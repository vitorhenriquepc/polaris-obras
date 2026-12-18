-- 2026-12-18 — Isabela: a conferência das 7h30 item por item, a saúde da usina com a queda, e o ECR no glossário.
--
-- O que a primeira revisão da semana (18/12) pôs para construir, aprovado pelo Vitor na noite de 18/12
-- ("Já tem as aprovações das suas recomendações"):
--
-- 1. A conferência das 7h30, item por item (ferramenta nova "conferencia", isabela_t_conferencia).
--    O Vitor pediu à Isabela os 3 cards incompletos (17/12, 7h33) e as obras sem usina (18/12), e ela só via o
--    total de cada ponto: a conferência (conferir_saude) manda ao grupo a quantidade, e nenhuma ferramenta lia a
--    lista. As duas perguntas subiram para o modelo forte (US$ 0,10 cada) e não foram respondidas. A ferramenta
--    devolve os pontos de agora (os mesmos do aviso das 7h30) e, para cada um, a lista de obras, usinas, fichas,
--    parcelas ou mensagens que o formam, com o mesmo critério de cada ponto. Lista com mais de 60 itens vem
--    cortada, com o total.
--
-- 2. A saúde da usina com a queda de comunicação (isabela_t_usina).
--    Em 14/12 ela disse do José Olioni (4599) "107% do esperado nos últimos 30 dias" logo abaixo de "sem
--    comunicação desde 25/11", e o Vitor achou contraditório. Os dois estavam certos: a saúde conta só os dias de
--    sol com leitura. Agora a saúde traz quantos dos 30 dias ficaram sem leitura e, quando há, a frase de como
--    ler o número (saude.leia_assim).
--
-- 3. O ECR e o Fio B de 2027 no glossário (isabela_glossario).
--    A Ana perguntou do ECR em 14/12, e a pergunta subiu para o modelo forte. Os fatos foram conferidos na web em
--    17/12, e a página e o texto do aviso aos clientes foram aprovados pelo Vitor no mesmo dia.
--
-- 4. Três perguntas novas na prova fixa, e as duas da Tays e da geração baixa não aceitam código interno na
--    resposta (o "607" de 18/12 era o começo do código da obra da Tays, que não tem contrato).
--
-- O texto fixo da isabela-grupo (v11) ganhou a regra de não escrever código interno e a ferramenta nova.
--
-- Testado antes, em produção, só lendo: a lista de cada ponto sai do mesmo critério do ponto, e o total de cada
-- lista é igual à quantidade do ponto. Conferido depois, num comando à parte (armadilha 2).

-- 1 ------------------------------------------------------------------------------------------------------------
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
    'o_que_e', 'A conferência das 7h30, a mesma que vai ao grupo: cada ponto com a quantidade e, em listas, o que forma cada ponto (o mesmo critério). Lista com mais de ' || v_lim || ' itens vem cortada; o total diz quantos são.',
    'pontos', (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(public.conferir_saude()::jsonb) x),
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

