-- =====================================================================
-- A Isabela responde no grupo do pós-venda (10/12/2026)
-- =====================================================================
-- Pedido do Vitor (10/12): "Eu quero implementar ao máximo esse agente de IA, o quanto antes, que
-- ele seja completo e eficiente, pode fazer todas as etapas. Qualquer pessoa no grupo pode perguntar
-- para ela, mas aprovações somente de mim e do pós-venda. Pode chamar ela como Isabela. Pode gravar
-- mensagem no grupo. Vamos seguir sua sugestão no ponto 4" (o modelo mais certeiro primeiro).
--
-- Até aqui a Isabela só entendia, no grupo do pós-venda, os comandos de aprovação ("ok 3", "lista"),
-- e o resto da conversa nem era gravado. Agora:
--   * toda mensagem do grupo fica em grupo_posvenda_mensagens (só este grupo; senha mascarada);
--   * quem chama a Isabela ("Isabela, como está a usina do Edilson?", ", Isabela?" no fim, @ ou
--     respondendo a uma resposta dela) recebe a resposta no grupo. Quem responde é a edge function
--     isabela-grupo, que consulta o banco pelas ferramentas abaixo (isabela_t_*), todas só de leitura;
--   * ações (anotar a causa de uma usina, segurar uma mensagem da régua, fechar uma espera, anotar na
--     obra, pôr o telefone da indicação, marcar Google ou brinde) viram PROPOSTA (isabela_acao) e só
--     acontecem com o "sim" de quem está em config.aprovacao_grupo_pode (o Vitor e a pós-venda), em
--     cima da proposta ou logo depois dela. Executa com o acesso de quem confirmou (o e-mail da equipe
--     em usuarios_autorizados), pelas mesmas funções da tela;
--   * mensagem para cliente vira rascunho na régua (modelo isabela_rascunho, aguardando) e passa pela
--     aprovação do grupo, como as da IA hoje. Nada vai ao cliente sem aprovação (regra 3.5);
--   * cada pergunta fica em isabela_conversa (resposta, ferramentas usadas, tokens, custo, números
--     barrados pela conferência da regra 3.1). Nada se apaga (regra 3.6).
-- Liga com config.isabela_grupo_ativo = 1 (nasce em 0: grava a conversa, não responde).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Auxiliares de formato (data e hora de Brasília, telefone)
-- ---------------------------------------------------------------------
create or replace function public.isabela_norm(p text) returns text
language sql immutable as $f$
  select btrim(regexp_replace(translate(lower(coalesce(p, '')),
           'áàâãäéèêëíìîïóòôõöúùûüç', 'aaaaaeeeeiiiiooooouuuuc'), '\s+', ' ', 'g'))
$f$;

create or replace function public.isabela_quando(p timestamptz) returns text
language sql stable as $f$
  select to_char(p at time zone 'America/Sao_Paulo', 'DD/MM/YYYY HH24:MI')
$f$;

create or replace function public.isabela_dia(p date) returns text
language sql immutable as $f$
  select to_char(p, 'DD/MM/YYYY')
$f$;

create or replace function public.isabela_fone(p text) returns text
language sql immutable as $f$
  select case
           when length(d) = 11 then '(' || substr(d, 1, 2) || ') ' || substr(d, 3, 5) || '-' || substr(d, 8, 4)
           when length(d) = 10 then '(' || substr(d, 1, 2) || ') ' || substr(d, 3, 4) || '-' || substr(d, 7, 4)
           else nullif(d, '') end
    from (select case when length(x) in (12, 13) and x like '55%' then substr(x, 3) else x end as d
            from (select regexp_replace(coalesce(p, ''), '\D', '', 'g') as x) a) b
$f$;

create or replace function public.isabela_parse_data(p text) returns date
language plpgsql stable as $f$
declare
  t text := btrim(coalesce(p, ''));
  v_ano int := extract(year from (now() at time zone 'America/Sao_Paulo'))::int;
begin
  if t = '' then return null; end if;
  if t ~ '^\d{4}-\d{1,2}-\d{1,2}$' then return t::date; end if;
  if t ~ '^\d{1,2}/\d{1,2}/\d{4}$' then return to_date(t, 'DD/MM/YYYY'); end if;
  if t ~ '^\d{1,2}/\d{1,2}$' then return to_date(t || '/' || v_ano, 'DD/MM/YYYY'); end if;
  return null;
exception when others then
  return null;
end $f$;

-- ---------------------------------------------------------------------
-- 2. Tabelas
-- ---------------------------------------------------------------------
create table if not exists public.grupo_posvenda_mensagens (
  id              bigserial primary key,
  zapi_message_id text unique,
  referencia      text,                 -- referenceMessageId: a mensagem respondida
  recebida_em     timestamptz not null default now(),
  de_isabela      boolean not null default false,   -- fromMe: saiu pelo número da Isabela
  fone            text,
  equipe_id       uuid references public.equipe(id),
  quem            text,
  tipo            text not null default 'texto',    -- texto, imagem, audio, documento, video, figurinha, reacao, outro
  texto           text,
  editada_em      timestamptz,
  chamou_isabela  boolean not null default false,
  payload         jsonb
);
create index if not exists grupo_posvenda_mensagens_quando on public.grupo_posvenda_mensagens (recebida_em desc);
create index if not exists grupo_posvenda_mensagens_ref on public.grupo_posvenda_mensagens (referencia);

create table if not exists public.isabela_conversa (
  id                   bigserial primary key,
  pergunta_msg_id      text unique,     -- nula na simulação
  pergunta             text not null,
  quem                 text,
  fone                 text,
  equipe_id            uuid references public.equipe(id),
  referencia           text,
  criada_em            timestamptz not null default now(),
  respondida_em        timestamptz,
  resposta             text,
  resposta_msg_id      text,
  ferramentas          jsonb not null default '[]'::jsonb,
  rodadas              int,
  modelo               text,
  tokens_entrada       int,
  tokens_saida         int,
  tokens_cache_lido    int,
  tokens_cache_gravado int,
  custo_usd            numeric(10,4),
  numeros_barrados     text[],
  erro                 text,
  simulada             boolean not null default false
);
create index if not exists isabela_conversa_resposta on public.isabela_conversa (resposta_msg_id);
create index if not exists isabela_conversa_quando on public.isabela_conversa (criada_em desc);

create table if not exists public.isabela_acao (
  id               bigserial primary key,
  conversa_id      bigint references public.isabela_conversa(id),
  tipo             text not null check (tipo in ('anotar_causa', 'segurar_mensagem', 'fechar_espera', 'anotar_obra',
                                                 'indicacao_telefone', 'marcar_google', 'brinde_entregue')),
  args             jsonb not null,
  descricao        text not null,       -- o que a pessoa leu antes de confirmar
  pedida_por       text,
  pedida_fone      text,
  status           text not null default 'proposta'
                   check (status in ('proposta', 'feita', 'cancelada', 'expirada', 'erro')),
  proposta_msg_id  text,                -- a mensagem da Isabela com a proposta
  postada_em       timestamptz,
  criada_em        timestamptz not null default now(),
  expira_em        timestamptz not null default now() + interval '2 hours',
  decidida_em      timestamptz,
  decidida_por     text,
  decidida_msg_id  text,
  resultado        jsonb
);
create index if not exists isabela_acao_msg on public.isabela_acao (proposta_msg_id);
create index if not exists isabela_acao_conversa on public.isabela_acao (conversa_id);

alter table public.grupo_posvenda_mensagens enable row level security;
alter table public.isabela_conversa enable row level security;
alter table public.isabela_acao enable row level security;
create policy ler_autorizado on public.grupo_posvenda_mensagens for select to authenticated using (public.is_autorizado());
create policy ler_autorizado on public.isabela_conversa for select to authenticated using (public.is_autorizado());
create policy ler_autorizado on public.isabela_acao for select to authenticated using (public.is_autorizado());
revoke all on public.grupo_posvenda_mensagens, public.isabela_conversa, public.isabela_acao from anon;
revoke insert, update, delete on public.grupo_posvenda_mensagens, public.isabela_conversa, public.isabela_acao from authenticated;
grant select on public.grupo_posvenda_mensagens, public.isabela_conversa, public.isabela_acao to authenticated;

-- ---------------------------------------------------------------------
-- 3. Parâmetros e o modelo da régua para o rascunho
-- ---------------------------------------------------------------------
insert into public.config (chave, valor) values
  ('isabela_grupo_ativo', '0'),             -- responde no grupo (0: só grava a conversa)
  ('isabela_grupo_gravar', '1'),            -- grava as mensagens do grupo do pós-venda
  ('isabela_grupo_modelo', 'claude-opus-5-5'),
  ('isabela_grupo_esforco', 'medium'),
  ('isabela_grupo_max_dia', '80'),          -- perguntas por dia; passou disso, ela avisa e para
  ('isabela_fone', '5518996906474')         -- para reconhecer a menção com @ (o LID vem do /device)
on conflict (chave) do nothing;

insert into public.regua_modelos (codigo, nome, icone, dia, tipo, condicao, texto, ativo, ordem, janela_dias,
                                  precisa_aprovacao, gerado_por_ia, repetivel, envio_proprio)
values ('isabela_rascunho', 'Mensagem pedida à Isabela no grupo do pós-venda', '💬', 0, 'da', 'sempre', '{texto_custom}',
        true, 96, 3, true, true, true, false)
on conflict (codigo) do nothing;

-- ---------------------------------------------------------------------
-- 4. Quem chamou a Isabela
-- ---------------------------------------------------------------------
-- Chamada é: o nome no começo ("Isabela, ...", "Oi Isabela", "Bom dia, Isabela!"), o nome no fim
-- (", Isabela?"), a menção com @ ou responder a uma resposta ou proposta dela. Em cima das outras
-- mensagens dela (a lista, o pedido de aprovação, o aviso das 8h) só a pergunta (com "?") conta: o
-- comentário para outra pessoa não é com ela. Cortesia ("valeu", "obrigada") não chama.
-- Em cima da mensagem dela, quem começa chamando outra pessoa da equipe ("Vitor, ...") não fala com ela.
create or replace function public.isabela_grupo_chamada(p_texto text, p_ref text)
returns boolean language plpgsql stable security definer set search_path = public as $f$
declare
  v_n      text := public.isabela_norm(p_texto);
  v_fone   text := (select valor from public.config where chave = 'isabela_fone');
  v_lid    text := (select valor from public.config where chave = 'isabela_lid');
  c_ini    constant text := '^(@\S+\s+)?((oi|ola|ei|opa|e ai|bom dia|boa tarde|boa noite)\s*[,!.]?\s+)?(isabela|isa)\M';
  c_fim    constant text := ',\s*(isabela|isa)\s*[?!.]*\s*$';
  v_resto  text;
  v_agente boolean;
  v_dela   boolean;
begin
  if v_n = '' then return false; end if;
  if (coalesce(v_fone, '') <> '' and p_texto ~ ('@' || v_fone))
     or (coalesce(v_lid, '') <> '' and p_texto ~ ('@' || v_lid)) then
    return true;
  end if;
  v_resto := btrim(regexp_replace(regexp_replace(v_n, c_ini || '[[:space:],:!.]*', ''), c_fim, ''));
  if v_n ~ c_ini or v_n ~ c_fim then
    return v_resto = '' or p_texto ~ '\?' or not public.msg_trivial(v_resto);
  end if;
  if p_ref is null then return false; end if;
  v_agente := exists (select 1 from public.isabela_conversa where resposta_msg_id = p_ref)
           or exists (select 1 from public.isabela_acao where proposta_msg_id = p_ref);
  v_dela := v_agente
         or exists (select 1 from public.grupo_posvenda_mensagens where zapi_message_id = p_ref and de_isabela)
         or exists (select 1 from public.aprovacao_grupo where zapi_message_id = p_ref);
  if not v_dela then return false; end if;
  if exists (select 1 from public.equipe e
              where e.ativo and length(public.isabela_norm(split_part(btrim(e.nome), ' ', 1))) >= 3
                and v_n ~ ('^' || public.isabela_norm(split_part(btrim(e.nome), ' ', 1)) || '\M')) then
    return false;
  end if;
  if public.msg_trivial(v_resto) then return false; end if;
  return v_agente or p_texto ~ '\?';
end $f$;

