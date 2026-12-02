-- 02/12 (Vitor): "A data de instalação do Rodrigo e do Bassetto, você pode jogar no dia 20 de
-- outubro, para poder deixar registrado, mas não precisa mandar nenhuma mensagem."
-- RODRIGO JUNCAL (4402) e o eletroposto do Bassetto (4674) estavam na etapa 8 sem data de
-- instalação (armadilha 37): a venda não entrava em mês nenhum do DRE.
--
-- Simulado antes de gravar (com raise no fim): a régua não muda (16 → 16), a cobrança
-- das fotos não pega nenhuma das duas, e o DRE ganha três lançamentos com competência
-- 20/10/2026: a venda do 4402 (R$ 14.300,00), a do 4674 (R$ 150.000,00) e o custo da
-- ficha do 4674 (R$ 9.386,01, conta 03.1.05). Gravar pelo banco não manda mensagem: os
-- avisos de agendamento saem do painel, não de gatilho.
-- Observação: o 4402 foi ativado em 01/10 e o instalador mandou as fotos em 28/09; com
-- 20/10 a instalação fica depois da ativação. É a data que o Vitor pediu.
update public.obras set data_instalacao = date '2026-10-20'
 where contrato in ('4402', '4674') and data_instalacao is null and cancelada_em is null;
