-- 2026-12-10 — Potências que o Vitor confirmou (Edilson, Alessandro, Igreja)
--
-- Vitor, 10/12, no chat:
--   · Edilson (3344): "é isso mesmo, 7 mais 3". A usina inteira (SolarView 973083) tem os 7 kWp de
--     antes mais os 3,72 kWp da expansão: 10,72 kWp. O vínculo da obra continua compartilhado, com
--     kwp_parte 3,72 (a parte desta venda). Em 09/12, o primeiro dia inteiro depois da volta, ela
--     gerou 47,34 kWh, com as usinas de Araçatuba a 4,55 kWh por kWp: ~97% contra 10,72 kWp.
--   · Alessandro (4865): "é 10 kWp, está correto". O sistema de 2024 (SolarView 960238) tinha os
--     7,7 kWp do SolarView e gerava 131% do esperado todo dia; com 10 kWp, 101%.
--   · Igreja (4810): "um prédio tem 12 placas e o outro prédio tem 16 placas" (620 W: 7,44 e 9,92
--     kWp). Qual prédio tem 12 ele não disse. A usina "matriz" (986528, a única com dado) gera como
--     um sistema saudável de 12 placas: 104% do esperado com 7,44 kWp, contra 79% com 9,92. Ficou
--     Igreja central = 12 placas e Barracão = 16 (perguntado ao Vitor). A soma dá 28 placas, e o
--     card da obra diz 30 (18,6 kWp): a obra não foi mexida, porque a potência da obra é o projeto
--     vendido (perguntado também).
--
-- Simulado antes de gravar (o mesmo bloco terminando em raise): Edilson segue "em observação após a
-- correção" (patamar de 12/11, poucos dias de dado depois da volta); Alessandro 2024 de 131% para
-- 101%; Igreja central de 84% (9,3 kWp) para 104% (7,44 kWp); o barracão segue sem dado do
-- SolarView. Nenhuma das quatro tinha fator_local calibrado.

do $grava$
begin
  update usinas set potencia_kwp = 10.72 where id = 'ffd628da-04dc-4d27-a751-b86506dc456e' and potencia_kwp = 7.44;
  if not found then raise exception 'Edilson: a usina não estava com 7,44 kWp.'; end if;
  update usinas set potencia_kwp = 10 where id = '85da65d3-51cd-40a1-8f25-610db7045ee3' and potencia_kwp = 7.7;
  if not found then raise exception 'Alessandro: a usina de 2024 não estava com 7,7 kWp.'; end if;
  update usinas set potencia_kwp = 7.44 where id = '67624224-22ee-49c6-8afc-27a2b4a4df52' and potencia_kwp = 9.3;
  if not found then raise exception 'Igreja central: não estava com 9,3 kWp.'; end if;
  update usinas set potencia_kwp = 9.92 where id = '1f0c0761-e7ac-4c52-8437-eeceb3ed6976' and potencia_kwp = 9.3;
  if not found then raise exception 'Barracão: não estava com 9,3 kWp.'; end if;
end $grava$;

-- Parte 2 (10/12, 19h30): o kWh por kWp guardado em usina_dia não acompanha a potência. Ele é
-- calculado na leitura (solarview-diario: kwh / kWp, 3 casas), e a leitura diária só refaz os
-- últimos 35 dias. Depois da troca acima, os dias antigos dessas usinas ainda estavam com a potência
-- de antes (a Igreja central, com os 18,6 kWp da obra inteira: 1,985 em 09/12, que com 7,44 kWp é
-- 4,964). Simulado antes de gravar: Igreja central 30 de 82 dias diferentes, sistema de 2024 do
-- Alessandro 61 de 61, Edilson 372 de 423; o barracão não tem dia nenhum.
update usina_dia d
   set kwh_kwp = round(d.kwh / u.potencia_kwp, 3)
  from usinas u
 where u.id = d.usina_id
   and u.potencia_kwp > 0
   and d.usina_id in ('ffd628da-04dc-4d27-a751-b86506dc456e', '85da65d3-51cd-40a1-8f25-610db7045ee3',
                      '67624224-22ee-49c6-8afc-27a2b4a4df52', '1f0c0761-e7ac-4c52-8437-eeceb3ed6976')
   and d.kwh_kwp is distinct from round(d.kwh / u.potencia_kwp, 3);