-- ---------------------------------------------------------------------
-- 5. Gravar cada mensagem do grupo e dizer o caminho dela
-- ---------------------------------------------------------------------
-- rota: 'acao' (é o "sim"/"não" a uma proposta da Isabela), 'repetida' (a Z-API entregou de novo ou
-- é edição) ou 'normal' (segue para a aprovação; se 'chamou', e a aprovação disser que é conversa,
-- vai para a Isabela responder).
-- O "sim" solto (sem responder em cima) vale para a última proposta, se ela é a última mensagem da
-- Isabela no grupo e tem até 15 minutos, e só de quem confirma ou de quem pediu.
create or replace function public.grupo_posvenda_gravar(p jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_msg    text := nullif(coalesce(p->>'messageId', p->>'id'), '');
  v_ref    text := nullif(p->>'referenceMessageId', '');
  v_eu     boolean := coalesce(p->>'fromMe', 'false') = 'true';
  v_fone   text := nullif(coalesce(p->>'participantPhone', p->>'senderPhone'), '');
  v_tipo   text := 'texto';
  v_txt    text;
  v_membro json;
  v_equipe uuid;
  v_quem   text;
  v_pode   boolean := false;
  v_id     bigint;
  v_novo   boolean;
  v_chamou boolean := false;
  v_rota   text := 'normal';
  v_prop   text;
  v_post   timestamptz;
  v_dec    text;
  v_cmd    text;
  v_pal    int;
  c_sim    constant text := '^(sim|ok|okay|okk|pode|confirmo|confirmado|confirma|isso|faz|faca|manda|beleza|blz|certo|perfeito|aprovado|aprova|fechado)\M';
  c_nao    constant text := '^(nao|cancela|cancelar|cancele|deixa|esquece|para|pare|melhor nao)\M';
  c_sim_solto constant text := '^(sim|pode|confirmo|confirmado|faz|faca|isso mesmo)\M';
  c_nao_solto constant text := '^(cancela|cancelar|cancele|nao precisa|nao faz|nao faca|deixa pra la|esquece|melhor nao)\M';
begin
  if p ? 'reaction' then
    v_tipo := 'reacao';
    v_ref := nullif(p#>>'{reaction,referencedMessage,messageId}', '');
    v_txt := coalesce(p#>>'{reaction,value}', '');
  else
    v_txt := coalesce(p#>>'{text,message}', case when jsonb_typeof(p->'text') = 'string' then p->>'text' end,
                      p#>>'{message,text}');
    if v_txt is null then
      if p ? 'image' then v_tipo := 'imagem'; v_txt := p#>>'{image,caption}';
      elsif p ? 'audio' then v_tipo := 'audio';
      elsif p ? 'document' then v_tipo := 'documento'; v_txt := coalesce(p#>>'{document,caption}', p#>>'{document,fileName}');
      elsif p ? 'video' then v_tipo := 'video'; v_txt := p#>>'{video,caption}';
      elsif p ? 'sticker' then v_tipo := 'figurinha';
      else v_tipo := 'outro';
      end if;
    end if;
  end if;
  v_txt := public.mascarar_credenciais(v_txt);

  if v_eu then
    v_quem := 'Isabela';
  else
    v_membro := public.equipe_por_fone(v_fone);
    v_equipe := nullif(v_membro->>'id', '')::uuid;
    v_quem := coalesce(v_membro->>'nome', nullif(p->>'senderName', ''), v_fone);
    v_pode := v_equipe is not null and public.aprovacao_grupo_pode(v_equipe);
  end if;

  if not v_eu and v_tipo = 'texto' and coalesce(v_txt, '') !~ '\?' then
    v_cmd := public.isabela_norm(v_txt);
    v_cmd := regexp_replace(v_cmd, '^(@\S+|isabela|isa)\s*[,:]?\s*', '');
    v_cmd := btrim(regexp_replace(regexp_replace(v_cmd, '[,;:.!✅👍]+', ' ', 'g'), '\s+', ' ', 'g'));
    v_pal := coalesce(array_length(string_to_array(v_cmd, ' '), 1), 0);
    if v_ref is not null then
      select a.proposta_msg_id into v_prop from public.isabela_acao a where a.proposta_msg_id = v_ref limit 1;
      if v_prop is not null and v_pal between 1 and 6 then
        v_dec := case when v_cmd ~ c_nao then 'nao' when v_cmd ~ c_sim then 'sim' end;
      end if;
      if v_dec is null then v_prop := null; end if;
    elsif v_pal between 1 and 5 and (v_cmd ~ c_sim_solto or v_cmd ~ c_nao_solto) then
      select a.proposta_msg_id, a.postada_em into v_prop, v_post
        from public.isabela_acao a
       where a.status = 'proposta' and a.proposta_msg_id is not null and a.postada_em > now() - interval '15 minutes'
       order by a.postada_em desc limit 1;
      if v_prop is not null
         and not exists (select 1 from public.grupo_posvenda_mensagens m
                          where m.de_isabela and m.tipo <> 'reacao' and m.recebida_em > v_post + interval '5 seconds'
                            and m.zapi_message_id is distinct from v_prop)
         and (v_pode or exists (select 1 from public.isabela_acao a
                                 where a.proposta_msg_id = v_prop
                                   and public.fone_nucleo(a.pedida_fone) = public.fone_nucleo(v_fone))) then
        v_dec := case when v_cmd ~ c_nao_solto then 'nao' else 'sim' end;
      else
        v_prop := null;
      end if;
    end if;
    if v_dec is not null then v_rota := 'acao'; end if;
  end if;

  if not v_eu and v_rota = 'normal' and v_tipo <> 'reacao' then
    v_chamou := public.isabela_grupo_chamada(v_txt, v_ref);
  end if;

  insert into public.grupo_posvenda_mensagens (zapi_message_id, referencia, de_isabela, fone, equipe_id, quem, tipo,
                                               texto, chamou_isabela, payload)
  values (v_msg, v_ref, v_eu, v_fone, v_equipe, v_quem, v_tipo, v_txt, v_chamou or v_rota = 'acao', p)
  on conflict (zapi_message_id) do update
     set texto = excluded.texto,
         editada_em = case when excluded.texto is distinct from public.grupo_posvenda_mensagens.texto then now()
                           else public.grupo_posvenda_mensagens.editada_em end
  returning id, (xmax::text = '0') into v_id, v_novo;

  if not v_novo then
    return jsonb_build_object('id', v_id, 'novo', false, 'rota', 'repetida');
  end if;
  return jsonb_build_object('id', v_id, 'novo', true, 'rota', v_rota, 'proposta_msg_id', v_prop, 'decisao', v_dec,
                            'chamou', v_chamou, 'quem', v_quem, 'pode_aprovar', v_pode, 'de_isabela', v_eu);
end $f$;

-- ---------------------------------------------------------------------
-- 6. A conversa: abrir (com a trava de repetida e o teto do dia), contexto e fechar
-- ---------------------------------------------------------------------
create or replace function public.isabela_grupo_contexto(p_conversa bigint)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  c       public.isabela_conversa%rowtype;
  v_hoje  date := (now() at time zone 'America/Sao_Paulo')::date;
  v_dias  text[] := array['domingo', 'segunda-feira', 'terça-feira', 'quarta-feira', 'quinta-feira', 'sexta-feira', 'sábado'];
  v_ate   timestamptz;
  v_ref   jsonb;
  v_extra jsonb;
  v_ag    public.aprovacao_grupo%rowtype;
  v_conv  jsonb;
  v_quem  jsonb;
  v_acoes jsonb;
begin
  select * into c from public.isabela_conversa where id = p_conversa;
  if not found then return jsonb_build_object('erro', 'conversa não encontrada'); end if;
  v_ate := coalesce((select recebida_em from public.grupo_posvenda_mensagens where zapi_message_id = c.pergunta_msg_id),
                    c.criada_em);

  select jsonb_strip_nulls(jsonb_build_object(
           'nome', e.nome, 'papel', e.papel,
           'funcao', nullif(concat_ws(', ', case when e.resp_posvenda then 'pós-venda' end,
                                            case when e.resp_alertas then 'alertas (dono da empresa)' end), ''),
           'pode_confirmar_acoes', public.aprovacao_grupo_pode(e.id)))
    into v_quem from public.equipe e where e.id = c.equipe_id;
  if v_quem is null then
    v_quem := jsonb_build_object('nome', coalesce(c.quem, 'não identificado'), 'pode_confirmar_acoes', false,
                                 'observacao', 'número fora do cadastro da equipe');
  end if;

  if c.referencia is not null then
    select jsonb_strip_nulls(jsonb_build_object(
             'quem', case when m.de_isabela then 'Isabela' else m.quem end,
             'hora', public.isabela_quando(m.recebida_em), 'texto', left(m.texto, 1500)))
      into v_ref from public.grupo_posvenda_mensagens m where m.zapi_message_id = c.referencia;
    select * into v_ag from public.aprovacao_grupo where zapi_message_id = c.referencia;
    if found then
      v_ref := coalesce(v_ref, jsonb_build_object('quem', 'Isabela', 'hora', public.isabela_quando(v_ag.postado_em)))
        || jsonb_strip_nulls(jsonb_build_object(
             'tipo', case v_ag.tipo when 'pedido' then 'pedido de aprovação de uma mensagem para cliente'
                                    when 'lista' then 'lista de mensagens para aprovar'
                                    when 'confirmacao' then 'confirmação de uma decisão de aprovação'
                                    else v_ag.tipo end,
             'numero_na_lista', case when v_ag.tipo = 'pedido' then v_ag.ordem end,
             'mensagens_da_regua', (
               select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                        'regua_id', rc.id, 'obra_id', rc.obra_id, 'cliente', o.cliente, 'contrato', o.contrato,
                        'tipo', m.nome, 'status', rc.status, 'aprovacao', rc.status_aprovacao,
                        'aprovada_por', rc.aprovada_por, 'vale_ate', public.isabela_dia(rc.data_limite),
                        'texto', left(coalesce(nullif(rc.texto_custom, ''), public.regua_texto(rc.obra_id, rc.modelo)),
                                      case when v_ag.tipo = 'lista' then 200 else 900 end))) order by rc.id)
                 from public.regua_contatos rc
                 join public.obras o on o.id = rc.obra_id
                 join public.regua_modelos m on m.codigo = rc.modelo
                where rc.id = any(v_ag.regua_ids))));
    end if;
    select jsonb_build_object('era_a_resposta_dela_a', left(ic.pergunta, 600))
      into v_extra from public.isabela_conversa ic where ic.resposta_msg_id = c.referencia and ic.id <> c.id limit 1;
    if v_extra is not null then v_ref := coalesce(v_ref, '{}'::jsonb) || v_extra; end if;
    v_extra := null;
    select jsonb_build_object('proposta', jsonb_agg(a.descricao || ' [' || a.status || ']'))
      into v_extra from public.isabela_acao a where a.proposta_msg_id = c.referencia having count(*) > 0;
    if v_extra is not null then v_ref := coalesce(v_ref, '{}'::jsonb) || v_extra; end if;
  end if;

  select coalesce(jsonb_agg(x.j order by x.recebida_em), '[]'::jsonb) into v_conv
    from (select m.recebida_em,
                 jsonb_strip_nulls(jsonb_build_object(
                   'hora', public.isabela_quando(m.recebida_em),
                   'quem', case when m.de_isabela then 'Isabela' else m.quem end,
                   'tipo', nullif(m.tipo, 'texto'),
                   'texto', left(m.texto, case when m.de_isabela then 350 else 600 end),
                   'em_resposta_a', (select left(r.texto, 80) from public.grupo_posvenda_mensagens r
                                      where r.zapi_message_id = m.referencia))) as j
            from public.grupo_posvenda_mensagens m
           where m.recebida_em < v_ate and m.recebida_em > v_ate - interval '48 hours'
             and m.tipo <> 'reacao' and m.zapi_message_id is distinct from c.pergunta_msg_id
           order by m.recebida_em desc
           limit 25) x;

  select coalesce(jsonb_agg(jsonb_build_object('descricao', a.descricao,
                                               'proposta_em', public.isabela_quando(coalesce(a.postada_em, a.criada_em)))
                            order by a.id), '[]'::jsonb)
    into v_acoes
    from public.isabela_acao a
   where a.status = 'proposta' and a.expira_em > now() and a.proposta_msg_id is not null;

  return jsonb_strip_nulls(jsonb_build_object(
    'agora', public.isabela_quando(now()) || ' (' || v_dias[extract(dow from v_hoje)::int + 1] || ')',
    'hoje_e_dia_util', public.hoje_e_dia_util(),
    'pergunta', jsonb_build_object('texto', c.pergunta, 'hora', public.isabela_quando(v_ate)),
    'quem_pergunta', v_quem,
    'respondendo_a', v_ref,
    'conversa_recente_do_grupo', v_conv,
    'acoes_esperando_confirmacao', v_acoes));
end $f$;

create or replace function public.isabela_conversa_abrir(p jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_msg    text := nullif(p->>'msg_id', '');
  m        public.grupo_posvenda_mensagens%rowtype;
  v_id     bigint;
  v_max    int := coalesce(nullif((select valor from public.config where chave = 'isabela_grupo_max_dia'), '')::int, 80);
  v_n      int;
  v_membro json;
begin
  if v_msg is not null then
    select * into m from public.grupo_posvenda_mensagens where zapi_message_id = v_msg;
    if not found then return jsonb_build_object('erro', 'mensagem não gravada'); end if;
    insert into public.isabela_conversa (pergunta_msg_id, pergunta, quem, fone, equipe_id, referencia)
    values (v_msg, coalesce(nullif(m.texto, ''), '[' || m.tipo || ']'), m.quem, m.fone, m.equipe_id, m.referencia)
    on conflict (pergunta_msg_id) do nothing
    returning id into v_id;
    if v_id is null then return jsonb_build_object('repetida', true); end if;
    select count(*) into v_n from public.isabela_conversa
     where not simulada
       and criada_em >= (date_trunc('day', now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo');
    if v_n > v_max then
      update public.isabela_conversa set erro = 'passou o teto do dia (' || v_max || ')' where id = v_id;
      return jsonb_build_object('conversa_id', v_id, 'limite', true, 'max', v_max,
                                'avisar', v_n = v_max + 1);
    end if;
  else
    v_membro := public.equipe_por_fone(p->>'fone');
    insert into public.isabela_conversa (pergunta, quem, fone, equipe_id, referencia, simulada)
    values (coalesce(nullif(p->>'texto', ''), '?'), coalesce(v_membro->>'nome', p->>'fone'), p->>'fone',
            nullif(v_membro->>'id', '')::uuid, nullif(p->>'referencia', ''), true)
    returning id into v_id;
  end if;
  return jsonb_build_object('conversa_id', v_id, 'contexto', public.isabela_grupo_contexto(v_id));
end $f$;

create or replace function public.isabela_conversa_fechar(p jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_id  bigint := (p->>'conversa_id')::bigint;
  v_msg text := nullif(p->>'resposta_msg_id', '');
  v_n   int := 0;
begin
  update public.isabela_conversa set
    respondida_em        = case when p ? 'resposta' then now() else respondida_em end,
    resposta             = coalesce(p->>'resposta', resposta),
    resposta_msg_id      = coalesce(v_msg, resposta_msg_id),
    ferramentas          = coalesce(p->'ferramentas', ferramentas),
    rodadas              = coalesce((p->>'rodadas')::int, rodadas),
    modelo               = coalesce(p->>'modelo', modelo),
    tokens_entrada       = coalesce((p->>'tokens_entrada')::int, tokens_entrada),
    tokens_saida         = coalesce((p->>'tokens_saida')::int, tokens_saida),
    tokens_cache_lido    = coalesce((p->>'tokens_cache_lido')::int, tokens_cache_lido),
    tokens_cache_gravado = coalesce((p->>'tokens_cache_gravado')::int, tokens_cache_gravado),
    custo_usd            = coalesce((p->>'custo_usd')::numeric, custo_usd),
    numeros_barrados     = case when p ? 'numeros_barrados'
                                then array(select jsonb_array_elements_text(p->'numeros_barrados'))
                                else numeros_barrados end,
    erro                 = coalesce(p->>'erro', erro)
  where id = v_id;
  if v_msg is not null then
    update public.isabela_acao
       set proposta_msg_id = v_msg, postada_em = now(), expira_em = now() + interval '2 hours'
     where conversa_id = v_id and status = 'proposta' and proposta_msg_id is null;
    get diagnostics v_n = row_count;
  elsif coalesce((p->>'falhou_envio')::boolean, false) then
    update public.isabela_acao
       set status = 'erro', resultado = jsonb_build_object('erro', 'a proposta não chegou ao grupo')
     where conversa_id = v_id and status = 'proposta';
  end if;
  return jsonb_build_object('ok', true, 'acoes_postadas', v_n);
end $f$;

-- ---------------------------------------------------------------------
-- 7. Ferramentas de leitura (isabela_t_*): o que ela pode consultar
-- ---------------------------------------------------------------------
-- Toda data sai no horário de Brasília e em dd/mm/aaaa, e todo telefone formatado, para a conferência
-- de números da resposta (regra 3.1) achar o mesmo número que a ferramenta devolveu.

create or replace function public.isabela_t_buscar(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_t      text := btrim(coalesce(a->>'texto', ''));
  v_n      text := public.isabela_norm(a->>'texto');
  v_dig    text := regexp_replace(coalesce(a->>'texto', ''), '\D', '', 'g');
  v_lim    int := least(greatest(coalesce(nullif(a->>'limite', '')::int, 8), 1), 20);
  v_pal    text[];
  v_obras  jsonb;
  v_usinas jsonb;
begin
  if length(v_n) < 2 then
    return jsonb_build_object('erro', 'escreva pelo menos 2 letras ou o número do contrato');
  end if;
  v_pal := array(select w from unnest(string_to_array(btrim(regexp_replace(regexp_replace(v_n, '[^a-z0-9 ]', ' ', 'g'), '\s+', ' ', 'g')), ' ')) w
                  where length(w) >= 2
                    and w not in ('do', 'da', 'de', 'dos', 'das', 'usina', 'usinas', 'obra', 'obras', 'cliente', 'sr', 'sra',
                                  'dona', 'seu', 'senhor', 'senhora', 'contrato', 'casa', 'sistema'));
  with c as (
    select o.id, o.cliente, o.contrato, o.cidade, o.trilha, o.etapa_numero, o.potencia_kwp, o.cancelada_em, o.telefone,
           o.data_fechamento, o.vendedor_id, o.criado_em,
           public.isabela_norm(o.cliente) as nc,
           public.isabela_norm(coalesce(cl.chamar_de, '')) as nchamar,
           public.isabela_norm(coalesce(cl.nome, '')) as ncli
      from public.obras o
      left join public.clientes cl on cl.id = o.cliente_id
  ), p as (
    select c.*,
           case
             when v_dig <> '' and length(v_dig) <= 6 and c.contrato = v_dig then 100
             when length(v_dig) >= 10 and public.fone_nucleo(c.telefone) = public.fone_nucleo(v_dig) then 95
             when c.nc = v_n or c.nchamar = v_n then 90
             when cardinality(v_pal) > 0
                  and (select bool_and(c.nc ~ ('\m' || w) or c.nchamar ~ ('\m' || w) or c.ncli ~ ('\m' || w))
                         from unnest(v_pal) w) then 60
             when cardinality(v_pal) > 0
                  and (select bool_and(c.nc like '%' || w || '%') from unnest(v_pal) w) then 40
             when public.isabela_norm(coalesce(c.cidade, '')) = v_n then 20
             else 0
           end as pontos
      from c
  ), top as (
    select * from p where pontos > 0
     order by pontos desc, (cancelada_em is null) desc, criado_em desc
     limit v_lim
  )
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'obra_id', t.id, 'cliente', t.cliente, 'contrato', t.contrato, 'cidade', t.cidade,
           'trilha', case t.trilha when 'padrao' then 'instalação' when 'manutencao' then 'manutenção' else t.trilha end,
           'etapa', t.etapa_numero || ' - ' || coalesce(e.nome, '?'),
           'situacao', case when t.cancelada_em is not null then 'cancelada'
                            when public.obra_ativa(t.id) then 'concluída'
                            else 'em andamento' end,
           'potencia_kwp', t.potencia_kwp,
           'fechamento', public.isabela_dia(t.data_fechamento),
           'vendedor', v.nome))
         order by t.pontos desc, (t.cancelada_em is null) desc, t.criado_em desc), '[]'::jsonb)
    into v_obras
    from top t
    left join public.etapas e on e.trilha = t.trilha and e.numero = t.etapa_numero
    left join public.equipe v on v.id = t.vendedor_id;

  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'usina_id', u.id, 'usina', coalesce(u.apelido, u.apelido_cliente), 'kwp', u.potencia_kwp, 'cidade', u.cidade,
           'obra_id', ou.obra_id, 'cliente', o.cliente, 'contrato', o.contrato))), '[]'::jsonb)
    into v_usinas
    from (select x.* from public.usinas x
           where x.ativa and cardinality(v_pal) > 0
             and (select bool_and(public.isabela_norm(concat_ws(' ', x.apelido, x.apelido_cliente, x.endereco)) like '%' || w || '%')
                    from unnest(v_pal) w)
           limit 8) u
    left join lateral (select y.obra_id from public.obra_usina y
                        where y.usina_id = u.id and y.saiu_em is null
                        order by y.principal desc nulls last limit 1) ou on true
    left join public.obras o on o.id = ou.obra_id;

  return jsonb_build_object('obras', v_obras, 'total_obras', jsonb_array_length(v_obras),
                            'usinas_pelo_nome', v_usinas);
