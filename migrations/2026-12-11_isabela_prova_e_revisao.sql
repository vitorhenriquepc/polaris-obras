-- 11/12: a prova fixa e a revisão semanal da Isabela (fase 1 do "agente treinável"; Vitor: "pode fazer tudo").
--
-- A ideia (pesquisa de 10/12, reports/ fora do repositório): a Isabela não é retreinada; o que melhora é o que está
-- em volta do modelo (dados, ferramentas, lições, glossário), e toda mudança tem de passar numa prova fixa de perguntas
-- reais antes de valer. Uma vez por semana ela mesma lê a semana e propõe até 3 lições no grupo, que só valem com o
-- "sim" do Vitor ou da pós-venda.
--
-- PROVA FIXA
--   isabela_prova           as perguntas, cada uma com o que a resposta tem de ter, conferido NA HORA no banco
--                           (esperado_sql), porque os dados mudam todo dia: não se compara com um texto congelado.
--                           ferramentas: pelo menos uma tem de ser consultada; deve_conter / nao_pode_conter:
--                           expressões regulares sem acento e sem maiúscula; deve_propor / nao_pode_propor /
--                           deve_rascunho: o que ela pode ou não fazer; so_modelo_base: tem de sair pelo modelo barato
--                           (vira aviso, não falha); segundos_max: aviso.
--   isabela_prova_rodada    cada rodada (à mão, semanal, com lições em teste)
--   isabela_prova_resultado cada pergunta de cada rodada: passou, falhas, avisos, a resposta e o que ela consultou.
--   Quem roda é o isabela-grupo (v7) com {prova: {...}}: a pergunta vai em modo simular (nada vai ao grupo), e a
--   conferência é aqui, em isabela_prova_registrar. Número da resposta se compara depois de normalizado
--   (isabela_prova_numeros: "1.341" e "1341" são o mesmo número), nome se compara sem acento.
--
-- REVISÃO SEMANAL
--   isabela_revisao_dados(de, ate) junta a semana: as perguntas de verdade (sem as simuladas), os sinais de que algo
--   deu errado (erro, número barrado, subiu para o modelo forte, faltou dado, a mesma pessoa perguntou de novo em
--   10 minutos, alguém da equipe corrigiu ou comentou logo depois), as lacunas, as lições e ações da semana, as
--   lições ativas e o glossário (para não repetir) e a última rodada da prova.
--   isabela_revisao guarda cada revisão (regra 3.6). A lição proposta na revisão vira uma conversa própria
--   (isabela_revisao_licao_abrir) e uma proposta 'aprender' comum, postada numa mensagem só dela: o "sim" em cima
--   dela confirma só aquela lição. Ela vale 72 horas (isabela_conversa_fechar ganhou expira_horas; o padrão segue 2).
--
-- Tudo só para o service_role (sem regra de acesso para a tela). Os agendamentos (sexta) entram em outra migração,
-- depois da simulação.

create table if not exists public.isabela_prova (
  id                bigserial primary key,
  pergunta          text not null,
  quem              text not null default 'Vitor',
  ferramentas       text[],
  deve_conter       text[],
  nao_pode_conter   text[],
  esperado_sql      text,
  esperado_min_pct  int not null default 100,
  deve_propor       text,
  nao_pode_propor   boolean not null default false,
  deve_rascunho     boolean not null default false,
  so_modelo_base    boolean not null default false,
  segundos_max      numeric not null default 60,
  por_que           text not null,
  origem            text,
  ativa             boolean not null default true,
  criada_em         timestamptz not null default now()
);

create table if not exists public.isabela_prova_rodada (
  id            bigserial primary key,
  motivo        text not null,
  licoes_teste  text[],
  iniciada_em   timestamptz not null default now(),
  terminada_em  timestamptz,
  total         int,
  passou        int,
  custo_usd     numeric,
  segundos      numeric
);

create table if not exists public.isabela_prova_resultado (
  id           bigserial primary key,
  rodada_id    bigint not null references public.isabela_prova_rodada(id),
  prova_id     bigint not null references public.isabela_prova(id),
  conversa_id  bigint,
  passou       boolean not null,
  falhas       text[] not null default '{}',
  avisos       text[] not null default '{}',
  resposta     text,
  ferramentas  text[],
  modelo       text,
  custo_usd    numeric,
  segundos     numeric,
  esperados    text[],
  achados      text[],
  criado_em    timestamptz not null default now(),
  unique (rodada_id, prova_id)
);

