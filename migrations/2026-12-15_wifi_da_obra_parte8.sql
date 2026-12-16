-- 2026-12-15_wifi_da_obra_parte8.sql
-- A rede Wi-Fi da obra, parte 8: o agendamento pede a rede e a senha, e a pós-venda conduz.
--
-- Vitor, 15/12 à noite: "a gente tem que ter a senha e a rede para ver como que ela vai estar ...
-- quando o cliente passar o nome da rede e a senha, o pós-venda, ele mesmo já assuma a liderança para
-- poder conversar e passar para o instalador para ver se vai precisar mudar a senha ou não, para não ficar
-- muito robotizado e automático pela Isabela". À proposta (a pergunta pede rede e senha; a Isabela não
-- escreve mais ao cliente sobre o Wi-Fi, só um ✅ de recebido; cada resposta vai à pós-venda; o card
-- confere a senha sem gravar; a véspera só pede de novo se a pós-venda não conferiu): "Pode sim, pode
-- colocar isso já junto com o agendamento de obra".
--
-- 1. config: wifi_aviso_auto_ativo = 0 (desligada às 18h47 de 15/12: a explicação do nome que não serve
--    e o aviso da senha não saem mais sozinhos). A marca da pergunta aceita mais de uma frase, separadas
--    por "|": a nova ("o nome da rede e a senha", que está no agendamento, na pergunta sozinha e na
--    véspera) e a de antes ("Responda só o nome", das 8 obras perguntadas às 17h35 e de aba velha).
-- 2. obra_wifi: senha_recebida_em e senha_mensagem_id (a mensagem do cliente com a senha, já escondida
--    pela máscara: a senha nunca é gravada); confirmado_em e confirmado_por (a pós-venda conferiu rede e
--    senha com o cliente, no card); equipe_aviso_chave (o último aviso à pós-venda: o mesmo não sai de
--    novo).
-- 3. wifi_pergunta_aberta: aberta até a pós-venda conferir, ou até a senha chegar depois da pergunta com
--    uma rede que serve. O nome que serve não fecha mais a pergunta sozinho: falta a senha.
-- 4. wifi_na_mensagem: a marca com mais de uma frase.
-- 5. Os textos: a pergunta sozinha (wifi_texto_pergunta), a véspera (wifi_vespera: com a pós-venda tendo
--    conferido, "tenha à mão a senha"; senão, "confirme aqui o nome da rede e a senha"), a linha da
--    equipe (wifi_linha_equipe, que vai na agenda da véspera e na página do instalador) e o aviso à
--    pós-venda de cada resposta (wifi_texto_equipe, tipo 'recebido': a rede conferida pela marca, se a
--    senha veio, a regra da senha da marca e o que fazer).
-- 6. obra_wifi_registrar: a rede nova desfaz a conferência da pós-venda. obra_wifi_evento:
--    'senha_recebida', 'equipe_recebido' (reserva o aviso pela chave) e 'equipe_falhou' (solta).
-- 7. obra_wifi_confirmar(obra, confirmado): a marca do card "Rede e senha conferidas com o cliente".
-- 8. wifi_contexto: devolve a mensagem do cliente com a senha escondida desde a pergunta, e o estado novo.
-- 9. pendencias_posvenda → wifi (a lista das 8h e a aba Hoje): a instalação dos próximos 3 dias sem a
--    pós-venda ter conferido, com a frase do que falta.

-- 1. config
update config set valor = '0' where chave = 'wifi_aviso_auto_ativo';
update config set valor = 'o nome da rede e a senha|Responda só o nome' where chave = 'wifi_pergunta_marca';

-- 2. obra_wifi
alter table public.obra_wifi add column if not exists senha_recebida_em timestamptz;   -- a mensagem com a senha (escondida)
alter table public.obra_wifi add column if not exists senha_mensagem_id bigint;
alter table public.obra_wifi add column if not exists confirmado_em timestamptz;       -- a pós-venda conferiu rede e senha
alter table public.obra_wifi add column if not exists confirmado_por text;
alter table public.obra_wifi add column if not exists equipe_aviso_chave text;         -- o último aviso à pós-venda

