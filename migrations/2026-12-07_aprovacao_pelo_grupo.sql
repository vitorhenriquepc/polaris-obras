-- 07/12: aprovar as mensagens da régua pelo grupo do pós-venda.
--
-- Vitor: "A gente conseguiria aprovar tudo dentro do grupo do pós-venda?" e, para o teste,
-- "vamos fazer um teste com as mensagens que tem aberto hoje; somente eu e o pós-venda aprova".
--
-- Por quê: nos 90 dias até 07/12, 213 mensagens pediram aprovação. Das 159 decisões, 148
-- foram do Vitor e 10 da Lívia: a aprovação mora na aba Hoje do posvenda.html, que ela quase
-- não abre. 28 venceram sem ninguém decidir, e em 07/12 havia 15 esperando (10 marcos de
-- retorno desde 06/12 e 5 avisos de Wi-Fi). O aviso das 11h já leva a lista ao grupo, mas
-- termina em "abra o Pós-venda → Régua".
--
-- Como funciona:
-- * a edge function aprovacao-grupo posta no grupo do pós-venda (config.posvenda_grupo_id)
--   um cabeçalho numerado, com menção a quem está no pós-venda, e depois uma mensagem por
--   item, com o texto exato que o cliente vai ler. Cada mensagem postada fica em
--   aprovacao_grupo, com o id que a Z-API devolveu;
-- * quem decide responde em cima da mensagem do cliente: "ok" (aprova), "não" (e o motivo,
--   se quiser), "texto:" e o texto novo (a versão nova é postada e pede outro ok) ou
--   "desfaz". No cabeçalho: "ok todos", "ok 1 3 5", "ok 1 a 10", "não 2". Sem dizer qual
--   mensagem, vale o número da última lista ("ok 3");
-- * o webhook-whatsapp-v2 manda cada mensagem do grupo para aprovacao_grupo_responder(),
--   que decide pela mesma regra do regua_decidir e devolve o texto da confirmação. Só
--   decide quem está em config.aprovacao_grupo_pode (por papel, "resp_posvenda", ou pelo
--   id da equipe): no teste, o Vitor e quem está no pós-venda;
-- * aprovar exige que o texto de agora seja o mesmo que foi mostrado no grupo; se mudou
--   (ajuste na tela), a versão nova é postada. Aprovado, o texto mostrado fica gravado
--   (texto_custom): sai o que foi lido;
-- * a reação (👍) não aprova: a equipe reage com 👍 para dizer "vi" (49 vezes em 60 dias
--   nos grupos de clientes). A reação a uma mensagem nossa só fica registrada;
-- * cada resposta fica em aprovacao_grupo_resposta, com o que a Z-API mandou (regra 3.6).
--   Conversa normal do grupo não é gravada.
--
-- Liga e desliga: config.aprovacao_grupo_ativa. Em 0, o webhook trata o grupo como antes
-- ("grupo interno") e a edge function não posta nada. A aba Hoje continua funcionando.

insert into public.config (chave, valor) values
  ('aprovacao_grupo_ativa', '0'),
  -- quem aprova pelo grupo: "resp_posvenda", "resp_alertas" ou o id de alguém da equipe,
  -- separados por vírgula. 07/12: quem está no pós-venda e o Vitor.
  ('aprovacao_grupo_pode', 'resp_posvenda,744f325f-c450-43cf-8f1e-afb59e754077'),
  ('aprovacao_grupo_pausa_seg', '6')
on conflict (chave) do nothing;

create table if not exists public.aprovacao_grupo (
  id bigint generated always as identity primary key,
  zapi_message_id text not null unique,
  tipo text not null check (tipo in ('lista', 'pedido', 'confirmacao')),
  lote bigint references public.aprovacao_grupo(id),
  ordem int,
  regua_ids bigint[] not null default '{}',
  texto_cliente text,
  postado_em timestamptz not null default now(),
  substituido_em timestamptz
);
comment on table public.aprovacao_grupo is
  'O que a Isabela postou no grupo do pós-venda para aprovação (07/12): a lista numerada, um pedido por mensagem da régua (com o texto mostrado) e as confirmações.';
create index if not exists aprovacao_grupo_regua on public.aprovacao_grupo using gin (regua_ids);
create index if not exists aprovacao_grupo_lote on public.aprovacao_grupo (lote);

create table if not exists public.aprovacao_grupo_resposta (
  id bigint generated always as identity primary key,
  zapi_message_id text unique,
  referencia text,
  equipe_id uuid references public.equipe(id),
  quem text,
  fone text,
  texto text,
  acao text not null,
  regua_ids bigint[] not null default '{}',
  resultado jsonb,
  payload jsonb,
  recebida_em timestamptz not null default now()
);
comment on table public.aprovacao_grupo_resposta is
  'Cada resposta dada no grupo do pós-venda a uma mensagem de aprovação (07/12), com o que a Z-API mandou. Não se apaga (regra 3.6).';

