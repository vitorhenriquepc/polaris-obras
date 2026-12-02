-- 02/12 (item 15): a visão "Precisam de você" (Automações › Régua) lia o "cliente
-- esperando" antigo, clientes_esperando(60): última mensagem do cliente há mais de 60
-- minutos sem resposta, a regra do alerta_espera, desligada em 15/10 quando a escada
-- da Isabela entrou. Agora lê as esperas abertas da escada (atendimento_espera sem
-- fechado_em), as mesmas do selo, da aba Hoje e da lista de clientes, no mesmo formato
-- (obra_id, cliente, contrato, minutos, trecho): a tela não muda. `minutos` conta desde
-- o começo da espera; `trecho` é o resumo da IA (senha e e-mail já mascarados).
-- Conferido como usuário logado: 2 esperando (MARIA NAIANE 4916 e THALES 4695).

do $do$
declare
  v_def text := pg_get_functiondef('public.get_posvenda_mensagens'::regproc);
  v_velho text := E'    ''esperando'', coalesce(clientes_esperando(60),''[]''::json),';
  v_novo  text := E'    -- 02/12 (item 15): quem espera resposta é a escada da Isabela (atendimento_espera\n'
               || E'    -- aberta), não mais a regra antiga de 60 min (alerta_espera, desligada em 15/10)\n'
               || E'    ''esperando'', (select coalesce(json_agg(json_build_object(\n'
               || E'        ''obra_id'', o.id, ''cliente'', o.cliente, ''contrato'', o.contrato,\n'
               || E'        ''minutos'', round(extract(epoch from (now() - ae.desde)) / 60),\n'
               || E'        ''trecho'', left(coalesce(ae.resumo, ''''), 70)) order by ae.desde), ''[]''::json)\n'
               || E'      from atendimento_espera ae join obras o on o.id = ae.obra_id\n'
               || E'      where ae.fechado_em is null),';
begin
  if (length(v_def) - length(replace(v_def, v_velho, ''))) / length(v_velho) <> 1 then
    raise exception 'get_posvenda_mensagens: o trecho do esperando não está como esperado';
  end if;
  execute replace(v_def, v_velho, v_novo);
end $do$;
