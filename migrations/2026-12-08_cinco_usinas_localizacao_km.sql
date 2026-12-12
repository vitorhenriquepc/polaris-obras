-- 2026-12-08 — Cinco usinas ligadas à mão, a localização das usinas fora de Araçatuba e o km de
-- cinco obras de fora de Araçatuba (Vitor: "pode considerar o km de araçatuba para essas cidades e
-- você pode ligar as usinas sim"). Simulado antes (o mesmo bloco terminando em raise) e gravado em
-- seguida pelo execute_sql.
--
-- 1) Usinas. O Vitor renomeou as usinas no SolarView, mas às 16h14 a API ainda devolvia os nomes
--    antigos: só o João Batista entrou com o contrato no nome. As outras quatro batem pelo nome e
--    pela data de instalação, e são ligadas aqui como o vinculador faria (usina + obra_usina como
--    'propria' e 'inversor_proprio' + usina_monitoramento):
--      4631 João Batista      → "Joao Batista Ferraz 4631" (1007328), Birigui
--      4750 Luciana Cordeiro  → "Luciana Cordeiro de  Andrade" (981891), instalada 09/10 = a
--                               conclusão da obra; o SolarView diz Araçatuba, a obra é em Lins
--      4663 Gustavo           → "Gustavo Fogolin" (1007027), 30/10 (obra instalada em 29/10), Lins
--      4956 Antonio Carlos    → "ANTONIO BREGALANTE" (1007028), 16/11 e GoodWe de 6 kW, Castilho
--      4985 Luiz Carlos       → "Luiz  Carlos  Vieira 4986" (1007017), 26/11 (obra de 24/11); o
--                               contrato lá está errado, e não existe obra 4986
--    Ficam de fora: 3344 Edilson (é expansão; falta a potência total do sistema) e 4975 Aline (não
--    está no SolarView).
-- 2) Cidade e km. Em 07/12 as obras sem cidade ficaram com 0 km, como se fossem de Araçatuba, e
--    quatro delas são de outra cidade. Vale a distância de Araçatuba até a cidade: a que as outras
--    obras da mesma cidade já têm (Birigui 20, Coroados 27,3; Bilac 26, a da obra na mesma rua da
--    ENI) e, para José Bonifácio, que não tinha nenhuma, 110 km por estrada (OSRM, centro a centro;
--    o mesmo cálculo dá Lins 94 e Coroados 26,9, como as obras de lá). O 4985 estava com 1 km.
-- 3) Localização das usinas. Usina sem latitude e longitude cai no ponto de Araçatuba (sol e
--    chuva da saúde e do resumo do mês). As de cidade que já tem usina com localização ficam com a
--    média delas (como em 02/12): Bilac, Birigui, Coroados, Guaiçara e Sabino. As outras ficam com
--    o centro da cidade (Open-Meteo, a mesma fonte da radiação): Lins, Castilho, São Carlos e
--    Penápolis (a do 3610 estava com o ponto de Araçatuba). As duas da fazenda do UNI AUTO POSTO
--    (Clementina) ficam com o ponto do endereço da obra ("-21.605525,-50.472175 (Fazenda solar)").
--    Depois disto, a radiacao-diaria roda com 92 dias para os pontos novos terem histórico.

do $grava$
declare
  r record;
  v_usina uuid;
  n int;
  n_obras int := 0;
  n_usinas int := 0;
  n_coord int := 0;