alter table public.aprovacao_grupo enable row level security;
alter table public.aprovacao_grupo_resposta enable row level security;
do $p$
begin
  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'aprovacao_grupo' and policyname = 'aprovacao_grupo_ler') then
    create policy aprovacao_grupo_ler on public.aprovacao_grupo for select to authenticated using (public.is_autorizado());
  end if;
  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'aprovacao_grupo_resposta' and policyname = 'aprovacao_grupo_resposta_ler') then
    create policy aprovacao_grupo_resposta_ler on public.aprovacao_grupo_resposta for select to authenticated using (public.is_autorizado());
  end if;
end $p$;
revoke all on public.aprovacao_grupo, public.aprovacao_grupo_resposta from anon;

-- O texto que o cliente vai ler: o mesmo da regua_fila.
create or replace function public.aprovacao_grupo_texto(p_id bigint)
returns text language sql stable security definer set search_path = public as $$
  select coalesce(nullif(c.texto_custom, ''), public.regua_texto(c.obra_id, c.modelo))
    from public.regua_contatos c where c.id = p_id
$$;

-- Quem pode aprovar pelo grupo (config.aprovacao_grupo_pode).
create or replace function public.aprovacao_grupo_pode(p_equipe uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(bool_or((trim(t.item) = 'resp_posvenda' and e.resp_posvenda)
                       or (trim(t.item) = 'resp_alertas' and e.resp_alertas)
                       or trim(t.item) = e.id::text), false)
    from public.equipe e
   cross join unnest(string_to_array(coalesce(
           (select valor from public.config where chave = 'aprovacao_grupo_pode'), ''), ',')) as t(item)
   where e.id = p_equipe and e.ativo
$$;

-- "Livia e Vitor": os primeiros nomes de quem pode aprovar.
create or replace function public.aprovacao_grupo_quem()
returns text language sql stable security definer set search_path = public as $$
  select coalesce((select case when count(*) <= 2 then string_agg(nome, ' e ' order by nome)
                               else string_agg(nome, ', ' order by nome) end
                     from (select distinct split_part(trim(e.nome), ' ', 1) as nome
                             from public.equipe e
                            where e.ativo and public.aprovacao_grupo_pode(e.id)) q), 'ninguém')
$$;

-- "EDILSON EZEQUIEL DA CRUZ" → "Edilson Ezequiel"
create or replace function public.aprovacao_grupo_nome(p text)
returns text language sql immutable set search_path = public as $$
  select initcap(lower(array_to_string((regexp_split_to_array(trim(coalesce(p, '')), '\s+'))[1:2], ' ')))
$$;

-- A mensagem de um item: quem, o quê, quando, o contexto e o texto do cliente.
create or replace function public.aprovacao_grupo_pedido_texto(p_id bigint, p_ordem int, p_total int,
                                                               p_versao_nova boolean default false)
returns json language plpgsql stable security definer set search_path = public as $$
declare
  v record; v_u record; v_txt text; v_blq text; v_vig boolean; v_linhas text[];
begin
  select c.id, c.obra_id, c.modelo, c.data_limite, c.bloqueio_motivo, c.usina_id,
         o.cliente, o.contrato, m.nome as nome_modelo, m.icone, coalesce(m.envio_proprio, false) as envio_proprio
    into v
    from public.regua_contatos c
    join public.obras o on o.id = c.obra_id
    join public.regua_modelos m on m.codigo = c.modelo
   where c.id = p_id;
  if v.id is null then return null; end if;

  v_txt := public.aprovacao_grupo_texto(p_id);
  v_blq := public.regua_bloqueio(v.obra_id, v.modelo);
  v_linhas := array[
    case when p_versao_nova then '✏️ *Versão nova* · ' else '' end
      || '*' || p_ordem || '/' || p_total || ' · ' || public.aprovacao_grupo_nome(v.cliente) || '*'
      || coalesce(' (#' || nullif(v.contrato, '') || ')', ''),
    coalesce(nullif(v.icone, '') || ' ', '') || v.nome_modelo || ' · '
      || case when v.envio_proprio then 'sai às 9h, no dia do resumo' else 'sai na régua das 17h' end
      || ' · vale até ' || to_char(v.data_limite, 'DD/MM')];

  if v.modelo = 'resumo_mensal' and nullif(v.bloqueio_motivo, '') is not null then
    v_linhas := v_linhas || ('👀 Por que precisa de vocês: ' || v.bloqueio_motivo);
  end if;

  if v.usina_id is not null then
    select u.status_atual, u.causa, u.causa_nota, u.causa_em, u.geracao_hoje_kwh, u.geracao_hoje_dia
      into v_u from public.usinas u where u.id = v.usina_id;
    if v_u.status_atual is not null then
      v_linhas := v_linhas || ('📡 SolarView agora: ' || v_u.status_atual
        || case when v_u.geracao_hoje_dia = (now() at time zone 'America/Sao_Paulo')::date
                     and coalesce(v_u.geracao_hoje_kwh, 0) > 0
                then ' · hoje já gerou ' || replace(round(v_u.geracao_hoje_kwh, 1)::text, '.', ',') || ' kWh'
                else '' end);
    end if;
    begin
      select cv.vigente into v_vig from public.usina_causa_vigente(v.usina_id) cv limit 1;
    exception when others then v_vig := null;
    end;
    if coalesce(v_vig, false) and v_u.causa is not null then
      v_linhas := v_linhas || ('📝 A equipe anotou'
        || coalesce(' em ' || to_char(v_u.causa_em at time zone 'America/Sao_Paulo', 'DD/MM'), '')
        || ': ' || coalesce(nullif(v_u.causa_nota, ''), v_u.causa));
    end if;
  end if;

  if v_blq is not null then
    v_linhas := v_linhas || ('⚠️ Hoje a régua não mandaria: ' || v_blq);
  end if;

  return json_build_object(
    'texto_cliente', v_txt,
    'texto_pedido', array_to_string(v_linhas, E'\n')
      || E'\n\n━━━━━━━━━━\n' || coalesce(v_txt, '(sem texto)') || E'\n━━━━━━━━━━\n\n'
      || '_Responda aqui: *ok* manda · *não* não manda · *texto:* e o texto novo_');
end $$;

-- O que postar. Sem itens: um lote novo com o que espera aprovação e nunca foi postado
-- (cabeçalho numerado + um pedido por item). Com itens: a versão nova de cada um (texto
-- ajustado), no mesmo número, respondendo à versão anterior. Só lê.
create or replace function public.aprovacao_grupo_preparar(p_itens bigint[] default null)
returns json language plpgsql stable security definer set search_path = public as $$
declare
  v_itens jsonb := '[]'::jsonb;
  v_lista text := '';
  v_total int;
  v_ped json;
  v_pordia text;
  v_resumo boolean := false;
  r record;
  i int := 0;
begin
  if p_itens is not null then
    for r in
      select c.id, g.lote, g.ordem, g.zapi_message_id,
             (select coalesce(array_length(l.regua_ids, 1), 0) from public.aprovacao_grupo l where l.id = g.lote) as total
        from public.regua_contatos c
        join lateral (select * from public.aprovacao_grupo g
                       where g.tipo = 'pedido' and c.id = any(g.regua_ids)
                       order by g.id desc limit 1) g on true
       where c.id = any(p_itens) and c.status = 'pendente' and c.status_aprovacao = 'aguardando'
       order by g.ordem
    loop
      v_ped := public.aprovacao_grupo_pedido_texto(r.id, coalesce(r.ordem, 1),
                 greatest(coalesce(r.total, 1), coalesce(r.ordem, 1)), true);
      v_itens := v_itens || jsonb_build_array(jsonb_build_object(
        'regua_id', r.id, 'ordem', r.ordem, 'lote', r.lote, 'responder_a', r.zapi_message_id,
        'texto_pedido', v_ped->>'texto_pedido', 'texto_cliente', v_ped->>'texto_cliente'));
    end loop;
    return json_build_object('itens', v_itens);
  end if;

  select count(*) into v_total
    from public.regua_contatos c
    join public.regua_modelos m on m.codigo = c.modelo
   where m.precisa_aprovacao and c.status = 'pendente' and c.status_aprovacao = 'aguardando'
     and c.data_limite >= current_date
     and not exists (select 1 from public.aprovacao_grupo g where g.tipo = 'pedido' and c.id = any(g.regua_ids));
  if v_total = 0 then return json_build_object('itens', '[]'::json); end if;

  for r in
    select c.id, o.cliente, m.nome as nome_modelo, coalesce(m.envio_proprio, false) as envio_proprio
      from public.regua_contatos c
      join public.regua_modelos m on m.codigo = c.modelo
      join public.obras o on o.id = c.obra_id
     where m.precisa_aprovacao and c.status = 'pendente' and c.status_aprovacao = 'aguardando'
       and c.data_limite >= current_date
       and not exists (select 1 from public.aprovacao_grupo g where g.tipo = 'pedido' and c.id = any(g.regua_ids))
     order by m.nome, c.data_programada, o.cliente, c.id
  loop
    i := i + 1;
    v_ped := public.aprovacao_grupo_pedido_texto(r.id, i, v_total, false);
    v_itens := v_itens || jsonb_build_array(jsonb_build_object(
      'regua_id', r.id, 'ordem', i, 'texto_pedido', v_ped->>'texto_pedido', 'texto_cliente', v_ped->>'texto_cliente'));
    v_lista := v_lista || E'\n' || i || '. ' || public.aprovacao_grupo_nome(r.cliente) || ' — ' || r.nome_modelo;
    v_resumo := v_resumo or r.envio_proprio;
  end loop;

  v_pordia := coalesce((select valor from public.config where chave = 'regua_por_dia'), '12');
  return json_build_object(
    'mencionar', (select e.telefone from public.equipe e
                   where e.ativo and e.resp_posvenda and e.telefone is not null order by e.nome limit 1),
    'cabecalho',
      '📝 *' || v_total || case when v_total = 1 then ' mensagem esperando' else ' mensagens esperando' end
      || E' aprovação*\n\n'
      || 'Mando cada uma logo abaixo, com o texto que o cliente vai ler. Para decidir, responda em cima dela:'
      || E'\n• *ok*: pode mandar'
      || E'\n• *não* (e o motivo, se quiser): não vai'
      || E'\n• *texto:* e o texto novo: eu mostro a versão nova para o ok'
      || E'\n\nPara várias de uma vez, responda *esta* mensagem com *ok todos*, *ok 1 3 5* ou *ok 1 a 10*.'
      || E'\nQuem aprova por aqui: ' || public.aprovacao_grupo_quem() || '. O aprovado entra na régua das 17h, que manda até '
      || v_pordia || ' por dia' || case when v_resumo then ' (o resumo do mês sai às 9h)' else '' end || '.'
      || E'\n' || v_lista,
    'itens', v_itens);
end $$;

-- Guarda o que foi postado (o id que a Z-API devolveu). Pedido novo de um item troca o anterior.
create or replace function public.aprovacao_grupo_registrar(p_tipo text, p_message_id text, p_regua_ids bigint[],
                                                            p_lote bigint default null, p_ordem int default null,
                                                            p_texto text default null)
returns bigint language plpgsql security definer set search_path = public as $$
declare v_id bigint;
begin
  if nullif(p_message_id, '') is null then return null; end if;
  if p_tipo = 'pedido' then
    update public.aprovacao_grupo set substituido_em = now()
     where tipo = 'pedido' and substituido_em is null and regua_ids && coalesce(p_regua_ids, '{}');
  end if;
  insert into public.aprovacao_grupo (zapi_message_id, tipo, lote, ordem, regua_ids, texto_cliente)
  values (p_message_id, p_tipo, p_lote, p_ordem, coalesce(p_regua_ids, '{}'), p_texto)
  on conflict (zapi_message_id) do nothing
  returning id into v_id;
  return v_id;
end $$;

-- Quando sai o que acabou de ser aprovado.
create or replace function public.aprovacao_grupo_quando(p_id bigint)
returns text language plpgsql stable security definer set search_path = public as $$
declare v record; v_pos int; v_pordia text; v_dia date; v_agora timestamp := now() at time zone 'America/Sao_Paulo';
begin
  select c.id, c.obra_id, c.modelo, coalesce(c.adiado_para, c.data_programada) as quando,
         coalesce(m.envio_proprio, false) as envio_proprio, public.regua_bloqueio(c.obra_id, c.modelo) as blq
    into v
    from public.regua_contatos c join public.regua_modelos m on m.codigo = c.modelo
   where c.id = p_id;
  if v.id is null then return ''; end if;
  if v.blq is not null then return '⚠️ A régua não manda enquanto: ' || v.blq || '.'; end if;
  if v.envio_proprio then
    v_dia := public.proximo_dia_util(greatest(v.quando,
               case when v_agora::time < time '09:50' then v_agora::date else v_agora::date + 1 end));
    return 'Sai às 9h de ' || to_char(v_dia, 'DD/MM') || '.';
  end if;
  if v.quando > v_agora::date then
    return 'Entra na régua a partir de ' || to_char(v.quando, 'DD/MM') || ', às 17h.';
  end if;
  v_pordia := coalesce((select valor from public.config where chave = 'regua_por_dia'), '12');
  select q.n into v_pos
    from (select f.id, row_number() over (order by c.data_programada, f.id) as n
            from public.regua_fila(500) f join public.regua_contatos c on c.id = f.id
           where f.bloqueio is null) q
   where q.id = p_id;
  if v_pos is null then return 'Entra na régua das 17h.'; end if;
  return 'Na fila da régua, é a ' || v_pos || 'ª; a régua manda ' || v_pordia || ' por dia, às 17h.';
end $$;

-- Lê uma mensagem do grupo do pós-venda (o corpo que a Z-API mandou ao webhook), decide
-- e devolve o que responder. Conversa normal do grupo volta como 'conversa' e não é gravada.
create or replace function public.aprovacao_grupo_responder(p jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare
  v_msg    text := nullif(coalesce(p->>'messageId', p->>'id'), '');
  v_ref    text := nullif(p->>'referenceMessageId', '');
  v_fone   text := nullif(coalesce(p->>'participantPhone', p->>'senderPhone'), '');
  v_raw    text := coalesce(p#>>'{text,message}',
                            case when jsonb_typeof(p->'text') = 'string' then p->>'text' end,
                            p#>>'{message,text}', '');
  v_norm   text;
  v_cmd    text;
  v_acao   text;
  v_resto  text := '';
  v_motivo text;
  v_novo   text;
  v_todos  boolean := false;
  v_nums   int[] := '{}';
  v_alvo   public.aprovacao_grupo%rowtype;
  v_membro json;
  v_equipe uuid;
  v_nome   text;
  v_primeiro text;
  v_ids    bigint[] := '{}';
  v_resp   bigint;
  v_ok     text[] := '{}';
  v_nao    text[] := '{}';
  v_decid  bigint[] := '{}';
  v_rep    bigint[] := '{}';
  v_txt    text;
  v_rot    text;
  v_resposta text;
  v_pordia text;
  r record;
  mm text[];
  a int; b int; k int;
begin
  -- Reação a uma mensagem nossa: não aprova nada, só fica registrada.
  if p ? 'reaction' then
    v_ref := nullif(p#>>'{reaction,referencedMessage,messageId}', '');
    if v_ref is not null and exists (select 1 from public.aprovacao_grupo where zapi_message_id = v_ref) then
      insert into public.aprovacao_grupo_resposta (zapi_message_id, referencia, fone, texto, acao, payload)
      values (v_msg, v_ref, v_fone, coalesce(p#>>'{reaction,value}', ''), 'reacao', p)
      on conflict (zapi_message_id) do nothing;
    end if;
    return json_build_object('acao', 'reacao');
  end if;

  -- O que a mensagem pede.
  v_norm := regexp_replace(translate(lower(btrim(v_raw)), 'áàâãäéèêëíìîïóòôõöúùûüç', 'aaaaaeeeeiiiiooooouuuuc'),
                           '\s+', ' ', 'g');
  v_cmd := btrim(regexp_replace(v_norm, '[[:space:].!✅✔️👍]+$', ''));
  if v_cmd = '' and v_norm ~ '✅|✔' then v_cmd := 'ok'; end if;

  if v_norm ~ '^texto\s*:' then
    v_acao := 'editar';
    v_novo := btrim(regexp_replace(v_raw, '^\s*texto\s*:\s*', '', 'i'));
  elsif v_cmd in ('desfaz', 'desfazer', 'desfaca') then
    v_acao := 'desfazer';
  elsif v_cmd in ('ok', 'okay', 'okk', 'sim', 'pode mandar', 'pode enviar', 'pode ir', 'manda', 'mande', 'envia',
                  'aprova', 'aprovo', 'aprovado', 'aprovada', 'aprovar')
        or v_cmd ~ '^(ok|sim)[, ]+(pode )?(mandar|manda|mande|enviar|envia|ir)$' then
    v_acao := 'aprovar';
  elsif v_cmd ~ '^(ok|aprova|aprovo|aprovado|aprovados|aprovadas|aprovar)\s+(todos|todas|tudo|[0-9])' then
    v_acao := 'aprovar';
    v_resto := regexp_replace(v_cmd, '^(ok|aprova|aprovo|aprovado|aprovados|aprovadas|aprovar)\s+', '');
  elsif v_cmd in ('nao', 'nao manda', 'nao mandar', 'nao envia', 'nao enviar', 'nao precisa',
                  'recusa', 'recusado', 'recusada', 'recusar', '❌') then
    v_acao := 'recusar';
  elsif v_cmd ~ '^(nao|recusa|recusar|recusado|recusada)\s+[0-9]' then
    v_acao := 'recusar';
    v_resto := regexp_replace(v_cmd, '^(nao|recusa|recusar|recusado|recusada)\s+', '');
  elsif v_norm ~ '^(nao|recusa|recusado|recusada)\s*[,:;.!–-]\s*\S'
        or v_norm ~ '^nao (manda|mandar|envia|enviar|precisa)\M' then
    v_acao := 'recusar';
    v_motivo := btrim(regexp_replace(v_raw,
      '^\s*(n[aãáAÃÁ]o(\s+(manda|mandar|envia|enviar|precisa))?|recusad[ao]|recusar?)\s*[,:;.!–-]?\s*', '', 'i'));
  end if;

  if v_resto <> '' then
    if v_resto ~ '^(todos|todas|tudo)' then
      v_todos := true;
    else
      for mm in select regexp_matches(v_resto, '([0-9]+)\s*(?:ate|a|-)\s*([0-9]+)|([0-9]+)', 'g') loop
        if mm[1] is not null then
          a := mm[1]::int; b := mm[2]::int;
          if b >= a and b - a < 100 then
            for k in a..b loop v_nums := v_nums || k; end loop;
          end if;
        elsif mm[3] is not null then
          v_nums := v_nums || mm[3]::int;
        end if;
      end loop;
    end if;
  end if;

  -- Qual mensagem foi respondida.
  if v_ref is not null then
    select * into v_alvo from public.aprovacao_grupo where zapi_message_id = v_ref;
  end if;

  if v_acao is null then
    -- conversa; se foi em cima de uma mensagem nossa, fica registrada
    if v_alvo.id is not null then
      insert into public.aprovacao_grupo_resposta (zapi_message_id, referencia, fone, texto, acao, payload)
      values (v_msg, v_ref, v_fone, left(v_raw, 2000), 'conversa', p)
      on conflict (zapi_message_id) do nothing;
    end if;
    return json_build_object('acao', 'conversa');
  end if;

  if v_alvo.id is null then
    -- respondeu a outra mensagem do grupo (o aviso das 8h, por exemplo): não é com a Isabela.
    -- O comando fica registrado (só ele, não a conversa), para conferir o que a Z-API manda.
    if v_ref is not null then
      insert into public.aprovacao_grupo_resposta (zapi_message_id, referencia, fone, texto, acao, payload)
      values (v_msg, v_ref, v_fone, left(v_raw, 2000), 'outra_mensagem', p)
      on conflict (zapi_message_id) do nothing;
      return json_build_object('acao', 'conversa');
    end if;
    if v_todos or coalesce(array_length(v_nums, 1), 0) > 0 then
      select * into v_alvo from public.aprovacao_grupo
       where tipo = 'lista' and postado_em > now() - interval '3 days' order by id desc limit 1;
    end if;
    if v_alvo.id is null then
      -- comando solto: orienta, se há pedido aberto e não orientou nos últimos 10 minutos
      if exists (select 1 from public.aprovacao_grupo g join public.regua_contatos c on c.id = any(g.regua_ids)
                  where g.tipo = 'pedido' and g.substituido_em is null and g.postado_em > now() - interval '3 days'
                    and c.status = 'pendente' and c.status_aprovacao = 'aguardando')
         and not exists (select 1 from public.aprovacao_grupo_resposta
                          where acao = 'orientacao' and recebida_em > now() - interval '10 minutes') then
        insert into public.aprovacao_grupo_resposta (zapi_message_id, referencia, fone, texto, acao, payload)
        values (v_msg, v_ref, v_fone, left(v_raw, 2000), 'orientacao', p)
        on conflict (zapi_message_id) do nothing;
        return json_build_object('acao', 'orientacao', 'citar', v_msg, 'responder',
          'Não vi em qual mensagem você respondeu. Responda em cima da mensagem do cliente (arraste para o lado) '
          || 'ou escreva o número da lista: *ok 3*, *não 3*, *ok todos*.');
      end if;
      insert into public.aprovacao_grupo_resposta (zapi_message_id, referencia, fone, texto, acao, payload)
      values (v_msg, v_ref, v_fone, left(v_raw, 2000), 'sem_referencia', p)
      on conflict (zapi_message_id) do nothing;
      return json_build_object('acao', 'conversa');
    end if;
  end if;

  -- De quem é. Gravada já aqui: a mesma mensagem entregue de novo pela Z-API não decide duas vezes.
  v_membro := public.equipe_por_fone(v_fone);
  v_equipe := nullif(v_membro->>'id', '')::uuid;
  v_nome := v_membro->>'nome';
  v_primeiro := split_part(btrim(coalesce(v_nome, '')), ' ', 1);
  insert into public.aprovacao_grupo_resposta (zapi_message_id, referencia, equipe_id, quem, fone, texto, acao, payload)
  values (v_msg, v_ref, v_equipe, coalesce(v_nome, v_fone), v_fone, left(v_raw, 2000), v_acao, p)
  on conflict (zapi_message_id) do nothing
  returning id into v_resp;
  if v_resp is null and v_msg is not null then return json_build_object('acao', 'repetida'); end if;

  if v_equipe is null or not public.aprovacao_grupo_pode(v_equipe) then
    update public.aprovacao_grupo_resposta set acao = 'sem_permissao' where id = v_resp;
    return json_build_object('acao', 'sem_permissao', 'citar', v_msg, 'responder',
      case when v_equipe is null
           then 'Não reconheci quem respondeu' || coalesce(' (número final ' || right(regexp_replace(v_fone, '\D', '', 'g'), 4) || ')', '')
                || '. Quem aprova por aqui: ' || public.aprovacao_grupo_quem() || '. Nada foi mudado.'
           else 'Quem aprova por aqui: ' || public.aprovacao_grupo_quem() || '. Nada foi mudado.' end);
  end if;

  -- Quais mensagens da régua.
  if v_alvo.tipo = 'pedido' then
    if v_alvo.substituido_em is not null and v_acao in ('aprovar', 'editar') then
      update public.aprovacao_grupo_resposta set acao = 'versao_antiga' where id = v_resp;
      return json_build_object('acao', 'versao_antiga', 'citar', v_msg, 'responder',
        'Essa é uma versão antiga do texto. Responda na versão nova, que veio depois.');
    end if;
    v_ids := v_alvo.regua_ids;
  elsif v_alvo.tipo = 'lista' then
    if v_acao in ('editar', 'desfazer') then
      update public.aprovacao_grupo_resposta set acao = 'nao_entendi' where id = v_resp;
      return json_build_object('acao', 'nao_entendi', 'citar', v_msg, 'responder',
        case when v_acao = 'editar' then 'Para mudar o texto, responda *texto:* em cima da mensagem do cliente.'
             else 'Para desfazer, responda *desfaz* em cima da confirmação ou da mensagem do cliente.' end);
    end if;
    if v_todos then
      select coalesce(array_agg(x order by g.ordem, g.id), '{}') into v_ids
        from public.aprovacao_grupo g cross join unnest(g.regua_ids) x
       where g.lote = v_alvo.id and g.tipo = 'pedido' and g.substituido_em is null;
    elsif coalesce(array_length(v_nums, 1), 0) > 0 then
      select coalesce(array_agg(x order by g.ordem, g.id), '{}') into v_ids
        from public.aprovacao_grupo g cross join unnest(g.regua_ids) x
       where g.lote = v_alvo.id and g.tipo = 'pedido' and g.substituido_em is null and g.ordem = any(v_nums);
    else
      update public.aprovacao_grupo_resposta set acao = 'nao_entendi' where id = v_resp;
      return json_build_object('acao', 'nao_entendi', 'citar', v_msg, 'responder',
        'Quais? Responda *ok todos*, *ok 1 3 5* ou *ok 1 a 10* (e *não 2* para não mandar a 2).');
    end if;
    if coalesce(array_length(v_ids, 1), 0) = 0 then
      update public.aprovacao_grupo_resposta set acao = 'nao_entendi' where id = v_resp;
      return json_build_object('acao', 'nao_entendi', 'citar', v_msg, 'responder',
        'Não achei esse número na lista. Nada foi mudado.');
    end if;
  elsif v_alvo.tipo = 'confirmacao' then
    if v_acao <> 'desfazer' then
      update public.aprovacao_grupo_resposta set acao = 'nao_entendi' where id = v_resp;
      return json_build_object('acao', 'nao_entendi', 'citar', v_msg, 'responder',
        'Para mudar uma decisão, responda *desfaz* aqui e depois decida de novo na mensagem do cliente.');
    end if;
    v_ids := v_alvo.regua_ids;
  end if;

  -- Decide, uma a uma, pela mesma regra do regua_decidir.
  for r in
    select c.id, c.status, c.status_aprovacao, c.aprovada_por, c.enviado_em, c.data_limite, c.bloqueio_motivo,
           o.cliente,
           (select g.ordem from public.aprovacao_grupo g
             where g.tipo = 'pedido' and c.id = any(g.regua_ids) order by g.id desc limit 1) as ordem,
           (select g.texto_cliente from public.aprovacao_grupo g
             where g.tipo = 'pedido' and c.id = any(g.regua_ids) and g.substituido_em is null
             order by g.id desc limit 1) as mostrado
      from public.regua_contatos c join public.obras o on o.id = c.obra_id
     where c.id = any(v_ids)
     order by array_position(v_ids, c.id)
       for update of c
  loop
    v_rot := coalesce(r.ordem || ' · ', '') || public.aprovacao_grupo_nome(r.cliente);
    if v_acao = 'aprovar' then
      if r.status = 'enviado' then
        v_nao := v_nao || (v_rot || ' já foi enviada');
      elsif r.status <> 'pendente' then
        v_nao := v_nao || (v_rot || ' saiu da fila (' || coalesce(nullif(r.bloqueio_motivo, ''), r.status) || ')');
      elsif r.status_aprovacao = 'aprovada' then
        v_nao := v_nao || (v_rot || ' já estava aprovada' || coalesce(' por ' || r.aprovada_por, ''));
      elsif r.data_limite < current_date then
        v_nao := v_nao || (v_rot || ' passou do prazo');
      else
        v_txt := public.aprovacao_grupo_texto(r.id);
        if r.mostrado is null or v_txt is distinct from r.mostrado then
          v_nao := v_nao || (v_rot || ': o texto mudou depois que eu mostrei; mando a versão nova');
          v_rep := v_rep || r.id;
        else
          update public.regua_contatos
             set texto_custom = r.mostrado, status_aprovacao = 'aprovada', aprovada_em = now(),
                 aprovada_por = v_nome || ' (grupo do pós-venda)'
           where id = r.id;
          v_ok := v_ok || v_rot;
          v_decid := v_decid || r.id;
        end if;
      end if;
    elsif v_acao = 'recusar' then
      if r.status = 'enviado' then
        v_nao := v_nao || (v_rot || ' já foi enviada');
      elsif r.status <> 'pendente' then
        v_nao := v_nao || (v_rot || ' saiu da fila (' || coalesce(nullif(r.bloqueio_motivo, ''), r.status) || ')');
      else
        update public.regua_contatos
           set status = 'pulado',
               bloqueio_motivo = 'recusada no grupo' || coalesce(': ' || nullif(v_motivo, ''), ''),
               status_aprovacao = 'recusada', aprovada_em = now(), aprovada_por = v_nome || ' (grupo do pós-venda)'
         where id = r.id;
        v_ok := v_ok || v_rot;
        v_decid := v_decid || r.id;
      end if;
    elsif v_acao = 'editar' then
      if r.status <> 'pendente' then
        v_nao := v_nao || (v_rot || case when r.status = 'enviado' then ' já foi enviada' else ' saiu da fila' end);
      elsif coalesce(length(v_novo), 0) < 10 then
        v_nao := v_nao || (v_rot || ': o texto novo veio vazio ou curto demais');
      else
        update public.regua_contatos
           set texto_custom = v_novo, status_aprovacao = 'aguardando', aprovada_em = null, aprovada_por = null
         where id = r.id;
        v_ok := v_ok || v_rot;
        v_rep := v_rep || r.id;
      end if;
    elsif v_acao = 'desfazer' then
      if r.status = 'enviado' then
        v_nao := v_nao || (v_rot || ' já foi enviada'
          || coalesce(' em ' || to_char(r.enviado_em at time zone 'America/Sao_Paulo', 'DD/MM "às" HH24:MI'), '')
          || ', não dá para desfazer');
      elsif r.status = 'pendente' and r.status_aprovacao = 'aprovada' then
        update public.regua_contatos set status_aprovacao = 'aguardando', aprovada_em = null, aprovada_por = null
         where id = r.id;
        v_ok := v_ok || v_rot;
      elsif r.status = 'pulado' and r.status_aprovacao = 'recusada' and r.data_limite >= current_date then
        update public.regua_contatos
           set status = 'pendente', bloqueio_motivo = null, status_aprovacao = 'aguardando',
               aprovada_em = null, aprovada_por = null
         where id = r.id;
        v_ok := v_ok || v_rot;
      else
        v_nao := v_nao || (v_rot || ' não tinha decisão para desfazer');
      end if;
    end if;
  end loop;

  -- A confirmação.
  v_pordia := coalesce((select valor from public.config where chave = 'regua_por_dia'), '12');
  if v_acao = 'aprovar' and cardinality(v_ok) = 1 and cardinality(v_nao) = 0 then
    v_resposta := '✅ *' || v_ok[1] || '*: aprovada por ' || v_primeiro || '. ' || public.aprovacao_grupo_quando(v_decid[1]);
  elsif v_acao = 'aprovar' and cardinality(v_ok) > 0 then
    v_resposta := '✅ *Aprovadas por ' || v_primeiro || ' (' || cardinality(v_ok) || '):* ' || array_to_string(v_ok, ', ')
      || E'.\nEntram na fila da régua das 17h, que manda ' || v_pordia || ' por dia.';
  elsif v_acao = 'recusar' and cardinality(v_ok) > 0 then
    v_resposta := '❌ *' || array_to_string(v_ok, ', ') || '*: ' || case when cardinality(v_ok) = 1 then 'não vai' else 'não vão' end
      || ' (' || v_primeiro || coalesce(': ' || nullif(v_motivo, ''), '') || ').';
  elsif v_acao = 'editar' and cardinality(v_ok) > 0 then
    v_resposta := '✏️ Guardei o texto novo de *' || v_ok[1] || '*. A versão nova vem logo abaixo: responda *ok* nela para mandar.';
  elsif v_acao = 'desfazer' and cardinality(v_ok) > 0 then
    v_resposta := '↩️ Desfeito: *' || array_to_string(v_ok, ', ') || '* '
      || case when cardinality(v_ok) = 1 then 'voltou' else 'voltaram' end || ' a esperar decisão.';
  end if;
  if cardinality(v_nao) > 0 then
    v_resposta := coalesce(v_resposta || E'\n\n', '') || '⚠️ ' || array_to_string(v_nao, E'\n⚠️ ') || '.';
  end if;
  if v_acao in ('aprovar', 'recusar') and cardinality(v_ok) > 0 then
    v_resposta := v_resposta || E'\n\n_Errou? Responda *desfaz* aqui._';
  end if;

  update public.aprovacao_grupo_resposta
     set regua_ids = v_ids,
         resultado = jsonb_build_object('ok', to_jsonb(v_ok), 'nao', to_jsonb(v_nao), 'decididas', to_jsonb(v_decid),
                                        'versao_nova', to_jsonb(v_rep), 'resposta', v_resposta)
   where id = v_resp;

  return json_build_object('acao', v_acao, 'citar', v_msg, 'responder', v_resposta,
                           'confirmar_ids', v_decid, 'repostar', v_rep);
end $$;

-- Só as edge functions (service_role) chamam. Dois revokes (armadilha 10).
do $g$
declare f text;
begin
  foreach f in array array[
    'public.aprovacao_grupo_texto(bigint)', 'public.aprovacao_grupo_pode(uuid)', 'public.aprovacao_grupo_quem()',
    'public.aprovacao_grupo_nome(text)', 'public.aprovacao_grupo_pedido_texto(bigint, integer, integer, boolean)',
    'public.aprovacao_grupo_preparar(bigint[])',
    'public.aprovacao_grupo_registrar(text, text, bigint[], bigint, integer, text)',
    'public.aprovacao_grupo_quando(bigint)', 'public.aprovacao_grupo_responder(jsonb)']
  loop
    execute format('revoke execute on function %s from public', f);
    execute format('revoke execute on function %s from anon', f);
    execute format('revoke execute on function %s from authenticated', f);
    execute format('grant execute on function %s to service_role', f);
  end loop;
end $g$;
