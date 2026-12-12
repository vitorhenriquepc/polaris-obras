-- 09/12: a aprovação pelo grupo do pós-venda passa a ser automática e entende pedido de lista.
--
-- Vitor (09/12): "eu pedi pra enviar as mensagens ali pra aprovar e não apareceu as mensagens
-- ... pra não precisar ficar entrando no sistema, conversar tudo ali no grupo de forma
-- inteligente automatizada".
--
-- O que aconteceu: a postagem no grupo era chamada à mão (§10 do CLAUDE.md, "Por enquanto ela
-- é chamada à mão: não há cron"). As 5 mensagens de 09/12 (dois avisos de geração baixa e três
-- resumos de novembro) nunca tinham ido ao grupo. Às 17h01 o Vitor escreveu "Aprovar todas"
-- sem responder a nenhuma mensagem, e o "todas" caiu na última lista, a de 07/12, já enviada:
-- a Isabela respondeu "já foi enviada" quinze vezes.
--
-- O que muda:
-- * a lista sai sozinha: cron aprovacao-grupo às :35, das 9h35 às 16h35, em dia útil, com o
--   que espera aprovação e não foi mostrado no grupo nos últimos 3 dias (o que ninguém decidiu
--   em 3 dias volta a aparecer). Desliga com config.aprovacao_grupo_auto = 0;
-- * pedir a lista no grupo ("lista", "o que tem pra aprovar?", "Isabela, manda as mensagens
--   para aprovar") faz a Isabela mandar tudo o que espera, com o texto de cada uma. O que foi
--   mandado há menos de 15 minutos não vai de novo: fica na lista com ↑;
-- * "ok todos" sem responder a nenhuma mensagem aprova o que espera e foi mostrado no grupo nos
--   últimos 3 dias. O que ainda não foi mostrado não é aprovado: vai ao grupo para ser lido.
--   Sem nada esperando, ela diz isso (e não "já foi enviada");
-- * o número vale o dia todo: a segunda lista do dia continua a contagem (6, 7...), e "ok 6"
--   acha a mensagem pelas listas do dia. A primeira lista do dia traz as instruções; as outras,
--   só o essencial;
-- * "ok todos", "ok 1 3" e "não 2" só valem escritos assim, sem mais nada na frase: "ok tudo
--   certo" e "não 2 dias atrás eu falei" são conversa, não decisão;
-- * mais jeitos de aprovar em cima da mensagem do cliente: "beleza, pode mandar", "aprovado,
--   pode enviar", "pode sim";
-- * a confirmação diz em que régua entra: depois das 17h, "na régua de amanhã (10/12)";
-- * uma postagem por vez (config.aprovacao_grupo_postando_em): o cron e o pedido de lista não
--   postam a mesma coisa duas vezes;
-- * mandar de novo o mesmo texto não torna a mensagem anterior "versão antiga".
--
-- Nada muda para o cliente: aprovar continua exigindo que o texto de agora seja o mostrado no
-- grupo, e só aprova quem está em config.aprovacao_grupo_pode.

insert into public.config (chave, valor) values
  ('aprovacao_grupo_auto', '1'),
  ('aprovacao_grupo_postando_em', '')
on conflict (chave) do nothing;

-- A mensagem pede a lista? "lista", "o que tem pra aprovar?", "Isabela, manda as mensagens
-- para aprovar", "tem algo pendente?". Conversa da equipe ("Lívia, você aprovou?", "manda o
-- boleto", "tem que aprovar o orçamento") não pede.
create or replace function public.aprovacao_grupo_pede_lista(p text)
returns boolean language plpgsql immutable set search_path = public as $$
declare
  v text;
  v_verbo constant text := '^(me )?(manda|mande|mandar|envia|envie|enviar|mostra|mostre|mostrar|lista|liste|listar|passa|passe|traz|traga|posta|poste|coloca|coloque|reenvia|reenvie|reenviar|repete|repita)\M';
begin
  v := regexp_replace(translate(lower(btrim(coalesce(p, ''))), 'áàâãäéèêëíìîïóòôõöúùûüç', 'aaaaaeeeeiiiiooooouuuuc'),
                      '\s+', ' ', 'g');
  -- sem a menção, o vocativo e as cortesias do começo
  v := regexp_replace(v, '^((@\S+|isabela|isa|ok|oi|ola|ei|e ai|bom dia|boa tarde|boa noite|por favor|por gentileza|pfv|pfvr|pf|pode|poderia|consegue|voce pode|vc pode|me)([[:space:],:;!.?-]+|$))+', '');
  v := btrim(regexp_replace(v, '[[:space:]?!.]+$', ''));
  if v = '' then return false; end if;
  -- a palavra sozinha
  if v ~ '^(a )?(lista|listar|liste|pendentes?|pendencias?|aprovacoes?( pendentes)?|mensagens?( pendentes?| (para|pra) (aprovar|aprovacao))|(o que|oque|oq) (falta|tem) (para|pra) aprovar|(o que|oque|oq) falta aprovar)$' then
    return true;
  end if;
  -- um pedido: "manda as mensagens para aprovar", "mostra as pendentes", "envia a lista de novo"
  if v ~ v_verbo and regexp_replace(v, v_verbo, '') ~ '(aprov|pendente|pendencia|esperando|aguardando|\mlista\M)' then
    return true;
  end if;
  -- uma pergunta: "o que tem para aprovar?", "tem algo pendente?", "quais estão esperando aprovação?"
  if v ~ '^(tem|temos|ha|quais|qual|o que|oque|oq|cade|quantas|quantos|ainda tem|falta|faltam|existe|existem|alguma|algum|algo)\M'
     and v !~ '^tem que\M'
     and v ~ '(aprov|pendente|pendencia|esperando|aguardando)' then
    return true;
  end if;
  return false;
end $$;

-- Uma postagem por vez. Pega a trava se estiver livre (ou presa há mais de 4 minutos, que é
-- mais do que uma postagem leva); solta com p_pegar = false.
create or replace function public.aprovacao_grupo_trava(p_pegar boolean default true)
returns boolean language plpgsql security definer set search_path = public as $$
declare v_ok boolean;
begin
  if not coalesce(p_pegar, true) then
    update public.config set valor = '' where chave = 'aprovacao_grupo_postando_em';
    return true;
  end if;
  update public.config set valor = to_char(now() at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')
   where chave = 'aprovacao_grupo_postando_em'
     and case when coalesce(valor, '') ~ '^\d{4}-\d{2}-\d{2}T'
              then valor::timestamptz < now() - interval '4 minutes'
              else true end
  returning true into v_ok;
  return coalesce(v_ok, false);
end $$;

-- O dia da próxima régua: hoje até as 17h de dia útil; depois, o próximo dia útil.
create or replace function public.aprovacao_grupo_dia_regua()
returns date language sql stable set search_path = public as $$
  select public.proximo_dia_util(case when (now() at time zone 'America/Sao_Paulo')::time >= time '17:00'
                                      then (now() at time zone 'America/Sao_Paulo')::date + 1
                                      else (now() at time zone 'America/Sao_Paulo')::date end)
$$;

-- "de hoje", "de amanhã (10/12)", "de segunda (14/12)"
create or replace function public.aprovacao_grupo_dia_txt(p date)
returns text language sql stable set search_path = public as $$
  select case when p = (now() at time zone 'America/Sao_Paulo')::date then 'de hoje'
              when p = (now() at time zone 'America/Sao_Paulo')::date + 1 then 'de amanhã (' || to_char(p, 'DD/MM') || ')'
              else 'de ' || (array['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'])[extract(dow from p)::int + 1]
                   || ' (' || to_char(p, 'DD/MM') || ')' end
$$;

-- O que postar. Só lê.
--   'novas' (o horário automático): o que espera aprovação e não foi mostrado no grupo nos
--           últimos 3 dias; a lista e uma mensagem por item, com menção à pós-venda;
--   'todas' (alguém pediu a lista no grupo): tudo o que espera; o que foi mandado há menos de
--           15 minutos fica na lista com ↑ e não vai de novo;
--   'itens' (texto ajustado): a versão nova de cada um, no mesmo número, respondendo à anterior.
-- O número vale o dia todo (horário de Brasília): quem já tem número hoje fica com ele, e os
-- novos continuam a contagem. A primeira lista do dia traz as instruções.
create or replace function public.aprovacao_grupo_montar(p_modo text default 'novas', p_itens bigint[] default null)
returns json language plpgsql stable security definer set search_path = public as $$
declare
  v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
  v_itens jsonb := '[]'::jsonb;
  v_linhas text[] := '{}';
  v_sel bigint[] := '{}';
  v_num int[] := '{}';
  v_vai boolean[] := '{}';
  v_prox int;
  v_ate int;
  v_n int := 0;
  v_total int;
  v_ja int := 0;
  v_primeira boolean;
  v_ped json;
  v_pordia text;
  v_resumo boolean := false;
  v_cab text;
  r record;
  i int;
begin
  if coalesce(p_modo, '') not in ('novas', 'todas', 'itens') then
    raise exception 'aprovacao_grupo_montar: modo "%" não existe (novas, todas, itens)', p_modo;
  end if;

  if p_modo = 'itens' then
    for r in
      select c.id, g.lote, g.ordem, g.zapi_message_id,
             greatest((select max(g2.ordem) from public.aprovacao_grupo g2 where g2.lote = g.lote and g2.tipo = 'pedido'),
                      (select l.ordem from public.aprovacao_grupo l where l.id = g.lote)) as total
        from public.regua_contatos c
        join lateral (select * from public.aprovacao_grupo g
                       where g.tipo = 'pedido' and c.id = any(g.regua_ids)
                       order by g.id desc limit 1) g on true
       where c.id = any(coalesce(p_itens, '{}')) and c.status = 'pendente' and c.status_aprovacao = 'aguardando'
       order by g.ordem
    loop
      v_ped := public.aprovacao_grupo_pedido_texto(r.id, coalesce(r.ordem, 1),
                 greatest(coalesce(r.total, 1), coalesce(r.ordem, 1)), true);
      v_itens := v_itens || jsonb_build_array(jsonb_build_object(
        'regua_id', r.id, 'ordem', r.ordem, 'lote', r.lote, 'responder_a', r.zapi_message_id,
        'texto_pedido', v_ped->>'texto_pedido', 'texto_cliente', v_ped->>'texto_cliente'));
    end loop;
    return json_build_object('modo', 'itens', 'itens', v_itens);
  end if;

  v_primeira := not exists (select 1 from public.aprovacao_grupo l
                             where l.tipo = 'lista' and (l.postado_em at time zone 'America/Sao_Paulo')::date = v_hoje);
  -- o maior número já usado hoje (na lista ou num pedido)
  select greatest(
           coalesce((select max(l.ordem) from public.aprovacao_grupo l
                      where l.tipo = 'lista' and (l.postado_em at time zone 'America/Sao_Paulo')::date = v_hoje), 0),
           coalesce((select max(g.ordem) from public.aprovacao_grupo g
                       join public.aprovacao_grupo l on l.id = g.lote and l.tipo = 'lista'
                      where g.tipo = 'pedido' and (l.postado_em at time zone 'America/Sao_Paulo')::date = v_hoje), 0))
    into v_prox;

  for r in
    select q.* from (
      select c.id, o.cliente, m.nome as nome_modelo, coalesce(m.envio_proprio, false) as envio_proprio,
             c.data_programada,
             (select g.ordem from public.aprovacao_grupo g
                join public.aprovacao_grupo l on l.id = g.lote and l.tipo = 'lista'
               where g.tipo = 'pedido' and c.id = any(g.regua_ids)
                 and (l.postado_em at time zone 'America/Sao_Paulo')::date = v_hoje
               order by g.id desc limit 1) as num_hoje,
             (select max(g.postado_em) from public.aprovacao_grupo g
               where g.tipo = 'pedido' and c.id = any(g.regua_ids) and g.substituido_em is null) as mostrada_em
        from public.regua_contatos c
        join public.regua_modelos m on m.codigo = c.modelo
        join public.obras o on o.id = c.obra_id
       where m.precisa_aprovacao and c.status = 'pendente' and c.status_aprovacao = 'aguardando'
         and c.data_limite >= current_date) q
     where p_modo = 'todas' or q.mostrada_em is null or q.mostrada_em < now() - interval '3 days'
     order by (q.num_hoje is null), q.num_hoje, q.nome_modelo, q.data_programada, q.cliente, q.id
  loop
    if r.num_hoje is not null then
      i := r.num_hoje;
    else
      v_n := v_n + 1;
      i := v_prox + v_n;
    end if;
    v_sel := v_sel || r.id;
    v_num := v_num || i;
    v_vai := v_vai || (p_modo = 'novas' or r.mostrada_em is null or r.mostrada_em < now() - interval '15 minutes');
    v_resumo := v_resumo or r.envio_proprio;
    v_linhas := v_linhas || (i || '. ' || public.aprovacao_grupo_nome(r.cliente) || ' — ' || r.nome_modelo);
  end loop;

  v_total := cardinality(v_sel);
  if v_total = 0 then
    return json_build_object('modo', p_modo, 'total', 0, 'itens', '[]'::json);
  end if;
  select max(x) into v_ate from unnest(v_num) x;

  for i in 1 .. v_total loop
    if v_vai[i] then
      v_ped := public.aprovacao_grupo_pedido_texto(v_sel[i], v_num[i], v_ate, false);
      v_itens := v_itens || jsonb_build_array(jsonb_build_object(
        'regua_id', v_sel[i], 'ordem', v_num[i],
        'texto_pedido', v_ped->>'texto_pedido', 'texto_cliente', v_ped->>'texto_cliente'));
    else
      v_ja := v_ja + 1;
      v_linhas[i] := v_linhas[i] || ' ↑';
    end if;
  end loop;

  v_pordia := coalesce((select valor from public.config where chave = 'regua_por_dia'), '12');
  if p_modo = 'novas' and not v_primeira then
    v_cab := '📝 *Mais ' || v_total || ' para aprovar*';
  else
    v_cab := '📝 *' || v_total || case when v_total = 1 then ' mensagem esperando' else ' mensagens esperando' end || ' aprovação*';
  end if;
  v_cab := v_cab || E'\n\n';
  if v_primeira then
    v_cab := v_cab || 'Mando cada uma logo abaixo, com o texto que o cliente vai ler. Para decidir, responda em cima dela:'
      || E'\n• *ok*: pode mandar'
      || E'\n• *não* (e o motivo, se quiser): não vai'
      || E'\n• *texto:* e o texto novo: eu mostro a versão nova para o ok'
      || E'\n\nPara várias de uma vez: *ok todos* (aprova todas as que já vieram para cá), *ok 1 3 5* ou *ok 1 a 10*. '
      || 'Escreva *lista* quando quiser que eu mande de novo o que está esperando.'
      || E'\nQuem aprova por aqui: ' || public.aprovacao_grupo_quem() || '. O aprovado entra na régua das 17h, que manda até '
      || v_pordia || ' por dia' || case when v_resumo then ' (o resumo do mês sai às 9h)' else '' end || '.';
  elsif v_ja = 0 then
    v_cab := v_cab || case when v_total = 1 then 'Mando logo abaixo.' else 'Mando cada uma logo abaixo.' end
      || ' Responda em cima com *ok*, *não* ou *texto:*; *ok todos* aprova todas as que já vieram para cá.';
  elsif v_ja = v_total then
    v_cab := v_cab || 'Acabaram de vir, logo acima (↑). Responda em cima com *ok*, *não* ou *texto:*; '
      || '*ok todos* aprova todas as que já vieram para cá.';
  else
    v_cab := v_cab || 'Mando de novo logo abaixo as que não vieram agora há pouco (as com ↑ estão logo acima). '
      || 'Responda em cima com *ok*, *não* ou *texto:*; *ok todos* aprova todas as que já vieram para cá.';
  end if;
  v_cab := v_cab || E'\n\n' || array_to_string(v_linhas, E'\n');

  return json_build_object(
    'modo', p_modo, 'primeira', v_primeira, 'total', v_total, 'ate', v_ate, 'ja_mostradas', v_ja,
    'mencionar', case when p_modo = 'novas' then
                   (select e.telefone from public.equipe e
                     where e.ativo and e.resp_posvenda and e.telefone is not null order by e.nome limit 1) end,
    'regua_ids', to_json(v_sel),
    'cabecalho', v_cab,
    'itens', v_itens);
end $$;

-- A de 07/12 continua respondendo: sem itens, 'novas'; com itens, a versão nova.
create or replace function public.aprovacao_grupo_preparar(p_itens bigint[] default null)
returns json language sql stable security definer set search_path = public as $$
  select public.aprovacao_grupo_montar(case when p_itens is null then 'novas' else 'itens' end, p_itens)
$$;

-- Guarda o que foi postado (o id que a Z-API devolveu). Pedido novo com outro texto troca o
-- anterior ("versão antiga"); com o mesmo texto, os dois continuam valendo. Na lista, p_ordem
-- é o maior número dela (o número vale o dia todo).
create or replace function public.aprovacao_grupo_registrar(p_tipo text, p_message_id text, p_regua_ids bigint[],
                                                            p_lote bigint default null, p_ordem int default null,
                                                            p_texto text default null)
returns bigint language plpgsql security definer set search_path = public as $$
declare v_id bigint;
begin
  if nullif(p_message_id, '') is null then return null; end if;
  if p_tipo = 'pedido' then
    update public.aprovacao_grupo set substituido_em = now()
     where tipo = 'pedido' and substituido_em is null and regua_ids && coalesce(p_regua_ids, '{}')
       and texto_cliente is distinct from p_texto;
  end if;
  insert into public.aprovacao_grupo (zapi_message_id, tipo, lote, ordem, regua_ids, texto_cliente)
  values (p_message_id, p_tipo, p_lote, p_ordem, coalesce(p_regua_ids, '{}'), p_texto)
  on conflict (zapi_message_id) do nothing
  returning id into v_id;
  return v_id;
end $$;

-- Quando sai o que acabou de ser aprovado. Depois das 17h, a régua é a do próximo dia útil.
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
  v_dia := public.aprovacao_grupo_dia_regua();
  if v.quando > v_dia then
    return 'Entra na régua a partir de ' || to_char(v.quando, 'DD/MM') || ', às 17h.';
  end if;
  v_pordia := coalesce((select valor from public.config where chave = 'regua_por_dia'), '12');
  select q.n into v_pos
    from (select f.id, row_number() over (order by c.data_programada, f.id) as n
            from public.regua_fila(500) f join public.regua_contatos c on c.id = f.id
           where f.bloqueio is null) q
   where q.id = p_id;
  if v_pos is null then return 'Entra na régua ' || public.aprovacao_grupo_dia_txt(v_dia) || ', às 17h.'; end if;
  return 'Na fila da régua ' || public.aprovacao_grupo_dia_txt(v_dia) || ', é a ' || v_pos || 'ª; a régua manda '
         || v_pordia || ' por dia, às 17h.';
end $$;

-- Lê uma mensagem do grupo do pós-venda (o corpo que a Z-API mandou ao webhook), decide
-- e devolve o que responder. Conversa normal do grupo volta como 'conversa' e não é gravada.
-- Devolve 'postar' ('novas' ou 'todas') quando é para a edge function mandar a lista.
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
                  'aprova', 'aprovo', 'aprovado', 'aprovada', 'aprovar', 'pode sim', 'pode mandar sim', 'manda sim')
        or v_cmd ~ '^(ok|sim|aprovado|aprovada|aprovo|certo|beleza|blz|perfeito|show|tudo certo)[, ]+(pode )?(mandar|manda|mande|enviar|envia|ir|seguir)( sim)?$' then
    v_acao := 'aprovar';
  elsif v_cmd ~ ('^(ok|aprova|aprovo|aprovado|aprovados|aprovadas|aprovar)\s+' || c_nums) then
    v_acao := 'aprovar';
    v_resto := regexp_replace(v_cmd, '^(ok|aprova|aprovo|aprovado|aprovados|aprovadas|aprovar)\s+', '');
  elsif v_cmd ~ '^(ok|aprova|aprovo|aprovado|aprovados|aprovadas|aprovar|pode aprovar|pode mandar|pode enviar|manda|mande|mandar|envia|envie|enviar)\s+(todos|todas|tudo)( as mensagens| elas| eles)?$'
        or v_cmd ~ '^(todos|todas|tudo)\s+(ok|aprovad[oa]s?|pode mandar|pode ir|pode enviar)$' then
    v_acao := 'aprovar';
    v_resto := 'todos';
  elsif v_cmd in ('nao', 'nao manda', 'nao mandar', 'nao envia', 'nao enviar', 'nao precisa',
                  'recusa', 'recusado', 'recusada', 'recusar', '❌') then
    v_acao := 'recusar';
  elsif v_cmd ~ ('^(nao|recusa|recusar|recusado|recusada)\s+' || c_nums) then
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

  -- Pedido de lista ("lista", "o que tem pra aprovar?"). Em cima da mensagem de um cliente ou
  -- de uma confirmação, vale o que a resposta diz sobre ela, não isto.
  if v_acao is null and coalesce(v_alvo.tipo, '') not in ('pedido', 'confirmacao')
     and public.aprovacao_grupo_pede_lista(v_raw) then
    v_acao := 'listar';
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

  if v_alvo.id is null then
    -- respondeu a outra mensagem do grupo (o aviso das 8h, por exemplo): não é com a Isabela.
    -- O comando fica registrado (só ele, não a conversa), para conferir o que a Z-API manda.
    if v_ref is not null then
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
  elsif v_sem_ref or (v_alvo.tipo = 'lista' and cardinality(v_nums) > 0) then
    -- número da lista: vale o dia da lista respondida (ou da última, sem citar)
    if v_alvo.tipo = 'lista' then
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

-- Só as edge functions (service_role) chamam. Dois revokes (armadilha 10).
do $g$
declare f text;
begin
  foreach f in array array[
    'public.aprovacao_grupo_pede_lista(text)', 'public.aprovacao_grupo_trava(boolean)',
    'public.aprovacao_grupo_dia_regua()', 'public.aprovacao_grupo_dia_txt(date)',
    'public.aprovacao_grupo_montar(text, bigint[])', 'public.aprovacao_grupo_preparar(bigint[])',
    'public.aprovacao_grupo_registrar(text, text, bigint[], bigint, integer, text)',
    'public.aprovacao_grupo_quando(bigint)', 'public.aprovacao_grupo_responder(jsonb)']
  loop
    execute format('revoke execute on function %s from public', f);
    execute format('revoke execute on function %s from anon', f);
    execute format('revoke execute on function %s from authenticated', f);
    execute format('grant execute on function %s to service_role', f);
  end loop;
end $g$;

-- O horário automático (aplicado depois da edge function aprovacao-grupo v2): às :35, das 9h35
-- às 16h35, em dia útil. Depois do resumo das 9h e das mensagens da IA das 10h20, e antes da
-- régua das 17h. Pelo cron_registrar (armadilha 55): refazer é seguro, porque a lista só leva
-- o que ainda não foi mostrado e uma postagem espera a outra.
--
-- select cron.schedule('aprovacao-grupo', '35 12-19 * * 1-5', $cron$
-- select public.cron_registrar('aprovacao-grupo', (
--   net.http_post(
--     url := 'https://dakubhcgohiwzyqiegqf.supabase.co/functions/v1/aprovacao-grupo',
--     headers := jsonb_build_object('Content-Type','application/json'),
--     body := jsonb_build_object('token',(select valor from config where chave='cron_token'),'modo','novas','auto',true),
--     timeout_milliseconds := 160000)
-- ))
-- where public.hoje_e_dia_util();
-- $cron$);