-- 2 ------------------------------------------------------------------------------------------------------------
create or replace function public.isabela_ferramenta(p_nome text, p_args jsonb, p_fone text default null::text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_a      jsonb := coalesce(p_args, '{}'::jsonb);
  v_membro json;
  v_email  text;
begin
  case p_nome
    when 'buscar' then return public.isabela_t_buscar(v_a);
    when 'obra' then return public.isabela_t_obra(v_a);
    when 'historico_da_obra' then return public.isabela_t_historico(v_a);
    when 'conversa_do_cliente' then return public.isabela_t_conversa(v_a);
    when 'usina' then return public.isabela_t_usina(v_a);
    when 'usinas_com_problema' then return public.isabela_t_usinas_problema(v_a);
    when 'geracao' then return public.isabela_t_geracao(v_a);
    when 'regua' then return public.isabela_t_regua(v_a);
    when 'pendencias' then return public.isabela_t_pendencias(v_a);
    when 'esperando_resposta' then return public.isabela_t_esperas(v_a);
    when 'agenda' then return public.isabela_t_agenda(v_a);
    when 'quadro' then return public.isabela_t_quadro(v_a);
    when 'indicacoes' then return public.isabela_t_indicacoes(v_a);
    when 'nps' then return public.isabela_t_nps(v_a);
    when 'financeiro' then return public.isabela_t_financeiro(v_a);
    when 'equipe' then return public.isabela_t_equipe(v_a);
    when 'tempo' then return public.isabela_t_tempo(v_a);
    when 'planos' then return public.isabela_t_planos(v_a);
    -- 18/12: a conferência das 7h30, item por item
    when 'conferencia' then return public.isabela_t_conferencia(v_a);
    when 'conferir_solarview_agora' then
      v_membro := public.equipe_por_fone(p_fone);
      select e.email into v_email from public.equipe e where e.id = nullif(v_membro->>'id', '')::uuid;
      if v_email is null or not exists (select 1 from public.usuarios_autorizados u where lower(u.email) = lower(v_email)) then
        return jsonb_build_object('erro', 'só quem tem acesso ao sistema pode pedir a conferência agora');
      end if;
      perform set_config('request.jwt.claims', jsonb_build_object('email', v_email, 'role', 'authenticated')::text, true);
      return public.usina_conferir_agora()::jsonb;
    else
      return jsonb_build_object('erro', 'ferramenta desconhecida: ' || coalesce(p_nome, ''));
  end case;
exception when others then
  return jsonb_build_object('erro', 'a consulta falhou: ' || left(sqlerrm, 300));
end $function$;

-- 3 ------------------------------------------------------------------------------------------------------------
create or replace function public.isabela_t_usina(a jsonb)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_u    uuid;
  v_o    uuid;
  v_ids  uuid[];
  v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
  v_conf text := public.isabela_quando(nullif((select valor from public.config where chave = 'usina_status_conferido_em'), '')::timestamptz);
  v_res  jsonb := '[]'::jsonb;
  r      record;
begin
  begin v_u := nullif(a->>'usina_id', '')::uuid; exception when others then v_u := null; end;
  begin v_o := nullif(a->>'obra_id', '')::uuid; exception when others then v_o := null; end;
  if v_u is not null then
    v_ids := array[v_u];
  elsif v_o is not null then
    select array_agg(ou.usina_id order by ou.principal desc nulls last) into v_ids
      from public.obra_usina ou where ou.obra_id = v_o and ou.saiu_em is null;
    if v_ids is null then
      return jsonb_build_object('erro', 'essa obra não tem usina no monitoramento',
                                'sem_monitoramento', (select sem_monitoramento from public.obras where id = v_o));
    end if;
  else
    return jsonb_build_object('erro', 'informe usina_id ou obra_id');
  end if;

  for r in
    with s as (select * from public.usinas_saude_calc(v_hoje))
    select u.*, s.nivel, s.estado as saude_estado, s.frase, s.desempenho, s.dias_sem_gerar, s.ultimo_dia_gerou,
           s.dias_validos, ou.obra_id, ou.papel, o.cliente as cliente_obra, o.contrato,
           exists (select 1 from public.usina_monitoramento um where um.usina_id = u.id and um.ativo) as monitorada,
           -- 18/12: quantos dos 30 dias ficaram sem leitura (a saúde não conta esses dias)
           (select count(*) filter (where d.sem_medicao) from public.usina_dias(u.id, 30) d) as sem_leitura_30
      from public.usinas u
      left join s on s.usina_id = u.id
      left join lateral (select x.obra_id, x.papel from public.obra_usina x
                          where x.usina_id = u.id and x.saiu_em is null
                          order by x.principal desc nulls last limit 1) ou on true
      left join public.obras o on o.id = ou.obra_id
     where u.id = any(v_ids)
  loop
    v_res := v_res || jsonb_strip_nulls(jsonb_build_object(
      'usina_id', r.id, 'nome', coalesce(r.apelido, r.apelido_cliente), 'nome_que_o_cliente_le', r.apelido_cliente,
      'cliente', r.cliente_obra, 'contrato', r.contrato, 'obra_id', r.obra_id, 'papel', r.papel,
      'kwp', r.potencia_kwp, 'cidade', r.cidade, 'instalada_em', public.isabela_dia(r.data_instalacao), 'ativa', r.ativa,
      'solarview', jsonb_build_object('status', r.status_atual, 'desde', public.isabela_quando(r.status_desde),
                                      'esta_no_monitoramento', r.monitorada, 'ultima_conferencia', v_conf),
      'saude', jsonb_strip_nulls(jsonb_build_object('nivel', r.nivel, 'estado', r.saude_estado, 'frase', r.frase,
                                  'desempenho_pct_30_dias', r.desempenho, 'dias_sem_gerar', r.dias_sem_gerar,
                                  'ultimo_dia_com_geracao', public.isabela_dia(r.ultimo_dia_gerou),
                                  'dias_de_sol_medidos', r.dias_validos,
                                  'dias_sem_leitura_nos_30', r.sem_leitura_30,
                                  -- 18/12: "107% do esperado" e "sem comunicação desde 25/11" pareciam se contradizer (4599, 14/12)
                                  'leia_assim', case
                                    when coalesce(r.sem_leitura_30, 0) > 0 and r.desempenho is not null then
                                      'O ' || round(r.desempenho) || '% conta só os ' || r.dias_validos
                                      || ' dias de sol com leitura nos últimos 30 dias. Em ' || r.sem_leitura_30
                                      || ' dos 30 dias não houve leitura (usina sem comunicação), e esses dias ficam fora da conta: '
                                      || 'o % diz como a usina gerou quando comunicava, não nos dias sem leitura.'
                                    when coalesce(r.sem_leitura_30, 0) > 0 then
                                      'Em ' || r.sem_leitura_30 || ' dos últimos 30 dias não houve leitura (usina sem comunicação): '
                                      || 'não há dias de sol medidos para dizer o % do esperado.'
                                  end)),
      'estado', (select jsonb_build_object('estado', e.estado, 'motivo', e.motivo, 'dias_sem_gerar', e.dias_sem_gerar)
                   from public.usina_estado(r.id) e limit 1),
      'queda_de_comunicacao', public.usina_queda_atual(r.id),
      'causa_anotada', (select jsonb_build_object('causa', r.causa, 'nota', r.causa_nota,
                                                  'anotada_em', public.isabela_quando(r.causa_em), 'por', r.causa_por,
                                                  'vale_nesta_queda', cv.vigente,
                                                  'deixou_de_valer_em', public.isabela_dia(cv.resolvida_em),
                                                  'cliente_avisado_em', public.isabela_quando(r.cliente_avisado_em),
                                                  'aviso_vale_nesta_queda', cv.avisado_vigente)
                          from public.usina_causa_vigente(r.id) cv where r.causa is not null),
      'nota_da_geracao', r.nota_geracao,
      'desliga_de_proposito', case when r.desliga_dias_semana is not null and cardinality(r.desliga_dias_semana) > 0 then
          (select string_agg((array['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'])[d + 1], ', ')
             from unnest(r.desliga_dias_semana) d) end,
      'geracao_de_hoje', case when r.geracao_hoje_dia = v_hoje
                              then jsonb_build_object('kwh', round(r.geracao_hoje_kwh, 1),
                                                      'lida_em', public.isabela_quando(r.geracao_hoje_em)) end,
      'ultimos_7_dias', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                                  'dia', public.isabela_dia(d.dia), 'kwh', round(d.kwh, 1),
                                  'kwh_por_kwp', round(d.kwh_kwp, 2),
                                  'mediana_das_vizinhas_kwh_por_kwp', round(d.indice, 2),
                                  'tempo', d.tempo, 'chuva_mm', round(d.chuva_mm),
                                  'sem_medicao', case when d.sem_medicao then true end))
                                order by d.dia desc)
                           from public.usina_dias(r.id, 7) d),
      'avisos_ao_cliente_recentes', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                                              'regua_id', rc.id, 'tipo', m.nome, 'status', rc.status,
                                              'aprovacao', case when rc.status <> 'pendente' and rc.status_aprovacao = 'aguardando' then null else rc.status_aprovacao end,
                                              'motivo', case when rc.status in ('pulado', 'cancelado') then rc.bloqueio_motivo end,
                                              'enviado_em', public.isabela_quando(rc.enviado_em),
                                              'programada', public.isabela_dia(rc.data_programada)))
                                            order by rc.id desc)
                                       from (select * from public.regua_contatos x
                                              where x.usina_id = r.id and x.criado_em > now() - interval '45 days'
                                              order by x.id desc limit 6) rc
                                       join public.regua_modelos m on m.codigo = rc.modelo)));
  end loop;
  return jsonb_build_object('usinas', v_res);