begin
  -- 2) Cidade e km (só se ainda estiver como estava; não sobrescreve correção feita no card)
  update obras set cidade = 'José Bonifácio', distancia_km = 110
   where id = '123ecffb-e8b2-4917-9878-fcff38c076f2' and cidade is null and distancia_km = 0;      -- 4205
  get diagnostics n = row_count; n_obras := n_obras + n;
  update obras set cidade = 'Coroados', distancia_km = 27.3
   where id = 'e9592fd1-4c92-4ba7-9ec3-fe7efb7c6703' and cidade is null and distancia_km = 0;      -- 4274
  get diagnostics n = row_count; n_obras := n_obras + n;
  update obras set cidade = 'Bilac', distancia_km = 26
   where id = 'c8b22835-14ea-4747-a72e-a4d9e4edb820' and cidade is null and distancia_km = 0;      -- 4659
  get diagnostics n = row_count; n_obras := n_obras + n;
  update obras set cidade = 'Birigui', distancia_km = 20
   where id = 'd2d46a64-74d1-4be8-af3a-11b30b8447bc' and cidade is null and distancia_km = 0;      -- Pastor Reginaldo (manutenção)
  get diagnostics n = row_count; n_obras := n_obras + n;
  update obras set cidade = 'Birigui', distancia_km = 20
   where id = '4e88abdb-f780-41dd-ab68-04e4379698ef' and cidade is null and distancia_km = 1;      -- 4985
  get diagnostics n = row_count; n_obras := n_obras + n;
  update obras set cidade = 'Birigui'
   where id = 'e587fe07-5830-4ba2-b3ac-081f0620393d' and cidade is null;                           -- 4631 (já tinha 20 km)
  get diagnostics n = row_count; n_obras := n_obras + n;

  -- 1) As cinco usinas (Lins e Castilho já com a localização; Birigui pega a média no passo 3)
  for r in
    select o.id as obra_id, o.cliente_id, o.potencia_kwp, o.data_instalacao, o.data_conclusao,
           o.cidade, x.id_externo, x.lat, x.lon
      from (values ('4631', '1007328', null::numeric, null::numeric),
                   ('4750', '981891',  -21.67861, -49.7425),
                   ('4663', '1007027', -21.67861, -49.7425),
                   ('4956', '1007028', -20.87222, -51.4875),
                   ('4985', '1007017', null, null)) as x(contrato, id_externo, lat, lon)
      join obras o on o.contrato = x.contrato and o.cancelada_em is null
     where not exists (select 1 from obra_usina ou where ou.obra_id = o.id)
       and not exists (select 1 from usina_monitoramento m
                        where m.plataforma = 'solarview' and m.id_externo::text = x.id_externo)
  loop
    insert into usinas (cliente_id, apelido, potencia_kwp, data_instalacao, data_estimada, cidade,
                        ativa, latitude, longitude)
    values (r.cliente_id, coalesce(r.cidade, 'Usina principal'), r.potencia_kwp,
            coalesce(r.data_instalacao, r.data_conclusao), r.data_instalacao is null, r.cidade,
            true, r.lat, r.lon)
    returning id into v_usina;
    insert into obra_usina (obra_id, usina_id, papel, medicao, entrou_em, principal)
    values (r.obra_id, v_usina, 'propria', 'inversor_proprio',
            coalesce(r.data_instalacao, r.data_conclusao), true);
    insert into usina_monitoramento (usina_id, plataforma, id_externo, ativo)
    values (v_usina, 'solarview', r.id_externo, true);
    n_usinas := n_usinas + 1;
  end loop;

  -- 3) Localização: média das usinas da mesma cidade
  update usinas u set latitude = c.la, longitude = c.lo
    from (select v.cidade, round(avg(v.latitude), 6) as la, round(avg(v.longitude), 6) as lo
            from usinas v
           where v.ativa and v.latitude is not null and v.longitude is not null
             and v.cidade in ('Bilac', 'Birigui', 'Coroados', 'Guaiçara', 'Sabino')
           group by v.cidade) c
   where u.cidade = c.cidade and u.ativa and u.latitude is null and u.longitude is null;
  get diagnostics n = row_count; n_coord := n_coord + n;
  -- centro da cidade (sem vizinha com localização)
  update usinas set latitude = -22.0175, longitude = -47.89083
   where ativa and cidade = 'São Carlos' and latitude is null and longitude is null;
  get diagnostics n = row_count; n_coord := n_coord + n;
  update usinas set latitude = -21.41972, longitude = -50.0775
   where ativa and cidade = 'Penápolis'
     and ((latitude is null and longitude is null)
          or (id = 'a33c7d64-e304-4291-927e-4cc0ff4190ea' and round(latitude, 4) = -21.2090));
  get diagnostics n = row_count; n_coord := n_coord + n;
  -- a fazenda do UNI AUTO POSTO, pelo endereço da obra
  update usinas set latitude = -21.605525, longitude = -50.472175
   where id in ('e9340eca-ff04-4134-9fa5-132e9346e094', '91c8fb35-f53b-47f0-94e9-5328de2594c2')
     and latitude is null and longitude is null;
  get diagnostics n = row_count; n_coord := n_coord + n;

  raise notice 'obras: %, usinas ligadas: %, localizações: %', n_obras, n_usinas, n_coord;
end $grava$;
