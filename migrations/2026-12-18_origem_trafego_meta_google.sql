-- 2026-12-18 — De qual anúncio veio cada venda do tráfego pago (obras.origem_detalhe: 'meta' ou 'google').
--
-- Pedido do Vitor (tráfego pago, 04/12: medir por canal), aprovado em 18/12 com as recomendações da noite. A coluna
-- obras.origem_detalhe existia e estava vazia em todas as obras. Desde 18/12 o card pergunta "Qual anúncio trouxe
-- o cliente?" quando a origem é "Tráfego pago" (painel.html: obrigatório no card novo e no que passa a ser tráfego).
--
-- Aqui vão as 25 vendas do tráfego que a planilha dos leads da IA ("BASE ATENDIMENTOS IA", que não entra no
-- repositório) achou pelo telefone, com contato anterior ao fechamento: o canal é o do primeiro contato (nenhum
-- cliente trocou de canal). Na planilha, o Meta se chama "LEAD". Ficam sem o anúncio as 7 vendas do tráfego que a
-- planilha não achou (4205, 4274, 4459, 4571, 4875, 4985 e 5172): quem sabe é o vendedor de cada uma.
--
-- Simulado antes: as 25 existem, uma obra por contrato, todas com origem 'trafego', o anúncio em branco e nenhuma
-- cancelada (16 Meta e 9 Google).

do $x$
declare
  v_meta text[] := array['4319','4308','4321','4151','4312','4420','4324','4767','4846','4847','4872','4914','4969','5042','5146','5103'];
  v_google text[] := array['4197','4201','3610','4640','4143','4301','4934','5056','5044'];
  v_n int;
begin
  if exists (select 1 from public.obras o
              where o.contrato = any(v_meta || v_google)
                and (coalesce(o.origem_lead, '') <> 'trafego' or o.origem_detalhe is not null)) then
    raise exception 'uma das 25 obras mudou de origem ou já tem o anúncio: confira antes';
  end if;

  update public.obras set origem_detalhe = 'meta' where contrato = any(v_meta) and origem_lead = 'trafego';
  get diagnostics v_n = row_count;
  if v_n <> 16 then raise exception 'Meta: % obras em vez de 16', v_n; end if;

  update public.obras set origem_detalhe = 'google' where contrato = any(v_google) and origem_lead = 'trafego';
  get diagnostics v_n = row_count;
  if v_n <> 9 then raise exception 'Google: % obras em vez de 9', v_n; end if;
end $x$;