end $f$;

create or replace function public.isabela_t_obra(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_id    uuid;
  o       public.obras%rowtype;
  v_hoje  date := (now() at time zone 'America/Sao_Paulo')::date;
  v_desde timestamptz;
  v_etapa text;
  v_ult   int;
begin
  begin v_id := (a->>'obra_id')::uuid; exception when others then v_id := null; end;
  if v_id is null then
    return jsonb_build_object('erro', 'obra_id inválido: use o obra_id que a ferramenta buscar devolveu');
  end if;
  select * into o from public.obras where id = v_id;
  if not found then return jsonb_build_object('erro', 'obra não encontrada'); end if;
  select nome into v_etapa from public.etapas where trilha = o.trilha and numero = o.etapa_numero;
  select max(numero) into v_ult from public.etapas where trilha = o.trilha;
  select max(entrou_em) into v_desde from public.etapas_historico where obra_id = v_id and etapa_numero = o.etapa_numero;

  return jsonb_strip_nulls(jsonb_build_object(
    'obra_id', o.id, 'cliente', o.cliente, 'contrato', o.contrato, 'cidade', o.cidade, 'endereco', o.endereco,
    'telefone', public.isabela_fone(o.telefone),
    'trilha', case o.trilha when 'padrao' then 'instalação' when 'manutencao' then 'manutenção' else o.trilha end,
    'tipo_manutencao', o.tipo_manutencao, 'motivo_manutencao', o.motivo_manutencao,
    'etapa', jsonb_build_object('numero', o.etapa_numero, 'ultima_da_trilha', v_ult, 'nome', v_etapa,
                                'desde', public.isabela_quando(v_desde),
                                'dias_na_etapa', case when v_desde is not null
                                                      then floor(extract(epoch from now() - v_desde) / 86400)::int end),
    'situacao', case when o.cancelada_em is not null then 'cancelada'
                     when public.obra_ativa(o.id) then 'concluída (chegou à última etapa da trilha)'
                     else 'em andamento' end,
    'cancelada', case when o.cancelada_em is not null
                      then jsonb_build_object('em', public.isabela_quando(o.cancelada_em), 'motivo', o.cancelada_motivo) end,
    'datas', jsonb_build_object(
       'fechamento', public.isabela_dia(o.data_fechamento),
       'prazo_do_contrato_60_dias', case when o.trilha = 'padrao' and o.data_fechamento is not null
                                         then public.isabela_dia(o.data_fechamento + 60) end,
       'projeto_enviado', public.isabela_dia(o.projeto_enviado_em),
       'projeto_aprovado', public.isabela_dia(o.projeto_aprovado_em),
       'entrega_material', public.isabela_dia(o.entrega_material_em),
       'instalacao', public.isabela_dia(o.data_instalacao),
       'termino_previsto', public.isabela_dia(o.data_fim),
       'relatorio_do_instalador', public.isabela_quando(o.relatorio_enviado_em),
       'termo_assinado', public.isabela_quando(o.aceite_em),
       'vistoria_pedida', public.isabela_dia(o.cpfl_solicitado_em),
       'vistoria_prazo', public.isabela_dia(o.cpfl_prazo_em),
       'vistoria_avisada_ao_cliente', public.isabela_quando(o.cpfl_avisado_em),
       'conclusao', public.isabela_dia(o.data_conclusao)),
    'sistema', jsonb_build_object('potencia_kwp', o.potencia_kwp, 'modulos', o.qtd_modulos, 'modulo', o.modelo_modulo,
                                  'inversor', o.inversor_descricao, 'inversor_kw', o.inversor_kw, 'telhado', o.tipo_telhado,
                                  'fast_track', o.fast_track, 'autoconsumo_remoto', o.autoconsumo_remoto),
    'valor_projeto', o.valor_projeto,
    'vendedor', (select nome from public.equipe where id = o.vendedor_id),
    'equipe_de_campo', (select nome from public.equipe where id = o.instalador_id),
    'grupo_whatsapp', case when coalesce(o.whatsapp_grupo_id, '') = '' then 'sem grupo'
                           when o.whatsapp_grupo_id like 'http%' then 'só o link do convite'
                           else 'tem grupo' end,
    'saiu_das_mensagens_em', public.isabela_quando(o.optout_em),
    'sem_monitoramento', o.sem_monitoramento,
    'link_do_cliente', (public.atendimento_fatos(o.id))->>'link_da_obra',
    'usinas', (with s as (select * from public.usinas_saude_calc(v_hoje))
               select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                        'usina_id', u.id, 'nome', coalesce(u.apelido, u.apelido_cliente), 'kwp', u.potencia_kwp,
                        'papel', ou.papel, 'cidade', u.cidade, 'solarview', u.status_atual,
                        'saude', s.estado, 'frase', s.frase))
                      order by ou.principal desc nulls last, u.apelido)
                 from public.obra_usina ou
                 join public.usinas u on u.id = ou.usina_id
                 left join s on s.usina_id = u.id
                where ou.obra_id = o.id and ou.saiu_em is null),
    'nps', (select jsonb_build_object('nota', n.nota, 'comentario', left(n.comentario, 300),
                                      'respondeu_em', public.isabela_quando(n.criado_em),
                                      'avaliou_google_em', public.isabela_quando(n.avaliou_google_em),
                                      'brinde', n.brinde, 'brinde_entregue_em', public.isabela_quando(n.entregue_em))
              from public.nps n where n.obra_id = o.id),
    'plano', (select jsonb_build_object('plano', coalesce(pl.nome, pc.plano_codigo), 'status', pc.status,
                                        'inicio', public.isabela_dia(pc.inicio), 'fim', public.isabela_dia(pc.fim),
                                        'valor', pc.valor, 'forma', pc.forma)
                from public.plano_contratos pc left join public.planos pl on pl.codigo = pc.plano_codigo
               where pc.obra_id = o.id order by pc.criado_em desc limit 1),
    'regua_pendente', (select jsonb_agg(jsonb_build_object(
                                'regua_id', rc.id, 'tipo', m.nome,
                                'programada', public.isabela_dia(coalesce(rc.adiado_para, rc.data_programada)),
                                'vale_ate', public.isabela_dia(rc.data_limite),
                                'aprovacao', case when m.precisa_aprovacao then coalesce(rc.status_aprovacao, 'aguardando') end)
                              order by rc.data_programada)
                         from public.regua_contatos rc join public.regua_modelos m on m.codigo = rc.modelo
                        where rc.obra_id = o.id and rc.status = 'pendente' and rc.data_limite >= v_hoje),
    'esperando_resposta', (select jsonb_build_object('espera_id', e.id, 'desde', public.isabela_quando(e.desde),
                                                     'resumo', e.resumo,
                                                     'vendedor_avisado_em', public.isabela_quando(e.vendedor_avisado_em),
                                                     'posvenda_avisada_em', public.isabela_quando(e.posvenda_avisado_em))
                             from public.atendimento_espera e
                            where e.obra_id = o.id and e.fechado_em is null
                            order by e.desde desc limit 1)));
