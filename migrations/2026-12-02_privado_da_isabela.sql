-- 02/12 (item 8): quem escreve no PRIVADO da Isabela (18 99690-6474) entra na escada.
--
-- Até hoje o webhook descartava tudo o que não era grupo ("não é grupo"): o cliente que
-- escrevia direto para o número da Isabela não ficava gravado, não entrava na escada
-- (1 h útil → vendedor, 2 h → pós-venda, aviso de horário no fim de semana) e ninguém
-- era avisado. Agora (webhook-whatsapp-v2 v7):
--
--   * telefone de obra (obras.telefone, clientes.telefone ou o telefone extra da
--     autoleitura) → a mensagem entra em mensagens_recebidas na obra, com grupo_id =
--     o telefone (sem "-group"), e segue o caminho de sempre (classificação, NPS,
--     "pediu para sair?", indicação). Quem escolhe a obra é obra_por_fone();
--   * o que sai pelo número da Isabela para esse telefone (alguém digitando no
--     WhatsApp dela, ou a autoleitura, ou o aviso de horário) entra como da equipe —
--     automática com a assinatura ou quando a Z-API diz que saiu pela API (fromApi);
--   * telefone da equipe → ignorado (são os avisos que a Isabela manda à equipe e as
--     respostas da equipe a eles);
--   * número que não é de obra nem da equipe → contato_privado (um por número, com o
--     último texto e a senha escondida) e um aviso à pós-venda, no máximo um por número
--     a cada 24 h e privado_aviso_max_dia (10) por dia.
--
-- A escada (atendimento_candidatos) passa a separar as conversas: a resposta de gente
-- da equipe fecha a espera da MESMA conversa (grupo ou privado), não a outra. A espera
-- continua uma por obra: começa na primeira mensagem sem resposta de qualquer das duas
-- e o aviso de horário vai para onde o cliente escreveu por último ('grupo' passa a
-- ser essa conversa; 'privado' diz se é o privado). Se a equipe respondeu na outra
-- conversa, a IA relê e decide se aquilo respondeu (isabela-atendimento).
--
-- Conferido antes de gravar: a função nova, em 721 pontos de 45 dias (de 90 em 90 min,
-- 6.672 candidatos), devolve exatamente o mesmo que a antiga, inclusive o grupo — não
-- há mensagem de privado gravada ainda, então para os grupos nada muda.
--
-- A Z-API não documenta o campo fromApi (aparece nos exemplos, sem descrição). Por isso
-- ele fica gravado em mensagens_recebidas.via_api nas mensagens que saem pelo número,
-- para conferir com os envios conhecidos. Errar para o lado de "automática" só faz a
-- escada avisar a mais; o contrário fechava espera de cliente sem resposta.

-- 1) o que a Z-API disse do envio (fromApi) nas mensagens que saem pelo número da Isabela
alter table public.mensagens_recebidas add column if not exists via_api boolean;
comment on column public.mensagens_recebidas.via_api is
  'Só nas mensagens que saem pelo número da Isabela (fromMe): o fromApi da Z-API. true = saiu pela API (automação ou tela); false = alguém digitou no WhatsApp dela; nulo = a Z-API não informou (02/12).';

-- 2) o núcleo do telefone: DDD + os 8 últimos dígitos. O WhatsApp de celular antigo pode
-- chegar sem o 9 (5518 9xxxx-xxxx ou 5518 xxxx-xxxx): o núcleo é o mesmo nos dois.
create or replace function public.fone_nucleo(t text)
 returns text
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case when length(public.fone_norm(t)) between 10 and 11
              then left(public.fone_norm(t), 2) || right(public.fone_norm(t), 8) end;
$function$;

-- 3) quem da equipe escreveu: agora pelo núcleo (com ou sem o 9)
create or replace function public.equipe_por_fone(p_fone text)
 returns json
 language sql
 security definer
 set search_path to 'public'
as $function$
  select json_build_object('id', e.id, 'nome', e.nome, 'papel', e.papel)
  from equipe e
  where e.ativo
    and public.fone_nucleo(p_fone) is not null
    and (public.fone_nucleo(e.telefone) = public.fone_nucleo(p_fone)
         or exists (select 1 from unnest(coalesce(e.telefones_extra, '{}'::text[])) x
                    where public.fone_nucleo(x) = public.fone_nucleo(p_fone)))
  limit 1;
