-- 02/12 (Vitor): "O resumo do mês você pode estender para os outros clientes. Tomar cuidado
-- quando for algum erro, alguma coisa que não comunicou o Wi-Fi: se não produziu conforme o
-- esperado, enviar a mensagem informando que dia tal ficou desconectado do Wi-Fi, então esse
-- mês não conseguimos acompanhar o dado."
--
-- O que muda:
--
-- 1. Quem recebe. Com config.resumo_mensal_todos = 1, o resumo do cliente modelo vale para
--    todo cliente do pós-venda (obra_no_posvenda) com usina no mês, além dos de
--    resumo_mensal_obras. Continua igual o resto: entra na régua como `aguardando`, a
--    equipe aprova um a um (regra 3.5), sai às 9h do dia 5 ou do próximo dia útil.
--    O resumo escrito pela IA (mensagens-usina-auto, dia 5) fica desligado
--    (pilula_mensal_ativa = 0): com os dois, o cliente receberia dois resumos.
--
-- 2. Usina sem comunicação no mês (resumo_mensal_obra):
--    * o motivo de cada dia zerado sai das leituras do SolarView do período; sem leitura
--      nenhuma (de 24/11 a 02/12 o nosso sistema ficou parado, armadilha 50), vale a
--      leitura de logo antes ou de logo depois, e só para dizer "sem comunicação";
--    * dias sem comunicação saem numa seção própria, "📶 Dias sem internet": a usina
--      ficou desconectada do Wi-Fi e não conseguimos acompanhar a geração desses dias,
--      com o que o sol daria, "que não estão no total acima". Os outros dias zerados
--      continuam em "⚠️ Dias sem geração", como antes;
--    * com dia sem comunicação, uma linha logo abaixo da economia diz que os números não
--      incluem esses dias;
--    * a comparação com o mês anterior ("+12% em relação a outubro") só sai se nenhum dos
--      dois meses teve dia zerado: com dias faltando, a porcentagem engana.
--
-- 3. Registro que não começa na instalação. João Vitor (instalado em 27/07, com dado só de
--    setembro: a internet chegou em 18/09) e Arnaldo (12/05, dado de agosto) leriam
--    "Desde a instalação (setembro/2026)" e um retorno do investimento menor que o real.
--    Quando o primeiro mês com dado é mais de um mês depois da instalação, o acumulado vira
--    "Desde setembro/2026 (desde quando temos o registro da usina)" e o retorno não sai.
--
-- 4. "Olá, {nome}!": empresa e igreja sem `chamar_de` liam "Olá, Igreja!" e "Olá, Tanaka!".
--    Agora o primeiro nome do cadastro só vale para residencial e rural; nos outros, sem
--    `chamar_de`, sai "Olá!". A Tays está como comercial (o açougue) e ganha chamar_de.
--
-- Simulado antes de gravar, com uma cópia da função (_rm_teste) dentro de um bloco que
-- termina em raise, novembro para os 69 clientes do pós-venda com usina: 62 com resumo
-- (7 param por falta do número do mês de uma usina), 47 com o texto igual ao de antes,
-- byte a byte (entre eles o Gilberto e a academia). Mudaram 22, todos pelo que está acima:
-- 11 com dias sem comunicação, 2 com registro parcial (João Vitor e Arnaldo), 4 empresas e
-- igrejas com "Olá!" e 5 sem a comparação porque outubro teve dias zerados.

-- ───── 1 e 2: resumo_mensal_obra, trecho a trecho (cada trecho tem de existir uma vez) ─────
do $do$
declare
  d text := pg_get_functiondef('public.resumo_mensal_obra(uuid,date)'::regprocedure);
  r record;