end $f$;

create or replace function public.isabela_t_historico(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_id  uuid;
  v_lim int := least(greatest(coalesce(nullif(a->>'limite', '')::int, 15), 1), 40);
  v_res jsonb;
begin
  begin v_id := (a->>'obra_id')::uuid; exception when others then v_id := null; end;
  if v_id is null then return jsonb_build_object('erro', 'obra_id inválido'); end if;
  select coalesce(jsonb_agg(x.j order by x.quando desc), '[]'::jsonb) into v_res
    from (select q.quando, q.j from (
            select l.quando,
                   jsonb_strip_nulls(jsonb_build_object('quando', public.isabela_quando(l.quando),
                                                        'o_que', concat_ws(' ', l.icone, l.titulo),
                                                        'detalhe', left(l.detalhe, 300))) as j
              from public.linha_do_tempo(v_id) l
            union all
            select (n.aconteceu_em::timestamp + interval '12 hours') at time zone 'America/Sao_Paulo',
                   jsonb_strip_nulls(jsonb_build_object('quando', public.isabela_dia(n.aconteceu_em),
                                                        'o_que', '📝 anotação da equipe (' || n.tipo || ')',
                                                        'detalhe', left(n.texto, 300), 'por', n.criado_por))
              from public.obra_nota n where n.obra_id = v_id) q
          order by q.quando desc
          limit v_lim) x;
  return jsonb_build_object('eventos', v_res, 'observacao', 'do mais novo para o mais antigo');
end $f$;

create or replace function public.isabela_t_conversa(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_id   uuid;
  v_lim  int := least(greatest(coalesce(nullif(a->>'limite', '')::int, 20), 1), 40);
  v_dias int := least(greatest(coalesce(nullif(a->>'dias', '')::int, 30), 1), 180);
  v_res  jsonb;
begin
  begin v_id := (a->>'obra_id')::uuid; exception when others then v_id := null; end;
  if v_id is null then return jsonb_build_object('erro', 'obra_id inválido'); end if;
  select coalesce(jsonb_agg(x.j order by x.recebida_em), '[]'::jsonb) into v_res
    from (select m.recebida_em,
                 jsonb_strip_nulls(jsonb_build_object(
                   'quando', public.isabela_quando(m.recebida_em),
                   'canal', case when m.grupo_id like '%-group' then 'grupo' else 'privado' end,
                   'quem', case when m.remetente_nome = 'Sistema/Polaris' then 'Polaris, pelo número da Isabela'
                                when m.da_equipe then 'equipe: ' || coalesce(m.remetente_nome, '?')
                                else 'cliente: ' || coalesce(m.remetente_nome, '?') end,
                   'texto', left(public.mascarar_credenciais(coalesce(nullif(m.transcricao, ''), m.texto)), 500))) as j
            from public.mensagens_recebidas m
           where m.obra_id = v_id and m.recebida_em > now() - make_interval(days => v_dias)
           order by m.recebida_em desc
           limit v_lim) x;
  return jsonb_build_object('mensagens', v_res, 'total', jsonb_array_length(v_res),
                            'observacao', 'as mais recentes, em ordem de chegada');
end $f$;

create or replace function public.isabela_t_usina(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_u    uuid;
  v_o    uuid;
  v_ids  uuid[];
  v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
  v_conf text := public.isabela_quando(nullif((select valor from public.config where chave = 'usina_status_conferido_em'), '')::timestamptz);
  v_res  jsonb := '[]'::jsonb;
  r      record;
begin
  begin v_u := nullif(a->>'usina_id', '')::uuid; exception when others then v_u := null; end;
  begin v_o := nullif(a->>'obra_id', '')::uuid; exception when others then v_o := null; end;
  if v_u is not null then
    v_ids := array[v_u];
  elsif v_o is not null then
    select array_agg(ou.usina_id order by ou.principal desc nulls last) into v_ids
      from public.obra_usina ou where ou.obra_id = v_o and ou.saiu_em is null;
    if v_ids is null then
      return jsonb_build_object('erro', 'essa obra não tem usina no monitoramento',
                                'sem_monitoramento', (select sem_monitoramento from public.obras where id = v_o));
    end if;
  else
    return jsonb_build_object('erro', 'informe usina_id ou obra_id');
  end if;

  for r in
    with s as (select * from public.usinas_saude_calc(v_hoje))
    select u.*, s.nivel, s.estado as saude_estado, s.frase, s.desempenho, s.dias_sem_gerar, s.ultimo_dia_gerou,
           s.dias_validos, ou.obra_id, ou.papel, o.cliente as cliente_obra, o.contrato,
           exists (select 1 from public.usina_monitoramento um where um.usina_id = u.id and um.ativo) as monitorada
      from public.usinas u
      left join s on s.usina_id = u.id
      left join lateral (select x.obra_id, x.papel from public.obra_usina x
                          where x.usina_id = u.id and x.saiu_em is null
                          order by x.principal desc nulls last limit 1) ou on true
      left join public.obras o on o.id = ou.obra_id
     where u.id = any(v_ids)
  loop
    v_res := v_res || jsonb_strip_nulls(jsonb_build_object(
      'usina_id', r.id, 'nome', coalesce(r.apelido, r.apelido_cliente), 'nome_que_o_cliente_le', r.apelido_cliente,
      'cliente', r.cliente_obra, 'contrato', r.contrato, 'obra_id', r.obra_id, 'papel', r.papel,
      'kwp', r.potencia_kwp, 'cidade', r.cidade, 'instalada_em', public.isabela_dia(r.data_instalacao), 'ativa', r.ativa,
      'solarview', jsonb_build_object('status', r.status_atual, 'desde', public.isabela_quando(r.status_desde),
                                      'esta_no_monitoramento', r.monitorada, 'ultima_conferencia', v_conf),
      'saude', jsonb_build_object('nivel', r.nivel, 'estado', r.saude_estado, 'frase', r.frase,
                                  'desempenho_pct_30_dias', r.desempenho, 'dias_sem_gerar', r.dias_sem_gerar,
                                  'ultimo_dia_com_geracao', public.isabela_dia(r.ultimo_dia_gerou),
                                  'dias_de_sol_medidos', r.dias_validos),
      'estado', (select jsonb_build_object('estado', e.estado, 'motivo', e.motivo, 'dias_sem_gerar', e.dias_sem_gerar)
                   from public.usina_estado(r.id) e limit 1),
      'queda_de_comunicacao', public.usina_queda_atual(r.id),
      'causa_anotada', (select jsonb_build_object('causa', r.causa, 'nota', r.causa_nota,
                                                  'anotada_em', public.isabela_quando(r.causa_em), 'por', r.causa_por,
                                                  'vale_nesta_queda', cv.vigente,
                                                  'deixou_de_valer_em', public.isabela_dia(cv.resolvida_em),
                                                  'cliente_avisado_em', public.isabela_quando(r.cliente_avisado_em),
                                                  'aviso_vale_nesta_queda', cv.avisado_vigente)
                          from public.usina_causa_vigente(r.id) cv where r.causa is not null),
      'nota_da_geracao', r.nota_geracao,
      'desliga_de_proposito', case when r.desliga_dias_semana is not null and cardinality(r.desliga_dias_semana) > 0 then
          (select string_agg((array['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'])[d + 1], ', ')
             from unnest(r.desliga_dias_semana) d) end,
      'geracao_de_hoje', case when r.geracao_hoje_dia = v_hoje
                              then jsonb_build_object('kwh', round(r.geracao_hoje_kwh, 1),
                                                      'lida_em', public.isabela_quando(r.geracao_hoje_em)) end,
      'ultimos_7_dias', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                                  'dia', public.isabela_dia(d.dia), 'kwh', round(d.kwh, 1),
                                  'kwh_por_kwp', round(d.kwh_kwp, 2),
                                  'mediana_das_vizinhas_kwh_por_kwp', round(d.indice, 2),
                                  'tempo', d.tempo, 'chuva_mm', round(d.chuva_mm),
                                  'sem_medicao', case when d.sem_medicao then true end))
                                order by d.dia desc)
                           from public.usina_dias(r.id, 7) d),
      'avisos_ao_cliente_recentes', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                                              'regua_id', rc.id, 'tipo', m.nome, 'status', rc.status,
                                              'aprovacao', rc.status_aprovacao,
                                              'enviado_em', public.isabela_quando(rc.enviado_em),
                                              'programada', public.isabela_dia(rc.data_programada)))
                                            order by rc.id desc)
                                       from (select * from public.regua_contatos x
                                              where x.usina_id = r.id and x.criado_em > now() - interval '45 days'
                                              order by x.id desc limit 6) rc
                                       join public.regua_modelos m on m.codigo = rc.modelo)));
  end loop;
  return jsonb_build_object('usinas', v_res);
end $f$;

create or replace function public.isabela_t_usinas_problema(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_hoje   date := (now() at time zone 'America/Sao_Paulo')::date;
  v_lista  jsonb;
  v_resumo jsonb;
begin
  with s as (select * from public.usinas_saude_calc(v_hoje)),
  base as (
    select s.usina_id, s.cliente, s.apelido, s.kwp, s.nivel, s.estado, s.frase, s.dias_sem_gerar, s.ultimo_dia_gerou,
           u.status_atual, u.status_desde, u.causa, u.nota_geracao, u.cidade,
           coalesce(ou.obra_id, s.obra_id) as obra_id, o.contrato, o.cliente as cliente_obra,
           (select cv.vigente from public.usina_causa_vigente(u.id) cv limit 1) as causa_vale
      from s
      join public.usinas u on u.id = s.usina_id
      left join lateral (select x.obra_id from public.obra_usina x
                          where x.usina_id = u.id and x.saiu_em is null
                          order by x.principal desc nulls last limit 1) ou on true
      left join public.obras o on o.id = coalesce(ou.obra_id, s.obra_id)
     where u.ativa and (s.nivel <> 'ok' or coalesce(u.status_atual, 'operando') <> 'operando')
  )
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'usina_id', b.usina_id, 'usina', b.apelido, 'cliente', coalesce(b.cliente_obra, b.cliente),
           'contrato', b.contrato, 'obra_id', b.obra_id, 'cidade', b.cidade, 'kwp', b.kwp,
           'situacao', b.estado, 'nivel', b.nivel, 'frase', b.frase,
           'solarview', b.status_atual, 'solarview_desde', public.isabela_quando(b.status_desde),
           'dias_sem_gerar', b.dias_sem_gerar, 'ultimo_dia_com_geracao', public.isabela_dia(b.ultimo_dia_gerou),
           'causa_anotada_nesta_queda', case when b.causa is not null and coalesce(b.causa_vale, false) then b.causa end,
           'nota', b.nota_geracao))
         order by case b.nivel when 'alerta' then 1 when 'sem_sinal' then 2 when 'atencao' then 3 else 4 end,
                  b.dias_sem_gerar desc nulls last)
    into v_lista from base b;
  select jsonb_object_agg(z.k, z.n) into v_resumo
    from (select s.estado as k, count(*) as n
            from public.usinas_saude_calc(v_hoje) s join public.usinas u on u.id = s.usina_id
           where u.ativa group by 1) z;
  return jsonb_build_object(
    'total_fora_do_normal', coalesce(jsonb_array_length(v_lista), 0),
    'todas_as_usinas_por_situacao', v_resumo,
    'usinas', coalesce(v_lista, '[]'::jsonb),
    'solarview_conferido_em', public.isabela_quando(nullif((select valor from public.config
                                                             where chave = 'usina_status_conferido_em'), '')::timestamptz));
