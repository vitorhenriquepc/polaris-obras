-- 2026-12-02 — Coordenada da cidade para duas usinas que estavam sem nenhuma
--
-- Por quê: usina sem latitude/longitude cai no ponto de Araçatuba (_rm_usinas,
-- usina_dias, saúde). Para o JOSE OLIONI (Sabino, ~100 km de Araçatuba) isso põe no
-- resumo do mês o sol e a chuva de Araçatuba, e o previsto dos dias sem internet sai
-- pelo sol errado. O RODRIGO JUNCAL ROSSLER (Bilac) estava igual.
--
-- O que faz: põe nelas a média das coordenadas das outras usinas ativas da mesma cidade
-- (Sabino: 3 usinas; Bilac: 4), que já têm o ponto de radiação com o histórico desde
-- junho. É coordenada da cidade, não do endereço: quando alguém tiver o ponto do
-- telhado, troca. Só preenche o que está vazio; não mexe em usina que já tem coordenada.
--
-- Simulado antes (02/12, resumo de novembro): no OLIONI mudam só as linhas do tempo e o
-- previsto dos dias sem internet (154 → 150 kWh, ≈ R$ 123 → 120); o RODRIGO não tem
-- resumo de novembro, antes e depois.
--
-- Ficaram de fora de propósito: Penápolis (3 usinas, nenhuma com coordenada própria — a
-- do ARNALDO está com a de Araçatuba — e não há ponto de radiação lá) e Clementina (as
-- duas da fazenda do UNI AUTO POSTO). Para elas é preciso o ponto de verdade e carregar o
-- histórico de radiação do ponto novo antes (CLAUDE.md §10).

update usinas u
   set latitude = c.la, longitude = c.lo
  from (select v.cidade, round(avg(v.latitude), 6) as la, round(avg(v.longitude), 6) as lo
          from usinas v
         where v.ativa and v.latitude is not null and v.longitude is not null
           and v.cidade in ('Sabino', 'Bilac')
         group by v.cidade) c
 where u.ativa and u.cidade = c.cidade
   and u.latitude is null and u.longitude is null;
