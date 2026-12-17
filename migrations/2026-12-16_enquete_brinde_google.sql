-- 16/12 (à noite): o brinde e a avaliação do Google por enquete no grupo do cliente.
--
-- Pedido do Vitor às 20h15 de 16/12: "a parte do brinde poderíamos fazer por enquete fone ou copo. E sempre perguntar
-- pro cliente se ele já avaliou no Google para liberar o brinde ... Todas as ações estão aprovadas". Às perguntas, ele
-- escolheu:
--   * uma enquete com 3 opções logo depois do pedido de avaliação (que continua com o link): "⭐ Já avaliei · quero o
--     fone Bluetooth", "⭐ Já avaliei · quero o copo térmico" e "Ainda não avaliei";
--   * o "já avaliei" libera o brinde: a avaliação fica como dita pelo cliente (nps.avaliou_origem = 'enquete'), e a
--     pós-venda, avisada no grupo, confere no Google antes de entregar (o Google não avisa o sistema de quem avaliou);
--   * depois do voto, a Isabela confirma no grupo do cliente com um texto fixo ("🎁 Anotado, Celia: fone Bluetooth! A
--     equipe combina a entrega com você por aqui."), exceção à regra 3.5 como o aviso de horário;
--   * só daqui para a frente: o convite automático (nps-google-fila) e o botão "⭐ Cobrar no grupo" da ficha.
-- E o que eu decidi sem perguntar (dito a ele): vale o último voto até o brinde ser entregue; quem responde "ainda não
-- avaliei" não ganha lembrete automático (fica na lista da semana, como hoje); o voto não conta como cliente esperando
-- resposta (atendimento_candidatos); o voto de alguém da equipe fica gravado e não muda nada.
--
-- Como funciona:
--   * a nps-google-fila (v5) manda o pedido e, logo depois, a enquete da situação do cliente (enquete_brinde_spec), e
--     guarda o id que a Z-API devolveu (enquete_registrar). É esse id que volta em cada voto (pollVote.pollMessageId),
--     visto no teste de 16/12 no grupo do pós-venda;
--   * o webhook (v22) grava o voto como mensagem legível ("🗳️ Votou na enquete: ..."), tipo e metodo 'enquete', sem IA
--     e fora da escada, e chama enquete_votar, que muda o nps; 20 s depois (enquete_confirma_seg), se não veio voto mais
--     novo, pede o texto a enquete_voto_confirmar, manda a confirmação ao cliente (em cima da enquete) e o aviso à
--     pós-venda (tipo 'brinde', no grupo do pós-venda), e marca com enquete_voto_confirmado;
--   * tirar o voto (a Z-API manda options vazio, visto em 16/12) fica gravado e não muda nada;
--   * a enquete só sai com config.enquete_brinde_ativa = 1. Desligada, o convite volta ao texto de antes ("avise aqui
--     no grupo"), e os votos das enquetes que já saíram continuam valendo.
-- O botão da ficha (nps_google_cobrar) põe o pedido na fila (google_agendado_para), e a fila (de 2 em 2 minutos) manda o
-- mesmo pedido e a mesma enquete do convite automático. A nps_cobranca_google continua devolvendo o texto de antes em
-- "texto" (a aba aberta antes da publicação manda esse, sem enquete), e o pedido novo vai em "convite".
--
-- Aplicada às 20h28 de 16/12, com a enquete desligada (enquete_brinde_ativa = 0) até o webhook e a fila novos irem ao
-- ar. Às 20h35, a enquete_voto_confirmar foi aplicada de novo (migração enquete_brinde_google_aviso_neutro), só com
-- duas frases do aviso à equipe sem "dele": o aviso não sabe se é cliente homem ou mulher. O arquivo é o estado final.
-- O webhook v22 foi ao ar às 20h48, a nps-google-fila v5 às 20h55 e a nps-lembretes v4 às 20h57; a enquete foi ligada
-- às 21h08 (update config set valor = '1' where chave = 'enquete_brinde_ativa').

-- ===== As tabelas (só o service_role: RLS ligado e nenhuma regra) =====
create table if not exists public.enquete (
  id bigserial primary key,
  obra_id uuid not null references public.obras(id),
  grupo_id text not null,
  tipo text not null check (tipo in ('brinde_google', 'google', 'brinde')),
  pergunta text not null,
  opcoes jsonb not null,                 -- [{"nome": "o texto da opção", "valor": "google_fone"}, ...]
  origem text not null default 'convite', -- convite (automático), cobranca (botão da ficha), lembrete_brinde
  zapi_message_id text unique,           -- o id que a Z-API devolveu no send-poll: é o pollMessageId de cada voto
  criada_em timestamptz not null default now(),
  copia_em timestamptz                   -- quando a cópia voltou do grupo (a prova de que chegou)
);
create index if not exists enquete_obra_idx on public.enquete (obra_id, criada_em desc);

create table if not exists public.enquete_voto (
  id bigserial primary key,
  enquete_id bigint not null references public.enquete(id),
  obra_id uuid not null references public.obras(id),
  zapi_message_id text unique,           -- o id do voto: a Z-API pode entregar de novo
  fone text,                             -- quem votou (participantPhone)
  opcoes text[] not null default '{}',   -- o que veio marcado (vazio: tirou o voto)
  valor text,                            -- o que a opção quer dizer: google_fone, google_copo, google_sim, google_nao, fone, copo
  da_equipe boolean not null default false,
  mensagem_id bigint,                    -- a linha em mensagens_recebidas
  efeito jsonb,                          -- o que mudou no nps (antes e depois) ou por que nada mudou
  recebido_em timestamptz not null default now(),
  confirmado_em timestamptz,             -- a confirmação saiu no grupo do cliente
  confirmacao_msg_id text,
  avisado_em timestamptz                 -- o aviso saiu para a pós-venda
);
create index if not exists enquete_voto_enquete_idx on public.enquete_voto (enquete_id, fone, id desc);

alter table public.enquete enable row level security;
alter table public.enquete_voto enable row level security;
revoke all on public.enquete, public.enquete_voto from anon, authenticated;
revoke all on sequence public.enquete_id_seq, public.enquete_voto_id_seq from anon, authenticated;

-- quem pôs o pedido do Google na fila: o automático (nulo) ou quem clicou no botão da ficha
alter table public.nps add column if not exists google_agendado_por text;

insert into public.config (chave, valor) values ('enquete_brinde_ativa', '0'), ('enquete_confirma_seg', '20')
  on conflict (chave) do nothing;
update public.config set valor = valor || ',brinde:grupo'
 where chave = 'avisos_destino' and valor not like '%brinde:%';

-- ===== A enquete certa para a situação do cliente (nula se não há o que perguntar) =====
create or replace function public.enquete_brinde_spec(p_obra uuid)
returns jsonb
language sql
stable security definer
set search_path to 'public'
as $$
  select case
    when n.id is null or coalesce(n.nota, 0) < 9 then null
    when n.avaliou_google_em is null and n.brinde is null then jsonb_build_object(
      'tipo', 'brinde_google',
      'pergunta', 'Já avaliou no Google? Escolha seu brinde 🎁',
      'opcoes', jsonb_build_array(
        jsonb_build_object('nome', '⭐ Já avaliei · quero o fone Bluetooth', 'valor', 'google_fone'),
        jsonb_build_object('nome', '⭐ Já avaliei · quero o copo térmico', 'valor', 'google_copo'),
        jsonb_build_object('nome', 'Ainda não avaliei', 'valor', 'google_nao')))
    when n.avaliou_google_em is null then jsonb_build_object(
      'tipo', 'google',
      'pergunta', 'Já avaliou a Polaris no Google? ⭐',
      'opcoes', jsonb_build_array(
        jsonb_build_object('nome', '⭐ Sim, já avaliei', 'valor', 'google_sim'),
        jsonb_build_object('nome', 'Ainda não', 'valor', 'google_nao')))
    when n.brinde is null then jsonb_build_object(
      'tipo', 'brinde',
      'pergunta', 'Qual brinde você prefere? 🎁',
      'opcoes', jsonb_build_array(
        jsonb_build_object('nome', '🎧 Fone Bluetooth', 'valor', 'fone'),
        jsonb_build_object('nome', '🥤 Copo térmico', 'valor', 'copo')))
    else null end
  from public.obras o
  left join public.nps n on n.obra_id = o.id
  where o.id = p_obra and o.cancelada_em is null
$$;

-- ===== O pedido do Google: o texto e a enquete (o mesmo para a fila e para o botão da ficha) =====
create or replace function public.nps_convite_google_texto(p_obra uuid)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $$
declare
  v record; v_link text; v_nome text; v_nome_brinde text; v_linha text; v_enq jsonb;
begin
  select o.cliente, o.whatsapp_grupo_id, n.brinde, n.entregue_em
    into v
  from public.obras o left join public.nps n on n.obra_id = o.id
  where o.id = p_obra;
  if not found then return null; end if;
  select valor into v_link from public.config where chave = 'google_review_url';
  v_nome := nullif(btrim(public.obra_chamar(p_obra)), '');
  v_nome_brinde := case v.brinde when 'copo' then 'copo térmico' when 'fone' then 'fone Bluetooth' end;
  if coalesce((select valor from public.config where chave = 'enquete_brinde_ativa'), '0') = '1' then
    v_enq := public.enquete_brinde_spec(p_obra);
  end if;
  v_linha := case
    when v_enq is not null and v.entregue_em is not null then 'Depois de avaliar, é só votar na enquete aqui embaixo. 🙏'
    when v_enq is not null and v_nome_brinde is not null then
      'Depois de avaliar, é só votar na enquete aqui embaixo que a gente separa seu ' || v_nome_brinde || '. 🎁'
    when v_enq is not null then 'Depois de avaliar, escolha seu brinde na enquete aqui embaixo. 🎁'
    when v.entregue_em is not null then 'Depois de avaliar, avise aqui no grupo. 🙏'
    when v_nome_brinde is not null then 'Depois de avaliar, avise aqui no grupo que a gente separa seu ' || v_nome_brinde || '. 🎁'
    else 'Depois de avaliar, avise aqui no grupo e diga qual brinde prefere, fone Bluetooth ou copo '
         || 'térmico, que a gente separa para você. 🎁'
  end;
  return jsonb_build_object(
    'texto', '⭐ ' || case when v_nome is null then 'Pode' else v_nome || ', pode' end
      || ' avaliar a Polaris no Google? Leva 30 segundos:' || E'\n' || coalesce(v_link, '') || E'\n\n'
      || v_linha || E'\n\n' || '*Equipe Polaris Energia Solar* ☀️',
    'enquete', v_enq,
    'grupo_id', v.whatsapp_grupo_id,
    'cliente', v.cliente);
end;
$$;

-- ===== A ficha: o texto de antes em "texto" (aba velha) e o pedido novo, com a enquete, em "convite" =====
create or replace function public.nps_cobranca_google(p_obra uuid)
returns json
language plpgsql
stable security definer
set search_path to 'public'
as $$
declare
  v record; v_link text; v_nome text; v_txt text; v_nome_brinde text; v_brinde text;
begin
  if not public.pode_ver_posvenda(p_obra) then
    return json_build_object('erro','Sem permissão para este cliente.');
  end if;

  select o.cliente, o.whatsapp_grupo_id,
         n.nota, n.brinde, n.entregue_em, n.avaliou_google_em,
         coalesce(n.lembretes_google,0) as lembretes
    into v
  from obras o left join nps n on n.obra_id = o.id
  where o.id = p_obra;

  if not found then return json_build_object('erro','Obra não encontrada.'); end if;
  if v.nota is null then
    return json_build_object('erro','Este cliente ainda não respondeu a pesquisa.'); end if;
  if v.nota < 9 then
    return json_build_object('erro','A nota foi ' || v.nota || '. Convite para o Google só sai para 9 ou 10.'); end if;
  if v.avaliou_google_em is not null then
    return json_build_object('erro','Este cliente já avaliou no Google.'); end if;
  if coalesce(v.whatsapp_grupo_id,'') = '' then
    return json_build_object('erro','Esta obra não tem grupo no WhatsApp.'); end if;

  select valor into v_link from config where chave = 'google_review_url';
  if coalesce(v_link,'') = '' then
    return json_build_object('erro','Falta a chave google_review_url na config.'); end if;

  v_nome := nullif(btrim(public.obra_chamar(p_obra)), '');
  v_nome_brinde := case v.brinde when 'copo' then 'copo térmico'
                                 when 'fone' then 'fone Bluetooth' else null end;

  v_brinde := case
    when v.entregue_em is not null then 'Depois de avaliar, avise aqui no grupo. 🙏'
    when v_nome_brinde is not null then 'Depois de avaliar, avise aqui no grupo que a gente separa seu '
                                        || v_nome_brinde || '. 🎁'
    else 'Depois de avaliar, avise aqui no grupo e diga qual brinde prefere, fone Bluetooth ou copo '
         || 'térmico, que a gente separa para você. 🎁'
  end;

  v_txt := '⭐ ' || case when v_nome is null then 'Pode' else v_nome || ', pode' end
        || ' avaliar a Polaris no Google? Leva 30 segundos:' || E'\n' || v_link || E'\n\n'
        || v_brinde || E'\n\n'
        || '*Equipe Polaris Energia Solar* ☀️';

  return json_build_object(
    'ok', true,
    'cliente', v.cliente,
    'grupo_id', v.whatsapp_grupo_id,
    'nota', v.nota,
    'cobrancas', v.lembretes,
    'texto', v_txt,
    'convite', public.nps_convite_google_texto(p_obra)
  );
end; $$;

-- ===== O botão "⭐ Cobrar no grupo": põe o pedido na fila, que manda o texto e a enquete =====
create or replace function public.nps_google_cobrar(p_obra uuid)
returns json
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v json; n record;
begin
  v := public.nps_cobranca_google(p_obra);
  if (v->>'erro') is not null then return v; end if;
  select id, google_agendado_para, lembrete_google_em into n from nps where obra_id = p_obra for update;
  if n.id is null then return json_build_object('erro', 'Este cliente ainda não respondeu a pesquisa.'); end if;
  if n.google_agendado_para is not null then
    return json_build_object('erro', 'Este pedido já está na fila: sai no grupo em até 2 minutos.');
  end if;
  if n.lembrete_google_em > now() - interval '10 minutes' then
    return json_build_object('erro', 'O pedido saiu no grupo há pouco, às '
      || to_char(n.lembrete_google_em at time zone 'America/Sao_Paulo', 'HH24:MI') || '.');
  end if;
  update nps set google_agendado_para = now(),
                 google_agendado_por = coalesce(nullif(auth.jwt()->>'email', ''), 'equipe'),
                 lembretes_google = coalesce(lembretes_google, 0) + 1
   where id = n.id;
  return json_build_object('ok', true, 'cliente', v->>'cliente',
    'com_enquete', json_typeof(v->'convite'->'enquete') = 'object');
end;
$$;

-- ===== A enquete que saiu (a fila guarda o id que a Z-API devolveu) =====
create or replace function public.enquete_registrar(p jsonb)
returns bigint
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_id bigint;
begin
  insert into enquete (obra_id, grupo_id, tipo, pergunta, opcoes, origem, zapi_message_id)
  values ((p->>'obra_id')::uuid, p->>'grupo_id', p->>'tipo', p->>'pergunta', p->'opcoes',
          coalesce(nullif(p->>'origem', ''), 'convite'), nullif(p->>'zapi_message_id', ''))
  on conflict (zapi_message_id) do nothing
  returning id into v_id;
  return v_id;
end;
$$;

-- ===== A cópia da enquete voltou do grupo do cliente =====
create or replace function public.enquete_copia(p_msg text)
returns boolean
language sql
security definer
set search_path to 'public'
as $$
  with u as (
    update enquete set copia_em = now() where zapi_message_id = p_msg and copia_em is null returning 1
  ) select exists (select 1 from u)
$$;

-- o voto em palavras, para o aviso à equipe
create or replace function public.enquete_valor_texto(p_valor text)
returns text
language sql
immutable
set search_path to 'public'
as $$
  select case p_valor
    when 'google_fone' then 'já avaliei · fone'
    when 'google_copo' then 'já avaliei · copo'
    when 'google_sim' then 'já avaliei'
    when 'google_nao' then 'ainda não avaliei'
    when 'fone' then 'fone'
    when 'copo' then 'copo'
    else coalesce(p_valor, 'nada') end
$$;

-- ===== O voto: grava e muda o nps =====
-- p: {poll_message_id, voto_message_id, fone, opcoes: [nomes marcados], mensagem_id, da_equipe}
create or replace function public.enquete_votar(p jsonb)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  e record; n record; v_valor text; v_opcoes text[]; v_id bigint; v_brinde text; v_code text;
  v_antes jsonb; v_depois jsonb; v_efeito jsonb := '{}'::jsonb; v_msg bigint; v_voto text;
begin
  select * into e from enquete where zapi_message_id = nullif(p->>'poll_message_id', '');
  if e.id is null then return jsonb_build_object('conhecida', false); end if;
  v_voto := nullif(p->>'voto_message_id', '');
  if v_voto is not null and exists (select 1 from enquete_voto where zapi_message_id = v_voto) then
    return jsonb_build_object('conhecida', true, 'repetido', true);
  end if;
  v_opcoes := coalesce(array(select jsonb_array_elements_text(
                case when jsonb_typeof(p->'opcoes') = 'array' then p->'opcoes' else '[]'::jsonb end)), '{}');
  v_msg := nullif(p->>'mensagem_id', '')::bigint;
  select o->>'valor' into v_valor
    from jsonb_array_elements(e.opcoes) o
   where exists (select 1 from unnest(v_opcoes) x
                  where btrim(x) = btrim(o->>'nome')
                     or public.isabela_sem_acento(btrim(x)) = public.isabela_sem_acento(btrim(o->>'nome')))
   limit 1;

  if coalesce((p->>'da_equipe')::boolean, false) then
    insert into enquete_voto (enquete_id, obra_id, zapi_message_id, fone, opcoes, valor, da_equipe, mensagem_id, efeito)
    values (e.id, e.obra_id, v_voto, nullif(p->>'fone', ''), v_opcoes, v_valor, true, v_msg,
            jsonb_build_object('nada', 'voto de alguém da equipe'))
    returning id into v_id;
    return jsonb_build_object('conhecida', true, 'voto_id', v_id, 'da_equipe', true, 'valor', v_valor);
  end if;

  if cardinality(v_opcoes) = 0 or v_valor is null then
    insert into enquete_voto (enquete_id, obra_id, zapi_message_id, fone, opcoes, valor, mensagem_id, efeito)
    values (e.id, e.obra_id, v_voto, nullif(p->>'fone', ''), v_opcoes, null, v_msg,
            jsonb_build_object('nada', case when cardinality(v_opcoes) = 0 then 'tirou o voto' else 'opção que a enquete não tem' end))
    returning id into v_id;
    return jsonb_build_object('conhecida', true, 'voto_id', v_id, 'valor', null, 'removido', cardinality(v_opcoes) = 0);
  end if;

  select * into n from nps where obra_id = e.obra_id for update;
  if n.id is null then
    insert into enquete_voto (enquete_id, obra_id, zapi_message_id, fone, opcoes, valor, mensagem_id, efeito)
    values (e.id, e.obra_id, v_voto, nullif(p->>'fone', ''), v_opcoes, v_valor, v_msg,
            jsonb_build_object('nada', 'a obra não tem pesquisa'))
    returning id into v_id;
    return jsonb_build_object('conhecida', true, 'voto_id', v_id, 'valor', v_valor, 'sem_pesquisa', true);
  end if;
  v_antes := jsonb_build_object('avaliou_google_em', n.avaliou_google_em, 'avaliou_origem', n.avaliou_origem,
               'brinde', n.brinde, 'voucher', n.voucher, 'brinde_em', n.brinde_em, 'entregue_em', n.entregue_em);

  v_brinde := case when v_valor in ('google_fone', 'fone') then 'fone' when v_valor in ('google_copo', 'copo') then 'copo' end;
  if v_brinde is not null then
    if n.entregue_em is null then
      if n.brinde is distinct from v_brinde then
        v_code := coalesce(n.voucher, 'PLR-' || upper(substr(md5(random()::text || e.obra_id::text), 1, 5)));
        update nps set brinde = v_brinde, brinde_em = now(), voucher = v_code where id = n.id;
      end if;
    elsif n.brinde is distinct from v_brinde then
      v_efeito := v_efeito || jsonb_build_object('brinde_ja_entregue', n.brinde);
    end if;
  end if;

  if v_valor in ('google_fone', 'google_copo', 'google_sim') and n.avaliou_google_em is null then
    update nps set avaliou_google_em = now(), avaliou_origem = 'enquete', google_agendado_para = null where id = n.id;
  elsif v_valor = 'google_nao' and n.avaliou_google_em is not null and n.avaliou_origem = 'enquete'
        and n.entregue_em is null then
    update nps set avaliou_google_em = null, avaliou_origem = null where id = n.id;
    v_efeito := v_efeito || jsonb_build_object('desfez_avaliacao', true);
  end if;

  select jsonb_build_object('avaliou_google_em', x.avaliou_google_em, 'avaliou_origem', x.avaliou_origem,
           'brinde', x.brinde, 'voucher', x.voucher, 'brinde_em', x.brinde_em, 'entregue_em', x.entregue_em)
    into v_depois from nps x where x.id = n.id;
  insert into enquete_voto (enquete_id, obra_id, zapi_message_id, fone, opcoes, valor, mensagem_id, efeito)
  values (e.id, e.obra_id, v_voto, nullif(p->>'fone', ''), v_opcoes, v_valor, v_msg,
          v_efeito || jsonb_build_object('antes', v_antes, 'depois', v_depois))
  returning id into v_id;
  return jsonb_build_object('conhecida', true, 'voto_id', v_id, 'valor', v_valor,
    'mudou', v_antes is distinct from v_depois, 'confirmar', true);
end;
$$;

-- ===== Depois da espera: o texto da confirmação ao cliente e o do aviso à pós-venda =====
create or replace function public.enquete_voto_confirmar(p_voto bigint)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $$
declare
  v record; e record; n record; o record; ult record;
  v_nome text; v_curto text; v_brinde_nome text; v_quem text; v_antes text := '';
  v_cli text; v_eq text;
  v_assina constant text := E'\n\n*Equipe Polaris Energia Solar* ☀️';
begin
  select * into v from enquete_voto where id = p_voto;
  if v.id is null then return jsonb_build_object('mandar', false, 'motivo', 'voto não encontrado'); end if;
  if v.da_equipe or v.valor is null then return jsonb_build_object('mandar', false, 'motivo', 'nada a confirmar'); end if;
  if v.confirmado_em is not null then return jsonb_build_object('mandar', false, 'motivo', 'já confirmado'); end if;
  if exists (select 1 from enquete_voto x where x.enquete_id = v.enquete_id and x.fone is not distinct from v.fone
               and x.id > v.id) then
    return jsonb_build_object('mandar', false, 'motivo', 'veio um voto mais novo');
  end if;
  select * into ult from enquete_voto x
   where x.enquete_id = v.enquete_id and x.fone is not distinct from v.fone and x.confirmado_em is not null
   order by x.id desc limit 1;
  if ult.id is not null and ult.valor is not distinct from v.valor then
    return jsonb_build_object('mandar', false, 'motivo', 'a mesma escolha já foi confirmada');
  end if;
  if ult.id is not null then v_antes := ' (antes: ' || public.enquete_valor_texto(ult.valor) || ')'; end if;

  select * into e from enquete where id = v.enquete_id;
  select * into n from nps where obra_id = e.obra_id;
  select cliente, contrato into o from obras where id = e.obra_id;
  v_nome := nullif(btrim(public.obra_chamar(e.obra_id)), '');
  v_brinde_nome := case n.brinde when 'fone' then 'fone Bluetooth' when 'copo' then 'copo térmico' end;
  v_curto := initcap(lower(array_to_string((regexp_split_to_array(btrim(coalesce(o.cliente, '')), '\s+'))[1:2], ' ')));
  v_quem := '*' || v_curto || coalesce(' #' || nullif(btrim(o.contrato), ''), '') || '*';

  v_cli := case
    when v.valor in ('google_fone', 'google_copo', 'fone', 'copo') and n.entregue_em is not null then
      '🎁 Anotado' || coalesce(', ' || v_nome, '') || '! Seu brinde já foi entregue: qualquer coisa, a equipe fala com você por aqui.'
    when v.valor in ('google_fone', 'fone') then
      '🎁 Anotado' || coalesce(', ' || v_nome, '') || ': fone Bluetooth! A equipe combina a entrega com você por aqui.'
    when v.valor in ('google_copo', 'copo') then
      '🎁 Anotado' || coalesce(', ' || v_nome, '') || ': copo térmico! A equipe combina a entrega com você por aqui.'
    when v.valor = 'google_sim' and v_brinde_nome is not null and n.entregue_em is null then
      '⭐ Obrigado pela avaliação' || coalesce(', ' || v_nome, '') || '! Seu ' || v_brinde_nome
        || ' está liberado: a equipe combina a entrega com você por aqui.'
    when v.valor = 'google_sim' then
      '⭐ Obrigado pela avaliação' || coalesce(', ' || v_nome, '') || '! 🙏'
    when v.valor = 'google_nao' then
      'Sem pressa' || coalesce(', ' || v_nome, '') || '! Depois de avaliar, é só mudar o voto aqui na enquete. 🙏'
  end;

  v_eq := case
    when v.valor in ('google_fone', 'google_copo') then
      '🎁 ' || v_quem || ' votou na enquete: já avaliou no Google e quer o *'
        || case v.valor when 'google_fone' then 'fone Bluetooth' else 'copo térmico' end || '*' || v_antes || '.'
        || E'\n' || case when n.entregue_em is not null then 'O brinde já consta como entregue.'
                         else 'Confira a avaliação no Google e combine a entrega.' end
    when v.valor in ('fone', 'copo') then
      '🎁 ' || v_quem || ' escolheu o *' || case v.valor when 'fone' then 'fone Bluetooth' else 'copo térmico' end
        || '* na enquete' || v_antes || '.'
        || E'\n' || case when n.entregue_em is not null then 'O brinde já consta como entregue.'
                         else 'Combine a entrega.' end
    when v.valor = 'google_sim' then
      '⭐ ' || v_quem || ' votou na enquete que já avaliou no Google' || v_antes || '.'
        || E'\n' || case when v_brinde_nome is not null and n.entregue_em is null
                           then 'O brinde é o *' || v_brinde_nome || '*: confira a avaliação no Google e combine a entrega.'
                         else 'Confira a avaliação no Google.' end
    when v.valor = 'google_nao' and ult.valor in ('google_fone', 'google_copo', 'google_sim') then
      'ℹ️ ' || v_quem || ' mudou o voto da enquete para *ainda não avaliei*' || v_antes || '.'
        || case when v.efeito ? 'desfez_avaliacao' then ' A avaliação dita na enquete saiu do sistema.' else '' end
    else null
  end;

  return jsonb_build_object('mandar', true, 'grupo_id', e.grupo_id, 'citar', e.zapi_message_id,
    'texto_cliente', v_cli || v_assina, 'texto_equipe', v_eq, 'valor', v.valor);
end;
$$;

create or replace function public.enquete_voto_confirmado(p_voto bigint, p_msg text, p_avisou boolean)
returns boolean
language sql
security definer
set search_path to 'public'
as $$
  with u as (
    update enquete_voto set confirmado_em = now(), confirmacao_msg_id = nullif(p_msg, ''),
           avisado_em = case when p_avisou then now() else avisado_em end
     where id = p_voto returning 1
  ) select exists (select 1 from u)
$$;

-- ===== O voto não é cliente esperando resposta: quem responde é a confirmação automática =====
create or replace function public.atendimento_candidatos(p_agora timestamp with time zone DEFAULT now(), p_desde_min timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS json
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with m as (
    select mr.id, mr.obra_id, mr.grupo_id as chat, mr.recebida_em, coalesce(mr.da_equipe, false) as eq, mr.contexto,
           mr.tipo, mr.metodo, coalesce(mr.transcricao, mr.texto) as conteudo, mr.remetente_nome
    from mensagens_recebidas mr
    where mr.recebida_em <= p_agora and mr.recebida_em > p_agora - interval '7 days'
  ), ult_eq as (
    -- a última resposta de GENTE da equipe em cada conversa: o grupo ou o privado da
    -- Isabela (02/12). Responder numa não fecha a espera da outra.
    select obra_id, chat, max(recebida_em) as em,
           (array_agg(remetente_nome order by recebida_em desc))[1] as quem
    from m where eq and coalesce(contexto, '') <> 'automatica'
    group by obra_id, chat
  ), ult_eq_obra as (
    select obra_id, max(em) as em, (array_agg(quem order by em desc))[1] as quem
    from ult_eq group by obra_id
  ), pend as (
    select m.obra_id, min(m.recebida_em) as desde, max(m.recebida_em) as ultima, count(*) as n,
           (array_agg(left(m.conteudo, 160) order by m.recebida_em desc))[1] as trecho,
           (array_agg(m.chat order by m.recebida_em desc))[1] as chat
    from m left join ult_eq u on u.obra_id = m.obra_id and u.chat = m.chat
    where not m.eq
      and m.recebida_em > coalesce(u.em, '-infinity'::timestamptz)
      -- o corte vale por mensagem (16/10): recado antigo sem resposta não esconde o novo
      and (p_desde_min is null or m.recebida_em >= p_desde_min)
      -- 'enquete' (16/12): o voto numa enquete nossa; quem responde é a confirmação automática
      and m.tipo not in ('reacao', 'figurinha', 'outro', 'enquete')
      and coalesce(m.contexto, '') not in ('nps', 'autorizacao', 'sair', 'aceite_relatorio', 'automatica')
      -- 'wifi' (15/12): a resposta com o nome da rede, já tratada pela wifi-resposta
      and coalesce(m.metodo, '') not in ('aceite', 'optin', 'nps', 'wifi', 'enquete')
      and (m.tipo in ('imagem', 'documento', 'video', 'audio') or not public.msg_trivial(m.conteudo))
    group by m.obra_id
  )
  select coalesce(json_agg(json_build_object(
      'obra_id', o.id, 'cliente', o.cliente, 'contrato', o.contrato,
      -- onde o cliente escreveu por último: o grupo, ou o privado da Isabela (o telefone)
      'grupo', p.chat, 'privado', p.chat not like '%-group',
      'vendedor_id', o.vendedor_id, 'trilha', coalesce(o.trilha, 'padrao'), 'etapa', o.etapa_numero,
      'desde', p.desde, 'ultima', p.ultima, 'msgs', p.n, 'trecho', p.trecho,
      'ult_equipe_em', u.em, 'ult_equipe_quem', u.quem,
      'min_uteis', public.minutos_uteis(p.desde, p_agora),
      'min_corridos', floor(extract(epoch from (p_agora - p.desde)) / 60)::int
    ) order by p.desde), '[]'::json)
  from pend p
  join obras o on o.id = p.obra_id
  left join ult_eq_obra u on u.obra_id = p.obra_id
  where o.optout_em is null;
$function$;

-- ===== Quem chama o quê =====
revoke execute on function public.enquete_brinde_spec(uuid) from public;
revoke execute on function public.enquete_brinde_spec(uuid) from anon;
revoke execute on function public.enquete_brinde_spec(uuid) from authenticated;
revoke execute on function public.nps_convite_google_texto(uuid) from public;
revoke execute on function public.nps_convite_google_texto(uuid) from anon;
revoke execute on function public.nps_convite_google_texto(uuid) from authenticated;
revoke execute on function public.enquete_registrar(jsonb) from public;
revoke execute on function public.enquete_registrar(jsonb) from anon;
revoke execute on function public.enquete_registrar(jsonb) from authenticated;
revoke execute on function public.enquete_copia(text) from public;
revoke execute on function public.enquete_copia(text) from anon;
revoke execute on function public.enquete_copia(text) from authenticated;
revoke execute on function public.enquete_valor_texto(text) from public;
revoke execute on function public.enquete_valor_texto(text) from anon;
revoke execute on function public.enquete_valor_texto(text) from authenticated;
revoke execute on function public.enquete_votar(jsonb) from public;
revoke execute on function public.enquete_votar(jsonb) from anon;
revoke execute on function public.enquete_votar(jsonb) from authenticated;
revoke execute on function public.enquete_voto_confirmar(bigint) from public;
revoke execute on function public.enquete_voto_confirmar(bigint) from anon;
revoke execute on function public.enquete_voto_confirmar(bigint) from authenticated;
revoke execute on function public.enquete_voto_confirmado(bigint, text, boolean) from public;
revoke execute on function public.enquete_voto_confirmado(bigint, text, boolean) from anon;
revoke execute on function public.enquete_voto_confirmado(bigint, text, boolean) from authenticated;
grant execute on function public.enquete_brinde_spec(uuid) to service_role;
grant execute on function public.nps_convite_google_texto(uuid) to service_role;
grant execute on function public.enquete_registrar(jsonb) to service_role;
grant execute on function public.enquete_copia(text) to service_role;
grant execute on function public.enquete_valor_texto(text) to service_role;
grant execute on function public.enquete_votar(jsonb) to service_role;
grant execute on function public.enquete_voto_confirmar(bigint) to service_role;
grant execute on function public.enquete_voto_confirmado(bigint, text, boolean) to service_role;
revoke execute on function public.nps_google_cobrar(uuid) from public;
revoke execute on function public.nps_google_cobrar(uuid) from anon;
grant execute on function public.nps_google_cobrar(uuid) to authenticated;
grant execute on function public.nps_google_cobrar(uuid) to service_role;