end $f$;

create or replace function public.isabela_t_geracao(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_o     uuid;
  v_hoje  date := (now() at time zone 'America/Sao_Paulo')::date;
  v_txt   text := public.isabela_norm(a->>'mes');
  v_mes   date;
  v_r     jsonb;
  v_total jsonb;
  v_atual jsonb;
  v_kwh   numeric := coalesce(replace(nullif((select valor from public.config where chave = 'economia_por_kwh'), ''), ',', '.')::numeric, 0);
begin
  begin v_o := (a->>'obra_id')::uuid; exception when others then v_o := null; end;
  if v_o is null then return jsonb_build_object('erro', 'obra_id inválido'); end if;
  if v_txt ~ '^\d{4}-\d{1,2}$' then v_mes := to_date(v_txt || '-01', 'YYYY-MM-DD');
  elsif v_txt ~ '^\d{1,2}/\d{4}$' then v_mes := to_date('01/' || v_txt, 'DD/MM/YYYY');
  elsif v_txt in ('', 'ultimo', 'anterior', 'mes passado', 'ultimo mes') then
    v_mes := date_trunc('month', v_hoje - interval '1 month')::date;
  elsif v_txt in ('atual', 'este', 'este mes', 'mes atual') then
    v_mes := date_trunc('month', v_hoje)::date;
  else
    return jsonb_build_object('erro', 'mes no formato AAAA-MM (ou "atual")');
  end if;

  select jsonb_build_object('kwh', round(t.kwh), 'economia_rs', round(t.economia),
                            'desempenho_medio_pct', round(t.desempenho), 'meses_medidos', t.meses)
    into v_total from public.obra_geracao_total(v_o) t;

  if v_mes >= date_trunc('month', v_hoje)::date then
    select jsonb_build_object(
             'mes', to_char(v_mes, 'MM/YYYY'),
             'kwh_ate_agora', round(sum(d.kwh)), 'economia_rs_ate_agora', round(sum(d.kwh) * v_kwh),
             'economia_por_kwh', v_kwh,
             'usinas', jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                         'usina', d.nome, 'kwh', round(d.kwh), 'dias_com_geracao', d.dias,
                         'ultimo_dia_com_geracao', public.isabela_dia(d.ultimo)))))
      into v_atual
      from (select coalesce(u.apelido, u.apelido_cliente) as nome, coalesce(sum(ud.kwh), 0) as kwh,
                   count(*) filter (where ud.kwh > 0) as dias, max(ud.dia) filter (where ud.kwh > 0) as ultimo
              from public.obra_usina ou
              join public.usinas u on u.id = ou.usina_id
              left join public.usina_dia ud on ud.usina_id = u.id and ud.dia >= v_mes
                                           and ud.dia < (v_mes + interval '1 month')::date
             where ou.obra_id = v_o and ou.saiu_em is null
             group by 1) d;
    return jsonb_strip_nulls(jsonb_build_object(
      'mes_em_andamento', v_atual, 'desde_a_instalacao', v_total,
      'observacao', 'mês em andamento: soma dos dias lidos até agora. O resumo do mês só existe depois que o mês fecha.'));
  end if;

  v_r := public.resumo_mensal_obra(v_o, v_mes)::jsonb;
  return jsonb_strip_nulls(jsonb_build_object(
    'mes', to_char(v_mes, 'MM/YYYY'),
    'resumo', v_r - 'texto',
    'texto_do_resumo_para_o_cliente', left(v_r->>'texto', 2500),
    'desde_a_instalacao', v_total));
end $f$;

create or replace function public.isabela_t_regua(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_tipo text := coalesce(nullif(a->>'tipo', ''), 'hoje');
  v_o    uuid;
  v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
  v_dias int := least(greatest(coalesce(nullif(a->>'dias', '')::int, 1), 1), 30);
  v_res  jsonb;
  v_apr  jsonb;
  v_dia  date;
  v_teto int;
begin
  if v_tipo = 'hoje' then
    return jsonb_build_object(
      'regua_ligada', (select valor from public.config where chave = 'regua_ativa') = '1',
      'hoje_e_dia_util', public.hoje_e_dia_util(),
      'teto_por_dia', (select valor from public.config where chave = 'regua_por_dia'),
      'horario', 'a régua sai às 17h nos dias úteis; o resumo do mês sai às 9h',
      'resumo_do_dia', public.regua_resumo_dia(),
      'fila_das_17h', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                                'regua_id', f.id, 'cliente', f.cliente, 'tipo', f.nome_modelo, 'bloqueio', f.bloqueio)))
                         from public.regua_fila(40) f));
  elsif v_tipo in ('aguardando', 'aprovacao') then
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'regua_id', c.id, 'cliente', o.cliente, 'contrato', o.contrato, 'obra_id', c.obra_id, 'tipo', m.nome,
             'criada_em', public.isabela_quando(c.criado_em), 'vale_ate', public.isabela_dia(c.data_limite),
             'numero_na_lista_de_hoje', (select g.ordem from public.aprovacao_grupo g
                                          where g.tipo = 'pedido' and c.id = any(g.regua_ids)
                                            and (g.postado_em at time zone 'America/Sao_Paulo')::date = v_hoje
                                          order by g.id desc limit 1),
             'mostrada_no_grupo_em', (select public.isabela_quando(max(g.postado_em)) from public.aprovacao_grupo g
                                       where c.id = any(g.regua_ids)),
             'motivo_de_ir_para_a_equipe', c.bloqueio_motivo,
             'texto', left(coalesce(nullif(c.texto_custom, ''), public.regua_texto(c.obra_id, c.modelo)), 500)))
           order by c.id)
      into v_res
      from public.regua_contatos c
      join public.regua_modelos m on m.codigo = c.modelo
      join public.obras o on o.id = c.obra_id
     where m.precisa_aprovacao and c.status = 'pendente' and coalesce(c.status_aprovacao, 'aguardando') = 'aguardando'
       and c.data_limite >= v_hoje;
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'regua_id', c.id, 'cliente', o.cliente, 'contrato', o.contrato, 'tipo', m.nome,
             'aprovada_por', c.aprovada_por, 'aprovada_em', public.isabela_quando(c.aprovada_em),
             'sai', case when m.envio_proprio then 'às 9h do dia do envio' else 'na régua das 17h' end,
             'programada', public.isabela_dia(coalesce(c.adiado_para, c.data_programada)),
             'vale_ate', public.isabela_dia(c.data_limite))) order by c.id)
      into v_apr
      from public.regua_contatos c
      join public.regua_modelos m on m.codigo = c.modelo
      join public.obras o on o.id = c.obra_id
     where m.precisa_aprovacao and c.status = 'pendente' and c.status_aprovacao = 'aprovada' and c.data_limite >= v_hoje;
    return jsonb_build_object(
      'esperando_aprovacao', coalesce(v_res, '[]'::jsonb), 'total_esperando', coalesce(jsonb_array_length(v_res), 0),
      'aprovadas_esperando_o_envio', coalesce(v_apr, '[]'::jsonb), 'total_aprovadas', coalesce(jsonb_array_length(v_apr), 0),
      'como_decidir', 'no grupo: responder ok ou não em cima da mensagem do cliente, ou ok N / não N pelo número da lista do dia; "lista" manda tudo de novo');
  elsif v_tipo = 'obra' then
    begin v_o := (a->>'obra_id')::uuid; exception when others then v_o := null; end;
    if v_o is null then return jsonb_build_object('erro', 'obra_id inválido'); end if;
    select jsonb_agg(x.j order by x.id desc) into v_res
      from (select c.id, jsonb_strip_nulls(jsonb_build_object(
                     'regua_id', c.id, 'tipo', m.nome, 'status', c.status, 'aprovacao', c.status_aprovacao,
                     'aprovada_por', c.aprovada_por, 'programada', public.isabela_dia(coalesce(c.adiado_para, c.data_programada)),
                     'vale_ate', public.isabela_dia(c.data_limite), 'enviada_em', public.isabela_quando(c.enviado_em),
                     'motivo', c.bloqueio_motivo,
                     'texto', left(coalesce(nullif(c.texto_enviado, ''), nullif(c.texto_custom, ''),
                                            case when c.status = 'pendente' then public.regua_texto(c.obra_id, c.modelo) end), 400))) as j
              from public.regua_contatos c join public.regua_modelos m on m.codigo = c.modelo
             where c.obra_id = v_o
             order by c.id desc limit 15) x;
    return jsonb_build_object('mensagens', coalesce(v_res, '[]'::jsonb), 'observacao', 'as 15 mais recentes da régua desta obra');
  elsif v_tipo in ('amanha', 'proximo') then
    -- a próxima régua das 17h (o próximo dia útil), pelo que está na fila agora: a mesma regra do
    -- disparo (regua_fila + regua_bloqueio + o teto do dia)
    v_dia := public.proximo_dia_util(v_hoje + 1);
    v_teto := coalesce(nullif((select valor from public.config where chave = 'regua_por_dia'), '')::int, 15);
    with f as (
      select c.id, o.cliente, o.contrato, m.nome, m.precisa_aprovacao, c.status_aprovacao, c.data_programada,
             public.regua_bloqueio(c.obra_id, c.modelo) as bloqueio
        from public.regua_contatos c
        join public.obras o on o.id = c.obra_id
        join public.regua_modelos m on m.codigo = c.modelo
       where c.status = 'pendente' and not coalesce(m.envio_proprio, false)
         and coalesce(o.whatsapp_grupo_id, '') not like 'http%'
         and coalesce(c.adiado_para, c.data_programada) <= v_dia and c.data_limite >= v_dia
         and not (m.texto = '{texto_custom}' and coalesce(c.texto_custom, '') = '')
    ), ok as (
      select f.*, row_number() over (order by f.data_programada, f.id) as pos
        from f where f.bloqueio is null and (not f.precisa_aprovacao or f.status_aprovacao = 'aprovada')
    )
    select jsonb_build_object(
      'dia', public.isabela_dia(v_dia), 'teto_por_dia', v_teto,
      'saem_as_17h', (select coalesce(jsonb_agg(jsonb_build_object('regua_id', ok.id, 'cliente', ok.cliente,
                                                                   'contrato', ok.contrato, 'tipo', ok.nome) order by ok.pos), '[]'::jsonb)
                        from ok where ok.pos <= v_teto),
      'ficam_para_o_dia_util_seguinte', (select count(*) from ok where ok.pos > v_teto),
      'esperando_aprovacao', (select coalesce(jsonb_agg(jsonb_build_object('regua_id', f.id, 'cliente', f.cliente,
                                                                          'contrato', f.contrato, 'tipo', f.nome)), '[]'::jsonb)
                                from f where f.bloqueio is null and f.precisa_aprovacao
                                 and coalesce(f.status_aprovacao, 'aguardando') = 'aguardando'),
      'bloqueadas', (select coalesce(jsonb_agg(jsonb_build_object('regua_id', f.id, 'cliente', f.cliente, 'tipo', f.nome,
                                                                 'motivo', f.bloqueio)), '[]'::jsonb)
                       from f where f.bloqueio is not null),
      'resumos_do_mes_as_9h', (select coalesce(jsonb_agg(jsonb_build_object('regua_id', c.id, 'cliente', o.cliente,
                                                                            'contrato', o.contrato, 'aprovacao', c.status_aprovacao)
                                                         order by c.id), '[]'::jsonb)
                                 from public.regua_contatos c join public.obras o on o.id = c.obra_id
                                 join public.regua_modelos m on m.codigo = c.modelo
                                where m.envio_proprio and c.status = 'pendente'
                                  and coalesce(c.adiado_para, c.data_programada) <= v_dia and c.data_limite >= v_dia),
      'observacao', 'previsão pelo que está na régua agora; o que entrar até lá (avisos da IA ou automáticos) muda a fila')
      into v_res;
    return v_res;
  elsif v_tipo = 'enviadas' then
    select jsonb_agg(jsonb_build_object('cliente', o.cliente, 'contrato', o.contrato, 'tipo', m.nome,
                                        'enviada_em', public.isabela_quando(c.enviado_em)) order by c.enviado_em desc)
      into v_res
      from public.regua_contatos c join public.regua_modelos m on m.codigo = c.modelo join public.obras o on o.id = c.obra_id
     where c.status = 'enviado' and c.enviado_em > now() - make_interval(days => v_dias);
    return jsonb_build_object('enviadas', coalesce(v_res, '[]'::jsonb), 'total', coalesce(jsonb_array_length(v_res), 0),
                              'periodo_dias', v_dias);
  end if;
  return jsonb_build_object('erro', 'tipo: hoje, amanha, aguardando, obra ou enviadas');