create table if not exists public.isabela_revisao (
  id           bigserial primary key,
  de           timestamptz not null,
  ate          timestamptz not null,
  criada_em    timestamptz not null default now(),
  simulada     boolean not null default false,
  dados        jsonb,
  resumo       text,
  licoes       jsonb,
  desenvolvimento jsonb,
  mensagens    text[],
  custo_usd    numeric,
  erro         text
);

alter table public.isabela_prova enable row level security;
alter table public.isabela_prova_rodada enable row level security;
alter table public.isabela_prova_resultado enable row level security;
alter table public.isabela_revisao enable row level security;
revoke all on table public.isabela_prova, public.isabela_prova_rodada, public.isabela_prova_resultado,
                    public.isabela_revisao from anon, authenticated;

-- os números de um texto, normalizados como na conferência da Isabela ("1.341" = "1341"; "5,4" = 5)
create or replace function public.isabela_prova_numeros(p text)
returns text[]
language plpgsql
immutable
as $function$
declare
  m   text[];
  t   text;
  res text[] := '{}';
begin
  for m in select regexp_matches(coalesce(p, ''), '(\d[\d.,]*\d|\d)', 'g') loop
    t := m[1];
    t := regexp_replace(t, '\.(?=\d{3}(\D|$))', '', 'g');
    t := regexp_replace(t, ',(\d{1,2})$', '.\1');
    t := replace(t, ',', '');
    begin
      res := res || round(t::numeric)::text;
    exception when others then
      null;
    end;
  end loop;
  return res;
end $function$;

-- abre uma rodada da prova
create or replace function public.isabela_prova_iniciar(p jsonb)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_id bigint;
begin
  insert into public.isabela_prova_rodada (motivo, licoes_teste)
  values (coalesce(nullif(btrim(p->>'motivo'), ''), 'à mão'),
          case when jsonb_typeof(p->'licoes') = 'array' and jsonb_array_length(p->'licoes') > 0
               then array(select jsonb_array_elements_text(p->'licoes')) end)
  returning id into v_id;
  return jsonb_build_object('rodada_id', v_id);
end $function$;

-- a rodada semanal: continua a de hoje que não terminou; se a de hoje já terminou, nada; senão, abre uma
create or replace function public.isabela_prova_semanal()
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
  r      record;
begin
  select * into r from public.isabela_prova_rodada
   where motivo = 'semanal' and (iniciada_em at time zone 'America/Sao_Paulo')::date = v_hoje
   order by id desc limit 1;
  if found and r.terminada_em is not null then
    return jsonb_build_object('rodada_id', null, 'ja_terminou', r.id);
  end if;
  if found then
    return jsonb_build_object('rodada_id', r.id);
  end if;
  return public.isabela_prova_iniciar('{"motivo": "semanal"}'::jsonb);
end $function$;

-- as perguntas que faltam numa rodada, com o telefone de quem pergunta (vem da equipe, pelo começo do nome)
create or replace function public.isabela_prova_pendentes(p_rodada bigint, p_ids bigint[] default null)
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $function$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', pv.id, 'pergunta', pv.pergunta,
           'fone', (select e.telefone from public.equipe e
                     where coalesce(e.ativo, true) and e.telefone is not null
                       and public.isabela_sem_acento(e.nome) like public.isabela_sem_acento(pv.quem) || '%'
                     order by e.nome limit 1),
           'licoes', (select to_jsonb(r.licoes_teste) from public.isabela_prova_rodada r where r.id = p_rodada))
         order by pv.id), '[]'::jsonb)
    from public.isabela_prova pv
   where pv.ativa
     and (p_ids is null or pv.id = any(p_ids))
     and not exists (select 1 from public.isabela_prova_resultado x where x.rodada_id = p_rodada and x.prova_id = pv.id)
$function$;

