-- 2026-12-10 — Igreja Batista Nacional Videira (4810): os dois sistemas no monitoramento
--
-- Vitor, 10/12: "são 2 sistemas que estão ligados lá: uma na igreja central e outra num barracão ao
-- lado." No SolarView são duas unidades: 986528 "Igreja Batista Nacional - matriz 4810" (a única
-- ligada até hoje, com os 18,6 kWp da obra inteira) e 1007026 "IGREJA BATISTA NACIONAL VIDEIRA 4810"
-- (cadastrada lá em 03/11, sem usina aqui: o vinculador não procura de novo obra que já tem usina,
-- armadilha 53). Por isso a usina ligada gerava ~45% do esperado: ela mede só parte dos 30 módulos.
--
-- Passo 1 (este bloco): a 1007026 vira a segunda usina da obra (papel 'propria': é a mesma venda),
-- com 9,3 kWp provisórios, e as duas ganham o nome do lugar. "matriz" foi lida como a igreja central
-- e a outra como o barracão (perguntado ao Vitor). Passo 2, depois de ler o histórico da 1007026: a
-- divisão dos 30 módulos (620 W) entre as duas, pela geração de cada uma nos mesmos dias.

do $grava$
declare
  v_obra uuid; v_cli uuid; v_uid uuid;
begin
  select id, cliente_id into v_obra, v_cli from obras where contrato = '4810' and cancelada_em is null;
  if v_obra is null then raise exception 'Igreja: a obra 4810 não foi achada.'; end if;
  if exists (select 1 from usina_monitoramento where plataforma = 'solarview' and id_externo = '1007026') then
    raise exception 'Igreja: a 1007026 já tem linha de monitoramento.';
  end if;
  insert into usinas (cliente_id, apelido, potencia_kwp, cidade, data_instalacao, data_estimada, ativa)
  values (v_cli, 'Barracão', 9.3, 'Araçatuba', '2026-10-19', false, true)
  returning id into v_uid;
  insert into obra_usina (obra_id, usina_id, papel, medicao, principal, entrou_em)
  values (v_obra, v_uid, 'propria', 'inversor_proprio', false, '2026-10-19');
  insert into usina_monitoramento (usina_id, plataforma, id_externo, ativo)
  values (v_uid, 'solarview', '1007026', true);
  update usinas set apelido = 'Igreja central'
   where id = '67624224-22ee-49c6-8afc-27a2b4a4df52' and apelido = 'Araçatuba';
  if not found then raise exception 'Igreja: a usina da matriz não está como esperado.'; end if;
end $grava$;

-- Aplicado às 16h36 de 10/12 (igreja_dois_sistemas). Lido em seguida (solarview-diario, 60 dias, e
-- solarview-geracao, 4 meses): a 1007026 voltou com 0 dias e 0 meses, sem falha. É o mesmo caso das
-- duas de Birigui (4631 e 4985): o SolarView tem a unidade, mas não devolve a geração. Não dá para
-- dividir os módulos pela geração.
--
-- Passo 2: 15 módulos em cada prédio (9,3 kWp + 9,3 kWp), provisório. São dois inversores de 10 kW
-- (a descrição da obra: "2x HUAWEI 10kW") e 30 módulos de 620 W, e a usina da matriz, contra 18,6 kWp,
-- gerava de 41% a 49% do que as vizinhas fazem por kWp: contra 9,3 kWp, de 82% a 98%. Perguntado ao
-- Vitor quantos módulos há em cada prédio. A nota da usina do barracão diz por que ela não tem dado.

do $grava$
begin
  update usinas set potencia_kwp = 9.3
   where id = '67624224-22ee-49c6-8afc-27a2b4a4df52' and potencia_kwp = 18.6;
  if not found then raise exception 'Igreja: a usina da matriz não está com 18,6 kWp.'; end if;
  update usinas
     set nota_geracao = 'O SolarView não devolve a geração desta usina: a unidade "IGREJA BATISTA NACIONAL '
                     || 'VIDEIRA 4810" (1007026) existe lá, mas sem dado. Conferir a ligação dela com o '
                     || 'FusionSolar (10/12/2026).'
   where id = '1f0c0761-e7ac-4c52-8437-eeceb3ed6976' and nota_geracao is null;
  if not found then raise exception 'Igreja: a usina do barracão já tinha nota.'; end if;
end $grava$;