end $f$;

create or replace function public.isabela_t_pendencias(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v   jsonb := public.pendencias_posvenda()::jsonb;
  v_r jsonb;
begin
  select jsonb_object_agg(t.k, case when jsonb_typeof(t.val) = 'array'
                                    then jsonb_build_object('total', jsonb_array_length(t.val),
                                                            'itens', (select coalesce(jsonb_agg(z.e), '[]'::jsonb)
                                                                        from (select e from jsonb_array_elements(t.val) e limit 12) z))
                                    else t.val end)
    into v_r
    from jsonb_each(v) as t(k, val)
   where t.k <> 'respostas';
  return jsonb_build_object('pendencias', v_r,
                            'observacao', 'o mesmo do aviso das 8h; listas cortadas em 12 itens (o total vem junto)');
end $f$;

create or replace function public.isabela_t_esperas(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare v_res jsonb;
begin
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'espera_id', e.id, 'cliente', o.cliente, 'contrato', o.contrato, 'obra_id', e.obra_id,
           'canal', case when e.grupo_id like '%-group' then 'grupo' else 'privado' end,
           'desde', public.isabela_quando(e.desde),
           'minutos_uteis_esperando', public.minutos_uteis(e.desde, now()),
           'o_que_o_cliente_quer', e.resumo, 'urgente', e.urgente,
           'vendedor', v.nome, 'vendedor_avisado_em', public.isabela_quando(e.vendedor_avisado_em),
           'posvenda_avisada_em', public.isabela_quando(e.posvenda_avisado_em)))
         order by e.desde)
    into v_res
    from public.atendimento_espera e
    join public.obras o on o.id = e.obra_id
    left join public.equipe v on v.id = coalesce(e.vendedor_id, o.vendedor_id)
   where e.fechado_em is null and coalesce(e.precisa_resposta, true);
  return jsonb_build_object('esperando', coalesce(v_res, '[]'::jsonb), 'total', coalesce(jsonb_array_length(v_res), 0),
    'regra', 'hora útil: seg a sex, 8h às 18h, sem feriado. 60 min úteis avisa o vendedor; 120, a pós-venda');
end $f$;

create or replace function public.isabela_t_agenda(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
  v_de   date := coalesce(public.isabela_parse_data(a->>'de'), (now() at time zone 'America/Sao_Paulo')::date);
  v_ate  date;
  v_serv jsonb;
  v_ent  jsonb;
  v_vis  jsonb;
begin
  v_ate := coalesce(public.isabela_parse_data(a->>'ate'), v_de + 6);
  if v_ate < v_de then v_ate := v_de; end if;
  if v_ate - v_de > 45 then v_ate := v_de + 45; end if;

  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'inicio', public.isabela_dia(o.data_instalacao),
           'fim', case when o.data_fim > o.data_instalacao then public.isabela_dia(o.data_fim) end,
           'cliente', o.cliente, 'contrato', o.contrato, 'obra_id', o.id, 'cidade', o.cidade,
           'servico', case when o.trilha = 'manutencao' then coalesce('manutenção ' || o.tipo_manutencao, 'manutenção')
                           when o.trilha = 'eletroposto' then 'eletroposto' else 'instalação' end,
           'equipe', eq.nome, 'etapa', et.nome,
           'relatorio_enviado', case when o.relatorio_enviado_em is not null then true end))
         order by o.data_instalacao, o.cliente)
    into v_serv
    from public.obras o
    left join public.equipe eq on eq.id = o.instalador_id
    left join public.etapas et on et.trilha = o.trilha and et.numero = o.etapa_numero
   where o.cancelada_em is null and o.data_instalacao is not null
     and o.data_instalacao <= v_ate
     and greatest(o.data_instalacao, coalesce(o.data_fim, o.data_instalacao)) >= v_de;

  select jsonb_agg(jsonb_build_object('dia', public.isabela_dia(o.entrega_material_em), 'cliente', o.cliente,
                                      'contrato', o.contrato) order by o.entrega_material_em)
    into v_ent
    from public.obras o
   where o.cancelada_em is null and o.entrega_material_em between v_de and v_ate;

  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'prazo', public.isabela_dia(o.cpfl_prazo_em), 'cliente', o.cliente, 'contrato', o.contrato,
           'pedida_em', public.isabela_dia(o.cpfl_solicitado_em),
           'vencida', case when o.cpfl_prazo_em < v_hoje then true end,
           'antes_da_instalacao', case when o.etapa_numero = 6 then true end))
         order by o.cpfl_prazo_em)
    into v_vis
    from public.obras o
   where o.cancelada_em is null and o.trilha = 'padrao' and o.etapa_numero in (6, 7) and o.cpfl_prazo_em is not null
     and (o.cpfl_prazo_em between v_de and v_ate or (o.etapa_numero = 7 and o.cpfl_prazo_em < v_de));

  return jsonb_build_object('de', public.isabela_dia(v_de), 'ate', public.isabela_dia(v_ate),
                            'servicos', coalesce(v_serv, '[]'::jsonb),
                            'entregas_de_material', coalesce(v_ent, '[]'::jsonb),
                            'vistorias_da_concessionaria', coalesce(v_vis, '[]'::jsonb));
end $f$;

create or replace function public.isabela_t_quadro(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_trilha text := coalesce(nullif(a->>'trilha', ''), 'padrao');
  v_etapa  int := nullif(a->>'etapa', '')::int;
  v_hoje   date := (now() at time zone 'America/Sao_Paulo')::date;
  v_res    jsonb;
begin
  if v_trilha in ('instalacao', 'instalação') then v_trilha := 'padrao'; end if;
  if v_trilha in ('manutenção') then v_trilha := 'manutencao'; end if;
  if v_etapa is null then
    select jsonb_agg(jsonb_build_object('etapa', e.numero, 'nome', e.nome,
                                        'obras', (select count(*) from public.obras o
                                                   where o.trilha = e.trilha and o.etapa_numero = e.numero
                                                     and o.cancelada_em is null)) order by e.numero)
      into v_res from public.etapas e where e.trilha = v_trilha;
    return jsonb_build_object('trilha', v_trilha, 'colunas', coalesce(v_res, '[]'::jsonb),
                              'canceladas', (select count(*) from public.obras where trilha = v_trilha and cancelada_em is not null));
  end if;
  select jsonb_agg(x.j order by x.ordem nulls last) into v_res
    from (select coalesce(o.data_instalacao, o.cpfl_prazo_em, o.data_fechamento + 60) as ordem,
                 jsonb_strip_nulls(jsonb_build_object(
                   'obra_id', o.id, 'cliente', o.cliente, 'contrato', o.contrato, 'cidade', o.cidade,
                   'dias_na_etapa', (select floor(extract(epoch from now() - max(h.entrou_em)) / 86400)::int
                                       from public.etapas_historico h
                                      where h.obra_id = o.id and h.etapa_numero = o.etapa_numero),
                   'fechamento', public.isabela_dia(o.data_fechamento),
                   'prazo_do_contrato_60_dias', case when o.trilha = 'padrao' and o.data_fechamento is not null
                                                     then public.isabela_dia(o.data_fechamento + 60) end,
                   'instalacao', public.isabela_dia(o.data_instalacao), 'termino', public.isabela_dia(o.data_fim),
                   'entrega_material', public.isabela_dia(o.entrega_material_em),
                   'vistoria_prazo', public.isabela_dia(o.cpfl_prazo_em),
                   'relatorio_enviado', case when o.relatorio_enviado_em is not null then true end,
                   'vendedor', v.nome, 'equipe', eq.nome)) as j
            from public.obras o
            left join public.equipe v on v.id = o.vendedor_id
            left join public.equipe eq on eq.id = o.instalador_id
           where o.trilha = v_trilha and o.etapa_numero = v_etapa and o.cancelada_em is null
           order by o.atualizado_em desc
           limit 50) x;
  return jsonb_build_object('trilha', v_trilha, 'etapa', v_etapa,
                            'nome', (select nome from public.etapas where trilha = v_trilha and numero = v_etapa),
                            'obras', coalesce(v_res, '[]'::jsonb), 'total', coalesce(jsonb_array_length(v_res), 0),
                            'observacao', 'até 50 obras; na última etapa, as 50 mexidas por último');
end $f$;

create or replace function public.isabela_t_indicacoes(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare v_res jsonb;
begin
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'indicacao_id', i.id, 'indicado', i.nome_indicado, 'telefone', public.isabela_fone(i.telefone_indicado),
           'status', i.status, 'indicada_por', o.cliente, 'contrato_de_quem_indicou', o.contrato,
           'criada_em', public.isabela_quando(i.criado_em), 'contatada_em', public.isabela_quando(i.contatada_em),
           'vendedor', v.nome, 'observacao', left(i.observacao, 200))) order by i.criado_em desc)
    into v_res
    from public.indicacoes i
    left join public.obras o on o.id = i.indicador_obra_id
    left join public.equipe v on v.id = i.vendedor_id
   where i.descartada_em is null and i.fechada_em is null and i.perdida_em is null;
  return jsonb_build_object('abertas', coalesce(v_res, '[]'::jsonb), 'total', coalesce(jsonb_array_length(v_res), 0),
    'fechadas_na_historia', (select count(*) from public.indicacoes where fechada_em is not null));
end $f$;

create or replace function public.isabela_t_nps(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_o   uuid;
  v_ult jsonb;
  v_g   jsonb;
  v_b   jsonb;
  v_c   jsonb;
begin
  begin v_o := nullif(a->>'obra_id', '')::uuid; exception when others then v_o := null; end;
  if v_o is not null then
    return coalesce((select jsonb_strip_nulls(jsonb_build_object(
                       'cliente', o.cliente, 'contrato', o.contrato, 'nota', n.nota, 'comentario', n.comentario,
                       'origem', n.origem, 'respondeu_em', public.isabela_quando(n.criado_em),
                       'avaliou_google_em', public.isabela_quando(n.avaliou_google_em),
                       'convite_google_agendado', public.isabela_quando(n.google_agendado_para),
                       'brinde', n.brinde, 'voucher', n.voucher, 'brinde_entregue_em', public.isabela_quando(n.entregue_em)))
                       from public.nps n join public.obras o on o.id = n.obra_id where n.obra_id = v_o),
                    jsonb_build_object('sem_resposta', true,
                                       'pesquisa_enviada_em', (select public.isabela_quando(nps_enviado_em) from public.obras where id = v_o)));
  end if;
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('cliente', o.cliente, 'contrato', o.contrato, 'nota', n.nota,
                                                        'comentario', left(n.comentario, 200), 'origem', n.origem,
                                                        'quando', public.isabela_quando(n.criado_em))) order by n.criado_em desc)
    into v_ult
    from (select * from public.nps order by criado_em desc limit 10) n join public.obras o on o.id = n.obra_id;
  select jsonb_agg(jsonb_build_object('cliente', o.cliente, 'contrato', o.contrato, 'nota', n.nota, 'obra_id', o.id))
    into v_g
    from public.nps n join public.obras o on o.id = n.obra_id
   where n.nota >= 9 and n.avaliou_google_em is null and o.cancelada_em is null;
  select jsonb_agg(jsonb_build_object('cliente', o.cliente, 'contrato', o.contrato, 'brinde', n.brinde, 'obra_id', o.id))
    into v_b
    from public.nps n join public.obras o on o.id = n.obra_id
   where n.brinde is not null and n.entregue_em is null and o.cancelada_em is null;
  select jsonb_build_object('promotores', count(*) filter (where nota >= 9),
                            'neutros', count(*) filter (where nota between 7 and 8),
                            'detratores', count(*) filter (where nota <= 6))
    into v_c from public.nps where criado_em > now() - interval '90 days';
  return jsonb_build_object('ultimas_respostas', coalesce(v_ult, '[]'::jsonb), 'ultimos_90_dias', v_c,
                            'promotores_sem_avaliacao_no_google', coalesce(v_g, '[]'::jsonb),
                            'brindes_a_entregar', coalesce(v_b, '[]'::jsonb));
end $f$;