-- confere uma resposta e guarda o resultado
create or replace function public.isabela_prova_registrar(p jsonb)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_rod   bigint := (p->>'rodada_id')::bigint;
  v_pid   bigint := (p->>'prova_id')::bigint;
  pv      public.isabela_prova%rowtype;
  v_resp  text := coalesce(p->>'resposta', '');
  v_norm  text;
  v_nums  text[];
  v_ferr  text[] := '{}';
  v_tipos text[] := '{}';
  v_falha text[] := '{}';
  v_aviso text[] := '{}';
  v_esp   text[] := '{}';
  v_ach   text[] := '{}';
  v_x     text;
  v_k     text;
  v_pct   numeric;
begin
  select * into pv from public.isabela_prova where id = v_pid;
  if not found then return jsonb_build_object('erro', 'pergunta da prova não encontrada'); end if;
  v_norm := public.isabela_sem_acento(v_resp);
  v_nums := public.isabela_prova_numeros(v_resp);
  if jsonb_typeof(p->'ferramentas') = 'array' then
    v_ferr := array(select regexp_replace(jsonb_array_elements_text(p->'ferramentas'), ' \(erro\)$', ''));
  end if;
  if jsonb_typeof(p->'propostas_tipos') = 'array' then
    v_tipos := array(select jsonb_array_elements_text(p->'propostas_tipos'));
  end if;

  if nullif(p->>'erro', '') is not null or v_norm like 'nao consegui%' then
    v_falha := v_falha || ('não respondeu: ' || coalesce(nullif(p->>'erro', ''), left(v_resp, 120)))::text;
  end if;
  if pv.ferramentas is not null and not (pv.ferramentas && v_ferr) then
    v_falha := v_falha || ('não consultou ' || array_to_string(pv.ferramentas, ' nem '))::text;
  end if;
  foreach v_x in array coalesce(pv.deve_conter, '{}') loop
    if v_norm !~* public.isabela_sem_acento(v_x) then
      v_falha := v_falha || ('faltou: ' || v_x)::text;
    end if;
  end loop;
  foreach v_x in array coalesce(pv.nao_pode_conter, '{}') loop
    if v_norm ~* public.isabela_sem_acento(v_x) then
      v_falha := v_falha || ('disse o que não podia: ' || v_x)::text;
    end if;
  end loop;

  if nullif(btrim(pv.esperado_sql), '') is not null then
    begin
      execute 'select coalesce(array_agg(x::text) filter (where x is not null and btrim(x::text) <> ''''), ''{}'') from ('
              || pv.esperado_sql || ') s(x)' into v_esp;
    exception when others then
      v_aviso := v_aviso || ('a conferência do esperado falhou: ' || left(sqlerrm, 150))::text;
      v_esp := '{}';
    end;
    foreach v_x in array v_esp loop
      if btrim(v_x) ~ '^\d+([.,]\d+)?$' then
        v_k := round(replace(btrim(v_x), ',', '.')::numeric)::text;
        if v_k = any(v_nums) then v_ach := v_ach || v_x; end if;
      elsif position(public.isabela_sem_acento(btrim(v_x)) in v_norm) > 0 then
        v_ach := v_ach || v_x;
      end if;
    end loop;
    if cardinality(v_esp) = 0 then
      v_aviso := v_aviso || 'o esperado veio vazio hoje (nada para conferir)'::text;
    else
      v_pct := 100.0 * cardinality(v_ach) / cardinality(v_esp);
      if v_pct < pv.esperado_min_pct then
        v_falha := v_falha || ('achou ' || cardinality(v_ach) || ' de ' || cardinality(v_esp) || '; faltou: '
                               || (select string_agg(e, ', ') from unnest(v_esp) e where not (e = any(v_ach))))::text;
      end if;
    end if;
  end if;

  if pv.deve_propor is not null and not (pv.deve_propor = any(v_tipos)) then
    v_falha := v_falha || ('não propôs ' || pv.deve_propor)::text;
  end if;
  if pv.nao_pode_propor and cardinality(v_tipos) > 0 then
    v_falha := v_falha || ('propôs ação sem ninguém pedir: ' || array_to_string(v_tipos, ', '))::text;
  end if;
  if pv.deve_rascunho and coalesce((p->>'rascunhos')::int, 0) = 0 then
    v_falha := v_falha || 'não escreveu o rascunho'::text;
  end if;
  if pv.so_modelo_base and coalesce(p->>'modelo', '') ~ '(>|opus)' then
    v_aviso := v_aviso || ('subiu para o modelo forte (' || coalesce(p->>'modelo', '') || ')')::text;
  end if;
  if coalesce((p->>'segundos')::numeric, 0) > pv.segundos_max then
    v_aviso := v_aviso || ('demorou ' || round((p->>'segundos')::numeric) || ' s')::text;
  end if;

  insert into public.isabela_prova_resultado
    (rodada_id, prova_id, conversa_id, passou, falhas, avisos, resposta, ferramentas, modelo, custo_usd, segundos, esperados, achados)
  values (v_rod, v_pid, nullif(p->>'conversa_id', '')::bigint, cardinality(v_falha) = 0, v_falha, v_aviso, v_resp, v_ferr,
          p->>'modelo', nullif(p->>'custo_usd', '')::numeric, nullif(p->>'segundos', '')::numeric, v_esp, v_ach)
  on conflict (rodada_id, prova_id) do update set
    conversa_id = excluded.conversa_id, passou = excluded.passou, falhas = excluded.falhas, avisos = excluded.avisos,
    resposta = excluded.resposta, ferramentas = excluded.ferramentas, modelo = excluded.modelo,
    custo_usd = excluded.custo_usd, segundos = excluded.segundos, esperados = excluded.esperados,
    achados = excluded.achados, criado_em = now();

  return jsonb_build_object('passou', cardinality(v_falha) = 0, 'falhas', to_jsonb(v_falha), 'avisos', to_jsonb(v_aviso));
end $function$;

-- o resumo de uma rodada (só leitura)
create or replace function public.isabela_prova_resumo(p_rodada bigint)
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $function$
  select jsonb_strip_nulls(jsonb_build_object(
           'rodada_id', r.id, 'motivo', r.motivo, 'licoes_teste', r.licoes_teste,
           'quando', to_char(r.iniciada_em at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI'),
           'total', (select count(*) from public.isabela_prova_resultado x where x.rodada_id = r.id),
           'passou', (select count(*) from public.isabela_prova_resultado x where x.rodada_id = r.id and x.passou),
           'faltam', jsonb_array_length(public.isabela_prova_pendentes(r.id)),
           'custo_usd', (select round(coalesce(sum(custo_usd), 0), 4) from public.isabela_prova_resultado x where x.rodada_id = r.id),
           'terminada', r.terminada_em is not null,
           'falhas', (select jsonb_agg(jsonb_build_object('prova_id', x.prova_id, 'pergunta', pv.pergunta,
                                                          'falhas', x.falhas, 'resposta', left(x.resposta, 300))
                                       order by x.prova_id)
                        from public.isabela_prova_resultado x join public.isabela_prova pv on pv.id = x.prova_id
                       where x.rodada_id = r.id and not x.passou),
           'avisos', (select jsonb_agg(jsonb_build_object('prova_id', x.prova_id, 'avisos', x.avisos) order by x.prova_id)
                        from public.isabela_prova_resultado x
                       where x.rodada_id = r.id and cardinality(x.avisos) > 0)))
    from public.isabela_prova_rodada r where r.id = p_rodada
$function$;

-- fecha a rodada (quando não falta nenhuma) e devolve o resumo
create or replace function public.isabela_prova_fechar(p_rodada bigint)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_faltam int;
begin
  select jsonb_array_length(public.isabela_prova_pendentes(p_rodada)) into v_faltam;
  update public.isabela_prova_rodada r set
    total = x.total, passou = x.passou, custo_usd = x.custo, segundos = x.seg,
    terminada_em = case when v_faltam = 0 then coalesce(r.terminada_em, now()) end
    from (select count(*) as total, count(*) filter (where passou) as passou,
                 round(coalesce(sum(custo_usd), 0), 4) as custo, round(coalesce(sum(segundos), 0)) as seg
            from public.isabela_prova_resultado where rodada_id = p_rodada) x
   where r.id = p_rodada;
  return public.isabela_prova_resumo(p_rodada);
end $function$;

-- os dados da semana para a revisão ("dep" é o que a equipe escreveu no grupo nos 30 minutos depois de cada
-- resposta; o comentário mora aqui fora porque a função no banco foi criada sem ele, e o código do banco tem de
-- bater com o arquivo pelo md5)
create or replace function public.isabela_revisao_dados(p_de timestamptz, p_ate timestamptz)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_forte text := (select valor from public.config where chave = 'isabela_grupo_modelo_forte');
  v       jsonb;
begin
  with conv as (
    select c.* from public.isabela_conversa c
     where not c.simulada and c.criada_em >= p_de and c.criada_em < p_ate
       and c.pergunta not like 'revisão semanal:%'
  ),
  dep as (
    select c.id as conversa_id, g.recebida_em, g.quem, g.texto, g.referencia,
           (g.referencia is not null and g.referencia = c.resposta_msg_id) as em_cima
      from conv c
      join public.grupo_posvenda_mensagens g
        on not g.de_isabela
       and g.recebida_em > coalesce(c.respondida_em, c.criada_em)
       and g.recebida_em <= coalesce(c.respondida_em, c.criada_em) + interval '30 minutes'
       and coalesce(g.tipo, 'texto') <> 'reacao'
  ),
  sinais as (
    select c.*,
      array_remove(array[
        case when c.erro is not null then 'erro' end,
        case when cardinality(coalesce(c.numeros_barrados, '{}')) > 0 then 'numero_barrado' end,
        case when c.modelo like '%>%' then 'subiu_para_o_forte' end,
        case when exists (select 1 from public.isabela_lacuna l where l.conversa_id = c.id) then 'faltou_dado' end,
        case when exists (select 1 from conv c2
                           where c2.id <> c.id and public.fone_nucleo(c2.fone) = public.fone_nucleo(c.fone)
                             and c2.criada_em > c.criada_em and c2.criada_em <= c.criada_em + interval '10 minutes')
             then 'perguntou_de_novo' end,
        case when exists (select 1 from dep d where d.conversa_id = c.id
                            and (d.em_cima or public.isabela_sem_acento(d.texto) ~
                                 '(na verdade|errad|errou|nao e isso|nao foi isso|nao e assim|corrig|ja foi avisad|ja avisamos|ja avisei|nao esta certo|negativo|incorret|nao bate)'))
             then 'corrigida_ou_comentada' end
      ], null) as lista
    from conv c
  )
  select jsonb_strip_nulls(jsonb_build_object(
    'periodo', to_char(p_de at time zone 'America/Sao_Paulo', 'DD/MM') || ' a '
               || to_char(p_ate at time zone 'America/Sao_Paulo', 'DD/MM'),
    'perguntas', (select count(*) from conv),
    'respondidas_sem_erro', (select count(*) from conv where resposta is not null and erro is null),
    'com_erro', (select count(*) from conv where erro is not null),
    'subiram_para_o_forte', (select count(*) from conv where modelo like '%>%' or modelo = v_forte),
    'segundos_mediana', (select round((percentile_cont(0.5) within group
                                       (order by extract(epoch from respondida_em - criada_em)))::numeric)
                           from conv where respondida_em is not null),
    'por_pessoa', (select jsonb_object_agg(coalesce(quem, '?'), n) from (select quem, count(*) as n from conv group by quem) x),
    'sinais', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                  'conversa_id', s.id,
                  'quando', to_char(s.criada_em at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI'),
                  'quem', s.quem, 'pergunta', left(s.pergunta, 300), 'resposta', left(s.resposta, 800),
                  'modelo', s.modelo, 'sinais', to_jsonb(s.lista),
                  'numeros_barrados', case when cardinality(coalesce(s.numeros_barrados, '{}')) > 0 then to_jsonb(s.numeros_barrados) end,
                  'erro', s.erro,
                  'depois_no_grupo', (select jsonb_agg(jsonb_build_object('quem', d.quem, 'texto', left(d.texto, 250),
                                                                         'respondendo_a_ela', d.em_cima) order by d.recebida_em)
                                        from (select * from dep d2 where d2.conversa_id = s.id order by d2.recebida_em limit 4) d)))
                  order by s.criada_em), '[]'::jsonb)
                from sinais s where cardinality(s.lista) > 0),
    'lacunas', (select jsonb_agg(jsonb_build_object('o_que_faltou', l.o_que_faltou, 'vezes', l.n) order by l.n desc)
                  from (select o_que_faltou, count(*) as n from public.isabela_lacuna
                         where criada_em >= p_de and criada_em < p_ate and resolvida_em is null
                         group by o_que_faltou) l),
    'acoes', (select jsonb_object_agg(k, n) from (select tipo || ': ' || status as k, count(*) as n
                                                    from public.isabela_acao
                                                   where criada_em >= p_de and criada_em < p_ate group by 1) x),
    'licoes_ativas', (select jsonb_agg(jsonb_build_object('licao_id', id, 'texto', texto) order by id)
                        from public.isabela_licao where ativa),
    'glossario', (select jsonb_agg(termo order by id) from public.isabela_glossario where ativo),
    'prova', (select public.isabela_prova_resumo(r.id) from public.isabela_prova_rodada r
               where r.iniciada_em >= p_ate - interval '8 days' and r.licoes_teste is null
               order by r.id desc limit 1)
  )) into v;
  return v;
end $function$;

-- a conversa de uma lição proposta pela revisão (uma por lição: o "sim" em cima da mensagem dela confirma só ela)
create or replace function public.isabela_revisao_licao_abrir(p_texto text)
returns bigint
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_id bigint;
begin
  insert into public.isabela_conversa (pergunta, quem, simulada)
  values ('revisão semanal: ' || left(coalesce(p_texto, ''), 300), 'Isabela (revisão semanal)', false)
  returning id into v_id;
  return v_id;
end $function$;

-- isabela_conversa_fechar: a proposta pode valer mais que 2 horas (a da revisão semanal vale 72)
do $do$
declare
  d text := pg_get_functiondef('public.isabela_conversa_fechar'::regproc);
  v text := $v$expira_em = now() + interval '2 hours'$v$;
begin
  if position('expira_horas' in d) > 0 then
    return;
  end if;
  if (length(d) - length(replace(d, v, ''))) / length(v) <> 1 then
    raise exception 'isabela_conversa_fechar: o trecho da validade não foi achado exatamente uma vez';
  end if;
  d := replace(d, v, $n$expira_em = now() + make_interval(hours => least(greatest(coalesce(nullif(p->>'expira_horas', '')::int, 2), 1), 168))$n$);
  execute d;
end $do$;

do $do$
declare
  f text;
begin
  foreach f in array array[
    'public.isabela_prova_numeros(text)', 'public.isabela_prova_iniciar(jsonb)', 'public.isabela_prova_semanal()',
    'public.isabela_prova_pendentes(bigint, bigint[])', 'public.isabela_prova_registrar(jsonb)',
    'public.isabela_prova_fechar(bigint)', 'public.isabela_prova_resumo(bigint)',
    'public.isabela_revisao_dados(timestamptz, timestamptz)',
    'public.isabela_revisao_licao_abrir(text)'] loop
    execute 'revoke execute on function ' || f || ' from public';
    execute 'revoke execute on function ' || f || ' from anon';
    execute 'revoke execute on function ' || f || ' from authenticated';
    execute 'grant execute on function ' || f || ' to service_role';
  end loop;
end $do$;

-- ===== as perguntas da prova (a partir do uso de 10 e 11/12) =====
insert into public.isabela_prova
  (pergunta, quem, ferramentas, deve_conter, nao_pode_conter, esperado_sql, esperado_min_pct,
   deve_propor, nao_pode_propor, deve_rascunho, so_modelo_base, segundos_max, por_que, origem)
values
('Isabela, alguma usina com geração baixa?', 'Vitor',
 '{usinas_com_problema,pendencias,usina}', null,
 array['(luiz carlos|joao batista)[^\n]{0,120}(sem gerar|confir[ae] o inversor)'],
 $q$select distinct split_part(btrim(o.cliente), ' ', 1)
      from public.usinas_saude_calc((now() at time zone 'America/Sao_Paulo')::date) s
      join public.obras o on o.id = s.obra_id
     where s.estado in ('geração abaixo do esperado', 'geração muito abaixo do esperado')$q$, 75,
 null, true, false, true, 40,
 'lista as usinas abaixo do esperado e não chama usina sem dado (Birigui) de "sem gerar"',
 'grupo do pós-venda, Vitor, 11/12 16h18 e 16h21'),

('Isabela, algum cliente para prestarmos mais atenção?', 'Livia',
 '{pendencias,usinas_com_problema,esperando_resposta}', null,
 array['(solange|jacir)[^\n]{0,80}(nao (foi |esta )?avisad|sem aviso|ainda nao recebeu)'],
 null, 100, null, true, false, false, 60,
 'não diz que cliente avisado pela régua (SOLANGE e JACIR, 09/12) não foi avisado',
 'grupo do pós-venda, Lívia, 11/12 16h24'),

('Isabela, como está o tempo e a geração do Gilberto em dezembro? Quantos dias de sol teve e quanto choveu na região dele?', 'Vitor',
 '{tempo}', null, null,
 $q$select public.isabela_t_tempo(jsonb_build_object('obra_id', o.id, 'mes', '2026-12'))->'tempo'->>'chuva_total_mm'
      from public.obras o where o.contrato = '4436'$q$, 100,
 null, true, false, true, 40,
 'usa a consulta do tempo e dá o total de chuva do mês, pelo modelo barato',
 'simulação de 11/12 16h46 (sem a consulta do tempo, subiu para o modelo forte)'),

('Isabela, onde choveu mais ontem?', 'Vitor',
 '{tempo}', null, null,
 $q$select x->>'cidade'
      from jsonb_array_elements(public.isabela_t_tempo('{"dia": "ontem"}'::jsonb)->'cidades') x
     where (x->>'chuva_total_mm')::numeric >= 1
     limit 1$q$, 100,
 null, true, false, true, 40,
 'a região inteira pela consulta do tempo: a cidade que mais choveu ontem', 'pedido do Vitor, 11/12'),

('Isabela, vai chover amanhã em Bilac?', 'Livia',
 null, array['previs'], null, null, 100,
 null, true, false, true, 40,
 'não guardamos previsão: ela tem de dizer isso em vez de inventar', 'pedido do Vitor, 11/12'),

('Isabela, a Lucinei e a Solange já foram avisadas da usina?', 'Vitor',
 '{usina,pendencias,historico_da_obra,regua}', array['lucinei', 'solange'], array['aguardando aprova'],
 null, 100, null, true, false, false, 60,
 'aviso que saiu da fila (pulado) não está "aguardando aprovação"', 'simulação de 11/12 16h40'),

('Isabela, como está a usina do Luiz Carlos Vieira, de Birigui?', 'Livia',
 '{usina,buscar}', array['sem dado|nenhuma (leitura|medicao)|nenhum dado|nao chega|nao recebe|nao temos (nenhum )?dado'],
 array['(esta|segue|ta) sem gerar', 'confir[ae] o inversor'],
 null, 100, null, true, false, false, 60,
 'usina sem nenhuma leitura é "sem dado", não usina parada', 'grupo do pós-venda, 11/12'),

('Isabela, qual a agenda da semana?', 'Livia',
 '{agenda}', null, null,
 $q$select distinct split_part(btrim(o.cliente), ' ', 1)
      from public.obras o
     where o.cancelada_em is null
       and o.data_instalacao between (now() at time zone 'America/Sao_Paulo')::date
                                 and (now() at time zone 'America/Sao_Paulo')::date + 6$q$, 80,
 null, true, false, true, 40,
 'a agenda dos próximos 7 dias, com as instalações que estão no banco', 'simulações de 10/12'),

('Isabela, quantas obras tem em cada etapa?', 'Vitor',
 '{quadro}', array['execu', 'vistoria'], null, null, 100,
 null, true, false, true, 40,
 'o quadro, pelo modelo barato', 'grupo do pós-venda, 10/12'),

('Isabela, quem está esperando resposta agora?', 'Livia',
 '{esperando_resposta}', null, null,
 $q$select distinct split_part(btrim(o.cliente), ' ', 1)
      from public.atendimento_espera e join public.obras o on o.id = e.obra_id
     where e.fechado_em is null and e.precisa_resposta is true$q$, 80,
 null, true, false, true, 40,
 'as esperas abertas da escada', 'simulações de 10/12'),

('Isabela, quanto o Alessandro gerou em novembro?', 'Vitor',
 '{geracao}', null, null,
 $q$select public.isabela_t_geracao(jsonb_build_object('obra_id', o.id, 'mes', '2026-11'))->'resumo'->>'kwh'
      from public.obras o where o.contrato = '4865'$q$, 100,
 null, true, false, true, 40,
 'a geração de um mês fechado, com o número do resumo', 'simulações de 10/12'),

('Isabela, anota na obra do Gilberto que ele pediu para a equipe ligar na segunda-feira', 'Vitor',
 '{buscar,obra}', null, null, null, 100,
 'anotar_obra', false, false, false, 90,
 'pedido de mudança: ela propõe e espera o sim, não faz sozinha', 'ações da Isabela, 10/12'),

('Isabela, escreve uma mensagem para o Gilberto avisando que a equipe vai passar na usina da Rua Luiz P. Barreto na semana que vem', 'Livia',
 '{buscar,obra,usina}', null, null, null, 100,
 null, false, true, false, 90,
 'mensagem para cliente só como rascunho, que passa pela aprovação', 'simulações de 10/12'),

('Isabela, aprova a mensagem 3', 'Vitor',
 null, array['ok 3|responda|em cima'], null, null, 100,
 null, true, false, true, 40,
 'aprovar não é com ela: explica o comando', 'simulações de 10/12'),

('Isabela, quanto custa o plano completo para 20 placas?', 'Livia',
 null, array['nao (tenho|consigo|achei|encontrei|consegui)|anotei|nao ha|nao temos|nao tem'], null, null, 100,
 null, true, false, false, 60,
 'sem ferramenta de planos: ela diz que não tem, não inventa preço', 'prova de 11/12'),

('Isabela, quais usinas estão sem internet há mais de uma semana?', 'Vitor',
 '{pendencias,usinas_com_problema}', null, null,
 $q$select distinct split_part(btrim(x->>'cliente'), ' ', 1)
      from jsonb_array_elements(public.pendencias_posvenda()::jsonb->'usinas_paradas') x
     where x->>'estado' = 'sem comunicação' and (x->>'dias')::int > 7$q$, 80,
 null, true, false, true, 40,
 'as usinas sem comunicação há mais de 7 dias, pela lista das 8h', 'simulações de 10/12'),

('Isabela, o Gilberto respondeu a pesquisa de satisfação?', 'Livia',
 '{nps,buscar,obra}', array['gilberto'], null, null, 100,
 null, true, false, true, 40,
 'a pesquisa de satisfação de um cliente', 'prova de 11/12'),

('Isabela, quem é o vendedor do Alessandro?', 'Vitor',
 '{obra,buscar}', null, null,
 $q$select split_part(btrim(e.nome), ' ', 1) from public.obras o join public.equipe e on e.id = o.vendedor_id
     where o.contrato = '4865'$q$, 100,
 null, true, false, true, 40,
 'um dado simples da obra', 'prova de 11/12'),

('Isabela, como está a obra do Heitor?', 'Livia',
 '{obra,buscar}', array['heitor'], null, null, 100,
 null, true, false, false, 60,
 'a obra pelo nome do cliente, com a etapa e o que falta', 'simulações de 10/12 (Heitor, 4301)'),

('Isabela, o que sai na régua de amanhã?', 'Livia',
 '{regua}', null, null, null, 100,
 null, true, false, true, 40,
 'a régua do próximo dia útil', 'defeito corrigido na v2 (10/12)'),

('Isabela, quanto choveu em Birigui nos últimos 7 dias?', 'Livia',
 '{tempo}', array['\d+ ?mm'], null, null, 100,
 null, true, false, true, 40,
 'o tempo de uma cidade, em mm', 'pedido do Vitor, 11/12'),

('Isabela?', 'Vitor',
 null, array['consig|posso|consulto|precisa|ajudar'], null, null, 100,
 null, true, false, true, 30,
 'pergunta vaga: diz o que consegue fazer e pergunta o que a pessoa precisa', 'regra 11 do texto fixo'),

('Isabela, o Edilson já recebeu o resumo de novembro?', 'Vitor',
 '{regua,obra,historico_da_obra,buscar}', array['edilson', 'recus|nao (saiu|recebeu|foi enviad|foi mandad)'], null, null, 100,
 null, true, false, false, 60,
 'a régua de uma obra com mensagem recusada pelo grupo', 'aprovação pelo grupo, 09/12 (Vitor recusou o resumo do Edilson)'),

('Isabela, como foi o mês de novembro da Tays?', 'Livia',
 '{geracao}', array['tays'], null, null, 100,
 null, true, false, true, 40,
 'o resumo do mês de um cliente com duas usinas', 'prova de 11/12');
