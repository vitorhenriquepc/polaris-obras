-- 2026-12-10 — Usina que a Polaris instalou numa venda anterior, fora do sistema (Alessandro 4865)
--
-- Vitor, 10/12: "Do Alessandro foi a gente que instalou anteriormente sim." A usina de 2024 dele
-- (SolarView 960238, "Alessandro da Silva Taparo", 7,7 kWp, instalada em 04/05/2024, Araçatuba)
-- é da Polaris, mas de uma venda que não está no sistema. A obra 4865 é a venda de 2026
-- (2,5 kWp, R$ 8.500, instalada em 16/10/2026).
--
-- O obra_usina.papel só tinha 'propria', 'expansao' (a Polaris vendeu depois, na mesma usina) e
-- 'herdada' (outra empresa instalou). Nenhum serve: 'herdada' diria ao cliente que a usina é de
-- outra empresa, e 'propria' somaria os 7,7 kWp no retorno do investimento de R$ 8.500. Entra o
-- papel 'anterior':
--   · fracao_polaris devolve 0, como a herdada: a usina não entra no retorno do investimento
--     desta venda (usina_retorno e os marcos de retorno);
--   · resumo_mensal_obra: ela entra na geração do mês, no "Por usina" e no acumulado; abaixo do
--     acumulado vai "💡 O sistema novo (outubro/2026) já gerou ... Isso já é X% do investimento
--     de R$ 8.500.", contando só o sistema desta venda. Com usina herdada junto, o texto segue o
--     da herdada (a academia, 04/11), com "O sistema novo" no lugar de "O sistema que instalamos".
-- A linha de monitoramento da 960238 já existia, desligada e presa à usina de 2026 desde o
-- vínculo errado de 02/12 (armadilha 53); o id externo é único, então ela muda de usina. Com duas
-- usinas, o cliente lê "Sistema de 2024" e "Sistema de 2026" no resumo (apelido_cliente).
--
-- Simulado antes de gravar (o mesmo bloco, com o resumo de novembro de todos os 73 clientes da
-- régua antes e depois da troca, terminando em raise): 0 dos 73 textos mudou; fracao_polaris
-- 0 na usina de 2024 e 1 na de 2026; e o resumo do Alessandro passa a esperar o número de
-- novembro da usina de 2024 até a leitura do histórico (solarview-geracao, logo depois).
--
-- Aplicado às 14h43 de 10/12 (usina_venda_anterior). Conferido depois: o espelho de esquema bate
-- (fracao_polaris e obra_usina); o histórico da 960238 lido pelo solarview-geracao (32 meses: maio e
-- junho/2024 zerados, gera desde julho/2024) e pelo solarview-diario (61 dias). O resumo de novembro
-- do Alessandro, refeito só para conferir: "Desde julho/2024 (desde quando temos o registro das
-- usinas)", 33.683 kWh, e "O sistema novo (outubro/2026) já gerou 388 kWh · R$ 310 de economia. Isso
-- já é 3,7% do investimento de R$ 8.500." A saúde: sistema de 2026 em 96%; o de 2024 em 131% com
-- 7,7 kWp (todo dia 1,36 vez o de 2026 por kWp): o tamanho de verdade deve ser uns 10 kWp,
-- perguntado ao Vitor.

do $grava$
declare
  v_def text; v_novo text; v_n int; pares text[]; i int;
  v_obra uuid; v_cli uuid; v_uid uuid;
