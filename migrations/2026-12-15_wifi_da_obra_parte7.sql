-- O Wi-Fi da obra, parte 7 (15/12, à noite): a resposta em dúvida vai para a equipe conferir, e a IA lê a
-- conversa desde a pergunta, com as mensagens da equipe.
--
-- As primeiras respostas de verdade vieram de 17h40 a 17h47 de 15/12, depois da pergunta às 8 obras já
-- agendadas:
--   4944: "Lima5G" e, depois, "Sim...tem Lima2.4": lidas, conferidas e explicadas em 10 s (a rede de 5 GHz; o
--         ponto no nome, na Growatt);
--   5160: "Vivo" e, depois, "Antonio 206": a IA leu "Antonio 206" com confiança de 5 a 6 em 10 ("pode ser nome
--         de pessoa"). Abaixo de 7 nada acontecia, e ninguém foi avisado;
--   5172: "Mario": a IA achou que era o cabeçalho da mensagem ("enviou apenas o cabeçalho, sem texto").
-- O que muda:
--   1. a leitura em dúvida (um nome escrito pelo cliente, com confiança de 4 a 6) avisa a equipe para conferir
--      (wifi_texto_equipe, tipo 'conferir'), uma vez por nome (obra_wifi_evento, evento 'conferir'). Nada vai ao
--      cliente: quem confere escreve o nome no card, que diz na hora se serve;
--   2. a IA lê a conversa desde a pergunta, com as mensagens da equipe e as nossas (wifi_contexto devolve
--      'conversa'), para saber a que o cliente respondeu. A conferência do nome continua só nas mensagens de
--      texto do cliente ('mensagens'): o nome que só nós escrevemos (a sugestão «Lima24» da explicação) não vale;
--   3. cada mensagem do cliente traz o id da Z-API, para o ✅ e o aviso da senha irem em cima da mensagem que
--      tem o nome (o Mario mandou "Mario" e, dois minutos depois, "Este é o nome do Wi-Fi").
-- A wifi-resposta v4 usa as três; a v3 ignora o que não conhece.

create or replace function public.wifi_texto_equipe(p_obra uuid, p_tipo text, p_trecho text default null)
returns text language plpgsql stable security definer set search_path to 'public' as $$
declare o record; w record; v_inst text; v_quem text; v_auto text;
begin
  select o2.*, e.nome as inst_nome into o from obras o2 left join equipe e on e.id = o2.instalador_id where o2.id = p_obra;
  if o is null then return null; end if;
  select * into w from obra_wifi where obra_id = p_obra;
  select valor into v_auto from config where chave = 'wifi_aviso_auto_ativo';
  v_quem := o.cliente || coalesce(' #' || nullif(btrim(o.contrato::text), ''), '');
  v_inst := case when o.data_instalacao is null then 'Instalação sem data.'
                 else 'Instalação ' || public.dia_em_texto(o.data_instalacao)
                      || coalesce(', equipe ' || o.inst_nome, '') || '.' end;
  if p_tipo = 'nao_serve' then
    return '📶 *Wi-Fi que não serve: ' || v_quem || '*' || E'\n' || v_inst || E'\n'
      || 'Rede informada: «' || coalesce(w.nome, '?') || '», ' || coalesce(w.motivo, 'não serve') || ' (' || coalesce(public.inversor_marcas_texto(w.marcas), '') || ').' || E'\n'
      || case when coalesce(v_auto, '0') = '1' then 'O cliente já recebeu no grupo como acertar. Se pedir ajuda, é ligar.'
              else 'A explicação automática está desligada: avise o cliente você.' end;
  elsif p_tipo = 'sem_internet' then
    return '📶 *Sem internet no local: ' || v_quem || '*' || E'\n' || v_inst || E'\n'
      || coalesce('No grupo: “' || left(p_trecho, 160) || '”' || E'\n', '')
      || 'Sem Wi-Fi o inversor não manda a geração: combinar com o cliente antes da instalação.';
  elsif p_tipo = 'ligacao' then
    return '📞 *' || v_quem || ' pediu que a gente ligue para acertar o Wi-Fi*' || E'\n' || v_inst || E'\n'
      || coalesce('Rede informada: «' || w.nome || '», ' || coalesce(w.motivo, '') || '.', '');
  elsif p_tipo = 'conferir' then
    -- 15/12 (parte 7): a leitura em dúvida; nada foi ao cliente
    return '📶 *Wi-Fi para conferir: ' || v_quem || '*' || E'\n' || v_inst || E'\n'
      || 'O cliente respondeu «' || left(coalesce(p_trecho, '?'), 80) || '», e não tenho certeza de que é o nome da rede.' || E'\n'
      || 'Se for, escreva no card (📶 Rede Wi-Fi do local): o card diz na hora se serve para o inversor. Se não for, pergunte de novo pelo 📣.';
  end if;
  return null;
end;
$$;

create or replace function public.obra_wifi_evento(p_obra uuid, p_evento text, p_mensagem bigint default null,
  p_detalhe jsonb default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare w record;
begin
  insert into obra_wifi (obra_id) values (p_obra) on conflict (obra_id) do nothing;
  select * into w from obra_wifi where obra_id = p_obra for update;
  if p_evento = 'explicacao' then
    update obra_wifi set cliente_avisado_em = now(), cliente_avisado_nome = w.nome, atualizado_em = now() where obra_id = p_obra;
  elsif p_evento = 'aviso_equipe' then
    update obra_wifi set equipe_avisada_em = now(), atualizado_em = now() where obra_id = p_obra;
  elsif p_evento = 'ligacao' then
    if w.ligacao_pedida_em > now() - interval '20 hours' then
      return jsonb_build_object('ok', true, 'repetido', true);
    end if;
    update obra_wifi set ligacao_pedida_em = now(), atualizado_em = now() where obra_id = p_obra;
  elsif p_evento = 'sem_internet' then
    if w.situacao = 'sem_internet' then return jsonb_build_object('ok', true, 'repetido', true); end if;
    update obra_wifi set situacao = 'sem_internet', motivo = 'o cliente disse que não tem internet no local',
      sem_internet_em = now(), informado_em = now(), informado_por = 'cliente', mensagem_id = p_mensagem,
      atualizado_em = now() where obra_id = p_obra;
  elsif p_evento = 'senha' then
    if w.senha_avisada_em is not null then return jsonb_build_object('ok', true, 'repetido', true); end if;
    update obra_wifi set senha_avisada_em = now(), atualizado_em = now() where obra_id = p_obra;
  elsif p_evento = 'senha_falhou' then
    update obra_wifi set senha_avisada_em = null, atualizado_em = now() where obra_id = p_obra;
  elsif p_evento = 'conferir' then
    -- 15/12 (parte 7): a equipe confere o nome em dúvida, uma vez por nome
    if coalesce(btrim(p_detalhe->>'candidato'), '') = '' then
      return jsonb_build_object('ok', false, 'erro', 'sem o nome para conferir');
    end if;
    if exists (select 1 from obra_wifi_hist h where h.obra_id = p_obra and h.evento = 'conferir'
                 and lower(btrim(h.detalhe->>'candidato')) = lower(btrim(p_detalhe->>'candidato'))) then
      return jsonb_build_object('ok', true, 'repetido', true);
    end if;
    update obra_wifi set atualizado_em = now() where obra_id = p_obra;
  else
    return jsonb_build_object('ok', false, 'erro', 'evento desconhecido');
  end if;
  insert into obra_wifi_hist (obra_id, evento, nome, situacao, origem, mensagem_id, detalhe, criado_por)
    values (p_obra, p_evento, w.nome, case when p_evento = 'sem_internet' then 'sem_internet' else w.situacao end,
            'sistema', p_mensagem, p_detalhe, 'wifi-resposta');
  return jsonb_build_object('ok', true, 'repetido', false);
end;
$$;

create or replace function public.wifi_contexto(p_mensagem bigint)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare m record; o record; w record; v_vend record;
begin
  select * into m from mensagens_recebidas where id = p_mensagem;
  if m is null or m.obra_id is null then return jsonb_build_object('aberta', false, 'por_que', 'mensagem sem obra'); end if;
  select * into o from obras where id = m.obra_id;
  select * into w from obra_wifi where obra_id = m.obra_id;
  select e.nome, e.telefone into v_vend from equipe e where e.id = o.vendedor_id;
  return jsonb_build_object(
    'aberta', public.wifi_pergunta_aberta(m.obra_id) and m.recebida_em >= w.pedido_em,
    'obra_id', o.id, 'cliente', o.cliente, 'contrato', o.contrato, 'grupo', o.whatsapp_grupo_id,
    'data_instalacao', o.data_instalacao, 'marcas', to_jsonb(public.inversor_marcas(o.inversor_descricao)),
    'situacao', w.situacao, 'nome', w.nome, 'pedido_em', w.pedido_em,
    'cliente_avisado_em', w.cliente_avisado_em, 'ligacao_pedida_em', w.ligacao_pedida_em,
    'mensagem', jsonb_build_object('id', m.id, 'texto', m.texto, 'zapi', m.zapi_message_id, 'em', m.recebida_em,
                                   'do_cliente', not coalesce(m.da_equipe, false) and m.remetente_nome <> 'Sistema/Polaris'),
    'vendedor', case when v_vend.nome is not null then jsonb_build_object('nome', v_vend.nome, 'telefone', v_vend.telefone) end,
    'posvenda_telefone', (select e.telefone from equipe e where e.resp_posvenda and coalesce(e.ativo, true) limit 1),
    -- as mensagens de texto do cliente: é só nelas que o nome da rede vale. Com o id da Z-API (parte 7),
    -- para o ✅ e o aviso da senha irem em cima da mensagem que tem o nome, e não da última
    'mensagens', coalesce((
      select jsonb_agg(jsonb_build_object('id', x.id, 'em', x.recebida_em, 'texto', x.texto, 'zapi', x.zapi_message_id) order by x.recebida_em)
      from (select mr.id, mr.recebida_em, mr.texto, mr.zapi_message_id from mensagens_recebidas mr
            where mr.obra_id = m.obra_id and mr.grupo_id = m.grupo_id
              and mr.recebida_em >= w.pedido_em and mr.recebida_em <= m.recebida_em
              and mr.tipo = 'texto' and not coalesce(mr.da_equipe, false) and not coalesce(mr.via_api, false)
              and mr.remetente_nome <> 'Sistema/Polaris'
            order by mr.recebida_em desc limit 8) x), '[]'::jsonb),
    -- 15/12 (parte 7): a conversa inteira desde a pergunta (a nossa pergunta, a equipe e o cliente, com os
    -- áudios já transcritos), para a IA saber a que o cliente respondeu
    'conversa', coalesce((
      select jsonb_agg(jsonb_build_object('em', x.recebida_em, 'quem', x.quem, 'texto', x.texto) order by x.recebida_em)
      from (select mr.recebida_em, left(mr.texto, 600) as texto,
                   case when mr.remetente_nome = 'Sistema/Polaris' or coalesce(mr.via_api, false) then 'polaris'
                        when coalesce(mr.da_equipe, false) then 'equipe' else 'cliente' end as quem
            from mensagens_recebidas mr
            where mr.obra_id = m.obra_id and mr.grupo_id = m.grupo_id
              and mr.recebida_em >= w.pedido_em and mr.recebida_em <= m.recebida_em
              and mr.tipo in ('texto', 'audio') and coalesce(btrim(mr.texto), '') <> ''
            order by mr.recebida_em desc limit 14) x), '[]'::jsonb)
  );
end;
$$;

revoke execute on function public.wifi_texto_equipe(uuid, text, text) from public;
revoke execute on function public.wifi_texto_equipe(uuid, text, text) from anon;
revoke execute on function public.wifi_texto_equipe(uuid, text, text) from authenticated;
revoke execute on function public.obra_wifi_evento(uuid, text, bigint, jsonb) from public;
revoke execute on function public.obra_wifi_evento(uuid, text, bigint, jsonb) from anon;
revoke execute on function public.obra_wifi_evento(uuid, text, bigint, jsonb) from authenticated;
revoke execute on function public.wifi_contexto(bigint) from public;
revoke execute on function public.wifi_contexto(bigint) from anon;
revoke execute on function public.wifi_contexto(bigint) from authenticated;
