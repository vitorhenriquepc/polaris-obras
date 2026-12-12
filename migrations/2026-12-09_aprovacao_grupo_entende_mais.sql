-- Aprovação pelo grupo do pós-venda: a Isabela entende mais jeitos de escrever (09/12, à noite).
--
-- Às 18h00 de 09/12 o Vitor respondeu em cima da lista "4, 5 ok". Era para aprovar a 4 e a 5, e
-- nada aconteceu: o número antes do "ok" não era entendido, e a conversa em cima da lista ficava
-- sem resposta. Às 18h00m58 ele escreveu "Ok 4 5", e aí foi. Nos três "Não" em cima da mensagem
-- de cada cliente, a Z-API mandou o referenceMessageId (a resposta em cima funciona).
--
-- O que muda (só a aprovacao_grupo_responder):
-- * o número antes ou depois: "4, 5 ok", "4 e 5 pode mandar", "2 não", "1 e 3 nao", "ok, 4 e 5";
-- * o chamado e o artigo não atrapalham: "Isabela, ok 4", "aprova a 4 e a 5", "ok pra 4", "ok nº 4",
--   "#4" (o "a" de "1 a 10" continua sendo de 1 a 10);
-- * "ok 4 5" em cima da mensagem do cliente 1 aprova a 4 e a 5 (antes aprovava a 1, a respondida);
--   "ok todos" em cima da mensagem de um cliente aprova todas as que vieram ao grupo (antes só ela);
-- * em cima de outra mensagem do grupo (a resposta da Isabela "mando agora, logo abaixo", o aviso
--   das 10h20 "esperando sua revisão"), "ok todos" e "ok 3" valem como soltos; antes ficavam sem
--   resposta, e a própria Isabela pede "responda *ok todos* de novo". O "ok" sozinho ali continua
--   sendo conversa;
-- * "ok" em cima da confirmação de uma decisão é "entendi" e fica quieto (antes ela respondia
--   "Para mudar uma decisão, responda desfaz"); o "não" ali continua dizendo como mudar;
-- * em cima de uma mensagem nossa, o que parece comando e não deu para entender (tem número e
--   começa com número, "ok" ou "não": "4 5", "ok 4 5 e não 2") ganha uma dica com os números que a
--   pessoa escreveu, em vez de silêncio. Sem responder em cima de nada, continua quieto.
--
-- Testado no Postgres local: os cenários de 07/12 e de 09/12 (um mudou de propósito: "ok" em cima
-- da confirmação agora é conversa) e os novos.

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
  v_faltam bigint[] := '{}';
  v_achou  bigint[];
  v_sem_ref boolean := false;
  v_dia    date;
  v_hoje   date := (now() at time zone 'America/Sao_Paulo')::date;
  v_postar text;
  v_n_regua int := 0;
  v_n_resumo int := 0;
  v_m      int;
  v_txt    text;
  v_rot    text;
  v_resposta text;
  v_pordia text;
  r record;
  mm text[];
  a int; b int; k int;
  -- "ok 1 3 5", "ok 1 a 10", "ok 2, 4 e 6": só números depois do comando
  c_nums constant text := '[0-9]+((\s*(,|;|e|a|ate|-)\s*|\s+)[0-9]+)*$';
  -- o mesmo sem o fim, para o número antes do comando ("4, 5 ok", "2 não")
  c_nums0 constant text := '[0-9]+((\s*(,|;|e|a|ate|-)\s*|\s+)[0-9]+)*';
  -- o que aprova e o que recusa, antes do número ("ok, 4 e 5") ou depois ("4 e 5 pode mandar")
  c_ok  constant text := '(ok|okay|okk|aprova|aprove|aprovo|aprovado|aprovados|aprovada|aprovadas|aprovar|pode mandar|pode enviar|pode ir|manda|mande|mandar|envia|envie|enviar)';
  c_ok2 constant text := '(ok|okay|okk|aprova|aprove|aprovo|aprovado|aprovados|aprovada|aprovadas|aprovar|pode mandar|pode enviar|pode ir|pode|manda|mande|mandar|envia|envie|enviar|sim)';
  c_nao constant text := '(nao|recusa|recuse|recuso|recusar|recusado|recusados|recusada|recusadas|nao manda|nao mande|nao mandar|nao envia|nao envie|nao enviar|nao vai|nao vao)';
  v_solto  boolean := false;
  v_sug    text;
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
  -- "Isabela, ok 4": o chamado no começo não muda o comando
  v_cmd := regexp_replace(v_cmd, '^(@\S+|isabela|isa)\s*[,:]?\s+', '');
  -- "ok a 4 e a 5", "ok pra 4", "ok nº 4", "#4": o artigo antes do número não muda nada (só depois
  -- de palavra: o "a" de "1 a 10" fica)
  v_cmd := regexp_replace(v_cmd, '#\s*(?=[0-9])', '', 'g');
  v_cmd := regexp_replace(v_cmd, '([^0-9 ])\s+(a|o|as|os|pra|para|pras|pros|numero|numeros|n[º°o])\s+(?=[0-9])', '\1 ', 'g');

  if v_norm ~ '^texto\s*:' then
    v_acao := 'editar';
    v_novo := btrim(regexp_replace(v_raw, '^\s*texto\s*:\s*', '', 'i'));
  elsif v_cmd in ('desfaz', 'desfazer', 'desfaca') then
    v_acao := 'desfazer';
  elsif v_cmd in ('ok', 'okay', 'okk', 'sim', 'pode mandar', 'pode enviar', 'pode ir', 'manda', 'mande', 'envia',
                  'aprova', 'aprovo', 'aprovado', 'aprovada', 'aprovar', 'pode sim', 'pode mandar sim', 'manda sim')
        or v_cmd ~ '^(ok|sim|aprovado|aprovada|aprovo|certo|beleza|blz|perfeito|show|tudo certo)[, ]+(pode )?(mandar|manda|mande|enviar|envia|ir|seguir)( sim)?$' then
    v_acao := 'aprovar';
  elsif v_cmd ~ ('^' || c_ok || '\s*[,:;-]?\s*' || c_nums) then
    v_acao := 'aprovar';
    v_resto := regexp_replace(v_cmd, '^' || c_ok || '\s*[,:;-]?\s*', '');
  elsif v_cmd ~ ('^' || c_nums0 || '\s*[,:;-]?\s*' || c_ok2 || '$') then
    -- "4, 5 ok": o número antes (a primeira resposta do Vitor à lista, em 09/12, foi assim)
    v_acao := 'aprovar';
    v_resto := regexp_replace(v_cmd, '\s*[,:;-]?\s*' || c_ok2 || '$', '');
  elsif v_cmd ~ '^(ok|aprova|aprovo|aprovado|aprovados|aprovadas|aprovar|pode aprovar|pode mandar|pode enviar|manda|mande|mandar|envia|envie|enviar)\s+(todos|todas|tudo)( as mensagens| elas| eles)?$'
        or v_cmd ~ '^(todos|todas|tudo)\s+(ok|aprovad[oa]s?|pode mandar|pode ir|pode enviar)$' then
    v_acao := 'aprovar';
    v_resto := 'todos';
  elsif v_cmd in ('nao', 'nao manda', 'nao mandar', 'nao envia', 'nao enviar', 'nao precisa',
                  'recusa', 'recusado', 'recusada', 'recusar', '❌') then
    v_acao := 'recusar';
  elsif v_cmd ~ ('^' || c_nao || '\s*[,:;-]?\s*' || c_nums) then
    v_acao := 'recusar';
    v_resto := regexp_replace(v_cmd, '^' || c_nao || '\s*[,:;-]?\s*', '');
  elsif v_cmd ~ ('^' || c_nums0 || '\s*[,:;-]?\s*' || c_nao || '$') then
    v_acao := 'recusar';
    v_resto := regexp_replace(v_cmd, '\s*[,:;-]?\s*' || c_nao || '$', '');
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

  -- Pedido de lista ("lista", "o que tem pra aprovar?"). Em cima da mensagem de um cliente ou
  -- de uma confirmação, vale o que a resposta diz sobre ela, não isto.
  if v_acao is null and coalesce(v_alvo.tipo, '') not in ('pedido', 'confirmacao')
     and public.aprovacao_grupo_pede_lista(v_raw) then
    v_acao := 'listar';
  end if;

  -- Em cima de uma mensagem nossa, o que parece comando e não deu para entender ganha uma dica, em
  -- vez de silêncio: tem número e começa com número, com "ok" ou com "não" ("ok 4 5 e não 2").
  if v_acao is null and v_alvo.id is not null and length(v_cmd) <= 60 and v_cmd ~ '[0-9]'
     and (v_cmd ~ '^[0-9]' or v_cmd ~ ('^' || c_ok2 || '\M') or v_cmd ~ ('^' || c_nao || '\M')) then
    -- o exemplo usa os números que a pessoa escreveu (a primeira sequência: "ok 4 5 e não 2" → 4 5)
    -- (entre parênteses: com grupo no padrão, o substring devolve só o primeiro grupo)
    v_sug := btrim(regexp_replace(substring(v_cmd from '(' || c_nums0 || ')'), '[^0-9]+', ' ', 'g'));
    v_membro := public.equipe_por_fone(v_fone);
    insert into public.aprovacao_grupo_resposta (zapi_message_id, referencia, equipe_id, quem, fone, texto, acao, payload)
    values (v_msg, v_ref, nullif(v_membro->>'id', '')::uuid, coalesce(v_membro->>'nome', v_fone), v_fone,
            left(v_raw, 2000), 'nao_entendi', p)
    on conflict (zapi_message_id) do nothing
    returning id into v_resp;
    if v_resp is null and v_msg is not null then return json_build_object('acao', 'repetida'); end if;
    v_resposta := E'Não entendi 🤔 Nada foi mudado.\nPara aprovar, escreva *ok ' || v_sug || '*; para não mandar, *não '
      || v_sug || '*. Uma decisão por mensagem.';
    update public.aprovacao_grupo_resposta set resultado = jsonb_build_object('resposta', v_resposta) where id = v_resp;
    return json_build_object('acao', 'nao_entendi', 'citar', v_msg, 'responder', v_resposta);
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

  if v_acao = 'listar' then
    -- qualquer um do grupo pode pedir a lista: ver não decide nada
    v_membro := public.equipe_por_fone(v_fone);
    insert into public.aprovacao_grupo_resposta (zapi_message_id, referencia, equipe_id, quem, fone, texto, acao, payload)
    values (v_msg, v_ref, nullif(v_membro->>'id', '')::uuid, coalesce(v_membro->>'nome', v_fone), v_fone,
            left(v_raw, 2000), 'listar', p)
    on conflict (zapi_message_id) do nothing
    returning id into v_resp;
    if v_resp is null and v_msg is not null then return json_build_object('acao', 'repetida'); end if;
    select count(*) into v_m
      from public.regua_contatos c join public.regua_modelos m on m.codigo = c.modelo
     where m.precisa_aprovacao and c.status = 'pendente' and c.status_aprovacao = 'aguardando'
       and c.data_limite >= current_date;
    if v_m = 0 then
      select count(*) into v_m
        from public.regua_contatos c join public.regua_modelos m on m.codigo = c.modelo
       where m.precisa_aprovacao and c.status = 'pendente' and c.status_aprovacao = 'aprovada'
         and c.data_limite >= current_date;
      v_resposta := 'Nada esperando aprovação agora ✅'
        || case when v_m = 1 then E'\n1 já aprovada espera o envio.'
                when v_m > 1 then E'\n' || v_m || ' já aprovadas esperam o envio.' else '' end;
    else
      v_resposta := case when v_m = 1 then 'Mando a que está esperando 👇'
                         else 'Mando as ' || v_m || ' que estão esperando 👇' end;
      v_postar := 'todas';
    end if;
    update public.aprovacao_grupo_resposta
       set resultado = jsonb_build_object('esperando', v_m, 'postar', v_postar, 'resposta', v_resposta)
     where id = v_resp;
    return json_build_object('acao', 'listar', 'citar', v_msg, 'responder', v_resposta, 'postar', v_postar);
  end if;

  -- Em cima de uma resposta da Isabela (a confirmação, o "mando agora, logo abaixo"), o número e o
  -- "todos" valem como se viessem soltos; em cima da mensagem de um cliente, o "todos" também.
  v_solto := coalesce((v_alvo.tipo = 'confirmacao' and (v_todos or cardinality(v_nums) > 0))
                      or (v_alvo.tipo = 'pedido' and v_todos), false);

  -- "ok" em cima de uma resposta da Isabela é "entendi", não decisão: fica quieto (o "não" também,
  -- quando a resposta não decidiu nada).
  if v_alvo.tipo = 'confirmacao' and not v_solto
     and (v_acao = 'aprovar' or (v_acao = 'recusar' and cardinality(v_alvo.regua_ids) = 0)) then
    insert into public.aprovacao_grupo_resposta (zapi_message_id, referencia, fone, texto, acao, payload)
    values (v_msg, v_ref, v_fone, left(v_raw, 2000), 'conversa', p)
    on conflict (zapi_message_id) do nothing;
    return json_build_object('acao', 'conversa');
  end if;

  if v_alvo.id is null or v_solto then
    -- respondeu a outra mensagem do grupo (o aviso das 8h, por exemplo): o "ok" sozinho não é com a
    -- Isabela e fica registrado (só ele, não a conversa), para conferir o que a Z-API manda. O
    -- número e o "todos" são com ela ("ok todos" em cima do "mando agora, logo abaixo").
    if v_alvo.id is null and v_ref is not null and not v_todos and cardinality(v_nums) = 0 then
      insert into public.aprovacao_grupo_resposta (zapi_message_id, referencia, fone, texto, acao, payload)
      values (v_msg, v_ref, v_fone, left(v_raw, 2000), 'outra_mensagem', p)
      on conflict (zapi_message_id) do nothing;
      return json_build_object('acao', 'conversa');
    end if;
    if v_todos then
      -- "ok todos" sem citar: o que espera e foi mostrado no grupo (abaixo)
      v_sem_ref := true;
    elsif cardinality(v_nums) > 0 then
      -- "ok 3" sem citar: o número da lista do dia da última lista (de até 3 dias)
      select (l.postado_em at time zone 'America/Sao_Paulo')::date into v_dia
        from public.aprovacao_grupo l
       where l.tipo = 'lista' and l.postado_em > now() - interval '3 days'
       order by l.id desc limit 1;
      v_sem_ref := v_dia is not null;
    end if;
    if not v_sem_ref and v_solto then
      insert into public.aprovacao_grupo_resposta (zapi_message_id, referencia, fone, texto, acao, payload)
      values (v_msg, v_ref, v_fone, left(v_raw, 2000), 'nao_entendi', p)
      on conflict (zapi_message_id) do nothing;
      return json_build_object('acao', 'nao_entendi', 'citar', v_msg, 'responder',
        'Não achei lista dos últimos 3 dias. Escreva *lista* que eu mando de novo. Nada foi mudado.');
    end if;
    if not v_sem_ref then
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
  if v_sem_ref and v_todos then
    -- o que espera aprovação: o mostrado no grupo nos últimos 3 dias é aprovado; o resto vai
    -- ao grupo para ser lido (nunca se aprova o que ninguém viu)
    select coalesce(array_agg(q.id order by q.num nulls last, q.id) filter (where q.mostrada), '{}'),
           coalesce(array_agg(q.id order by q.id) filter (where not q.mostrada), '{}')
      into v_ids, v_faltam
      from (select c.id,
                   (select g.ordem from public.aprovacao_grupo g
                     where g.tipo = 'pedido' and c.id = any(g.regua_ids) and g.substituido_em is null
                     order by g.id desc limit 1) as num,
                   exists (select 1 from public.aprovacao_grupo g
                            where g.tipo = 'pedido' and c.id = any(g.regua_ids) and g.substituido_em is null
                              and g.postado_em > now() - interval '3 days') as mostrada
              from public.regua_contatos c join public.regua_modelos m on m.codigo = c.modelo
             where m.precisa_aprovacao and c.status = 'pendente' and c.status_aprovacao = 'aguardando'
               and c.data_limite >= current_date) q;
    if cardinality(v_ids) = 0 then
      if cardinality(v_faltam) = 0 then
        v_resposta := 'Nada esperando aprovação agora ✅';
        update public.aprovacao_grupo_resposta
           set acao = 'nada', resultado = jsonb_build_object('resposta', v_resposta)
         where id = v_resp;
        return json_build_object('acao', 'nada', 'citar', v_msg, 'responder', v_resposta);
      end if;
      v_resposta := case when cardinality(v_faltam) = 1
        then '📨 A que está esperando ainda não tinha vindo para cá: mando agora, logo abaixo. Leia e responda *ok* nela.'
        else '📨 As ' || cardinality(v_faltam) || ' que estão esperando ainda não tinham vindo para cá: mando agora, '
             || 'logo abaixo. Leia e responda *ok todos* de novo (ou em cima de cada uma).' end;
      update public.aprovacao_grupo_resposta
         set regua_ids = v_faltam,
             resultado = jsonb_build_object('ok', '[]'::jsonb, 'faltam', to_jsonb(v_faltam), 'postar', 'novas',
                                            'resposta', v_resposta)
       where id = v_resp;
      return json_build_object('acao', 'aprovar', 'citar', v_msg, 'responder', v_resposta, 'postar', 'novas',
                               'confirmar_ids', '[]'::json, 'repostar', '[]'::json);
    end if;
  elsif v_sem_ref or (v_alvo.tipo in ('lista', 'pedido') and cardinality(v_nums) > 0) then
    -- número da lista: vale o dia da mensagem respondida, lista ou cliente (ou da última lista, sem
    -- citar). "ok 4 5" em cima da mensagem do cliente 1 aprova a 4 e a 5, não a 1.
    if not v_sem_ref then
      v_dia := (v_alvo.postado_em at time zone 'America/Sao_Paulo')::date;
    end if;
    foreach k in array v_nums loop
      select coalesce(array_agg(distinct x), '{}') into v_achou
        from public.aprovacao_grupo g
        join public.aprovacao_grupo l on l.id = g.lote and l.tipo = 'lista'
       cross join unnest(g.regua_ids) x
       where g.tipo = 'pedido' and g.substituido_em is null and g.ordem = k
         and (l.postado_em at time zone 'America/Sao_Paulo')::date = v_dia;
      if cardinality(v_achou) = 0 then
        v_nao := v_nao || ('o número ' || k || ' não está na lista '
                           || case when v_dia = v_hoje then 'de hoje' else 'de ' || to_char(v_dia, 'DD/MM') end);
      elsif cardinality(v_achou) > 1 then
        v_nao := v_nao || ('o número ' || k || ' está em mais de uma lista '
                           || case when v_dia = v_hoje then 'de hoje' else 'de ' || to_char(v_dia, 'DD/MM') end
                           || '; responda em cima da mensagem do cliente');
      elsif not (v_achou[1] = any(v_ids)) then
        v_ids := v_ids || v_achou[1];
      end if;
    end loop;
    if cardinality(v_ids) = 0 then
      update public.aprovacao_grupo_resposta
         set acao = 'nao_entendi', resultado = jsonb_build_object('nao', to_jsonb(v_nao))
       where id = v_resp;
      return json_build_object('acao', 'nao_entendi', 'citar', v_msg, 'responder',
        'Não achei: ' || array_to_string(v_nao, '; ') || '. Nada foi mudado.');
    end if;
  elsif v_alvo.tipo = 'pedido' then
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
    if not v_todos then
      update public.aprovacao_grupo_resposta set acao = 'nao_entendi' where id = v_resp;
      return json_build_object('acao', 'nao_entendi', 'citar', v_msg, 'responder',
        'Quais? Responda *ok todos*, *ok 1 3 5* ou *ok 1 a 10* (e *não 2* para não mandar a 2).');
    end if;
    -- "ok todos" em cima da lista: a lista como foi mostrada
    v_ids := v_alvo.regua_ids;
    if cardinality(v_ids) = 0 then
      update public.aprovacao_grupo_resposta set acao = 'nao_entendi' where id = v_resp;
      return json_build_object('acao', 'nao_entendi', 'citar', v_msg, 'responder',
        'Não achei nada nessa lista. Nada foi mudado.');
    end if;
  elsif v_alvo.tipo = 'confirmacao' then
    if cardinality(v_alvo.regua_ids) = 0 then
      update public.aprovacao_grupo_resposta set acao = 'nao_entendi' where id = v_resp;
      return json_build_object('acao', 'nao_entendi', 'citar', v_msg, 'responder',
        case when v_acao = 'editar' then 'Para mudar o texto, responda *texto:* em cima da mensagem do cliente.'
             else 'Essa mensagem não tem decisão para desfazer. Nada foi mudado.' end);
    end if;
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
           o.cliente, coalesce(m.envio_proprio, false) as envio_proprio,
           (select g.ordem from public.aprovacao_grupo g
             where g.tipo = 'pedido' and c.id = any(g.regua_ids) order by g.id desc limit 1) as ordem,
           (select g.texto_cliente from public.aprovacao_grupo g
             where g.tipo = 'pedido' and c.id = any(g.regua_ids) and g.substituido_em is null
             order by g.id desc limit 1) as mostrado
      from public.regua_contatos c
      join public.obras o on o.id = c.obra_id
      join public.regua_modelos m on m.codigo = c.modelo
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
          if r.envio_proprio then v_n_resumo := v_n_resumo + 1; else v_n_regua := v_n_regua + 1; end if;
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
      || E'.\n'
      || case when v_n_regua > 0
              then 'Entram na fila da régua ' || public.aprovacao_grupo_dia_txt(public.aprovacao_grupo_dia_regua())
                   || ', às 17h, que manda ' || v_pordia || ' por dia'
                   || case when v_n_resumo > 0 then '; o resumo do mês sai às 9h' else '' end || '.'
              else replace(public.aprovacao_grupo_quando(v_decid[1]), 'Sai às', 'Saem às') end;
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
  if cardinality(v_faltam) > 0 then
    -- "ok todos" sem citar, com coisa que ainda não veio ao grupo
    v_resposta := coalesce(v_resposta || E'\n\n', '') || '📨 '
      || case when cardinality(v_faltam) = 1
              then '1 ainda não tinha vindo para cá: mando agora, logo abaixo. Leia e responda *ok* nela.'
              else cardinality(v_faltam) || ' ainda não tinham vindo para cá: mando agora, logo abaixo. '
                   || 'Leia e responda em cima de cada uma (ou *ok todos* de novo).' end;
    v_postar := 'novas';
  elsif v_acao = 'aprovar' and cardinality(v_ok) = 0 and cardinality(v_rep) = 0 and v_alvo.tipo = 'lista' then
    -- respondeu a uma lista velha, com tudo já decidido: diz que há outras esperando
    select count(*) into v_m
      from public.regua_contatos c join public.regua_modelos m on m.codigo = c.modelo
     where m.precisa_aprovacao and c.status = 'pendente' and c.status_aprovacao = 'aguardando'
       and c.data_limite >= current_date and not (c.id = any(v_ids));
    if v_m > 0 then
      v_resposta := coalesce(v_resposta || E'\n\n', '') || '👉 Estão esperando ' || v_m
        || case when v_m = 1 then ' outra' else ' outras' end || ': escreva *lista* que eu mando de novo.';
    end if;
  end if;
  if v_acao in ('aprovar', 'recusar') and cardinality(v_ok) > 0 then
    v_resposta := v_resposta || E'\n\n_Errou? Responda *desfaz* aqui._';
  end if;

  update public.aprovacao_grupo_resposta
     set regua_ids = v_ids,
         resultado = jsonb_build_object('ok', to_jsonb(v_ok), 'nao', to_jsonb(v_nao), 'decididas', to_jsonb(v_decid),
                                        'versao_nova', to_jsonb(v_rep), 'faltam', to_jsonb(v_faltam),
                                        'postar', v_postar, 'resposta', v_resposta)
   where id = v_resp;

  return json_build_object('acao', v_acao, 'citar', v_msg, 'responder', v_resposta,
                           'confirmar_ids', v_decid, 'repostar', v_rep, 'postar', v_postar);
end $$;

-- Só as edge functions (service_role) chamam (armadilha 10): o create or replace mantém a ACL.