create or replace function public.isabela_t_financeiro(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_o    uuid;
  v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
  o      public.obras%rowtype;
  f      public.obra_financeiro%rowtype;
begin
  begin v_o := (a->>'obra_id')::uuid; exception when others then v_o := null; end;
  if v_o is null then return jsonb_build_object('erro', 'obra_id inválido'); end if;
  select * into o from public.obras where id = v_o;
  if not found then return jsonb_build_object('erro', 'obra não encontrada'); end if;
  select * into f from public.obra_financeiro where obra_id = v_o;
  return jsonb_strip_nulls(jsonb_build_object(
    'cliente', o.cliente, 'contrato', o.contrato, 'valor_projeto', o.valor_projeto,
    'preco_negociado', f.preco_negociado, 'ficha_dispensada', f.dispensado,
    'parcelas', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                          'numero', p.numero, 'valor', p.valor, 'vencimento', public.isabela_dia(p.vencimento),
                          'recebida', p.recebida, 'recebida_em', public.isabela_dia(p.recebida_em::date),
                          'observacao', p.observacao)) order by p.numero)
                   from public.obra_parcelas p where p.obra_id = v_o),
    'recebido', (select sum(valor) from public.obra_parcelas where obra_id = v_o and recebida),
    'a_receber', (select sum(valor) from public.obra_parcelas where obra_id = v_o and not coalesce(recebida, false)),
    'parcelas_vencidas_sem_baixa', (select count(*) from public.obra_parcelas
                                     where obra_id = v_o and not coalesce(recebida, false) and vencimento < v_hoje),
    'custos_lancados_no_extrato', public.obra_custos_realizados(v_o),
    'observacao', 'o extrato importado vai até a última importação; parcela vencida sem baixa pode estar paga e ainda não conciliada'));
end $f$;

create or replace function public.isabela_t_equipe(a jsonb)
returns jsonb language plpgsql security definer set search_path = public as $f$
begin
  return jsonb_build_object('equipe', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'nome', e.nome, 'papel', e.papel, 'vende', case when e.vende then true end,
           'pos_venda', case when e.resp_posvenda then true end, 'recebe_alertas', case when e.resp_alertas then true end,
           'confirma_acoes_da_isabela', case when public.aprovacao_grupo_pode(e.id) then true end,
           'grupo_proprio', case when coalesce(e.whatsapp_grupo_id, '') <> '' then true end)) order by e.nome)
         from public.equipe e where e.ativo));
end $f$;

-- O despachante: a edge function chama só ele (nome da ferramenta + argumentos)
-- conferir_solarview_agora é o mesmo do botão "Conferir agora" da aba Usinas, com o acesso de quem pediu.
create or replace function public.isabela_ferramenta(p_nome text, p_args jsonb, p_fone text default null)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_a      jsonb := coalesce(p_args, '{}'::jsonb);
  v_membro json;
  v_email  text;
begin
  case p_nome
    when 'buscar' then return public.isabela_t_buscar(v_a);
    when 'obra' then return public.isabela_t_obra(v_a);
    when 'historico_da_obra' then return public.isabela_t_historico(v_a);
    when 'conversa_do_cliente' then return public.isabela_t_conversa(v_a);
    when 'usina' then return public.isabela_t_usina(v_a);
    when 'usinas_com_problema' then return public.isabela_t_usinas_problema(v_a);
    when 'geracao' then return public.isabela_t_geracao(v_a);
    when 'regua' then return public.isabela_t_regua(v_a);
    when 'pendencias' then return public.isabela_t_pendencias(v_a);
    when 'esperando_resposta' then return public.isabela_t_esperas(v_a);
    when 'agenda' then return public.isabela_t_agenda(v_a);
    when 'quadro' then return public.isabela_t_quadro(v_a);
    when 'indicacoes' then return public.isabela_t_indicacoes(v_a);
    when 'nps' then return public.isabela_t_nps(v_a);
    when 'financeiro' then return public.isabela_t_financeiro(v_a);
    when 'equipe' then return public.isabela_t_equipe(v_a);
    when 'conferir_solarview_agora' then
      v_membro := public.equipe_por_fone(p_fone);
      select e.email into v_email from public.equipe e where e.id = nullif(v_membro->>'id', '')::uuid;
      if v_email is null or not exists (select 1 from public.usuarios_autorizados u where lower(u.email) = lower(v_email)) then
        return jsonb_build_object('erro', 'só quem tem acesso ao sistema pode pedir a conferência agora');
      end if;
      perform set_config('request.jwt.claims', jsonb_build_object('email', v_email, 'role', 'authenticated')::text, true);
      return public.usina_conferir_agora()::jsonb;
    else
      return jsonb_build_object('erro', 'ferramenta desconhecida: ' || coalesce(p_nome, ''));
  end case;
exception when others then
  return jsonb_build_object('erro', 'a consulta falhou: ' || left(sqlerrm, 300));
end $f$;

