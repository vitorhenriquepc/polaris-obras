-- 2026-12-18 · A ficha da 4067 com os custos que o Vitor passou
--
-- Vitor, 18/12: "o valor total dela foi 3500 / 2500 de mão de obra / 110 de art / 160 de
-- custo operacional". A obra é retirar e reinstalar, sem kit.
--
-- A equipe tinha digitado R$ 0 nos outros itens (kit, cabo, material CA, material
-- elétrico, deslocamento, seguro, frete, provisão de pós-venda, imposto e comissão),
-- nos dois salvamentos de 11h13 e 11h14: viram "não teve" (sem_custo, migração
-- 2026-12-18_ficha_zero_e_parcelas.sql). Sem a marca, a ficha trocava esses zeros pelo
-- orçamento de uma venda inteira (R$ 15.009,80) e mostrava prejuízo de R$ 14.279,80.
--
-- O custo operacional estava 0 no banco. A tela sugeria R$ 160 (16 placas × R$ 10, dos
-- parâmetros de 2026) e contava na margem sem gravar; é o número que o Vitor deu.
-- Com ele, o DRE da obra ganha a linha 03.2.07 (Custo operacional) de R$ 160.
--
-- Resultado: R$ 3.500 − (2.500 + 110 + 160) = R$ 730 de lucro (20,9%), antes do rateio
-- do mês. Simulado em produção num bloco desfeito no fim: a ficha e o DRE saíram assim.
-- Só grava se a ficha ainda estiver como a equipe deixou.
update public.obra_financeiro f
   set custo_operacional = 160,
       sem_custo = array['valor_kit','material_ca','material_eletrico','cabo','deslocamento',
                         'seguro','frete','provisao_posvenda','imposto_valor','comissao_valor']
 where f.obra_id = (select id from public.obras where contrato = '4067')
   and f.custo_operacional = 0 and f.instalacao = 2500 and f.art = 110
   and f.valor_kit = 0 and f.preco_negociado = 3500;