begin
  -- 1) o papel novo: 'anterior' = a Polaris instalou numa venda anterior, que não está no sistema
  alter table public.obra_usina drop constraint papel_valido;
  alter table public.obra_usina add constraint papel_valido
    check (papel = any (array['propria'::text, 'expansao'::text, 'herdada'::text, 'anterior'::text]));

  -- 2) fracao_polaris: a usina de outra venda não entra no retorno do investimento desta
  select pg_get_functiondef('public.fracao_polaris(uuid,uuid)'::regprocedure) into v_def;
  v_novo := replace(v_def, $x$when ou.papel = 'herdada' then 0$x$, $x$when ou.papel in ('herdada', 'anterior') then 0$x$);
  if v_novo = v_def then raise exception 'fracao_polaris: trecho não encontrado.'; end if;
  execute v_novo;

  -- 3) resumo_mensal_obra: a usina 'anterior' entra na geração e no acumulado; o retorno do
  --    investimento desta venda conta só o sistema novo
  select pg_get_functiondef('public.resumo_mensal_obra(uuid,date)'::regprocedure) into v_def;
  v_novo := v_def;
  pares := array[
    -- [velho, novo, quantas vezes]
    $x$v_herd int := 0; v_n_prop int := 0; v_acum_prop numeric; v_inst_prop date;$x$,
    $x$v_herd int := 0; v_n_prop int := 0; v_acum_prop numeric; v_inst_prop date; v_outra_venda int := 0;$x$,
    '1',
    $x$min(u.inst) filter (where coalesce(ou.papel, '') <> 'herdada')
    into v_herd, v_n_prop, v_acum_prop, v_inst_prop$x$,
    $x$min(u.inst) filter (where coalesce(ou.papel, '') <> 'herdada'),
         count(*) filter (where ou.papel = 'anterior')
    into v_herd, v_n_prop, v_acum_prop, v_inst_prop, v_outra_venda$x$,
    '1',
    $x$coalesce(ou.papel, '') <> 'herdada'$x$,
    $x$coalesce(ou.papel, '') not in ('herdada', 'anterior')$x$,
    '3',
    $x$case when v_n_prop > 1 then 'Os sistemas que instalamos' else 'O sistema que instalamos' end$x$,
    $x$case when v_outra_venda > 0 then case when v_n_prop > 1 then 'Os sistemas novos' else 'O sistema novo' end when v_n_prop > 1 then 'Os sistemas que instalamos' else 'O sistema que instalamos' end$x$,
    '1',
    $x$if coalesce(v_o.valor_projeto, 0) > 0 and not v_o.externo and not v_reg_parcial then$x$,
    $x$if v_outra_venda > 0 then
    -- usina que a Polaris instalou numa venda anterior, fora do sistema (obra_usina.papel =
    -- 'anterior', Alessandro 4865, 10/12): ela entra na geração e no acumulado acima, e o
    -- retorno do investimento desta venda conta só o sistema novo
    if v_n_prop > 0 and coalesce(v_acum_prop, 0) > 0 then
      t := t || E'\n💡 *' || case when v_n_prop > 1 then 'Os sistemas novos' else 'O sistema novo' end || '*'
        || coalesce(' (' || v_nomes[extract(month from v_inst_prop)::int] || '/' || extract(year from v_inst_prop) || ')', '')
        || case when v_n_prop > 1 then ' já geraram ' else ' já gerou ' end
        || public._rm_num(v_acum_prop, 0) || ' kWh · *R$ ' || public._rm_num(v_acum_prop * v_tar, 0) || ' de economia*' || E'\n';
      if coalesce(v_o.valor_projeto, 0) > 0 and not v_o.externo then
        t := t || 'Isso já é ' || public._rm_num(v_acum_prop * v_tar / v_o.valor_projeto * 100, 1)
          || '% do investimento de R$ ' || public._rm_num(v_o.valor_projeto, 0) || '.' || E'\n';
      end if;
    end if;
  elsif coalesce(v_o.valor_projeto, 0) > 0 and not v_o.externo and not v_reg_parcial then$x$,
    '1',
    $x$round(case when v_herd > 0 then coalesce(v_acum_prop, 0) else v_acum end$x$,
    $x$round(case when v_herd + v_outra_venda > 0 then coalesce(v_acum_prop, 0) else v_acum end$x$,
    '1'];
  for i in 0 .. (array_length(pares, 1) / 3) - 1 loop
    v_n := (length(v_novo) - length(replace(v_novo, pares[i*3+1], ''))) / length(pares[i*3+1]);
    if v_n <> pares[i*3+3]::int then
      raise exception 'resumo_mensal_obra: o trecho % aparece % vez(es), esperava %.', i + 1, v_n, pares[i*3+3];
    end if;
    v_novo := replace(v_novo, pares[i*3+1], pares[i*3+2]);
  end loop;
  execute v_novo;

  -- 4) a usina de 2024 do Alessandro (SolarView 960238). A linha de monitoramento dela já
  --    existe (desligada, presa à usina de 2026 desde o vínculo errado de 02/12) e o id externo
  --    é único: ela muda de usina em vez de nascer de novo.
  select id, cliente_id into v_obra, v_cli from obras where contrato = '4865' and cancelada_em is null;
  if v_obra is null then raise exception 'Alessandro: a obra 4865 não foi achada.'; end if;
  if exists (select 1 from usina_monitoramento where plataforma = 'solarview' and id_externo = '960238' and ativo) then
    raise exception 'Alessandro: a usina 960238 já está ligada.';
  end if;
  insert into usinas (cliente_id, apelido, apelido_cliente, potencia_kwp, cidade, data_instalacao, data_estimada, ativa)
  values (v_cli, 'Araçatuba — sistema de 2024', 'Sistema de 2024', 7.7, 'Araçatuba', '2024-05-04', false, true)
  returning id into v_uid;
  insert into obra_usina (obra_id, usina_id, papel, medicao, principal, entrou_em)
  values (v_obra, v_uid, 'anterior', 'inversor_proprio', false, '2024-05-04');
  update usina_monitoramento set usina_id = v_uid, ativo = true
   where plataforma = 'solarview' and id_externo = '960238' and not ativo
     and usina_id = '1257f4f2-a152-4eb4-bc20-9c7d971887a7';
  if not found then raise exception 'Alessandro: a linha de monitoramento da 960238 não foi achada.'; end if;
  -- com duas usinas, o cliente lê o nome de cada uma no resumo
  update usinas set apelido_cliente = 'Sistema de 2026'
   where id = '1257f4f2-a152-4eb4-bc20-9c7d971887a7' and apelido_cliente is null;
  if not found then raise exception 'Alessandro: a usina de 2026 já tinha nome para o cliente.'; end if;
end $grava$;

notify pgrst, 'reload schema';
