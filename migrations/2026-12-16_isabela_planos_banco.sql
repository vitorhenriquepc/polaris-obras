-- 16/12: a ferramenta de planos da Isabela, a parte do banco (item 8 da lista de 16/12). Na prova fixa,
-- "Quanto custa o plano completo para 20 placas?" subia para o modelo caro (US$ 0,03) porque não havia
-- ferramenta de planos. E, desde 16/12, a revisão de 6 meses pede ao cliente "VALOR" para saber o preço do
-- Completo: quem responde é a equipe, e a Isabela passa a dizer o preço certo do porte do cliente.
--
-- A edge function isabela-grupo ainda não declara a ferramenta: até ela ser publicada (depois da prova fixa),
-- nada chama a isabela_t_planos.
--
-- 1) plano_frase_obra(obra): a frase do plano que a régua mandava na revisão de 6 meses ({plano_frase}), agora
--    numa função só, que o regua_texto e a ferramenta usam. O texto não mudou: conferido em todas as obras,
--    antes e depois.
-- 2) regua_texto: o {plano_frase} chama a plano_frase_obra (nenhum modelo da régua usa o {plano_frase} desde
--    16/12, mas ele continua valendo).
-- 3) isabela_t_planos(a): a tabela de planos (todos os ativos), o adicional por endereço e, com obra_id, o
--    contrato de agora, os módulos, os endereços, a frase do plano e o Completo para o porte dela; com modulos
--    (e enderecos), o Completo para esse porte. Acima de 125 módulos é sob consulta, e a ferramenta diz isso.
-- 4) isabela_ferramenta: o caso 'planos'.

create or replace function public.plano_frase_obra(p_obra uuid)
 returns text
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_o record; v_c record; v_cp record; v_achou boolean; v_end int; v_adic numeric; v_anual numeric; v_frase text;
begin
  select * into v_o from obras where id = p_obra;
  if v_o is null then return null; end if;

  select pc.plano_codigo, pc.fim, coalesce(pc.valor, 0) as valor,
         split_part(coalesce(pl.nome, pc.plano_codigo), ' — ', 1) as nome,
         coalesce(pl.inclui_visita, false) as visita
    into v_c
    from plano_contratos pc left join planos pl on pl.codigo = pc.plano_codigo
   where pc.obra_id = p_obra and pc.status = 'ativo' and (pc.fim is null or pc.fim >= current_date)
   order by pc.inicio desc nulls last limit 1;

  if v_c.plano_codigo is not null and v_c.visita then
    return 'Seu *plano ' || v_c.nome || '* já inclui essa visita — é só me dizer o melhor dia que a gente agenda.';
  end if;

  v_frase := case when v_c.plano_codigo is null then ''
                  else 'Hoje você já tem o *plano ' || v_c.nome || '*'
                       || case when v_c.valor = 0 and v_c.fim is not null
                               then ' de cortesia até *' || to_char(v_c.fim, 'DD/MM/YYYY') || '*' else '' end
                       || ': a gente acompanha a geração e avisa se a usina parar. ' end
             || 'A revisão presencial faz parte do *plano Completo*';

  select pl.preco_anual, pl.preco_mensal, pl.desconto_servicos into v_cp
    from planos pl
   where pl.ativo and pl.nivel = 3
     and coalesce(v_o.qtd_modulos, 0) between coalesce(pl.mod_min, 0) and coalesce(pl.mod_max, 9999)
   order by pl.mod_min limit 1;
  v_achou := found;
  v_end := greatest(1, coalesce((select count(distinct coalesce(nullif(btrim(coalesce(u.endereco,'')),''), u.cidade))
                                   from obra_usina ou join usinas u on u.id = ou.usina_id
                                  where ou.obra_id = p_obra and u.ativa and ou.saiu_em is null), 1));
  v_adic := coalesce((select valor::numeric from config where chave = 'plano_endereco_adicional'), 0) * (v_end - 1);

  if coalesce(v_o.qtd_modulos, 0) = 0 or not v_achou then
    v_frase := v_frase || ', com a visita técnica anual, a limpeza e o laudo — te mando o valor para o seu sistema.';
  elsif v_cp.preco_anual is null then
    v_frase := v_frase || ': para o seu sistema, com *' || v_o.qtd_modulos || ' módulos*, o valor é sob consulta, '
               || 'e ele inclui a visita técnica anual, com a limpeza e o laudo.';
  else
    v_anual := v_cp.preco_anual + v_adic;
    v_frase := v_frase || ': para o seu sistema, com *' || v_o.qtd_modulos || ' módulos*, ele sai por *R$ '
               || public._rm_num(v_anual, case when v_anual = round(v_anual) then 0 else 2 end) || '/ano*'
               || case when v_end = 1 and v_cp.preco_mensal is not null
                       then ' (ou R$ ' || public._rm_num(v_cp.preco_mensal, 2) || '/mês)'
                       when v_end > 1 then ' (já com ' || (v_end - 1) || ' endereço' || case when v_end > 2 then 's' else '' end
                                           || ' além do primeiro — a visita é em cada um)'
                       else '' end
               || ' e inclui a visita técnica anual, com a limpeza e o laudo'
               || case when coalesce(v_cp.desconto_servicos, 0) > 0
                       then ', e *' || public._rm_num(v_cp.desconto_servicos, 0) || '% de desconto* em outros serviços'
                       else '' end || '.';
  end if;
  return v_frase;