-- ---------------------------------------------------------------------
-- 8. Ações: propor, e fazer só com o "sim" de quem confirma
-- ---------------------------------------------------------------------
create or replace function public.isabela_acao_propor(p_conversa bigint, p_tipo text, p_args jsonb, p_fone text,
                                                       p_simular boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  a        jsonb := coalesce(p_args, '{}'::jsonb);
  v_hoje   date := (now() at time zone 'America/Sao_Paulo')::date;
  v_causas jsonb := '{"wifi":"Wi-Fi desconectado","sem_energia":"Faltou energia no local","desligado_pelo_cliente":"Cliente desligou o sistema","obra_no_local":"Obra ou reforma no local","aguardando_concessionaria":"Aguardando a concessionária","defeito_inversor":"Defeito no inversor","cadastro_errado":"Cadastro errado na plataforma","outro":"Outro motivo"}';
  v_notas  jsonb := '{"visita":"Visita técnica","ligacao":"Ligação","combinado":"Combinado com o cliente","troca":"Troca de equipamento","observacao":"Observação"}';
  v_como   jsonb := '{"respondida":"respondida","resolvida_fora":"resolvida por fora (telefone ou pessoalmente)","nao_precisava":"não precisava de resposta"}';
  v_args   jsonb;
  v_desc   text;
  v_id     bigint;
  v_uuid   uuid;
  v_big    bigint;
  v_txt    text;
  v_data   date;
  v_quem   json;
  u        record;
  r        record;
begin
  if p_tipo = 'anotar_causa' then
    begin v_uuid := (a->>'usina_id')::uuid; exception when others then v_uuid := null; end;
    select x.*, o.cliente, o.contrato into u
      from public.usinas x
      left join lateral (select y.obra_id from public.obra_usina y where y.usina_id = x.id and y.saiu_em is null
                          order by y.principal desc nulls last limit 1) ou on true
      left join public.obras o on o.id = ou.obra_id
     where x.id = v_uuid;
    if u.id is null then return jsonb_build_object('erro', 'usina não encontrada: use o usina_id que a ferramenta devolveu'); end if;
    if not v_causas ? coalesce(a->>'causa', '') then
      return jsonb_build_object('erro', 'causa inválida; use uma destas: ' || (select string_agg(k, ', ') from jsonb_object_keys(v_causas) k));
    end if;
    v_txt := nullif(btrim(coalesce(a->>'nota', '')), '');
    v_args := jsonb_build_object('usina_id', u.id, 'causa', a->>'causa', 'nota', v_txt,
                                 'cliente_avisado', case when a ? 'cliente_avisado' then (a->>'cliente_avisado')::boolean end);
    v_desc := 'Causa da usina *' || coalesce(u.apelido, u.apelido_cliente, '?') || '*'
           || coalesce(' (' || u.cliente || coalesce(' · ' || u.contrato, '') || ')', '')
           || ': *' || (v_causas->>(a->>'causa')) || '*'
           || coalesce(', nota "' || left(v_txt, 200) || '"', '')
           || case when (a->>'cliente_avisado') = 'true' then ', cliente já avisado' else '' end
           || case when u.causa is not null then ' (hoje está anotado: ' || coalesce(v_causas->>u.causa, u.causa) || ')' else '' end;

  elsif p_tipo = 'segurar_mensagem' then
    begin v_big := (a->>'regua_id')::bigint; exception when others then v_big := null; end;
    select c.*, m.nome as modelo_nome, o.cliente, o.contrato into r
      from public.regua_contatos c join public.regua_modelos m on m.codigo = c.modelo join public.obras o on o.id = c.obra_id
     where c.id = v_big;
    if r.id is null then return jsonb_build_object('erro', 'mensagem da régua não encontrada'); end if;
    if r.status <> 'pendente' then
      return jsonb_build_object('erro', 'essa mensagem não está mais na fila (status: ' || r.status || ')');
    end if;
    v_txt := nullif(btrim(coalesce(a->>'motivo', '')), '');
    v_args := jsonb_build_object('regua_id', r.id, 'motivo', v_txt);
    v_desc := 'Mensagem *' || r.modelo_nome || '* de ' || r.cliente || coalesce(' (' || r.contrato || ')', '')
           || ', programada para ' || public.isabela_dia(coalesce(r.adiado_para, r.data_programada))
           || ', fora da fila: não vai ao cliente' || coalesce(' (motivo: ' || left(v_txt, 200) || ')', '');

  elsif p_tipo = 'fechar_espera' then
    begin v_big := (a->>'espera_id')::bigint; exception when others then v_big := null; end;
    select e.*, o.cliente, o.contrato into r
      from public.atendimento_espera e join public.obras o on o.id = e.obra_id where e.id = v_big;
    if r.id is null then return jsonb_build_object('erro', 'espera não encontrada'); end if;
    if r.fechado_em is not null then return jsonb_build_object('erro', 'essa espera já foi fechada'); end if;
    if not v_como ? coalesce(a->>'como', 'resolvida_fora') then
      return jsonb_build_object('erro', 'como: respondida, resolvida_fora ou nao_precisava');
    end if;
    v_txt := nullif(btrim(coalesce(a->>'obs', '')), '');
    v_args := jsonb_build_object('espera_id', r.id, 'como', coalesce(a->>'como', 'resolvida_fora'), 'obs', v_txt);
    v_desc := 'Espera de ' || r.cliente || coalesce(' (' || r.contrato || ')', '') || ', aberta em '
           || public.isabela_quando(r.desde) || ', fechada como *' || (v_como->>coalesce(a->>'como', 'resolvida_fora')) || '*'
           || coalesce(' (obs.: ' || left(v_txt, 200) || ')', '');

  elsif p_tipo = 'anotar_obra' then
    begin v_uuid := (a->>'obra_id')::uuid; exception when others then v_uuid := null; end;
    select o.* into r from public.obras o where o.id = v_uuid;
    if r.id is null then return jsonb_build_object('erro', 'obra não encontrada'); end if;
    if not v_notas ? coalesce(a->>'tipo', 'observacao') then
      return jsonb_build_object('erro', 'tipo: visita, ligacao, combinado, troca ou observacao');
    end if;
    v_txt := btrim(coalesce(a->>'texto', ''));
    if length(v_txt) < 3 then return jsonb_build_object('erro', 'o texto da anotação está vazio'); end if;
    v_data := coalesce(public.isabela_parse_data(a->>'data'), v_hoje);
    if v_data > v_hoje then return jsonb_build_object('erro', 'a anotação é do que já aconteceu: data no futuro'); end if;
    v_args := jsonb_build_object('obra_id', r.id, 'tipo', coalesce(a->>'tipo', 'observacao'), 'texto', left(v_txt, 1000),
                                 'data', v_data);
    v_desc := 'Anotação na obra de ' || r.cliente || coalesce(' (' || r.contrato || ')', '') || ', em '
           || public.isabela_dia(v_data) || ', *' || (v_notas->>coalesce(a->>'tipo', 'observacao')) || '*: "'
           || left(v_txt, 300) || '"';

  elsif p_tipo = 'indicacao_telefone' then
    begin v_big := (a->>'indicacao_id')::bigint; exception when others then v_big := null; end;
    select i.*, o.cliente into r from public.indicacoes i left join public.obras o on o.id = i.indicador_obra_id
     where i.id = v_big;
    if r.id is null then return jsonb_build_object('erro', 'indicação não encontrada'); end if;
    v_txt := regexp_replace(coalesce(a->>'telefone', ''), '\D', '', 'g');
    if length(v_txt) not between 10 and 13 then return jsonb_build_object('erro', 'telefone com DDD, 10 ou 11 dígitos'); end if;
    v_args := jsonb_build_object('indicacao_id', r.id, 'telefone', v_txt);
    v_desc := 'Telefone ' || public.isabela_fone(v_txt) || ' na indicação de ' || coalesce(r.nome_indicado, '?')
           || coalesce(' (indicada por ' || r.cliente || ')', '');

  elsif p_tipo in ('marcar_google', 'brinde_entregue') then
    begin v_uuid := (a->>'obra_id')::uuid; exception when others then v_uuid := null; end;
    select n.*, o.cliente, o.contrato into r from public.nps n join public.obras o on o.id = n.obra_id where n.obra_id = v_uuid;
    if r.obra_id is null then return jsonb_build_object('erro', 'essa obra não tem resposta da pesquisa (NPS)'); end if;
    if p_tipo = 'marcar_google' then
      if r.avaliou_google_em is not null then
        return jsonb_build_object('erro', 'já está marcado que avaliou no Google em ' || public.isabela_quando(r.avaliou_google_em));
      end if;
      v_args := jsonb_build_object('obra_id', r.obra_id);
      v_desc := r.cliente || coalesce(' (' || r.contrato || ')', '') || ' marcado como quem avaliou a Polaris no Google';
    else
      if r.brinde is null then return jsonb_build_object('erro', 'esse cliente não escolheu brinde'); end if;
      if r.entregue_em is not null then
        return jsonb_build_object('erro', 'o brinde já está marcado como entregue em ' || public.isabela_quando(r.entregue_em));
      end if;
      v_data := coalesce(public.isabela_parse_data(a->>'data'), v_hoje);
      v_args := jsonb_build_object('obra_id', r.obra_id, 'data', v_data);
      v_desc := 'Brinde (' || r.brinde || ') de ' || r.cliente || coalesce(' (' || r.contrato || ')', '')
             || ' marcado como entregue em ' || public.isabela_dia(v_data);
    end if;

  else
    return jsonb_build_object('erro', 'ação desconhecida: ' || coalesce(p_tipo, ''));
  end if;

  if p_simular then
    return jsonb_build_object('ok', true, 'simulada', true, 'descricao', v_desc);
  end if;
  v_quem := public.equipe_por_fone(p_fone);
  insert into public.isabela_acao (conversa_id, tipo, args, descricao, pedida_por, pedida_fone)
  values (p_conversa, p_tipo, v_args, v_desc, coalesce(v_quem->>'nome', p_fone), p_fone)
  returning id into v_id;
  return jsonb_build_object('ok', true, 'acao_id', v_id, 'descricao', v_desc);
end $f$;

-- As funções da tela conferem quem chama (is_autorizado) e anotam quem fez (auth.email()): a decisão roda
-- com o e-mail de quem confirmou, do cadastro da equipe, que tem de estar em usuarios_autorizados.
create or replace function public.isabela_acao_decidir(p_proposta_msg text, p_decisao text, p_fone text,
                                                        p_msg_id text default null)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  r        record;
  v_membro json;
  v_equipe uuid;
  v_nome   text;
  v_pnome  text;
  v_pode   boolean;
  v_email  text;
  v_quem   text := coalesce(public.aprovacao_grupo_quem(), 'o Vitor e a pós-venda');
  v_res    json;
  v_n      int := 0;
  v_ja     text;
  v_nota   int;
  v_feitas text[] := '{}';
  v_erros  text[] := '{}';
  v_resp   text;
begin
  v_membro := public.equipe_por_fone(p_fone);
  v_equipe := nullif(v_membro->>'id', '')::uuid;
  v_nome := coalesce(v_membro->>'nome', 'número final ' || right(regexp_replace(coalesce(p_fone, ''), '\D', '', 'g'), 4));
  v_pnome := split_part(btrim(v_nome), ' ', 1);
  v_pode := v_equipe is not null and public.aprovacao_grupo_pode(v_equipe);

  if not exists (select 1 from public.isabela_acao where proposta_msg_id = p_proposta_msg) then
    return jsonb_build_object('acao', 'nada');
  end if;
  if not exists (select 1 from public.isabela_acao where proposta_msg_id = p_proposta_msg and status = 'proposta') then
    select string_agg(distinct case status when 'feita' then 'feita' when 'cancelada' then 'cancelada'
                                           when 'expirada' then 'expirou' else status end
                               || coalesce(' por ' || split_part(decidida_por, ' ', 1), '')
                               || coalesce(' às ' || to_char(decidida_em at time zone 'America/Sao_Paulo', 'HH24:MI'), ''), '; ')
      into v_ja from public.isabela_acao where proposta_msg_id = p_proposta_msg;
    return jsonb_build_object('acao', 'ja_decidida',
                              'responder', 'Essa já foi decidida (' || coalesce(v_ja, '?') || '). Nada foi mudado.');
  end if;

  update public.isabela_acao
     set status = 'expirada', decidida_em = now(), decidida_por = v_nome, decidida_msg_id = p_msg_id
   where proposta_msg_id = p_proposta_msg and status = 'proposta' and expira_em < now();
  get diagnostics v_n = row_count;
  if v_n > 0 then
    return jsonb_build_object('acao', 'expirada', 'responder',
      'Essa proposta passou de 2 horas e expirou. Nada foi feito: peça de novo, que eu confiro os dados de agora.');
  end if;

  if p_decisao = 'nao' then
    if not v_pode and not exists (select 1 from public.isabela_acao
                                   where proposta_msg_id = p_proposta_msg
                                     and public.fone_nucleo(pedida_fone) = public.fone_nucleo(p_fone)) then
      return jsonb_build_object('acao', 'sem_permissao',
                                'responder', 'Quem pode cancelar: quem pediu, ' || v_quem || '. Nada foi mudado.');
    end if;
    update public.isabela_acao
       set status = 'cancelada', decidida_em = now(), decidida_por = v_nome, decidida_msg_id = p_msg_id
     where proposta_msg_id = p_proposta_msg and status = 'proposta';
    return jsonb_build_object('acao', 'cancelada', 'responder', 'Combinado, não fiz nada.');
  end if;

  if not v_pode then
    return jsonb_build_object('acao', 'sem_permissao',
                              'responder', 'Quem confirma ações por aqui: ' || v_quem || '. Nada foi feito.');
  end if;
  select e.email into v_email from public.equipe e where e.id = v_equipe;
  if v_email is null or not exists (select 1 from public.usuarios_autorizados u where lower(u.email) = lower(v_email)) then
    return jsonb_build_object('acao', 'sem_acesso',
                              'responder', 'Não achei o seu acesso ao sistema (o e-mail no cadastro da equipe). Nada foi feito.');
  end if;
  perform set_config('request.jwt.claims', jsonb_build_object('email', v_email, 'role', 'authenticated')::text, true);

  for r in select * from public.isabela_acao
            where proposta_msg_id = p_proposta_msg and status = 'proposta' order by id for update
  loop
    begin
      v_res := null;
      if r.tipo = 'anotar_causa' then
        v_res := public.salvar_causa((r.args->>'usina_id')::uuid, r.args->>'causa', r.args->>'nota',
                                     (r.args->>'cliente_avisado')::boolean);
      elsif r.tipo = 'segurar_mensagem' then
        update public.regua_contatos c
           set status = 'pulado',
               bloqueio_motivo = 'segurada no grupo do pós-venda' || coalesce(': ' || nullif(r.args->>'motivo', ''), ''),
               status_aprovacao = case when m.precisa_aprovacao then 'recusada' else c.status_aprovacao end,
               aprovada_em = case when m.precisa_aprovacao then now() else c.aprovada_em end,
               aprovada_por = case when m.precisa_aprovacao then v_nome || ' (grupo do pós-venda)' else c.aprovada_por end
          from public.regua_modelos m
         where c.id = (r.args->>'regua_id')::bigint and m.codigo = c.modelo and c.status = 'pendente';
        get diagnostics v_n = row_count;
        v_res := case when v_n = 1 then json_build_object('ok', true)
                      else json_build_object('erro', 'a mensagem já tinha saído da fila') end;
      elsif r.tipo = 'fechar_espera' then
        v_res := public.atendimento_fechar((r.args->>'espera_id')::bigint, r.args->>'como', r.args->>'obs');
      elsif r.tipo = 'anotar_obra' then
        insert into public.obra_nota (obra_id, tipo, texto, aconteceu_em, criado_por)
        values ((r.args->>'obra_id')::uuid, r.args->>'tipo', r.args->>'texto', (r.args->>'data')::date, v_email);
        v_res := json_build_object('ok', true);
      elsif r.tipo = 'indicacao_telefone' then
        v_res := public.indicacao_telefone((r.args->>'indicacao_id')::bigint, r.args->>'telefone');
      elsif r.tipo in ('marcar_google', 'brinde_entregue') then
        select nota into v_nota from public.nps where obra_id = (r.args->>'obra_id')::uuid;
        v_res := public.registrar_nps_manual((r.args->>'obra_id')::uuid, v_nota, null,
                                             r.tipo = 'marcar_google', null, r.tipo = 'brinde_entregue',
                                             case when r.tipo = 'brinde_entregue' then (r.args->>'data')::date
                                                  else (now() at time zone 'America/Sao_Paulo')::date end);
      end if;
      if v_res is null or (v_res::jsonb ? 'erro') then
        update public.isabela_acao
           set status = 'erro', decidida_em = now(), decidida_por = v_nome, decidida_msg_id = p_msg_id,
               resultado = coalesce(v_res::jsonb, '{}'::jsonb)
         where id = r.id;
        v_erros := v_erros || (r.descricao || ': ' || coalesce(v_res::jsonb->>'erro', 'sem resposta'));
      else
        update public.isabela_acao
           set status = 'feita', decidida_em = now(), decidida_por = v_nome, decidida_msg_id = p_msg_id,
               resultado = v_res::jsonb
         where id = r.id;
        v_feitas := v_feitas || r.descricao;
      end if;
    exception when others then
      update public.isabela_acao
         set status = 'erro', decidida_em = now(), decidida_por = v_nome, decidida_msg_id = p_msg_id,
             resultado = jsonb_build_object('erro', sqlerrm)
       where id = r.id;
      v_erros := v_erros || (r.descricao || ': ' || sqlerrm);
    end;
  end loop;

  v_resp := case when cardinality(v_feitas) > 0 then '✅ Feito, ' || v_pnome || E':\n• ' || array_to_string(v_feitas, E'\n• ')
                 else '' end
         || case when cardinality(v_erros) > 0
                 then case when cardinality(v_feitas) > 0 then E'\n' else '' end
                      || E'⚠️ Não consegui:\n• ' || array_to_string(v_erros, E'\n• ')
                 else '' end;
  return jsonb_build_object('acao', 'feita', 'feitas', cardinality(v_feitas), 'erros', cardinality(v_erros),
                            'responder', v_resp);
end $f$;

-- ---------------------------------------------------------------------
-- 9. Rascunho de mensagem para cliente: vai para a régua e passa pela aprovação do grupo
-- ---------------------------------------------------------------------
create or replace function public.isabela_rascunho_criar(p_conversa bigint, p_obra uuid, p_texto text, p_fone text,
                                                          p_simular boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  o      public.obras%rowtype;
  v_txt  text := btrim(coalesce(p_texto, ''));
  v_bloq text;
  v_id   bigint;
  v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
begin
  select * into o from public.obras where id = p_obra;
  if not found then return jsonb_build_object('erro', 'obra não encontrada'); end if;
  if o.cancelada_em is not null then return jsonb_build_object('erro', 'obra cancelada: nada vai para o grupo dela'); end if;
  if length(v_txt) < 20 then return jsonb_build_object('erro', 'texto curto demais'); end if;
  if length(v_txt) > 1500 then return jsonb_build_object('erro', 'texto longo demais (até 1500 caracteres)'); end if;
  v_bloq := public.regua_bloqueio(o.id, 'isabela_rascunho');
  if v_bloq is not null then return jsonb_build_object('erro', 'a régua não mandaria esta mensagem: ' || v_bloq); end if;
  if p_simular then
    return jsonb_build_object('ok', true, 'simulada', true, 'cliente', o.cliente, 'contrato', o.contrato);
  end if;
  insert into public.regua_contatos (obra_id, modelo, data_programada, data_limite, status, texto_custom, status_aprovacao)
  values (o.id, 'isabela_rascunho', v_hoje, v_hoje + 3, 'pendente', v_txt, 'aguardando')
  returning id into v_id;
  return jsonb_build_object('ok', true, 'regua_id', v_id, 'cliente', o.cliente, 'contrato', o.contrato,
                            'vale_ate', public.isabela_dia(v_hoje + 3));
end $f$;

-- ---------------------------------------------------------------------
-- 10. Permissões: só o service_role (a edge function e o webhook) chama
-- ---------------------------------------------------------------------
do $g$
declare f record;
begin
  for f in select p.oid::regprocedure as sig, p.proname
             from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public'
              and (p.proname like 'isabela\_%' or p.proname = 'grupo_posvenda_gravar')
  loop
    execute format('revoke execute on function %s from public', f.sig);
    execute format('revoke execute on function %s from anon', f.sig);
    if f.proname in ('isabela_norm', 'isabela_quando', 'isabela_dia', 'isabela_fone', 'isabela_parse_data') then
      execute format('grant execute on function %s to authenticated, service_role', f.sig);
    else
      execute format('revoke execute on function %s from authenticated', f.sig);
      execute format('grant execute on function %s to service_role', f.sig);
    end if;
  end loop;
end $g$;
