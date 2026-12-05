-- 2026-12-04 — Data de fechamento da obra 4950 (gravada às 20h30 pelo execute_sql)
--
-- Por quê: a obra foi cadastrada em 04/12 às 10h48 com o fechamento em 30/12/2026, uma data
-- futura. O Vitor confirmou em 04/12 que foi erro de digitação e que a venda foi em 30/11.
-- Com 30/12, a venda aparecia em dezembro e o prazo do contrato no quadro contava 60 dias a
-- partir de 30/12. Depois da correção, nenhuma obra tem fechamento depois de hoje.
--
-- Efeito: a venda volta para novembro. O DRE não muda, porque a competência é a data de
-- instalação (trg_dre_from_obra), que esta obra ainda não tem.

update public.obras
   set data_fechamento = date '2026-11-30'
 where contrato = '4950' and data_fechamento = date '2026-12-30';