$function$;

-- 4) a obra dona de um telefone (o privado da Isabela). Mesmo critério da obra_do_grupo,
-- com o mais novo no fim: obra de visita do plano nunca; cancelada por último; em
-- andamento antes da concluída; com grupo antes da sem grupo; depois a mais nova.
create or replace function public.obra_por_fone(p_fone text)
 returns uuid
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  with alvo as (select public.fone_nucleo(p_fone) as nucleo),
  c as (
    select o.id from obras o, alvo a
     where a.nucleo is not null and public.fone_nucleo(o.telefone) = a.nucleo
    union
    select o.id from obras o join clientes cl on cl.id = o.cliente_id, alvo a
     where a.nucleo is not null and public.fone_nucleo(cl.telefone) = a.nucleo
    union
    select uc.obra_id from unidade_consumidora uc
      cross join lateral unnest(coalesce(uc.telefones_extra, '{}'::text[])) x, alvo a
     where a.nucleo is not null and uc.obra_id is not null and public.fone_nucleo(x) = a.nucleo
  )
  select o.id
  from c join obras o on o.id = c.id
  order by exists (select 1 from plano_visita pv where pv.obra_id = o.id),
           (o.cancelada_em is not null),
           coalesce(public.obra_ativa(o.id), false),
           (o.whatsapp_grupo_id is null),
           o.criado_em desc
  limit 1;
$function$;
revoke execute on function public.obra_por_fone(text) from public;
revoke execute on function public.obra_por_fone(text) from anon;
revoke execute on function public.obra_por_fone(text) from authenticated;
grant  execute on function public.obra_por_fone(text) to service_role;

-- 5) quem escreveu no privado sem ser cliente nem da equipe
create table if not exists public.contato_privado (
  chave text primary key,            -- o núcleo do telefone, ou o id @lid quando a Z-API não dá o número
  fone text,                         -- como veio da Z-API (com 55)
  nome text,                         -- o nome do WhatsApp
  primeira_em timestamptz not null default now(),
  ultima_em timestamptz not null default now(),
  mensagens integer not null default 0,
  ultimo_texto text,                 -- o último, com senha escondida, até 300 caracteres
  avisado_em timestamptz             -- o último aviso à pós-venda
);
comment on table public.contato_privado is
  'Quem escreveu no privado da Isabela sem ser telefone de obra nem da equipe (02/12): um por número, com o último texto. É daqui que a pós-venda é avisada (um aviso por número a cada 24 h).';
alter table public.contato_privado enable row level security;
do $p$ begin
  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'contato_privado'
                 and policyname = 'contato_privado_ler') then
    create policy contato_privado_ler on public.contato_privado for select to authenticated using (public.is_autorizado());
  end if;
end $p$;
revoke all on table public.contato_privado from anon;

create or replace function public.contato_privado_registrar(p_chave text, p_fone text, p_nome text, p_texto text,
  p_intervalo_h integer default 24, p_max_dia integer default 10)
 returns json
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
-- Guarda (ou soma) o contato e diz se é para avisar a pós-venda agora. O aviso fica
-- carimbado aqui mesmo, na mesma transação: duas entregas juntas da mesma mensagem
-- não viram dois avisos.
declare
  r contato_privado;
  v_hoje int;
  v_avisar boolean := false;
