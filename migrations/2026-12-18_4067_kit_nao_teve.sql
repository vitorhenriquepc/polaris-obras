-- 2026-12-18 · O kit da 4067 volta a "não teve"
--
-- Vitor, 18/12: "Pode publicar agora e trocar o kit da 4067".
--
-- Às 14h16 de 18/12 alguém da equipe salvou a 4067 duas vezes: a ART passou de R$ 110,00 para
-- R$ 108,39, e o kit, que tinha o "não teve" (sem_custo, migração 2026-12-18_ficha_4067_custos.sql),
-- ganhou R$ 1,00. A fila de antes das 15h02 (get_fila_financeiro) seguia dizendo "Falta o custo do kit"
-- com o "não teve", e o R$ 1,00 tirava a obra da fila. Com a fila nova (15h02), o "não teve" basta.
--
-- O kit volta a 0 com a marca. O gatilho da ficha refaz o resultado da obra (com a cópia na
-- auditoria_exclusao): sai a linha 03.1.01 de R$ 1,00. A ART de R$ 108,39 fica como a equipe pôs.
-- Lucro: R$ 3.500 − (2.500 + 108,39 + 160) = R$ 731,61, antes do rateio do mês.
-- Simulado em produção num bloco desfeito no fim: a ficha e o resultado saíram assim.
-- Só grava se a ficha ainda estiver como às 14h16.
update public.obra_financeiro f
   set valor_kit = 0,
       sem_custo = array_append(f.sem_custo, 'valor_kit')
 where f.obra_id = (select id from public.obras where contrato = '4067')
   and f.valor_kit = 1 and not ('valor_kit' = any(f.sem_custo))
   and f.preco_negociado = 3500 and f.instalacao = 2500 and f.art = 108.39 and f.custo_operacional = 160;
