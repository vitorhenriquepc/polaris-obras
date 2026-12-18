CREATE OR REPLACE FUNCTION public.desfazer_lancamento(p_movimento bigint)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
end; $function$