-- 3. a pergunta aberta
create or replace function public.wifi_pergunta_aberta(p_obra uuid)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select coalesce((
    select w.pedido_em is not null
       and w.pedido_em > now() - interval '45 days'
       -- a pós-venda conferiu rede e senha depois da pergunta: fechada
       and not (w.confirmado_em is not null and w.confirmado_em >= w.pedido_em)
       -- a senha chegou depois da pergunta e a rede serve: fechada (a pós-venda conduz). Com a rede que
       -- não serve, segue aberta: a rede nova que o cliente mandar também é conferida
       and not (coalesce(w.situacao, '') in ('ok', 'atencao') and w.senha_recebida_em is not null and w.senha_recebida_em >= w.pedido_em)
       and o.cancelada_em is null and o.relatorio_enviado_em is null
       and coalesce(o.trilha, 'padrao') = 'padrao'
       and (o.data_instalacao is null or o.data_instalacao >= (now() at time zone 'America/Sao_Paulo')::date)
    from obra_wifi w join obras o on o.id = w.obra_id
    where w.obra_id = p_obra), false);
$$;

-- 4. o gatilho: a marca com mais de uma frase ("a nova|a de antes")
create or replace function public.wifi_na_mensagem()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare v_marca text; v_ativa text;
begin
  begin
    if new.obra_id is null or coalesce(new.tipo, '') <> 'texto' then return null; end if;
    -- a nossa mensagem com a pergunta voltou do grupo: a pergunta está aberta desde ela
    if new.remetente_nome = 'Sistema/Polaris' then
      select valor into v_marca from config where chave = 'wifi_pergunta_marca';
      if exists (select 1 from unnest(string_to_array(coalesce(v_marca, ''), '|')) mk
                  where btrim(mk) <> '' and position(lower(btrim(mk)) in lower(coalesce(new.texto, ''))) > 0)
         and exists (select 1 from obras o where o.id = new.obra_id and coalesce(o.trilha, 'padrao') = 'padrao'
                       and o.cancelada_em is null and o.relatorio_enviado_em is null) then
        insert into obra_wifi (obra_id, pedido_em) values (new.obra_id, new.recebida_em)
          on conflict (obra_id) do update set pedido_em = greatest(obra_wifi.pedido_em, excluded.pedido_em),
                                             atualizado_em = now();
        insert into obra_wifi_hist (obra_id, evento, origem, mensagem_id, criado_por)
          values (new.obra_id, 'pergunta', 'sistema', new.id, 'grupo');
      end if;
      return null;
    end if;
    if coalesce(new.da_equipe, false) or coalesce(new.via_api, false) then return null; end if;
    if not public.wifi_pergunta_aberta(new.obra_id) then return null; end if;
    select valor into v_ativa from config where chave = 'wifi_resposta_ativa';
    if coalesce(v_ativa, '0') <> '1' then return null; end if;
    perform net.http_post(
      url := 'https://dakubhcgohiwzyqiegqf.supabase.co/functions/v1/wifi-resposta',
      headers := jsonb_build_object('Content-Type', 'application/json'),
      body := jsonb_build_object('token', (select valor from config where chave = 'cron_token'),
                                 'mensagem_id', new.id),
      timeout_milliseconds := 60000);
  exception when others then
    -- a mensagem do cliente nunca deixa de ser gravada por causa disto
    raise warning 'wifi_na_mensagem: %', sqlerrm;
  end;
  return null;
end;
$$;

-- 5. Os textos

-- "da casa" em residencial e rural; "do local" no resto (o mesmo corte do obra_chamar)
create or replace function public.wifi_local(p_obra uuid)
returns text language sql stable security definer set search_path to 'public' as $$
  select case when coalesce(o.categoria, 'residencial') in ('residencial', 'rural') then 'da casa' else 'do local' end
  from obras o where o.id = p_obra;
$$;