begin
  if position('v_reg_parcial' in d) > 0 then return; end if;   -- já aplicada
  for r in select * from (values
    -- variáveis novas
    (1, $a$  t text; x jsonb;
$a$, $b$  t text; x jsonb;
  v_zero_ant boolean; v_sem_com boolean := false; v_inst_min date; v_reg_parcial boolean := false; v_cab boolean;
$b$),
    -- saudação: o primeiro nome do cadastro só para pessoa
    (2, $a$initcap(split_part(trim(v_o.cliente), ' ', 1)));$a$,
        $b$case when coalesce((select ob.categoria from obras ob where ob.id = p_obra), 'residencial') in ('residencial', 'rural')
                              then initcap(split_part(trim(v_o.cliente), ' ', 1)) end);$b$),
    (3, $a$|| 'Olá, ' || v_primeiro || '! Aqui vai o resumo do mês:'$a$,
        $b$|| 'Olá' || coalesce(', ' || v_primeiro, '') || '! Aqui vai o resumo do mês:'$b$),
    -- registro que começa depois da instalação
    (4, $a$left join obra_usina ou on ou.obra_id = p_obra and ou.usina_id = u.id and ou.saiu_em is null;$a$,
        $b$left join obra_usina ou on ou.obra_id = p_obra and ou.usina_id = u.id and ou.saiu_em is null;
  -- o primeiro mês com dado mais de um mês depois da instalação: o acumulado não é "desde a
  -- instalação" e o retorno do investimento sairia menor que o real (02/12)
  select min(u.inst) into v_inst_min from public._rm_usinas(p_obra, v_fim) u;
  v_reg_parcial := not coalesce(v_hist, false) and v_desde is not null and v_inst_min is not null
                   and v_desde > (date_trunc('month', v_inst_min) + interval '1 month')::date;$b$),
    -- o motivo dos dias zerados: sem leitura no período, a de logo antes ou depois
    (5, $a$select r.id, r.grp, string_agg(distinct l.status, ', ') as status$a$,
        $b$select r.id, r.grp,
           -- sem leitura nenhuma no período (o nosso sistema parado de 24/11 a 02/12,
           -- armadilha 50): vale a leitura de logo antes ou de logo depois, e só para
           -- dizer "sem comunicação" (02/12)
           coalesce(string_agg(distinct l.status, ', '),
                    (select string_agg(distinct l2.status, ', ') from usina_leitura l2
                      where l2.usina_id = r.id and l2.status ~ 'datalogger'
                        and (l2.lida_em at time zone 'America/Sao_Paulo')::date between r.ini - 1 and r.fim + 3)) as status$b$),
    (6, $a$from run r join usina_leitura l on l.usina_id = r.id$a$,
        $b$from run r left join usina_leitura l on l.usina_id = r.id$b$),
    (7, $a$group by r.id, r.grp),$a$, $b$group by r.id, r.grp, r.ini, r.fim),$b$),
    -- mês anterior com dia zerado; e se houve dia sem comunicação neste
    (8, $a$  select inter.j, desl.j into v_inter, v_desl from inter, desl;$a$,
        $b$,
  zant as (select coalesce(bool_or(d.zero and not d.desliga), false) as z from d where d.dia >= v_ant and d.dia < v_mes)
  select inter.j, desl.j, zant.z into v_inter, v_desl, v_zero_ant from inter, desl, zant;
  v_sem_com := exists (select 1 from jsonb_array_elements(coalesce(v_inter, '[]'::jsonb)) e
                        where e.value->>'motivo' = 'sem comunicação');
  -- dia zerado num dos dois meses (sem comunicação ou parada): a porcentagem engana (02/12)
  v_ant_cheio := v_ant_cheio and v_inter is null and not coalesce(v_zero_ant, false);$b$),
    -- logo abaixo da economia: os números não incluem os dias sem internet
    (9, $a$  if v_n > 1 then
    t := t || E'\n*Por usina*$a$,
        $b$  if v_sem_com then
    t := t || '_Esses números não incluem os dias sem internet (veja abaixo)._' || E'\n';
  end if;
  if v_n > 1 then
    t := t || E'\n*Por usina*$b$),
    -- "📶 Dias sem internet" antes, e os outros dias zerados como antes
    (10, $a$    t := t || E'\n⚠️ *Dias sem geração*\n';
    for x in select * from jsonb_array_elements(v_inter) loop$a$,
         $b$    -- Sem comunicação, a usina pode ter gerado: só não recebemos o número (Vitor,
    -- 02/12: "ficou desconectado do Wi-Fi, então esse mês não conseguimos acompanhar o
    -- dado"). Seção própria, fora dos "dias sem geração".
    v_cab := false;
    for x in select e.value from jsonb_array_elements(v_inter) e where e.value->>'motivo' = 'sem comunicação' loop
      if not v_cab then t := t || E'\n📶 *Dias sem internet*\n'; v_cab := true; end if;
      t := t || '• ' || case when v_n > 1 then (x->>'apelido') || ': ' else '' end
        || case when (x->>'de') = (x->>'ate')
                then case when v_n > 1 then 'em ' else 'Em ' end || to_char((x->>'de')::date, 'DD/MM')
                else case when v_n > 1 then 'de ' else 'De ' end || to_char((x->>'de')::date, 'DD/MM')
                     || ' a ' || to_char((x->>'ate')::date, 'DD/MM') end
        || case when ((x->>'ate')::date - (x->>'de')::date + 1) <> (x->>'dias_no_mes')::int
                then ' (' || (x->>'dias_no_mes') || ' dia' || case when (x->>'dias_no_mes')::int = 1 then '' else 's' end
                     || ' em ' || v_nome_mes || ')' else '' end
        || ', a usina ficou desconectada do Wi-Fi, então não conseguimos acompanhar a geração '
        || case when (x->>'de') = (x->>'ate') then 'desse dia' else 'desses dias' end
        || case when coalesce((x->>'kwh_previsto')::numeric, 0) > 0 then
             '. Pelo sol, a geração esperada era de cerca de ' || public._rm_num((x->>'kwh_previsto')::numeric, 0)
             || ' kWh (≈ R$ ' || public._rm_num((x->>'economia_prevista')::numeric, 0) || '), que não estão no total acima'
           else '' end || '.' || E'\n';
    end loop;
    v_cab := false;
    for x in select e.value from jsonb_array_elements(v_inter) e where e.value->>'motivo' is distinct from 'sem comunicação' loop
      if not v_cab then t := t || E'\n⚠️ *Dias sem geração*\n'; v_cab := true; end if;$b$),
    -- o acumulado sem afirmar "desde a instalação" quando o registro começa depois
    (11, $a$  t := t || E'\n📈 *Desde a instalação*' || coalesce(' (' || v_nomes[extract(month from v_desde)::int] || '/' || extract(year from v_desde) || ')', '') || E'\n'$a$,
         $b$  t := t || case when v_reg_parcial
                 then E'\n📈 *Desde ' || v_nomes[extract(month from v_desde)::int] || '/' || extract(year from v_desde) || '*' || E'\n'
                      || '_(desde quando temos o registro ' || case when v_n > 1 then 'das usinas' else 'da usina' end || ')_'
                 else E'\n📈 *Desde a instalação*' || coalesce(' (' || v_nomes[extract(month from v_desde)::int] || '/' || extract(year from v_desde) || ')', '') end
    || E'\n'$b$),
    (12, $a$  if coalesce(v_o.valor_projeto, 0) > 0 and not v_o.externo then
    t := t || 'Isso já é ' || public._rm_num(v_acum * v_tar$a$,
         $b$  if coalesce(v_o.valor_projeto, 0) > 0 and not v_o.externo and not v_reg_parcial then
    t := t || 'Isso já é ' || public._rm_num(v_acum * v_tar$b$),
    (13, $a$'interrupcoes', coalesce(v_inter, '[]'::jsonb),$a$,
         $b$'interrupcoes', coalesce(v_inter, '[]'::jsonb),
    'sem_comunicacao', v_sem_com, 'registro_completo', not v_reg_parcial,$b$)
  ) v(n, velho, novo) order by n loop
    if (length(d) - length(replace(d, r.velho, ''))) / length(r.velho) <> 1 then
      raise exception 'resumo_mensal_obra: o trecho % não aparece exatamente uma vez', r.n;
    end if;
    d := replace(d, r.velho, r.novo);
  end loop;
  execute d;
end $do$;

-- ───── 1: quem recebe ─────
create or replace function public.resumo_mensal_enfileirar(p_mes date default null::date, p_envio date default null::date, p_simular boolean default true)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_mes   date := date_trunc('month', coalesce(p_mes, (current_date - interval '1 month')::date))::date;
  v_prox  date;
  v_dia   int  := coalesce((select valor::int from config where chave = 'resumo_mensal_dia'), 5);
  v_envio date;
  v_obras uuid[];
  v_o     uuid;
  r       jsonb;
  v_id    bigint;
  v_nomes text[] := array['janeiro','fevereiro','março','abril','maio','junho','julho','agosto',
                          'setembro','outubro','novembro','dezembro'];
  itens   jsonb := '[]'::jsonb;
begin
  if session_user = 'authenticator' and coalesce(auth.role(), '') <> 'service_role' and not is_autorizado() then
    return jsonb_build_object('ok', false, 'erro', 'Sem permissão.');
  end if;
  v_prox := (v_mes + interval '1 month')::date;
  if p_envio is not null then
    if public.proximo_dia_util(p_envio) <> p_envio then
      return jsonb_build_object('ok', false, 'erro', to_char(p_envio, 'DD/MM') || ' não é dia útil.');
    end if;
    v_envio := p_envio;
  else
    -- nunca hoje: precisa sobrar tempo para alguém aprovar antes das 9h
    v_envio := public.proximo_dia_util(greatest(v_prox + (v_dia - 1), current_date + 1));
  end if;
  if v_envio <= current_date then
    return jsonb_build_object('ok', false, 'erro', 'O envio precisa ser depois de hoje, para dar tempo de aprovar.');
  end if;

  select coalesce(array_agg(x::uuid), '{}') into v_obras
  from unnest(string_to_array(replace(coalesce((select valor from config where chave = 'resumo_mensal_obras'), ''), ' ', ''), ',')) x
  where x <> '';
  -- 02/12 (Vitor: "pode estender para os outros clientes"): todo cliente do pós-venda com
  -- usina no mês, depois dos clientes modelo
  if coalesce((select valor from config where chave = 'resumo_mensal_todos'), '0') = '1' then
    v_obras := v_obras || coalesce((select array_agg(o.id order by o.cliente) from obras o
                                     where public.obra_no_posvenda(o.id) and not (o.id = any(v_obras))
                                       and exists (select 1 from public._rm_usinas(o.id, (v_prox - 1)))), '{}');
  end if;

  foreach v_o in array v_obras loop
    if exists (select 1 from regua_contatos c
               where c.obra_id = v_o and c.modelo = 'resumo_mensal'
                 and c.data_programada >= v_prox and c.data_programada < (v_prox + interval '1 month')::date) then
      itens := itens || jsonb_build_object('obra_id', v_o, 'pulado', 'já existe o resumo de ' || v_nomes[extract(month from v_mes)::int]);
      continue;
    end if;
    r := public.resumo_mensal_obra(v_o, v_mes);
    if not coalesce((r->>'ok')::boolean, false) then
      itens := itens || jsonb_build_object('obra_id', v_o, 'pulado', r->>'erro', 'falta_geracao', r->'falta_geracao',
                                           'cliente', (select ob.cliente from obras ob where ob.id = v_o));
      continue;
    end if;
    if not (r->>'grupo')::boolean or (r->>'optout')::boolean then
      itens := itens || jsonb_build_object('obra_id', v_o, 'cliente', r->>'cliente',
                                           'pulado', case when (r->>'optout')::boolean then 'cliente pediu para sair' else 'sem grupo no WhatsApp' end);
      continue;
    end if;
    v_id := null;
    if not p_simular then
      insert into regua_contatos (obra_id, modelo, data_programada, data_limite, status, status_aprovacao,
                                  texto_custom, bloqueio_motivo)
      values (v_o, 'resumo_mensal', v_envio, v_envio + 10, 'pendente', 'aguardando', r->>'texto',
              'Resumo de ' || v_nomes[extract(month from v_mes)::int] || ' · sai às 9h de '
              || to_char(v_envio, 'DD/MM') || ' se aprovado (se não, às 9h do próximo dia útil depois da aprovação)')
      returning id into v_id;
    end if;
    itens := itens || jsonb_build_object('obra_id', v_o, 'cliente', r->>'cliente', 'contato_id', v_id,
                                         'envio', v_envio, 'texto', r->>'texto',
                                         'sem_comunicacao', r->'sem_comunicacao');
  end loop;

  return jsonb_build_object('ok', true, 'simular', p_simular, 'mes', v_mes, 'envio', v_envio, 'itens', itens);
end $function$;

-- ───── as chaves ─────
insert into config (chave, valor) values
  ('resumo_mensal_todos', '1'),
  ('resumo_mensal_por_rodada', '15')
on conflict (chave) do update set valor = excluded.valor;
-- o resumo escrito pela IA (dia 5) sai: com os dois, o cliente receberia dois resumos
update config set valor = '0' where chave = 'pilula_mensal_ativa';

-- a Tays está como comercial (o açougue), e é pessoa: "Olá, Tays!"
update clientes c set chamar_de = 'Tays'
  from obras o
 where o.cliente_id = c.id and o.cliente = 'TAYS VALESE DIAS DO PRADO' and c.chamar_de is null;

-- ───── o envio em levas, dentro das 9h: de 10 em 10 minutos, das 9h00 às 9h50 ─────
-- O resumo-mensal v3 manda até resumo_mensal_por_rodada (15) por rodada, com 1,5 s entre
-- um e outro: o cron espera 60 s pela resposta. Seis rodadas dão 90 por dia; são ~60.
select cron.alter_job((select jobid from cron.job where jobname = 'resumo-mensal'),
                      schedule := '0,10,20,30,40,50 12 * * 1-5');