end $function$;
revoke execute on function public.plano_frase_obra(uuid) from public;
revoke execute on function public.plano_frase_obra(uuid) from anon;
revoke execute on function public.plano_frase_obra(uuid) from authenticated;
grant execute on function public.plano_frase_obra(uuid) to service_role;

CREATE OR REPLACE FUNCTION public.regua_texto(p_obra uuid, p_modelo text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_o record; v_m record; v_t text; v_g record; v_c record;
begin
  select * into v_o from obras where id = p_obra;
  select * into v_m from regua_modelos where codigo = p_modelo;
  if v_o is null or v_m is null then return null; end if;

  v_t := replace(v_m.texto, '{nome}', public.nome_tratamento(v_o.cliente, v_o.categoria));
  v_t := replace(v_t, '{link_relatorio}',
      'https://obras.polarisenergiasolar.com/relatorio.html?id=' || coalesce(v_o.slug,''));
  v_t := replace(v_t, '{concessionaria}',
      coalesce(nullif(trim(v_o.concessionaria),''), 'concessionária de energia'));

  if v_t like '%{kwh}%' or v_t like '%{economia}%' or v_t like '%{arvores}%' or v_t like '%{desempenho}%' then
    select * into v_g from public.obra_geracao_total(p_obra);
    v_t := replace(v_t, '{kwh}',
             coalesce(replace(to_char(v_g.kwh,'FM999G999G999'), ',', '.'), '—'));
    v_t := replace(v_t, '{economia}',
             coalesce(replace(to_char(v_g.economia,'FM999G999G999'), ',', '.'), '—'));
    v_t := replace(v_t, '{desempenho}', coalesce(v_g.desempenho::text,'—'));
    v_t := replace(v_t, '{arvores}', coalesce(round(coalesce(v_g.kwh,0) * 0.0385 / 22)::text,'—'));
  end if;

  -- {plano_frase}: o plano que o cliente tem hoje e o Completo para o porte dele, tudo do banco (d180, 15/10).
  -- Nunca afirma preço que a tabela não tem. Desde 16/12 a frase mora na plano_frase_obra, que a ferramenta de
  -- planos da Isabela também usa; nenhum modelo da régua usa o {plano_frase} desde 16/12.
  if v_t like '%{plano_frase}%' then
    v_t := replace(v_t, '{plano_frase}', public.plano_frase_obra(p_obra));
  end if;

  -- {revisao_pedido} (16/12): a última linha da revisão de 6 meses. Quem tem plano com visita (o Completo)
  -- lê que a revisão já está incluída; o resto responde AGENDAR ou VALOR. Palavra, e não número: o número
  -- sozinho é cortesia para a escada (msg_trivial) e nota para a pesquisa de satisfação.
  if v_t like '%{revisao_pedido}%' then
    select split_part(coalesce(pl.nome, pc.plano_codigo), ' — ', 1) as nome,
           coalesce(pl.inclui_visita, false) as visita
      into v_c
      from plano_contratos pc left join planos pl on pl.codigo = pc.plano_codigo
     where pc.obra_id = p_obra and pc.status = 'ativo' and (pc.fim is null or pc.fim >= current_date)
     order by pc.inicio desc nulls last limit 1;
    v_t := replace(v_t, '{revisao_pedido}',
             case when coalesce(v_c.visita, false)
                  then 'Seu *plano ' || v_c.nome || '* já inclui essa revisão: responda *AGENDAR* e marcamos a visita.'
                  else 'Responda *AGENDAR* para marcar a visita ou *VALOR* para saber o preço.' end);
  end if;

  return v_t;
end; $function$;

create or replace function public.isabela_t_planos(a jsonb)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_obra uuid; v_o record; v_mod int; v_end int; v_adic_un numeric; v_cp record; v_contrato jsonb; v_completo jsonb;
begin
  v_adic_un := coalesce((select nullif(valor, '')::numeric from config where chave = 'plano_endereco_adicional'), 0);
  begin
    v_obra := nullif(a->>'obra_id', '')::uuid;
  exception when others then
    return jsonb_build_object('erro', 'obra_id inválido: use o id que a busca devolveu');
  end;
  if v_obra is not null then
    select * into v_o from obras where id = v_obra;
    if v_o is null then return jsonb_build_object('erro', 'obra não achada'); end if;
    v_mod := v_o.qtd_modulos;
    v_end := greatest(1, coalesce((select count(distinct coalesce(nullif(btrim(coalesce(u.endereco,'')),''), u.cidade))
                                     from obra_usina ou join usinas u on u.id = ou.usina_id
                                    where ou.obra_id = v_obra and u.ativa and ou.saiu_em is null), 1));
    select jsonb_build_object('plano', pc.plano_codigo, 'nome', split_part(coalesce(pl.nome, pc.plano_codigo), ' — ', 1),
             'status', pc.status, 'valor', pc.valor, 'forma', pc.forma, 'inicio', pc.inicio, 'fim', pc.fim,
             'cortesia', coalesce(pc.valor, 0) = 0, 'inclui_visita', coalesce(pl.inclui_visita, false))
      into v_contrato
      from plano_contratos pc left join planos pl on pl.codigo = pc.plano_codigo
     where pc.obra_id = v_obra and pc.status in ('ativo', 'aguardando_pagamento')
       and (pc.fim is null or pc.fim >= current_date)
     order by (pc.status = 'ativo') desc, pc.inicio desc nulls last limit 1;
  end if;
  begin
    v_mod := coalesce(nullif(a->>'modulos', '')::int, v_mod);
    v_end := greatest(1, coalesce(nullif(a->>'enderecos', '')::int, v_end, 1));
  exception when others then
    return jsonb_build_object('erro', 'modulos e enderecos são números inteiros');
  end;
  if coalesce(v_mod, 0) > 0 then
    select pl.codigo, pl.nome, pl.preco_anual, pl.preco_mensal, pl.desconto_servicos into v_cp
      from planos pl
     where pl.ativo and pl.nivel = 3 and v_mod between coalesce(pl.mod_min, 0) and coalesce(pl.mod_max, 9999)
     order by pl.mod_min limit 1;
    v_completo := jsonb_build_object('modulos', v_mod, 'enderecos', v_end, 'plano', v_cp.codigo, 'faixa', v_cp.nome,
      'sob_consulta', v_cp.preco_anual is null,
      'preco_anual', case when v_cp.preco_anual is not null then v_cp.preco_anual + v_adic_un * (v_end - 1) end,
      'preco_mensal', case when v_end = 1 then v_cp.preco_mensal end,
      'adicional_enderecos_ano', v_adic_un * (v_end - 1),
      'desconto_servicos_pct', v_cp.desconto_servicos);
  end if;
  return jsonb_build_object(
    'tabela', (select jsonb_agg(jsonb_build_object('plano', p.codigo, 'nome', p.nome, 'modulos_de', p.mod_min, 'modulos_ate', p.mod_max,
                 'preco_anual', p.preco_anual, 'preco_mensal', p.preco_mensal, 'inclui_visita', p.inclui_visita,
                 'desconto_servicos_pct', p.desconto_servicos) order by p.nivel, p.mod_min nulls first)
                 from planos p where p.ativo),
    'endereco_adicional_ano', v_adic_un,
    'obra', case when v_obra is null then null else jsonb_build_object('obra_id', v_obra, 'cliente', v_o.cliente,
              'contrato', v_o.contrato, 'modulos', v_o.qtd_modulos, 'enderecos', v_end, 'plano_atual', v_contrato,
              'frase_do_plano', public.plano_frase_obra(v_obra)) end,
    'completo_para', v_completo,
    'como_ler', 'Só o Completo tem a visita técnica anual (com a limpeza e o laudo com fotos). O preço do Completo é o da faixa de módulos; com mais de um endereço, soma o adicional por endereço além do primeiro (a visita é em cada um) e o mensal não vale. Acima de 125 módulos é sob consulta: não diga preço. O Essencial e o Ativo acompanham a geração e avisam se a usina parar, sem visita. frase_do_plano é o texto que a régua mandava ao cliente na revisão de 6 meses, com o plano de agora e o Completo para o porte dele.');
end $function$;
revoke execute on function public.isabela_t_planos(jsonb) from public;
revoke execute on function public.isabela_t_planos(jsonb) from anon;
revoke execute on function public.isabela_t_planos(jsonb) from authenticated;
grant execute on function public.isabela_t_planos(jsonb) to service_role;

do $do$
declare v_def text; v_novo text; v_ancora text; v_n int;
begin
  select pg_get_functiondef('public.isabela_ferramenta(text,jsonb,text)'::regprocedure) into v_def;
  v_ancora := $x$    when 'tempo' then return public.isabela_t_tempo(v_a);
$x$;
  v_n := (length(v_def) - length(replace(v_def, v_ancora, ''))) / length(v_ancora);
  if v_n <> 1 then raise exception 'isabela_ferramenta: o caso tempo aparece % vez(es), esperava 1.', v_n; end if;
  if position($x$'planos'$x$ in v_def) > 0 then raise exception 'isabela_ferramenta: já tem o caso planos.'; end if;
  v_novo := replace(v_def, v_ancora, v_ancora || $x$    when 'planos' then return public.isabela_t_planos(v_a);
$x$);
  execute v_novo;
end $do$;