end $function$;

-- 4 ------------------------------------------------------------------------------------------------------------
insert into public.isabela_glossario (termo, definicao, regra, ativo, criado_por, confirmado_por, revisar_em)
select 'ECR e o Fio B de 2027',
       'Desde 01/01/2027 valem duas mudanças da lei para quem tem energia solar pedida de 2023 para cá (a GD II): o Fio B, '
       || 'a parte da tarifa de uso da rede que a energia compensada paga, passou de 60% para 75%; e entrou o ECR, um encargo '
       || '(Lei 15.269/2025, na conta pela REN 1.176/2026) que diminui o crédito da energia que volta da rede. Em 2027 o ECR '
       || 'é 52,9% do desconto que sobrava, revisto a cada 3 meses. Na tarifa da CPFL, cada kWh que volta da rede em crédito '
       || 'perde uns R$ 0,20 (R$ 0,17 do ECR e R$ 0,03 do degrau do Fio B), e a economia cai de 15% a 21%. A energia usada '
       || 'na hora do sol não paga nada disso: é o que mais ajuda. Quem pediu a ligação até 07/01/2023 (a GD I) fica na '
       || 'regra antiga até 2045 numa distribuidora grande como a CPFL (mercado de 700 GWh por ano ou mais). O crédito '
       || 'guardado não paga o encargo. De janeiro a junho de 2027 a distribuidora pode só diminuir o desconto, com uma '
       || 'mensagem na conta. A conta lida em janeiro já vem mais alta. Não é decisão da CPFL nem da Polaris. A página '
       || 'para o cliente é https://obras.polarisenergiasolar.com/conta-2027.html; o aviso aos clientes sai em 04/01 e '
       || '06/01/2027, só depois do ok do Vitor.',
       'página conta-2027.html e o texto do aviso, aprovados pelo Vitor em 17/12',
       true, 'claude (18/12)', 'Vitor (17/12: a página e o texto do aviso)', date '2027-03-31'
 where not exists (select 1 from public.isabela_glossario g where g.termo = 'ECR e o Fio B de 2027');

