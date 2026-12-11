-- 11/12: duas correções vistas numa pergunta do Vitor no grupo do pós-venda.
--
-- O que aconteceu (11/12, à tarde):
--   16h16m56  Vitor: "Tem alguma mensagem que precisa de aprovação ?"
--   16h17m01  Isabela: "Nada esperando aprovação agora ✅" (a aprovação pelo grupo, 5 s)
--   16h18m47  Vitor: "Alguma usina com geração baixa ?"          -> nenhuma resposta
--   16h21m37  Vitor: "Isabela Alguma usina com geração baixa ?"  -> resposta em 8 s
--
-- 1) A pergunta solta logo depois de falar com ela não chamava a Isabela. Pela regra de 10/12
--    (isabela_grupo_chamada), ela só responde quando é chamada pelo nome, por @ ou em cima de
--    uma mensagem dela. A pergunta das 16h18 veio 1m46 depois da resposta dela ao próprio
--    Vitor, e ficou sem resposta. Agora, a isabela_grupo_continua também chama quando:
--      · a mensagem é uma pergunta ("?"), escrita solta (sem responder em cima de nada),
--        que não começa pelo nome de alguém da equipe e não é cortesia ("ok?", "beleza?");
--      · a última mensagem do grupo (sem contar reação) é da Isabela respondendo a essa
--        mesma pessoa, ou é dessa pessoa chamando a Isabela;
--      · e veio há até isabela_grupo_continua_min (10) minutos. Em 0, a regra desliga.
--    Simulado com as mensagens de verdade do grupo (13 casos): a pergunta das 16h18 chama; a
--    mesma pergunta da Lívia, "Lívia, ...", "Ana, ...", sem "?", 12 minutos depois, em cima de
--    outra mensagem, depois de um aviso dela sem resposta a ninguém, "ok?" e "Beleza?" não.
--
-- 2) A resposta dela dizia que as duas usinas de Birigui (4985 e 4631) estavam "comunicando,
--    mas sem gerar há 17 e 24 dias. Confira o inversor". As duas não têm nenhum dia em
--    usina_dia: o SolarView diz "operando", mas não devolve a geração delas (armadilha 5:
--    não medir não é não gerar). A Isabela só repetiu a usinas_saude_calc, que dava "sem dado"
--    apenas quando também faltava o status do SolarView; com o status "operando", contava os
--    dias de sol desde a instalação e chamava de "sem gerar" (crítico). A usina_estado (o selo
--    da aba Usinas) já dizia certo: "sem dado — a plataforma não devolve nenhum dado". Agora:
--      · sem leitura nenhuma é "sem dado", com o status que for. Com "operando", a frase diz
--        que o inversor comunica, mas a geração não chega até aqui;
--      · dias de sol sem nenhuma leitura depois da última geração (o SolarView parou de mandar)
--        é "sem dado" também (sem_medicao), e não "sem gerar": só é "sem gerar" quando há dia
--        medido com zero depois da última geração.
--    Simulado em quatro datas (30/11, 05/12, 10/12 e 11/12), contra a função de antes, sem
--    gravar: mudam só as três usinas sem nenhum dia recebido. As duas de Birigui passam de
--    "crítico / sem gerar em dias de sol" a "sem dado" (em 05/12, João Batista era "poucos dias
--    medidos"), e o barracão da Igreja (4810), de "poucos dias medidos" a "sem dado". Nenhuma
--    outra usina muda, e o caminho "sem medição" não aparece em nenhuma das quatro datas.

insert into public.config (chave, valor) values ('isabela_grupo_continua_min', '10')
on conflict (chave) do nothing;

create or replace function public.isabela_grupo_continua(p_texto text, p_ref text, p_fone text)
returns boolean
language plpgsql
stable security definer
set search_path to 'public'
as $f$
declare
  v_n    text := public.isabela_norm(p_texto);
  v_min  int  := coalesce(nullif((select valor from public.config where chave = 'isabela_grupo_continua_min'), '')::int, 10);
  m      record;
  v_alvo text;
begin
  -- só a pergunta solta (sem responder em cima de nada); em cima de uma mensagem vale a isabela_grupo_chamada
  if v_min <= 0 or p_ref is not null or coalesce(p_fone, '') = '' or v_n = '' or p_texto !~ '\?' then
    return false;
  end if;
  -- quem começa chamando outra pessoa da equipe não fala com ela
  if exists (select 1 from public.equipe e
              where e.ativo and length(public.isabela_norm(split_part(btrim(e.nome), ' ', 1))) >= 3
                and v_n ~ ('^' || public.isabela_norm(split_part(btrim(e.nome), ' ', 1)) || '\M')) then
    return false;
  end if;
  -- cortesia não chama, nem com "?" ("ok?", "beleza?")
  if public.msg_trivial(btrim(regexp_replace(p_texto, '\?', '', 'g'))) then return false; end if;
  -- a última mensagem do grupo antes desta (a desta ainda não foi gravada), sem contar reação
  select g.de_isabela, g.referencia, g.fone, g.chamou_isabela, g.recebida_em into m
    from public.grupo_posvenda_mensagens g
   where g.tipo <> 'reacao'
   order by g.recebida_em desc, g.id desc
   limit 1;
  if not found or m.recebida_em < now() - make_interval(mins => v_min) then return false; end if;
  -- é a Isabela respondendo a esta mesma pessoa
  if m.de_isabela then
    if m.referencia is null then return false; end if;
    select g.fone into v_alvo from public.grupo_posvenda_mensagens g where g.zapi_message_id = m.referencia;
    return v_alvo is not null and public.fone_nucleo(v_alvo) = public.fone_nucleo(p_fone);
  end if;
  -- ou é esta mesma pessoa, que acabou de chamar a Isabela (e ela ainda não respondeu)
  return coalesce(m.chamou_isabela, false) and public.fone_nucleo(m.fone) = public.fone_nucleo(p_fone);
end $f$;

revoke execute on function public.isabela_grupo_continua(text, text, text) from public;
revoke execute on function public.isabela_grupo_continua(text, text, text) from anon;
revoke execute on function public.isabela_grupo_continua(text, text, text) from authenticated;
grant  execute on function public.isabela_grupo_continua(text, text, text) to service_role;

-- 1) o grupo_posvenda_gravar pergunta à isabela_grupo_continua quando a chamada não achou o nome
do $do$
declare
  d text := pg_get_functiondef('public.grupo_posvenda_gravar'::regproc);
  p text := $p$v_chamou := public\.isabela_grupo_chamada\(v_txt, v_ref\);$p$;
