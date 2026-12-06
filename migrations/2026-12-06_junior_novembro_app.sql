-- 2026-12-06 — Novembro das duas usinas da fazenda do Júnior (UNI AUTO POSTO), lido no app
--
-- Por quê: as duas SolarEdge da fazenda não têm API no SolarView (CLAUDE.md §4, "Usina sem API
-- entra no resumo pelo número do app do fabricante"). Sem o número do mês, o resumo de novembro
-- do Júnior não entra na régua (`resumo_mensal_obra` devolve `falta_geracao`). O Vitor mandou os
-- prints do app em 06/12, às 10h35, com o mês inteiro (barras de 1 a 30/11):
--   "Junior Bassetto"           (Usina 1 — fazenda, 105,40 kWp): novembro 11,9 MWh
--   "Junior Bassetto - Usina 2" (Usina 2 — fazenda, 129,60 kWp): novembro 12,9 MWh
-- Outubro não veio; sem ele, a comparação com o mês anterior não sai no resumo, como manda a regra.
--
-- O lançamento é o mesmo que a usina_geracao_manual faz. A função não foi usada porque ela pede o
-- login de alguém da equipe (is_autorizado), e quem lançou foi o Claude, a pedido do Vitor: a nota
-- diz isso. Simulado antes: não havia novembro nas duas (só setembro, também manual), o mês não é
-- futuro, e "não sobrescreve mês da plataforma" vale pelo `do nothing`.
-- Conferência: 11.900 / 105,4 = 112,9 kWh/kWp no mês; 12.900 / 129,6 = 99,5.

insert into usina_geracao (usina_id, referencia, kwh, origem, lido_em, parcial_ate, nota)
values
  ('e9340eca-ff04-4134-9fa5-132e9346e094', '2026-11-01', 11900, 'manual', now(), null,
   'app SolarEdge "Junior Bassetto" (105,40 kWp): novembro 11,9 MWh, mês inteiro — print do Vitor 06/12 — lançado pelo Claude a pedido do Vitor'),
  ('91c8fb35-f53b-47f0-94e9-5328de2594c2', '2026-11-01', 12900, 'manual', now(), null,
   'app SolarEdge "Junior Bassetto - Usina 2" (129,60 kWp): novembro 12,9 MWh, mês inteiro — print do Vitor 06/12 — lançado pelo Claude a pedido do Vitor')
on conflict (usina_id, referencia) do nothing;
