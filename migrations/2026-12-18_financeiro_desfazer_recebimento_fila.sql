-- 2026-12-18 · Financeiro: o "Desfazer" do extrato, a parcela escolhida no recebimento e a fila
--
-- Achados na análise do financeiro de 18/12 (https://claude.ai/artifact/6h1za2hDgzXbyg2sgyLP3B)
-- e aprovados pelo Vitor no mesmo dia ("Pode sim", aos defeitos que não dependem de decisão).
-- A regra do resultado (o recebimento conciliado vira receita 01.1.06) NÃO muda aqui: espera o
-- Vitor e o contador.
--
-- 1. desfazer_lancamento: dava erro em todo recebimento cuja parcela o extrato criou (31 em 18/12).
--    Ela apagava a parcela "criada pelo extrato" antes de apagar o vínculo (extrato_rateio.parcela_id
--    aponta para a parcela, sem cascata), e o banco recusava em inglês. Agora o vínculo sai primeiro e
--    a parcela depois, e só a parcela deste movimento: antes, a regra por obra, valor e texto pegava
--    também a do outro recebimento de mesmo valor (o caso da 4425, duas de R$ 1.000). A reabertura
--    segue o vínculo (parcela_id); sem vínculo (não há hoje), vale a regra de antes, por data e valor,
--    sem tocar em parcela casada com outro movimento.
--
-- 2. receber_do_extrato: a tela mandava a parcela escolhida como Number(uuid), que vira nulo, e a
--    função esperava bigint (o id da parcela é uuid). A escolha nunca chegou ao banco: valia a parcela
--    de mesmo valor que vence primeiro. E o vínculo era feito depois pelo casar_na_hora, que podia
--    escolher outra parcela (a de vencimento mais perto do pagamento), deixando duas marcadas.
--    A função nova recebe a parcela como uuid (p_parcela_id) e, com p_criar_nova, cria a parcela
--    recebida mesmo havendo outra de mesmo valor ("— criar nova parcela recebida —" na tela). O vínculo
--    já vai com a parcela, e o lançamento no resultado é o mesmo que o casar_na_hora fazia (conta
--    conciliacao_conta_receita, a data do banco, "conciliacao automatica").
--    A de antes (p_parcela bigint) fica para a aba aberta antes da publicação: passa a chamar a nova
--    sem parcela, que é o que ela sempre recebeu. Com nomes de parâmetro diferentes, o PostgREST
--    escolhe uma ou outra pelo nome, sem ambiguidade (a nova não tem padrão em p_parcela_id).
--
-- 3. get_fila_financeiro: "Falta o custo do kit" (parcial) aparecia em 42 obras; em 12 era falso.
--    11 tinham o kit pago no banco e a 4067 tem o kit marcado como "não teve" (sem_custo).
--    Agora: o "não teve" e a trilha sem o campo do kit (trilha_campos_fin) contam como completo, e o
--    kit pago no banco com a ficha em branco vira 'banco' ("falta trazer para a ficha"), porque a lista
--    Obra a obra (get_dre_obras) lê só a ficha. O item traz kit_banco e, como a tela já esperava, a
--    trilha (o selo do eletroposto nunca aparecia: a função calculava e não devolvia).

-- 1 -----------------------------------------------------------------------------------------------
create or replace function public.desfazer_lancamento(p_movimento bigint)
 returns json
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  m record; n_lanc int := 0; n_par int := 0; n_par2 int := 0; n_apag int := 0;
  v_ligadas uuid[]; v_criadas uuid[];
begin
  if not is_financeiro() then raise exception 'sem permissão'; end if;
  select * into m from extrato_movimentos where id = p_movimento and situacao = 'conciliado' for update;
  if not found then return json_build_object('ok', false, 'erro', 'movimento não está lançado'); end if;

  -- as parcelas ligadas a ESTE movimento, e as que ele mesmo criou
  select coalesce(array_agg(distinct r.parcela_id) filter (where r.parcela_id is not null), '{}')
    into v_ligadas from extrato_rateio r where r.movimento_id = p_movimento;
  select coalesce(array_agg(p.id), '{}') into v_criadas
    from obra_parcelas p
   where p.id = any(v_ligadas) and btrim(coalesce(p.observacao, '')) = 'criada pelo extrato';

  -- apaga os lançamentos do resultado gerados por ele
  delete from dre_lancamentos where id in (
    select lancamento_id from extrato_rateio
     where movimento_id = p_movimento and lancamento_id is not null);
  get diagnostics n_lanc = row_count;

  -- reabre a parcela que ele baixou (a ligada pelo vínculo), menos a que ele criou
  update obra_parcelas
     set recebida = false, recebida_em = null,
         observacao = nullif(btrim(replace(coalesce(observacao, ''), 'baixa pelo extrato', ''), ' ·'), '')
   where id = any(v_ligadas) and not (id = any(v_criadas));
  get diagnostics n_par = row_count;

  -- recebimento sem vínculo (não há hoje): o jeito de antes, por data e valor, sem tocar em
  -- parcela casada com outro movimento
  if m.classificacao = 'recebimento' and cardinality(v_ligadas) = 0 then
    update obra_parcelas p
       set recebida = false, recebida_em = null,
           observacao = nullif(btrim(replace(coalesce(p.observacao, ''), 'baixa pelo extrato', ''), ' ·'), '')
     where p.obra_id in (select obra_id from extrato_rateio where movimento_id = p_movimento)
       and p.recebida and p.recebida_em = m.data_mov and abs(p.valor - m.valor) < 0.02
       and not exists (select 1 from extrato_rateio x where x.parcela_id = p.id);
    get diagnostics n_par2 = row_count;
  end if;

  -- o vínculo sai antes da parcela que ele criou (extrato_rateio.parcela_id não tem cascata)
  delete from extrato_rateio where movimento_id = p_movimento;
  delete from obra_parcelas where id = any(v_criadas);
  get diagnostics n_apag = row_count;

  update extrato_movimentos set situacao = 'pendente', classificacao = null where id = p_movimento;

  return json_build_object('ok', true, 'lancamentos_apagados', n_lanc,
    'parcelas_reabertas', n_par + n_par2, 'parcelas_apagadas', n_apag);
end; $function$;

-- 2 -----------------------------------------------------------------------------------------------
create or replace function public.receber_do_extrato(p_movimento bigint, p_obra uuid, p_parcela_id uuid,
                                                     p_criar_nova boolean default false)
 returns json
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  m record; o record; v_par record; v_num int; v_val numeric; v_achou boolean := false;
  v_auto boolean; v_conta text; v_lanc uuid; v_dist int; v_dif numeric;
begin
  if not is_financeiro() then raise exception 'sem permissão'; end if;

  select * into m from extrato_movimentos where id = p_movimento and situacao = 'pendente' for update;
  if not found then
    return json_build_object('ok', false, 'erro', 'movimento não encontrado (já foi lançado ou descartado)');
  end if;
  if m.valor <= 0 then return json_build_object('ok', false, 'erro', 'não é entrada'); end if;
  v_val := m.valor;

  select * into o from obras where id = p_obra;
  if not found then return json_build_object('ok', false, 'erro', 'obra não encontrada'); end if;

  if p_parcela_id is not null then
    -- a parcela que a pessoa escolheu: desta obra, em aberto e sem outro recebimento casado
    select * into v_par from obra_parcelas pa
     where pa.id = p_parcela_id and pa.obra_id = p_obra and not pa.recebida
       and not exists (select 1 from extrato_rateio x where x.parcela_id = pa.id)
     for update;
    if not found then
      return json_build_object('ok', false,
        'erro', 'a parcela escolhida não está mais em aberto nesta obra: recarregue e escolha de novo');
    end if;
    v_achou := true;
  elsif not coalesce(p_criar_nova, false) then
    -- sem escolha (a aba de antes): a parcela aberta de mesmo valor que vence primeiro
    select * into v_par from obra_parcelas pa
     where pa.obra_id = p_obra and not pa.recebida and abs(pa.valor - v_val) < 0.02
       and not exists (select 1 from extrato_rateio x where x.parcela_id = pa.id)
     order by pa.vencimento, pa.numero
     limit 1
     for update;
    v_achou := found;
  end if;

  if v_achou then
    update obra_parcelas
       set recebida = true, recebida_em = m.data_mov,
           observacao = coalesce(observacao || ' · ', '') || 'baixa pelo extrato'
     where id = v_par.id;
  else
    select coalesce(max(numero), 0) + 1 into v_num from obra_parcelas where obra_id = p_obra;
    insert into obra_parcelas (obra_id, numero, valor, vencimento, recebida, recebida_em, observacao)
    values (p_obra, v_num, v_val, m.data_mov, true, m.data_mov, 'criada pelo extrato')
    returning * into v_par;
  end if;

  update extrato_movimentos set situacao = 'conciliado', classificacao = 'recebimento'
   where id = p_movimento;

  -- o vínculo já vai com a parcela (assim o casar_na_hora não escolhe outra). O lançamento no
  -- resultado é o mesmo que ele fazia: a regra do resultado não muda aqui.
  v_auto  := coalesce((select valor from config where chave = 'conciliacao_automatica'), '1') = '1';
  v_conta := coalesce((select valor from config where chave = 'conciliacao_conta_receita'), '01.1.06');
  v_dist  := abs(v_par.vencimento - m.data_mov);
  v_dif   := abs(v_par.valor - v_val);
  if v_auto then
    insert into dre_lancamentos (data_competencia, data_caixa, conta_codigo, obra_id,
                                 valor, descricao, origem, criado_por)
    values (m.data_mov, m.data_mov, v_conta, p_obra, v_val,
            'Recebimento conciliado do extrato (diferenca R$ ' || to_char(v_dif, 'FM999999990.00')
              || ' · ' || v_dist || ' dia(s) do vencimento'
              || case when p_parcela_id is not null then ' · parcela escolhida' else '' end || ')',
            'extrato', 'conciliacao automatica')
    returning id into v_lanc;
    insert into extrato_rateio (movimento_id, obra_id, valor, conta_codigo, lancamento_id, parcela_id)
    values (p_movimento, p_obra, v_val, v_conta, v_lanc, v_par.id);
  else
    insert into extrato_rateio (movimento_id, obra_id, valor, parcela_id)
    values (p_movimento, p_obra, v_val, v_par.id);
  end if;

  return json_build_object('ok', true, 'cliente', o.cliente, 'contrato', o.contrato,
    'parcela', v_par.numero, 'valor', v_val, 'baixou_existente', v_achou,
    'diferenca', v_dif, 'dias_do_vencimento', v_dist,
    'total_recebido', (select coalesce(sum(valor), 0) from obra_parcelas where obra_id = p_obra and recebida),
    'preco', (select preco_negociado from obra_financeiro where obra_id = p_obra));
end; $function$;

revoke execute on function public.receber_do_extrato(bigint, uuid, uuid, boolean) from public;
revoke execute on function public.receber_do_extrato(bigint, uuid, uuid, boolean) from anon;
grant  execute on function public.receber_do_extrato(bigint, uuid, uuid, boolean) to authenticated;
grant  execute on function public.receber_do_extrato(bigint, uuid, uuid, boolean) to service_role;

-- a de antes: a aba aberta antes da publicação manda p_parcela sempre nulo (Number(uuid) vira nulo)
create or replace function public.receber_do_extrato(p_movimento bigint, p_obra uuid, p_parcela bigint default null)
 returns json
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  -- desde 18/12 a parcela é uuid (receber_do_extrato com p_parcela_id); aqui ela nunca chegava
  return public.receber_do_extrato(p_movimento, p_obra, null::uuid, false);
end; $function$;

-- 3 -----------------------------------------------------------------------------------------------
create or replace function public.get_fila_financeiro()
 returns json
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v json;
begin
  if not is_financeiro() then return null; end if;
  with f as (
    select o.id, o.cliente, o.contrato, o.etapa_numero, o.potencia_kwp, o.qtd_modulos,
           o.data_fechamento, o.data_instalacao, o.data_conclusao,
           e.nome as vendedor, o.origem_lead,
           coalesce(o.trilha,'padrao') as trilha,
           (select t.nome from trilhas t where t.codigo = coalesce(o.trilha,'padrao')) as trilha_nome,
           (select t.icone from trilhas t where t.codigo = coalesce(o.trilha,'padrao')) as trilha_icone,
           o.tipo_manutencao, o.valor_projeto,
           fi.preco_negociado, fi.valor_kit, fi.dispensado, kb.kit_banco,
           case
             when fi.dispensado then 'dispensado'
             when fi.preco_negociado is null or fi.preco_negociado = 0 then
               case when o.etapa_numero >= 8 then 'atrasado' else 'aberto' end
             when coalesce(fi.valor_kit, 0) > 0 then 'completo'
             -- a trilha sem o campo do kit (a manutenção) não tem kit a lançar
             when not tk.pede_kit then 'completo'
             -- o kit saiu do banco e a ficha está em branco: o Obra a obra lê só a ficha
             when coalesce(kb.kit_banco, 0) > 0 then 'banco'
             -- o "não teve" digitado na ficha (18/12)
             when 'valor_kit' = any(coalesce(fi.sem_custo, '{}')) then 'completo'
             else 'parcial'
           end as situacao
    from obras o
    join obra_financeiro fi on fi.obra_id = o.id
    left join equipe e on e.id = o.vendedor_id
    left join lateral (
      select sum(r.valor) as kit_banco
        from extrato_rateio r
        join extrato_movimentos m on m.id = r.movimento_id
        join dre_plano_contas c on c.codigo = r.conta_codigo
       where r.obra_id = o.id and m.classificacao = 'custo_obra' and c.campo_ficha = 'valor_kit'
    ) kb on true
    cross join lateral (
      -- os campos da ficha vêm da trilha; sem configuração própria, vale a da padrão (get_campos_fin)
      select coalesce(
        (select bool_or(tc.campo = 'valor_kit') from trilha_campos_fin tc
          where tc.trilha = coalesce(o.trilha, 'padrao')),
        (select bool_or(tc.campo = 'valor_kit') from trilha_campos_fin tc where tc.trilha = 'padrao'),
        true) as pede_kit
    ) tk
    where o.cancelada_em is null
  )
  select json_build_object(
    'resumo', json_build_object(
      'atrasado',   (select count(*) from f where situacao='atrasado'),
      'aberto',     (select count(*) from f where situacao='aberto'),
      'parcial',    (select count(*) from f where situacao='parcial'),
      'banco',      (select count(*) from f where situacao='banco'),
      'completo',   (select count(*) from f where situacao='completo'),
      'dispensado', (select count(*) from f where situacao='dispensado')),
    'itens', (select coalesce(json_agg(json_build_object(
        'id',id,'cliente',cliente,'contrato',contrato,'etapa',etapa_numero,
        'kwp',potencia_kwp,'modulos',qtd_modulos,'vendedor',vendedor,'origem',origem_lead,
        'fechamento',data_fechamento,'instalacao',data_instalacao,'conclusao',data_conclusao,
        'trilha',trilha,'trilha_nome',trilha_nome,'trilha_icone',trilha_icone,
        'preco',preco_negociado,'kit',valor_kit,'kit_banco',kit_banco,'situacao',situacao)
        order by case situacao when 'atrasado' then 1 when 'parcial' then 2 when 'banco' then 3
                               when 'aberto' then 4 else 5 end,
                 data_fechamento desc nulls last),'[]'::json)
      from f where situacao <> 'completo' and situacao <> 'dispensado')
  ) into v;
  return v;
end; $function$;
