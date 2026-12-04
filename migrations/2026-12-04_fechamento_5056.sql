-- 2026-12-04 — Data de fechamento da obra 5056 (gravada às 20h28 pelo execute_sql)
--
-- Por quê: a obra foi cadastrada em 03/12 sem a data de fechamento e não entrava na conta das
-- vendas de novembro (origem: tráfego pago). O Vitor informou em 04/12 que a venda foi em
-- 10/11. A instalação continua marcada para 10/12.
--
-- Efeito: a venda passa a contar em novembro (métricas e vendas por origem). O DRE não muda,
-- porque a competência da venda é a data de instalação (trg_dre_from_obra). Dos gatilhos de
-- obras, só a trava de datas impossíveis lê a data de fechamento.

update public.obras
   set data_fechamento = date '2026-11-10'
 where contrato = '5056' and data_fechamento is null;
