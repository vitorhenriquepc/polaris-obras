-- 2026-12-10_tays_kwh_kwp_refeito.sql
-- O kWh por kWp dos dias antigos das duas usinas da Tays, com a potência de 07/12 (armadilha 58).
--
-- Em 07/12 a potência das duas passou a ser a da contagem de módulos (açougue 29,25 kWp, rancho
-- 40,95; Vitor: "ela tem 2 usinas, está certo a contagem"; 2026-12-07_ajustes_tays_4975_km.sql). A
-- migração mudou só usinas.potencia_kwp. O usina_dia.kwh_kwp é gravado na leitura (kWh ÷ kWp) e a
-- leitura diária só refaz os últimos 35 dias: os dias até 01/11 continuavam divididos pela potência
-- velha (20 e 38,5 kWp). A tela não tem esse problema: a usina_editar refaz o kwh_kwp quando a
-- potência muda. O kwh_kwp entra na mediana das vizinhas (v_indice_dia), no desempenho da ficha
-- (obra_geracao_total, get_geracao), na usina_dias, na usina_estado e nos dias anormais.
--
-- Simulado em 10/12, num bloco que terminou em erro de propósito (nada gravado): 703 dias (378 do
-- rancho, 325 do açougue); a média de junho do açougue foi de 1,663 para 1,137 kWh/kWp e a do rancho
-- de 2,033 para 1,912; o total da obra não mudou (82.172 kWh) e o desempenho foi de 81% para 82%.
update public.usina_dia d
   set kwh_kwp = round(d.kwh / u.potencia_kwp, 3)
  from public.usinas u
 where u.id = d.usina_id
   and u.apelido like 'TAYS VALESE%'
   and u.potencia_kwp > 0
   and d.kwh is not null
   and d.kwh_kwp is distinct from round(d.kwh / u.potencia_kwp, 3);
