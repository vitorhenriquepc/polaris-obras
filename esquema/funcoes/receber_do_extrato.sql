CREATE OR REPLACE FUNCTION public.receber_do_extrato(p_movimento bigint, p_obra uuid, p_parcela bigint DEFAULT NULL::bigint)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- desde 18/12 a parcela é uuid (receber_do_extrato com p_parcela_id); aqui ela nunca chegava
  return public.receber_do_extrato(p_movimento, p_obra, null::uuid, false);
end; $function$

CREATE OR REPLACE FUNCTION public.receber_do_extrato(p_movimento bigint, p_obra uuid, p_parcela_id uuid, p_criar_nova boolean DEFAULT false)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
end; $function$