begin
  if coalesce(p_chave, '') = '' then return json_build_object('avisar', false, 'erro', 'sem chave'); end if;
  insert into contato_privado as c (chave, fone, nome, mensagens, ultimo_texto)
  values (p_chave, p_fone, nullif(p_nome, ''), 1, left(public.mascarar_credenciais(p_texto), 300))
  on conflict (chave) do update set
     fone = coalesce(excluded.fone, c.fone),
     nome = coalesce(excluded.nome, c.nome),
     ultima_em = now(),
     mensagens = c.mensagens + 1,
     ultimo_texto = excluded.ultimo_texto
  returning * into r;

  select count(*) into v_hoje from contato_privado
   where avisado_em >= (date_trunc('day', now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo');

  if (r.avisado_em is null or r.avisado_em < now() - make_interval(hours => greatest(coalesce(p_intervalo_h, 24), 1)))
     and v_hoje < greatest(coalesce(p_max_dia, 10), 0) then
    update contato_privado set avisado_em = now() where chave = p_chave;
    v_avisar := true;
  end if;
  return json_build_object('avisar', v_avisar, 'mensagens', r.mensagens, 'primeira_em', r.primeira_em,
                           'ultimo_texto', r.ultimo_texto);
end $function$;
revoke execute on function public.contato_privado_registrar(text, text, text, text, integer, integer) from public;
revoke execute on function public.contato_privado_registrar(text, text, text, text, integer, integer) from anon;
revoke execute on function public.contato_privado_registrar(text, text, text, text, integer, integer) from authenticated;
grant  execute on function public.contato_privado_registrar(text, text, text, text, integer, integer) to service_role;

-- 6) a escada separa as conversas (grupo × privado), e a espera continua uma por obra
create or replace function public.atendimento_candidatos(p_agora timestamptz default now(), p_desde_min timestamptz default null)
 returns json
 language sql
 stable security definer
 set search_path to 'public'
as $function$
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
      and m.tipo not in ('reacao', 'figurinha', 'outro')
      and coalesce(m.contexto, '') not in ('nps', 'autorizacao', 'sair', 'aceite_relatorio', 'automatica')
      and coalesce(m.metodo, '') not in ('aceite', 'optin', 'nps')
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

-- 7) a tela diz onde o cliente escreveu
create or replace function public.atendimento_painel(p_dias integer default 14)
 returns json
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  v_dias int := greatest(coalesce(p_dias, 14), 1);
  v_ini timestamptz := now() - make_interval(days => greatest(coalesce(p_dias, 14), 1));
begin
  if not is_autorizado() then return json_build_object('erro', 'sem permissão'); end if;
  return json_build_object(
    'ativo', coalesce((select valor from config where chave = 'atendimento_ativo'), '0') = '1',
    'fds_ativo', coalesce((select valor from config where chave = 'atendimento_fds_ativo'), '0') = '1',
    'desde', (select valor from config where chave = 'atendimento_desde'),
    'vendedor_min', (select valor from config where chave = 'atendimento_vendedor_min'),
    'posvenda_min', (select valor from config where chave = 'atendimento_posvenda_min'),
    'posvenda', (select nome from equipe where resp_posvenda and ativo order by nome limit 1),
    'exemplos', (select count(*) from atendimento_exemplo where ativo),
    'dias', v_dias,
    'esperas', coalesce((
      select json_agg(x order by x.aberta desc, x.ordem desc)
      from (
        select e.id, e.obra_id, o.cliente, o.contrato, v.nome as vendedor,
               (e.fechado_em is null) as aberta,
               coalesce(e.fechado_em, e.criado_em) as ordem,
               case when coalesce(e.parecer ->> 'pendente_desde', '') ~ '^\d{4}-\d{2}-\d{2}'
                    then (e.parecer ->> 'pendente_desde')::timestamptz else e.desde end as escreveu_em,
               e.ultima_msg_em,
               coalesce(e.parecer ->> 'trecho', '') as trecho,
               e.resumo, e.parecer ->> 'motivo' as motivo, coalesce(e.urgente, false) as urgente,
               e.precisa_resposta, e.ja_respondida,
               e.vendedor_avisado_em, e.posvenda_avisado_em, e.fds_avisado_em,
               e.fechado_em, e.fechado_como, e.fechado_por, e.respondido_em,
               e.feedback, e.feedback_por, e.feedback_em,
               -- 02/12: 'privado' quando o cliente escreveu no privado da Isabela
               case when e.grupo_id like '%-group' then 'grupo' else 'privado' end as canal
        from atendimento_espera e
        join obras o on o.id = e.obra_id
        left join equipe v on v.id = e.vendedor_id
        where e.fechado_em is null or coalesce(e.fechado_em, e.criado_em) >= v_ini
        order by (e.fechado_em is null) desc, coalesce(e.fechado_em, e.criado_em) desc
        limit 150
      ) x), '[]'::json)
  );
end $function$;

-- 8) as chaves (a edge function lê em toda rodada)
insert into public.config (chave, valor) values
  ('privado_ativo', '1'),
  ('privado_desconhecido_aviso', '1'),
  ('privado_aviso_max_dia', '10')
on conflict (chave) do nothing;
