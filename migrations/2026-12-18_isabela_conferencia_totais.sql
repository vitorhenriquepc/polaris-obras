-- 2026-12-18 — A conferência da Isabela diz também o zero.
--
-- Na prova da noite de 18/12, a pergunta "quais obras estão sem usina no monitoramento?" falhou: as seis obras
-- tinham acabado de ganhar a usina (2026-12-18_usinas_novas_solarview), a lista ficou vazia, e a lista vazia some
-- da resposta da ferramenta (jsonb_strip_nulls). A Isabela não sabia se era zero ou se a ferramenta não olhava
-- aquilo, e disse que não tinha como confirmar. Agora a isabela_t_conferencia traz em totais a quantidade de cada
-- lista, sempre, o zero também. O resto da função não mudou.

create or replace function public.isabela_t_conferencia(a jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_lim int := 60;
  v_res jsonb;
begin
  with
  fin_sem_usina as (
    select o.contrato, o.cliente, o.cidade, public.obra_ativa_em(o.id) as ativa_em
      from public.obras o
     where o.status = 'Finalizado' and coalesce(o.trilha, 'padrao') = 'padrao' and o.sem_monitoramento is null
       and not exists (select 1 from public.obra_usina x where x.obra_id = o.id)),
  usina_sem_mon as (
    select u.apelido, u.cidade, ob.contrato, ob.cliente
      from public.usinas u
      left join lateral (select o.contrato, o.cliente from public.obra_usina x join public.obras o on o.id = x.obra_id
                          where x.usina_id = u.id and x.saiu_em is null order by x.principal desc nulls last limit 1) ob on true
     where u.ativa and not exists (select 1 from public.usina_monitoramento m where m.usina_id = u.id and m.ativo)),
  usina_sem_obra as (
    select u.apelido, u.cidade from public.usinas u
     where u.ativa and not exists (select 1 from public.obra_usina x where x.usina_id = u.id)),
  cards as (
    select o.contrato, o.cliente,
           array_remove(array[
             case when exists (select 1 from public.campos_obrigatorios where campo = 'cliente_id' and ativo)
                   and coalesce(btrim(o.cliente), '') = '' and o.cliente_id is null then 'cliente' end,
             case when exists (select 1 from public.campos_obrigatorios where campo = 'contrato' and ativo)
                   and coalesce(btrim(o.contrato::text), '') = '' then 'contrato' end,
             case when exists (select 1 from public.campos_obrigatorios where campo = 'potencia_kwp' and ativo)
                   and coalesce(o.potencia_kwp, 0) <= 0 then 'potência' end,
             case when exists (select 1 from public.campos_obrigatorios where campo = 'vendedor_id' and ativo)
                   and o.vendedor_id is null then 'vendedor' end,
             case when exists (select 1 from public.campos_obrigatorios where campo = 'origem_lead' and ativo)
                   and coalesce(btrim(o.origem_lead), '') = '' then 'origem do lead' end,
             case when exists (select 1 from public.campos_obrigatorios where campo = 'tipo_telhado' and ativo)
                   and coalesce(btrim(o.tipo_telhado), '') = '' then 'tipo de telhado' end,
             case when exists (select 1 from public.campos_obrigatorios where campo = 'endereco' and ativo)
                   and coalesce(btrim(o.endereco), '') = '' then 'endereço' end], null) as falta
      from public.obras o
     where coalesce(o.trilha, 'padrao') = 'padrao' and o.cancelada_em is null),
  fichas as (
    select o.contrato, o.cliente,
           array_remove(array[
             case when exists (select 1 from public.campos_obrigatorios where campo = 'preco_negociado' and ativo)
                   and coalesce(f.preco_negociado, 0) <= 0 and coalesce(o.valor_projeto, 0) <= 0 then 'valor do projeto' end,
             case when exists (select 1 from public.campos_obrigatorios where campo = 'distancia_km' and ativo)
                   and coalesce(o.distancia_km, 0) <= 0 then 'distância em km' end], null) as falta
      from public.obra_financeiro f join public.obras o on o.id = f.obra_id
     where not coalesce(f.dispensado, false) and o.cancelada_em is null),
  nao_fecham as (
    select o.contrato, o.cliente, f.preco_negociado as preco, sum(pa.valor) as soma, count(*) as parcelas
      from public.obra_financeiro f
      join public.obra_parcelas pa on pa.obra_id = f.obra_id
      join public.obras o on o.id = f.obra_id
     where coalesce(f.preco_negociado, 0) > 0 and not coalesce(f.dispensado, false) and o.cancelada_em is null
     group by o.contrato, o.cliente, f.preco_negociado
    having abs(sum(pa.valor) - f.preco_negociado) > 1),
  sem_extrato as (
    select o.contrato, o.cliente, pa.numero, pa.valor, pa.vencimento, pa.recebida_em
      from public.obra_parcelas pa join public.obras o on o.id = pa.obra_id
     where pa.recebida and not exists (select 1 from public.extrato_rateio r where r.parcela_id = pa.id)),
  iguais as (
    select o.contrato, o.cliente, d.vencimento, d.valor, d.n
      from (select obra_id, vencimento, valor, count(*) as n from public.obra_parcelas
             where vencimento is not null and not coalesce(recebida, false)
             group by 1, 2, 3 having count(*) > 1) d
      join public.obras o on o.id = d.obra_id
     where o.cancelada_em is null),
  rec_sem_parcela as (
    select o.contrato, o.cliente, m.data_mov, r.valor
      from public.extrato_rateio r join public.extrato_movimentos m on m.id = r.movimento_id
      join public.obras o on o.id = r.obra_id
     where r.conta_codigo is null and m.valor > 0),
  mov_pend as (
    select m.data_mov, m.valor, m.memo from public.extrato_movimentos m where m.situacao = 'pendente'),
  divergente as (
    select o.contrato, o.cliente, o.valor_projeto, f.preco_negociado
      from public.obras o join public.obra_financeiro f on f.obra_id = o.id
     where coalesce(o.valor_projeto, 0) > 0 and coalesce(f.preco_negociado, 0) > 0
       and abs(o.valor_projeto - f.preco_negociado) > 1),
  regua as (
    select case
             when c.status_aprovacao = 'aprovada' and c.data_limite < current_date then 'aprovada com limite vencido (nunca vai sair)'
             when c.status_aprovacao = 'aprovada' and c.data_programada < current_date - 3 then 'aprovada e não enviada há mais de 3 dias'
             when c.status_aprovacao = 'aguardando' and c.data_programada < current_date - 7 then 'esperando aprovação há mais de 7 dias'
           end as ponto,
           o.contrato, o.cliente, m.nome as mensagem, c.data_programada, c.data_limite
      from public.regua_contatos c
      join public.obras o on o.id = c.obra_id
      left join public.regua_modelos m on m.codigo = c.modelo
     where c.status = 'pendente'
       and ((c.status_aprovacao = 'aprovada' and (c.data_limite < current_date or c.data_programada < current_date - 3))
         or (c.status_aprovacao = 'aguardando' and c.data_programada < current_date - 7)))
  select jsonb_strip_nulls(jsonb_build_object(
    'o_que_e', 'A conferência das 7h30, a mesma que vai ao grupo: cada ponto com a quantidade e, em listas, o que forma cada ponto (o mesmo critério). Em totais, a quantidade de cada lista, agora: zero quer dizer que não há nenhum. Lista com mais de ' || v_lim || ' itens vem cortada; o total diz quantos são.',
    'pontos', (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(public.conferir_saude()::jsonb) x),
    -- 18/12: o total de cada lista, sempre (o zero também). Sem ele, a lista vazia sumia da resposta, e a Isabela
    -- não sabia dizer "nenhuma" (prova de 18/12: as seis obras sem usina foram ligadas no meio da rodada).
    'totais', jsonb_build_object(
      'obras_finalizadas_sem_usina', (select count(*) from fin_sem_usina),
      'usinas_sem_monitoramento', (select count(*) from usina_sem_mon),
      'usinas_sem_obra', (select count(*) from usina_sem_obra),
      'cards_de_obra_incompletos', (select count(*) from cards where cardinality(falta) > 0),
      'fichas_financeiras_incompletas', (select count(*) from fichas where cardinality(falta) > 0),
      'fichas_com_parcelas_que_nao_fecham', (select count(*) from nao_fecham),
      'parcelas_recebidas_sem_extrato', (select count(*) from sem_extrato),
      'parcelas_iguais_no_mesmo_vencimento', (select count(*) from iguais),
      'recebimentos_sem_parcela', (select count(*) from rec_sem_parcela),
      'movimentos_do_extrato_sem_classificar', (select count(*) from mov_pend),
      'valor_do_projeto_diferente_do_financeiro', (select count(*) from divergente),
      'mensagens_da_regua_paradas', (select count(*) from regua)),
    'obras_finalizadas_sem_usina', (select case when count(*) > 0 then jsonb_build_object('total', count(*),
        'itens', jsonb_agg(jsonb_strip_nulls(jsonb_build_object('contrato', z.contrato, 'cliente', z.cliente, 'cidade', z.cidade,
                                                                'ativa_desde', public.isabela_dia(z.ativa_em)))
                           order by z.contrato) filter (where z.rn <= v_lim)) end
        from (select t.*, row_number() over (order by t.contrato) rn from fin_sem_usina t) z),
    'usinas_sem_monitoramento', (select case when count(*) > 0 then jsonb_build_object('total', count(*),
        'itens', jsonb_agg(jsonb_strip_nulls(jsonb_build_object('usina', z.apelido, 'cidade', z.cidade, 'contrato', z.contrato, 'cliente', z.cliente))
                           order by z.contrato) filter (where z.rn <= v_lim)) end
        from (select t.*, row_number() over (order by t.contrato) rn from usina_sem_mon t) z),
    'usinas_sem_obra', (select case when count(*) > 0 then jsonb_build_object('total', count(*),
        'itens', jsonb_agg(jsonb_strip_nulls(jsonb_build_object('usina', z.apelido, 'cidade', z.cidade))) filter (where z.rn <= v_lim)) end
        from (select t.*, row_number() over (order by t.apelido) rn from usina_sem_obra t) z),
    'cards_de_obra_incompletos', (select case when count(*) > 0 then jsonb_build_object('total', count(*),
        'itens', jsonb_agg(jsonb_strip_nulls(jsonb_build_object('contrato', z.contrato, 'cliente', z.cliente, 'falta', z.falta))
                           order by z.contrato) filter (where z.rn <= v_lim)) end
        from (select t.*, row_number() over (order by t.contrato) rn from cards t where cardinality(t.falta) > 0) z),
    'fichas_financeiras_incompletas', (select case when count(*) > 0 then jsonb_build_object('total', count(*),
        'itens', jsonb_agg(jsonb_strip_nulls(jsonb_build_object('contrato', z.contrato, 'cliente', z.cliente, 'falta', z.falta))
                           order by z.contrato) filter (where z.rn <= v_lim)) end
        from (select t.*, row_number() over (order by t.contrato) rn from fichas t where cardinality(t.falta) > 0) z),
    'fichas_com_parcelas_que_nao_fecham', (select case when count(*) > 0 then jsonb_build_object('total', count(*),
        'itens', jsonb_agg(jsonb_strip_nulls(jsonb_build_object('contrato', z.contrato, 'cliente', z.cliente, 'preco', z.preco,
                                                                'soma_das_parcelas', z.soma, 'parcelas', z.parcelas,
                                                                'diferenca', z.soma - z.preco))
                           order by z.contrato) filter (where z.rn <= v_lim)) end
        from (select t.*, row_number() over (order by t.contrato) rn from nao_fecham t) z),
    'parcelas_recebidas_sem_extrato', (select case when count(*) > 0 then jsonb_build_object('total', count(*),
        'itens', jsonb_agg(jsonb_strip_nulls(jsonb_build_object('contrato', z.contrato, 'cliente', z.cliente, 'parcela', z.numero,
                                                                'valor', z.valor, 'vencimento', public.isabela_dia(z.vencimento),
                                                                'recebida_em', public.isabela_dia(z.recebida_em)))
                           order by z.contrato, z.numero) filter (where z.rn <= v_lim)) end
        from (select t.*, row_number() over (order by t.contrato, t.numero) rn from sem_extrato t) z),
    'parcelas_iguais_no_mesmo_vencimento', (select case when count(*) > 0 then jsonb_build_object('total', count(*),
        'itens', jsonb_agg(jsonb_build_object('contrato', z.contrato, 'cliente', z.cliente, 'vencimento', public.isabela_dia(z.vencimento),
                                              'valor', z.valor, 'quantas', z.n) order by z.contrato)) end
        from iguais z),
    'recebimentos_sem_parcela', (select case when count(*) > 0 then jsonb_build_object('total', count(*),
        'itens', jsonb_agg(jsonb_build_object('contrato', z.contrato, 'cliente', z.cliente, 'data', public.isabela_dia(z.data_mov),
                                              'valor', z.valor) order by z.data_mov) filter (where z.rn <= v_lim)) end
        from (select t.*, row_number() over (order by t.data_mov) rn from rec_sem_parcela t) z),
    'movimentos_do_extrato_sem_classificar', (select case when count(*) > 0 then jsonb_build_object('total', count(*),
        'itens', jsonb_agg(jsonb_build_object('data', public.isabela_dia(z.data_mov), 'valor', z.valor, 'descricao', left(z.memo, 60))
                           order by z.data_mov) filter (where z.rn <= v_lim)) end
        from (select t.*, row_number() over (order by t.data_mov) rn from mov_pend t) z),
    'valor_do_projeto_diferente_do_financeiro', (select case when count(*) > 0 then jsonb_build_object('total', count(*),
        'itens', jsonb_agg(jsonb_build_object('contrato', z.contrato, 'cliente', z.cliente, 'valor_no_card', z.valor_projeto,
                                              'preco_no_financeiro', z.preco_negociado) order by z.contrato) filter (where z.rn <= v_lim)) end
        from (select t.*, row_number() over (order by t.contrato) rn from divergente t) z),
    'mensagens_da_regua_paradas', (select case when count(*) > 0 then jsonb_build_object('total', count(*),
        'itens', jsonb_agg(jsonb_strip_nulls(jsonb_build_object('ponto', z.ponto, 'contrato', z.contrato, 'cliente', z.cliente,
                                                                'mensagem', z.mensagem, 'programada', public.isabela_dia(z.data_programada),
                                                                'limite', public.isabela_dia(z.data_limite)))
                           order by z.data_programada) filter (where z.rn <= v_lim)) end
        from (select t.*, row_number() over (order by t.data_programada) rn from regua t) z)
  )) into v_res;
  return v_res;
end $function$;

revoke execute on function public.isabela_t_conferencia(jsonb) from public;
revoke execute on function public.isabela_t_conferencia(jsonb) from anon;
revoke execute on function public.isabela_t_conferencia(jsonb) from authenticated;
grant execute on function public.isabela_t_conferencia(jsonb) to service_role;

-- A prova: "não encontrei nenhuma obra sem usina" é uma resposta certa, e a regra de "não pode dizer" das perguntas 30
-- e 31 a reprovava. Fica só o que é não conseguir responder ("não tenho como", "não consigo", "não consegui").
update public.isabela_prova
   set nao_pode_conter = array['\mnao (tenho como|consigo|consegui)', '\m[0-9a-f]{8}\M']
 where id in (30, 31);