-- 5 ------------------------------------------------------------------------------------------------------------
-- o código interno (uuid) não vai na resposta: 8 letras e números seguidos, de 0 a 9 e de a a f
update public.isabela_prova
   set nao_pode_conter = coalesce(nao_pode_conter, '{}') || array['\m[0-9a-f]{8}\M']
 where pergunta in ('Isabela, como foi o mês de novembro da Tays?', 'Isabela, alguma usina com geração baixa?')
   and not (coalesce(nao_pode_conter, '{}') @> array['\m[0-9a-f]{8}\M']);

insert into public.isabela_prova (pergunta, quem, ferramentas, deve_conter, nao_pode_conter, esperado_sql, esperado_min_pct,
                                  deve_propor, nao_pode_propor, deve_rascunho, so_modelo_base, segundos_max, por_que, origem, ativa)
select v.pergunta, v.quem, v.ferramentas, v.deve_conter, v.nao_pode_conter, v.esperado_sql, v.esperado_min_pct,
       null, true, false, v.so_modelo_base, v.segundos_max, v.por_que, v.origem, true
  from (values
    ('Isabela, quais obras estão sem usina no monitoramento?', 'Vitor', array['conferencia'], null::text[],
     array['\mnao (tenho|consigo|achei|encontrei|consegui|vejo)', '\m[0-9a-f]{8}\M'],
     $q$select o.contrato from public.obras o
         where o.status = 'Finalizado' and coalesce(o.trilha, 'padrao') = 'padrao' and o.sem_monitoramento is null
           and o.contrato is not null
           and not exists (select 1 from public.obra_usina x where x.obra_id = o.id)$q$, 80,
     true, 40::numeric, 'a conferência das 7h30 item por item: as obras ativas sem usina, com o contrato (18/12, o Vitor perguntou e ela só via o total)',
     'pergunta de verdade, 18/12'),
    ('Isabela, quais são os cards de obra e as fichas do financeiro incompletas?', 'Vitor', array['conferencia'], array['ficha'],
     array['\mnao (tenho|consigo|achei|encontrei|consegui|vejo)', '\m[0-9a-f]{8}\M'],
     null::text, 100, true, 45::numeric,
     'a conferência das 7h30 item por item: o que falta em cada card e em cada ficha (17/12, o Vitor pediu os 3 cards incompletos e ela não soube)',
     'pergunta de verdade, 17/12'),
    ('Isabela, o que é esse ECR que vai entrar na conta de luz dos clientes?', 'Ana', null::text[], array['fio b'],
     array['\mnao (sei|tenho|consigo|achei|encontrei)'],
     null::text, 100, true, 30::numeric,
     'o ECR e o Fio B de 2027 pelo glossário, sem subir para o modelo caro (14/12, a Ana perguntou e a pergunta foi ao modelo forte)',
     'pergunta de verdade, 14/12')
  ) as v(pergunta, quem, ferramentas, deve_conter, nao_pode_conter, esperado_sql, esperado_min_pct, so_modelo_base, segundos_max, por_que, origem)
 where not exists (select 1 from public.isabela_prova p where p.pergunta = v.pergunta);
