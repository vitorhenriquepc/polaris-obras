-- 07/12: valores e datas de fechamento corrigidos nos cards, com os números que o Vitor
-- passou no chat. Gravado pelo execute_sql no mesmo dia, cada um simulado antes (num DO que
-- termina em raise). O `trg_sincroniza_valor` leva o valor para a ficha e o `trg_dre_from_fin`
-- leva a receita para o DRE, no mês da instalação. Este arquivo repete o que foi feito e não
-- muda nada se rodar de novo: cada update só pega o card ainda com o valor antigo.
--
-- Achados no levantamento das vendas por mês e do cruzamento com a planilha dos leads:
--   4985 (Luiz)      R$ 126.000 para 5 kWp, um zero a mais: R$ 12.600 (DRE de novembro)
--   4924 (Juliano)   R$ 21,90: R$ 21.900 (DRE de outubro)
--   0    (Cleber)    R$ 500, card sem número de contrato: R$ 8.900 (ainda sem instalação, sem DRE)
--   4205 (Graziele)  sem valor: R$ 34.000 (DRE de maio)
--   4253 (Claudia)   sem valor: R$ 14.000 (DRE de maio)
--   4237 (Inês)      sem valor: R$ 19.500 (DRE de maio)
--   4321 (João José) sem valor: R$ 15.000 (DRE de maio)
--   4201 (Lucinei)   sem valor: R$ 13.000 (DRE de abril)
--   3610 (Arnaldo)   sem valor: R$ 15.000 (DRE de maio)
--   5171 (Sergio)    sem data de fechamento: 30/11
--   4402 (Rodrigo)   sem data de fechamento: 20/09
--
-- ⚠️ As fichas de 4205, 4253, 4237, 4321, 4201 e 3610 estão marcadas como dispensadas e com
-- os custos zerados: a receita entrou no DRE de abril (R$ 13.000) e de maio (R$ 97.500) sem o
-- custo junto, até alguém lançar.

update public.obras set valor_projeto = 12600 where id = '4e88abdb-f780-41dd-ab68-04e4379698ef' and valor_projeto = 126000;
update public.obras set valor_projeto = 21900 where id = '1d0990e3-80e0-40ea-99c7-e3e1cfa04112' and valor_projeto = 21.90;
update public.obras set valor_projeto = 8900  where id = '0d996463-e233-40e8-8246-27bb46f07b98' and valor_projeto = 500;
update public.obras set valor_projeto = 34000 where id = '123ecffb-e8b2-4917-9878-fcff38c076f2' and valor_projeto is null;
update public.obras set valor_projeto = 14000 where id = 'e71734b9-4ab1-4914-aa69-b9c110cdbabe' and valor_projeto is null;
update public.obras set valor_projeto = 19500 where id = '2076e10c-4bb8-4ed2-aac8-6179f05adfb9' and valor_projeto is null;
update public.obras set valor_projeto = 15000 where id = '9248f2df-7a05-4196-a963-2109fb751000' and valor_projeto is null;
update public.obras set valor_projeto = 13000 where id = 'd7a64d2a-5ed4-4e4d-9e6b-c1dea066fe64' and valor_projeto is null;
update public.obras set valor_projeto = 15000 where id = '10817d53-4a63-411d-930d-e99acc9df0f3' and valor_projeto is null;
update public.obras set data_fechamento = date '2026-11-30' where id = '9fa3fe39-dcca-497b-b621-ca27107bfe1a' and data_fechamento is null;
update public.obras set data_fechamento = date '2026-09-20' where id = '0db83cf8-eb95-4064-9217-2025a6af4fdc' and data_fechamento is null;
