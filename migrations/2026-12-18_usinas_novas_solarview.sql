-- 2026-12-18 — As seis obras ativas sem usina ganham a usina que o Vitor subiu no SolarView.
--
-- Vitor, 18/12 à noite: "Acabei de subir algumas usinas no solarview". O vinculador, em modo simulado, ligaria
-- quatro pelo contrato no nome e deixaria duas na dúvida. Conferido o portfólio do SolarView contra as obras:
--
--   4875 José Vicente    "José Vicente dos Santos 4875"        Avanhandava, instalada 09/12 · obra 08/12, Avanhandava
--   4970 Humberto        "Humberto Gimenez 4970"               Araçatuba (a obra é de Penápolis), instalada 15/12 · obra 14/12
--   5056 Guilherme       "Guilherme Araujo 5056"               Araçatuba (a obra é de Bilac), instalada 10/12 · obra 10/12
--   5034 Wilson Neves    "Gisele Cristina Gomes Pereira 5034"  outro titular, com o contrato no nome; instalada 17/12 · obra 14/12
--   5049 Celia           "Célia de Jesus"                      Araçatuba, instalada 14/12 · obra 15/12, Araçatuba
--   5067 Vivian          "Vivian Cristina"                     inversor de 5 kW, como o da obra; instalada 10/12 · obra 11/12
--
-- As duas sem o contrato no nome ficavam na dúvida do vinculador (a regra do nome pede um sobrenome em comum);
-- o nome, a cidade, a data e o inversor batem. A cidade do SolarView diferente da obra é só o cadastro de lá
-- (como o Alessandro, 4865). Ligadas à mão, como o vinculador faria, para não mandar o aviso das 10h40 ao grupo do
-- pós-venda à noite. A potência é a da obra (o SolarView mostra a do inversor, ou zero).
--
-- Depois de ligar, a geração de cada uma foi lida (solarview-diario) e conferida: tem de começar depois da
-- instalação e no tamanho da obra (armadilhas 27 e 53).

do $x$
declare
  r record;
  v_u uuid;
  n int := 0;
begin
  for r in
    select o.id, o.contrato, o.cliente_id, o.cidade, o.potencia_kwp, o.data_instalacao, o.data_conclusao, v.sv
      from (values ('4875', '1014827'), ('4970', '1014824'), ('5056', '1014826'),
                   ('5034', '1014825'), ('5049', '1014833'), ('5067', '1014834')) as v(contrato, sv)
      join public.obras o on o.contrato = v.contrato and o.cancelada_em is null
     where not exists (select 1 from public.obra_usina x where x.obra_id = o.id)
       and not exists (select 1 from public.usina_monitoramento m where m.id_externo = v.sv and m.plataforma = 'solarview')
  loop
    insert into public.usinas (cliente_id, apelido, potencia_kwp, data_instalacao, data_estimada, cidade, ativa)
    values (r.cliente_id, coalesce(r.cidade, 'Usina principal'), r.potencia_kwp,
            coalesce(r.data_instalacao, r.data_conclusao), r.data_instalacao is null, r.cidade, true)
    returning id into v_u;
    insert into public.obra_usina (obra_id, usina_id, papel, medicao, entrou_em, principal)
    values (r.id, v_u, 'propria', 'inversor_proprio', coalesce(r.data_instalacao, r.data_conclusao), true);
    insert into public.usina_monitoramento (usina_id, plataforma, id_externo, ativo)
    values (v_u, 'solarview', r.sv, true);
    n := n + 1;
  end loop;
  raise notice 'usinas ligadas: %', n;
end $x$;
