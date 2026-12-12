-- 2026-12-08 — Edilson Cavassana (3344): a usina inteira ligada, com a expansão como parte dela
--
-- Por quê: a obra 3344 é uma expansão de 3,72 kWp (R$ 4.800, instalada em 12/11/2026) num sistema
-- que já existia, e o SolarView mede o sistema inteiro numa unidade só ("Edilson Cavassana",
-- 973083, instalação 01/11/2025, sem potência). O Vitor deu o total em 08/12: 7,44 kWp. Então:
--   · a usina tem 7,44 kWp e a data de instalação do SolarView (01/11/2025, marcada como
--     estimada: não é de um registro nosso);
--   · a obra entra como 'expansao', com medição compartilhada e a parte dela, 3,72 kWp
--     (fracao_polaris = 0,5: é o que a usina_retorno e a ficha usam para o retorno);
--   · patamar_desde = 12/11/2026 (armadilha 29): até a expansão a usina gerava como 3,72 kWp, e a
--     saúde e a calibração só olham depois disso.
--
-- ⚠️ O resumo do mês (resumo_mensal_obra) não reparte usina compartilhada: o acumulado e o
-- "Isso já é X% do investimento" somariam os 7,44 kWp contra os R$ 4.800 da expansão. Por isso a
-- obra entra em config.resumo_sem_acumulado_obras (como a do UNI AUTO POSTO): o resumo dele traz o
-- mês do sistema inteiro, sem o acumulado e sem o retorno, até a conta aprender a repartir.
--
-- Simulado antes (o mesmo bloco terminando em raise) e gravado pelo execute_sql.
--
-- Lido em seguida (solarview-diario com 420 dias, solarview-geracao com 14 meses): 421 dias desde
-- 01/11/2025. Antes da expansão o sistema gerava como um de 6 a 7 kWp, e não de 3,72 (até 39,7 kWh
-- num dia; 23 kWh por dia, em média, de agosto a 11/11/2026). E parou de mandar dado em 12/11, o
-- dia da instalação da expansão: zero desde 13/11 (0,8 kWh em 18/11). O tamanho de antes e o
-- inversor depois da instalação ficam para o Vitor conferir; se o total for outro, é corrigir
-- usinas.potencia_kwp (a parte da obra continua 3,72).

do $grava$
declare
  v_obra  uuid := '8ce238c5-8186-42a3-87bf-58e27f13db81';   -- 3344
  v_cli   uuid;
  v_usina uuid;
begin
  if exists (select 1 from obra_usina where obra_id = v_obra) then
    raise exception 'A obra 3344 já tem usina ligada.';
  end if;
  if exists (select 1 from usina_monitoramento
              where plataforma = 'solarview' and id_externo::text = '973083') then
    raise exception 'O 973083 do SolarView já está ligado a outra usina.';
  end if;
  select cliente_id into v_cli from obras where id = v_obra;

  insert into usinas (cliente_id, apelido, potencia_kwp, data_instalacao, data_estimada, cidade,
                      ativa, patamar_desde)
  values (v_cli, 'Araçatuba', 7.44, '2025-11-01', true, 'Araçatuba', true, '2026-11-12')
  returning id into v_usina;

  insert into obra_usina (obra_id, usina_id, papel, medicao, kwp_parte, entrou_em, principal)
  values (v_obra, v_usina, 'expansao', 'compartilhado', 3.72, '2026-11-12', true);

  insert into usina_monitoramento (usina_id, plataforma, id_externo, ativo)
  values (v_usina, 'solarview', '973083', true);

  update config set valor = valor || ',8ce238c5-8186-42a3-87bf-58e27f13db81'
   where chave = 'resumo_sem_acumulado_obras'
     and valor not like '%8ce238c5-8186-42a3-87bf-58e27f13db81%';
end $grava$;