-- a pergunta sozinha (a de 15/12 às 17h35, para as obras agendadas antes; o 📣 do painel tem a mesma)
create or replace function public.wifi_texto_pergunta(p_obra uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare o record; w record; v_chamar text; v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
begin
  select * into o from obras where id = p_obra;
  if o.id is null then return jsonb_build_object('ok', false, 'motivo', 'obra não encontrada'); end if;
  if coalesce(o.trilha, 'padrao') <> 'padrao' then return jsonb_build_object('ok', false, 'motivo', 'não é da trilha padrão'); end if;
  if o.cancelada_em is not null then return jsonb_build_object('ok', false, 'motivo', 'obra cancelada'); end if;
  if nullif(btrim(coalesce(o.whatsapp_grupo_id, '')), '') is null then return jsonb_build_object('ok', false, 'motivo', 'sem grupo'); end if;
  if o.relatorio_enviado_em is not null then return jsonb_build_object('ok', false, 'motivo', 'o relatório da instalação já saiu'); end if;
  if o.data_instalacao is not null and o.data_instalacao < v_hoje then
    return jsonb_build_object('ok', false, 'motivo', 'a instalação já passou');
  end if;
  select * into w from obra_wifi where obra_id = p_obra;
  if w.confirmado_em is not null then return jsonb_build_object('ok', false, 'motivo', 'a pós-venda já conferiu a rede e a senha'); end if;
  if w.situacao = 'sem_internet' then return jsonb_build_object('ok', false, 'motivo', 'o cliente disse que não tem internet'); end if;
  v_chamar := public.obra_chamar(p_obra);
  return jsonb_build_object('ok', true, 'grupo', o.whatsapp_grupo_id, 'contrato', o.contrato, 'texto',
    '📶 *' || coalesce(v_chamar || ', para', 'Para') || ' a usina mandar a geração, o inversor usa o Wi-Fi '
    || public.wifi_local(p_obra) || '.*' || E'\n'
    || 'Mande aqui o nome da rede e a senha:' || E'\n' || 'Rede:' || E'\n' || 'Senha:' || E'\n'
    || '*Equipe Polaris Energia Solar* ☀️');
end;
$$;

-- a véspera: com a pós-venda tendo conferido, só "tenha à mão a senha"; senão, pede para confirmar a rede
-- e a senha (a frase tem a marca: a cópia que volta reabre a pergunta, e a resposta vai à pós-venda)
create or replace function public.wifi_vespera(p_obra uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare o record; w record;
begin
  select * into o from obras where id = p_obra;
  if o is null or coalesce(o.trilha, 'padrao') <> 'padrao' then return null; end if;
  select * into w from obra_wifi where obra_id = p_obra;
  if w.confirmado_em is not null then
    return jsonb_build_object('sufixo', case when w.nome is not null then ', e tenha à mão a senha da rede *' || w.nome || '* ✅'
                                             else ', e tenha à mão a senha do Wi-Fi ✅' end);
  elsif w.situacao = 'sem_internet' then
    return '{}'::jsonb;
  end if;
  return jsonb_build_object('linha', '📶 Para conectar a usina, confirme aqui o nome da rede e a senha do Wi-Fi:'
    || E'\n' || 'Rede:' || E'\n' || 'Senha:' || E'\n');
end;
$$;

-- a linha da rede na agenda da véspera da equipe e na página do instalador
create or replace function public.wifi_linha_equipe(p_obra uuid)
returns text language sql stable security definer set search_path to 'public' as $$
  select case
    when w.confirmado_em is not null then '📶 Wi-Fi: ' || coalesce(w.nome || ' ', '') || '✅ rede e senha conferidas pela pós-venda'
                                          || case when coalesce(w.regra_senha, false) then ' · senha só letras e números' else '' end
    when w.situacao = 'ok' then '📶 Wi-Fi: ' || w.nome || ' ✅'
                                || case when coalesce(w.regra_senha, false) then ' · senha só letras e números' else '' end
                                || case when w.senha_recebida_em is not null then ' · a senha está com a pós-venda' else ' · falta a senha' end
    when w.situacao = 'atencao' then '📶 Wi-Fi: ' || w.nome || ' ⚠️ ' || coalesce(w.motivo, '')
                                || case when coalesce(w.regra_senha, false) then ' · senha só letras e números' else '' end
                                || case when w.senha_recebida_em is not null then ' · a senha está com a pós-venda' else ' · falta a senha' end
    when w.situacao = 'nao_serve' then '📶 Wi-Fi: «' || w.nome || '» ❌ ' || coalesce(w.motivo, 'não serve') || ' (a pós-venda está vendo)'
    when w.situacao = 'sem_internet' then '📶 Wi-Fi: o cliente disse que não tem internet no local'
    when w.senha_recebida_em is not null then '📶 Wi-Fi: o cliente mandou a senha, mas não o nome da rede'
    when w.pedido_em is not null then '📶 Wi-Fi: o cliente não mandou a rede e a senha'
    else '📶 Wi-Fi: não perguntado ao cliente'
  end
  from obras o left join obra_wifi w on w.obra_id = o.id
  where o.id = p_obra and coalesce(o.trilha, 'padrao') = 'padrao';
$$;

-- o aviso à pós-venda (e ao vendedor, quando há problema)
create or replace function public.wifi_texto_equipe(p_obra uuid, p_tipo text, p_trecho text default null)
returns text language plpgsql stable security definer set search_path to 'public' as $$
declare o record; w record; v_inst text; v_quem text; v_auto text; v_marcas text[]; v_marca text; r jsonb; v_regra boolean;
begin
  select o2.*, e.nome as inst_nome into o from obras o2 left join equipe e on e.id = o2.instalador_id where o2.id = p_obra;
  if o is null then return null; end if;
  select * into w from obra_wifi where obra_id = p_obra;
  select valor into v_auto from config where chave = 'wifi_aviso_auto_ativo';
  v_quem := o.cliente || coalesce(' #' || nullif(btrim(o.contrato::text), ''), '');
  v_inst := case when o.data_instalacao is null then 'Instalação sem data.'
                 else 'Instalação ' || public.dia_em_texto(o.data_instalacao)
                      || coalesce(', equipe ' || o.inst_nome, '') || '.' end;
  if p_tipo = 'recebido' then
    -- 15/12 (parte 8): cada resposta com a rede ou a senha; a pós-venda conduz
    v_marcas := public.inversor_marcas(o.inversor_descricao);
    v_marca := nullif(public.inversor_marcas_texto(v_marcas), 'marca não lida');
    r := public.wifi_conferir(coalesce(w.nome, 'Rede'), v_marcas);
    v_regra := coalesce((r->>'regra_senha')::boolean, false);
    return '📶 *Wi-Fi da instalação: ' || v_quem || '*' || E'\n' || v_inst || E'\n'
      || case when w.nome is null then 'O cliente ainda não mandou o nome da rede.'
              when w.situacao = 'ok' then 'Rede «' || w.nome || '»: serve para o inversor' || coalesce(' (' || v_marca || ')', '') || '.'
              when w.situacao = 'atencao' then 'Rede «' || w.nome || '»: serve, com atenção: ' || coalesce(w.motivo, '') || '.'
              when w.situacao = 'nao_serve' then 'Rede «' || w.nome || '»: não serve para o inversor' || coalesce(' (' || v_marca || ')', '')
                   || ': ' || coalesce(w.motivo, '') || '.' || coalesce(' Um nome que serve: «' || nullif(r->>'sugestao', '') || '».', '')
              else 'Rede «' || w.nome || '».' end || E'\n'
      || case when w.senha_recebida_em is not null then '🔑 A senha veio na mensagem do cliente: veja no grupo dele.'
              else '🔑 A senha ainda não veio.' end || E'\n'
      || case when not v_regra then ''
              when v_marca is null then 'Sem a marca do inversor no card, vale a regra mais rígida: a senha só com letras e números (sem @, #, !, -).' || E'\n'
              else 'Na ' || v_marca || ', a senha tem de ser só letras e números (sem @, #, !, -).' || E'\n' end
      || case when coalesce(v_auto, '0') = '1' and w.cliente_avisado_em is not null and w.situacao = 'nao_serve'
              then 'O cliente recebeu no grupo como acertar o nome. '
              else 'Para o cliente foi só um ✅ de recebido. ' end
      || 'Converse com ele, passe a rede e a senha para a equipe e marque no card: ✅ Rede e senha conferidas com o cliente.';
  elsif p_tipo = 'nao_serve' then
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

-- 6. Gravar o nome: a rede nova desfaz a conferência da pós-venda (ela confere de novo)
create or replace function public.obra_wifi_registrar(p_obra uuid, p_nome text, p_origem text,
  p_mensagem bigint default null, p_por text default null, p_simular boolean default false)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare o record; w record; r jsonb; v_nome text := btrim(coalesce(p_nome, '')); v_marcas text[];
  v_mudou boolean; v_explicar boolean; v_senha boolean; v_regra_senha boolean; v_outra_rede boolean;
begin
  select * into o from obras where id = p_obra;
  if o is null then return jsonb_build_object('ok', false, 'erro', 'obra não encontrada'); end if;
  if v_nome = '' then return jsonb_build_object('ok', false, 'erro', 'nome vazio'); end if;
  if length(v_nome) > 64 then return jsonb_build_object('ok', false, 'erro', 'nome longo demais para ser de rede'); end if;
  v_marcas := public.inversor_marcas(o.inversor_descricao);
  r := public.wifi_conferir(v_nome, v_marcas);
  v_regra_senha := coalesce((r->>'regra_senha')::boolean, false);
  if not p_simular then
    insert into obra_wifi (obra_id) values (p_obra) on conflict (obra_id) do nothing;
  end if;
  select * into w from obra_wifi where obra_id = p_obra for update;
  v_mudou := w.nome is distinct from v_nome or w.situacao is distinct from r->>'situacao';
  v_outra_rede := w.nome is not null and w.nome is distinct from v_nome;
  v_explicar := v_mudou and r->>'situacao' = 'nao_serve' and p_origem = 'cliente'
                and w.cliente_avisado_nome is distinct from v_nome;
  -- a senha: o nome serve, a marca tem a regra da senha, veio do cliente, e ninguém falou da senha com
  -- ele ainda (nem este aviso, nem a explicação do nome que não servia, que já diz "nome e senha")
  v_senha := v_mudou and r->>'situacao' in ('ok', 'atencao') and p_origem = 'cliente' and v_regra_senha
             and w.senha_avisada_em is null and w.cliente_avisado_em is null;
  if not p_simular and v_mudou then
    update obra_wifi set nome = v_nome, situacao = r->>'situacao', motivo = r->>'motivo',
      problemas = array(select jsonb_array_elements_text(r->'problemas')), marcas = v_marcas,
      regra_senha = v_regra_senha,
      informado_em = now(), informado_por = coalesce(p_por, p_origem), mensagem_id = p_mensagem,
      sem_internet_em = null, atualizado_em = now(),
      -- 15/12 (parte 8): outra rede, a pós-venda confere de novo
      confirmado_em = case when v_outra_rede then null else confirmado_em end,
      confirmado_por = case when v_outra_rede then null else confirmado_por end
    where obra_id = p_obra;
    insert into obra_wifi_hist (obra_id, evento, nome, situacao, motivo, origem, mensagem_id, detalhe, criado_por)
      values (p_obra, 'nome', v_nome, r->>'situacao', r->>'motivo', p_origem, p_mensagem,
              r || case when v_outra_rede and w.confirmado_em is not null
                        then jsonb_build_object('conferencia_desfeita', jsonb_build_object('em', w.confirmado_em, 'por', w.confirmado_por))
                        else '{}'::jsonb end,
              coalesce(p_por, p_origem));
  end if;
  return jsonb_build_object('ok', true, 'mudou', v_mudou, 'simulado', p_simular,
    'nome', v_nome, 'situacao', r->>'situacao', 'motivo', r->>'motivo', 'regra', r->>'regra',
    'marcas', to_jsonb(v_marcas), 'sugestao', r->>'sugestao', 'explicar', v_explicar,
    'regra_senha', v_regra_senha, 'outra_rede', v_outra_rede,
    'texto_cliente', case when r->>'situacao' = 'nao_serve' then public.wifi_texto_cliente(p_obra, v_nome) end,
    'texto_senha', case when v_senha then public.wifi_texto_senha(p_obra, v_nome) end);
end;
$$;

-- os eventos: mais 'senha_recebida' (a mensagem do cliente com a senha escondida), 'equipe_recebido'
-- (reserva o aviso à pós-venda pela chave: a mesma rede, situação e senha não avisam de novo) e
-- 'equipe_falhou' (o aviso não saiu: solta a reserva)
create or replace function public.obra_wifi_evento(p_obra uuid, p_evento text, p_mensagem bigint default null,
  p_detalhe jsonb default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare w record; v_em timestamptz;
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
  elsif p_evento = 'senha_recebida' then
    -- 15/12 (parte 8): a mensagem do cliente com a senha (já escondida pela máscara)
    if p_mensagem is null then return jsonb_build_object('ok', false, 'erro', 'sem a mensagem'); end if;
    if w.senha_mensagem_id = p_mensagem then return jsonb_build_object('ok', true, 'repetido', true); end if;
    select recebida_em into v_em from mensagens_recebidas where id = p_mensagem;
    update obra_wifi set senha_recebida_em = coalesce(v_em, now()), senha_mensagem_id = p_mensagem, atualizado_em = now()
     where obra_id = p_obra;
  elsif p_evento = 'equipe_recebido' then
    if coalesce(btrim(p_detalhe->>'chave'), '') = '' then return jsonb_build_object('ok', false, 'erro', 'sem a chave'); end if;
    if w.equipe_aviso_chave = p_detalhe->>'chave' then return jsonb_build_object('ok', true, 'repetido', true); end if;
    update obra_wifi set equipe_aviso_chave = p_detalhe->>'chave', equipe_avisada_em = now(), atualizado_em = now()
     where obra_id = p_obra;
  elsif p_evento = 'equipe_falhou' then
    update obra_wifi set equipe_aviso_chave = null, atualizado_em = now() where obra_id = p_obra;
  else
    return jsonb_build_object('ok', false, 'erro', 'evento desconhecido');
  end if;
  insert into obra_wifi_hist (obra_id, evento, nome, situacao, origem, mensagem_id, detalhe, criado_por)
    values (p_obra, p_evento, w.nome, case when p_evento = 'sem_internet' then 'sem_internet' else w.situacao end,
            'sistema', p_mensagem, p_detalhe, 'wifi-resposta');
  return jsonb_build_object('ok', true, 'repetido', false);
end;
$$;

-- 7. A marca do card: "Rede e senha conferidas com o cliente" (a pós-venda)
create or replace function public.obra_wifi_confirmar(p_obra uuid, p_confirmado boolean)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_email text := coalesce(auth.jwt() ->> 'email', 'equipe'); w record;
begin
  if not public.is_autorizado() then raise exception 'Sem permissão.'; end if;
  if not exists (select 1 from obras where id = p_obra) then return jsonb_build_object('ok', false, 'erro', 'obra não encontrada'); end if;
  insert into obra_wifi (obra_id) values (p_obra) on conflict (obra_id) do nothing;
  select * into w from obra_wifi where obra_id = p_obra for update;
  if coalesce(p_confirmado, false) = (w.confirmado_em is not null) then
    return jsonb_build_object('ok', true, 'mudou', false, 'confirmado_em', w.confirmado_em, 'confirmado_por', w.confirmado_por);
  end if;
  if p_confirmado then
    update obra_wifi set confirmado_em = now(), confirmado_por = v_email, atualizado_em = now() where obra_id = p_obra;
  else
    update obra_wifi set confirmado_em = null, confirmado_por = null, atualizado_em = now() where obra_id = p_obra;
  end if;
  -- o histórico (regra 3.6): desfazer guarda quem tinha conferido e quando
  insert into obra_wifi_hist (obra_id, evento, nome, situacao, origem, detalhe, criado_por)
    values (p_obra, case when p_confirmado then 'conferido' else 'conferencia_desfeita' end, w.nome, w.situacao, 'equipe',
            case when not p_confirmado then jsonb_build_object('em', w.confirmado_em, 'por', w.confirmado_por) end, v_email);
  return jsonb_build_object('ok', true, 'mudou', true, 'confirmado', p_confirmado);
end;
$$;

-- 8. O contexto da wifi-resposta: a mensagem do cliente com a senha escondida desde a pergunta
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
    'senha_recebida_em', w.senha_recebida_em, 'senha_mensagem_id', w.senha_mensagem_id,
    'confirmado_em', w.confirmado_em, 'equipe_aviso_chave', w.equipe_aviso_chave,
    'mensagem', jsonb_build_object('id', m.id, 'texto', m.texto, 'zapi', m.zapi_message_id, 'em', m.recebida_em,
                                   'do_cliente', not coalesce(m.da_equipe, false) and m.remetente_nome <> 'Sistema/Polaris'),
    'vendedor', case when v_vend.nome is not null then jsonb_build_object('nome', v_vend.nome, 'telefone', v_vend.telefone) end,
    'posvenda_telefone', (select e.telefone from equipe e where e.resp_posvenda and coalesce(e.ativo, true) limit 1),
    -- as mensagens de texto do cliente: é só nelas que o nome da rede vale. Com o id da Z-API (parte 7),
    -- para o ✅ ir em cima da mensagem que tem o nome, e não da última
    'mensagens', coalesce((
      select jsonb_agg(jsonb_build_object('id', x.id, 'em', x.recebida_em, 'texto', x.texto, 'zapi', x.zapi_message_id) order by x.recebida_em)
      from (select mr.id, mr.recebida_em, mr.texto, mr.zapi_message_id from mensagens_recebidas mr
            where mr.obra_id = m.obra_id and mr.grupo_id = m.grupo_id
              and mr.recebida_em >= w.pedido_em and mr.recebida_em <= m.recebida_em
              and mr.tipo = 'texto' and not coalesce(mr.da_equipe, false) and not coalesce(mr.via_api, false)
              and mr.remetente_nome <> 'Sistema/Polaris'
            order by mr.recebida_em desc limit 8) x), '[]'::jsonb),
    -- 15/12 (parte 8): a mensagem do cliente com a senha (a máscara já escondeu: "Senha: ***"), a mais nova
    -- desde a pergunta. A senha mesma nunca é gravada
    'senha', (select jsonb_build_object('id', mr.id, 'zapi', mr.zapi_message_id, 'em', mr.recebida_em)
              from mensagens_recebidas mr
              where mr.obra_id = m.obra_id and mr.grupo_id = m.grupo_id
                and mr.recebida_em >= w.pedido_em and mr.recebida_em <= m.recebida_em
                and not coalesce(mr.da_equipe, false) and not coalesce(mr.via_api, false)
                and mr.remetente_nome <> 'Sistema/Polaris'
                and coalesce(mr.transcricao, mr.texto, '') ~* '(senha|password|passw|\mpwd\M|\mpass\M)[^\n]{0,60}\*\*\*'
              order by mr.recebida_em desc limit 1),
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

-- 9. A lista das 8h e a aba Hoje: a instalação dos próximos dias sem a pós-venda ter conferido
do $do$
declare d text; n text;
  velho_frase constant text := E'             case when w.situacao = ''nao_serve'' then ''mandou «'' || w.nome || ''», que não serve: '' || coalesce(w.motivo, '''')\n'
    || E'                  when w.situacao = ''sem_internet'' then ''disse que não tem internet no local''\n'
    || E'                  when w.pedido_em is not null then ''não mandou o nome da rede''\n';
  novo_frase constant text := E'             case when w.situacao = ''nao_serve'' then ''mandou a rede «'' || w.nome || ''», que não serve: '' || coalesce(w.motivo, '''')\n'
    || E'                  when w.situacao = ''sem_internet'' then ''disse que não tem internet no local''\n'
    || E'                  when w.nome is not null and w.senha_recebida_em is not null then ''mandou a rede «'' || w.nome || ''» e a senha: falta a pós-venda conferir''\n'
    || E'                  when w.nome is not null then ''mandou a rede «'' || w.nome || ''», falta a senha''\n'
    || E'                  when w.senha_recebida_em is not null then ''mandou a senha, falta o nome da rede''\n'
    || E'                  when w.pedido_em is not null then ''não mandou a rede nem a senha''\n';
  velho_onde constant text := E'        and coalesce(w.situacao, '''') not in (''ok'', ''atencao'')\n      limit 20) t)';
  novo_onde constant text := E'        and w.confirmado_em is null   -- 15/12 (parte 8): até a pós-venda conferir rede e senha\n      limit 20) t)';
begin
  d := pg_get_functiondef('public.pendencias_posvenda'::regproc);
  if position('falta a pós-venda conferir' in d) > 0 then return; end if;
  if position(velho_frase in d) = 0 then raise exception 'pendencias_posvenda mudou: a frase do Wi-Fi não foi achada'; end if;
  if position(velho_onde in d) = 0 then raise exception 'pendencias_posvenda mudou: o corte do Wi-Fi não foi achado'; end if;
  n := replace(replace(d, velho_frase, novo_frase), velho_onde, novo_onde);
  execute n;
end $do$;

-- quem chama (armadilha 10): só o service_role, menos a marca do card (equipe, com is_autorizado)
do $do$
declare f text;
begin
  foreach f in array array['public.wifi_pergunta_aberta(uuid)', 'public.wifi_local(uuid)', 'public.wifi_texto_pergunta(uuid)',
    'public.wifi_vespera(uuid)', 'public.wifi_linha_equipe(uuid)', 'public.wifi_texto_equipe(uuid, text, text)',
    'public.obra_wifi_registrar(uuid, text, text, bigint, text, boolean)',
    'public.obra_wifi_evento(uuid, text, bigint, jsonb)', 'public.wifi_contexto(bigint)']
  loop
    execute format('revoke execute on function %s from public', f);
    execute format('revoke execute on function %s from anon', f);
    execute format('revoke execute on function %s from authenticated', f);
  end loop;
end $do$;
revoke execute on function public.obra_wifi_confirmar(uuid, boolean) from public;
revoke execute on function public.obra_wifi_confirmar(uuid, boolean) from anon;
grant  execute on function public.obra_wifi_confirmar(uuid, boolean) to authenticated, service_role;