begin
  if (select count(*) from regexp_matches(d, p, 'g')) <> 1 then
    raise exception 'grupo_posvenda_gravar: trecho da chamada não achado exatamente uma vez';
  end if;
  d := regexp_replace(d, p, $r$v_chamou := public.isabela_grupo_chamada(v_txt, v_ref);
    -- 11/12: a pergunta solta de quem acabou de falar com ela também é para ela
    if not v_chamou and v_tipo = 'texto' then
      v_chamou := public.isabela_grupo_continua(v_txt, v_ref, v_fone);
    end if;$r$);
  execute d;
end $do$;

-- 2) a saúde da usina: sem leitura nenhuma é "sem dado", não "sem gerar"
do $do$
declare
  d text := pg_get_functiondef('public.usinas_saude_calc'::regproc);
  n int;
  p1 text := $p$and x\.kwh > 0\) as ult\n  from jan j$p$;
  p2 text := $p$a\.nublados, ult\.ult, s\.dias_sol,$p$;
  p3 text := $p$when b\.ult is null and b\.status_atual is null\s+then 'sem_dado'$p$;
  p4 text := $p$when b\.dias_sol >= b\.critdias\s+then 'parada'$p$;
  p5 text := $p$when 'sem_dado' then 'sem dado'$p$;
  p6 text := $p$when 'sem_dado' then 'Nenhuma medição recebida ainda\. '\s+\|\| coalesce\(cl\.nota_geracao \|\| '\.', 'Confira o cadastro no SolarView\.'\)$p$;
begin
  foreach n in array array[1,2,3,4,5,6] loop
    if (select count(*) from regexp_matches(d, (array[p1,p2,p3,p4,p5,p6])[n], 'g')) <> 1 then
      raise exception 'usinas_saude_calc: trecho % não achado exatamente uma vez', n;
    end if;
  end loop;
  d := regexp_replace(d, p1, $r$and x.kwh > 0) as ult,
         -- 11/12: o último dia com qualquer leitura. Sem leitura nenhuma não é "sem gerar":
         -- as duas de Birigui (4985, 4631) liam "confira o inversor" sem nenhum dia recebido
         (select max(x.dia) from usina_dia x where x.usina_id = j.id) as ult_medido
  from jan j$r$);
  d := regexp_replace(d, p2, 'a.nublados, ult.ult, ult.ult_medido, s.dias_sol,');
  d := regexp_replace(d, p3, $r$when b.ult_medido is null or (b.ult is null and b.status_atual is null) then 'sem_dado'$r$);
  d := regexp_replace(d, p4, $r$when b.dias_sol >= b.critdias and b.ult is not null and b.ult_medido <= b.ult then 'sem_medicao'
      when b.dias_sol >= b.critdias                                  then 'parada'$r$);
  d := regexp_replace(d, p5, $r$when 'sem_dado' then 'sem dado' when 'sem_medicao' then 'sem dado'$r$);
  d := regexp_replace(d, p6, $r$when 'sem_dado' then 'Nenhuma medição recebida ainda'
         || case when cl.status_atual = 'operando'
                 then ', mas o SolarView diz que o inversor comunica: a geração não chega até aqui. '
                 else '. ' end
         || coalesce(cl.nota_geracao || '.', 'Confira o cadastro no SolarView.')
    when 'sem_medicao' then 'Sem medição desde ' || to_char(cl.ult_medido,'DD/MM')
         || case when cl.status_atual = 'operando'
                 then ', mas o SolarView diz que o inversor comunica: a geração não chega até aqui. '
                 else '. ' end
         || 'Não dá para dizer se parou: confira a usina no SolarView.'$r$);
  execute d;
end $do$;
