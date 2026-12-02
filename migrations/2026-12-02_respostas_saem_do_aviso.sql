-- 02/12: as "mensagens de clientes sem tratar" saem do aviso das 8h e da aba Hoje.
--
-- O Vitor pediu para tirar a lista "Respostas" do painel: a equipe responde no grupo e
-- a mensagem ainda fica lá para marcar, e quem avisa de cliente esquecido é a escada da
-- Isabela. Medido nos 60 dias até 02/12: 2.336 mensagens de clientes; 71% saíram da
-- lista sozinhas quando alguém respondeu no grupo (tratar_por_resposta), 26% sozinhas na
-- chegada ("ok", nota do NPS, aceite) e só 2 foram marcadas à mão. As 54 que sobravam
-- (a mais antiga de 28/09, em 30 obras) não tinham resposta de gente no grupo depois;
-- a Isabela já tinha avaliado 35 delas.
--
-- O botão e a janela saem do painel.html, e a linha sai da aba Hoje do posvenda.html.
-- Aqui, a chave 'respostas' da pendencias_posvenda passa a voltar vazia: o aviso das 8h
-- (alerta-pendencias) e a aba Hoje leem p.respostas || [] e deixam de mostrar a seção.
-- A chave fica para nenhum dos dois quebrar. As indicações (indicacoes_pendentes) e o
-- resto da função não mudam.
--
-- Nada é apagado: as mensagens continuam em mensagens_recebidas, com lida_em como
-- estava. No posvenda.html continuam a lista de clientes "com pendência" e o "marcar
-- tratada" da ficha, que usam a mesma marcação (decisão para depois: trocar por "esperando
-- resposta" da Isabela).

do $do$
declare
  v_def  text := pg_get_functiondef('public.pendencias_posvenda'::regproc);
  v_velho text :=
'    ''respostas'', (select coalesce(json_agg(json_build_object(
        ''cliente'', o.cliente, ''contexto'', m.contexto,
        ''horas'', round(extract(epoch from (now()-m.recebida_em))/3600)
      ) order by m.recebida_em), ''[]''::json)
      from mensagens_recebidas m join obras o on o.id = m.obra_id
      where m.lida_em is null and m.da_equipe = false),';
  v_novo text :=
'    -- ''respostas'' (mensagem de cliente ainda não marcada como tratada) saiu em 02/12
    -- (Vitor): quem cuida de cliente esperando resposta é a escada da Isabela. A chave
    -- fica, vazia, para o aviso das 8h e a aba Hoje não quebrarem.
    ''respostas'', ''[]''::json,';
begin
  if (length(v_def) - length(replace(v_def, v_velho, ''))) / length(v_velho) <> 1 then
    raise exception 'pendencias_posvenda: o trecho de respostas não está como esperado';
  end if;
  execute replace(v_def, v_velho, v_novo);
end $do$;
