-- 2026-12-12 — A escada da Isabela avisa a pós-venda quando a IA não consegue ler a conversa de um grupo
--
-- Pedido do Vitor em 12/12 ("Sim" à recomendação de avisar quando a escada não consegue ler um grupo).
-- Armadilha 57: quando a IA recusa a leitura de um grupo (o emoji partido de 08/12 fez a API responder
-- 400 em toda rodada no grupo do 4483), a isabela-atendimento punha o erro só na resposta do cron e
-- tentava de novo a cada 15 minutos, calada. O grupo ficava sem a escada: o cliente que esperasse
-- resposta lá não gerava aviso a ninguém, das 8h às 11h15.
--
-- Agora cada falha vira um episódio em atendimento_falha_ia (um aberto por obra):
--   * a isabela-atendimento (v16) registra a falha a cada rodada (atendimento_falha_ia_registrar) e,
--     quando ela passa de atendimento_falha_ia_min (45) minutos, avisa a pós-venda no grupo (tipo
--     escada do avisar_equipe.ts), no expediente, uma vez por episódio a cada 24 h, e carimba o aviso
--     (atendimento_falha_ia_avisada);
--   * o episódio fecha (atendimento_falha_ia_voltou) quando a IA volta a ler aquele grupo ('leu') ou
--     quando a obra sai da lista da escada ('saiu_da_lista': alguém da equipe respondeu no grupo);
--   * falha que dura menos de 45 minutos (o limite da API, 429 e 529, que passa na rodada seguinte)
--     não avisa ninguém, e nada se apaga (regra 3.6).
-- Liga/desliga o aviso: config.atendimento_falha_ia_aviso (1). O registro do episódio continua com o
-- aviso desligado. p_min só serve ao simulado (a função recebe o número para testar o aviso sem esperar
-- 45 minutos); no ao vivo vale a config.
--
-- Simulado antes de ligar, num bloco que termina em erro (nada gravado): primeira falha, falha que
-- passa de 45 minutos, segunda falha no mesmo dia, falha 25 horas depois, a volta e a obra que sai da
-- lista. Ver o fim do arquivo.

create table if not exists public.atendimento_falha_ia (
  id bigint generated always as identity primary key,
  obra_id uuid not null references public.obras(id),
  grupo_id text,
  primeira_em timestamptz not null default now(),
  ultima_em timestamptz not null default now(),
  vezes integer not null default 1,
  ultimo_erro text,
  avisado_em timestamptz,
  avisos integer not null default 0,
  voltou_em timestamptz,
  voltou_como text check (voltou_como in ('leu', 'saiu_da_lista'))
);
comment on table public.atendimento_falha_ia is
  'Cada episódio em que a IA da escada da Isabela não consegue ler a conversa de um grupo (12/12). Um aberto por obra; nada se apaga.';
create unique index if not exists atendimento_falha_ia_uma_aberta
  on public.atendimento_falha_ia (obra_id) where voltou_em is null;
alter table public.atendimento_falha_ia enable row level security;
-- sem policy: só o service_role (a isabela-atendimento) lê e grava
revoke all on table public.atendimento_falha_ia from anon, authenticated;

insert into public.config (chave, valor) values
  ('atendimento_falha_ia_aviso', '1'),
  ('atendimento_falha_ia_min', '45')
on conflict (chave) do nothing;

-- registra a falha desta rodada e diz se é hora de avisar (no simulado, só diz)
create or replace function public.atendimento_falha_ia_registrar(
  p_obra uuid, p_grupo text, p_erro text, p_simular boolean default true, p_min integer default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v public.atendimento_falha_ia%rowtype;
  v_min integer := coalesce(p_min,
    nullif(trim((select valor from public.config where chave = 'atendimento_falha_ia_min')), '')::integer, 45);
  v_primeira timestamptz;
  v_avisado timestamptz;
  v_vezes integer;
begin
  if p_simular then
    select * into v from public.atendimento_falha_ia where obra_id = p_obra and voltou_em is null;
    v_primeira := coalesce(v.primeira_em, now());
    v_avisado := v.avisado_em;
    v_vezes := coalesce(v.vezes, 0) + 1;
  else
    insert into public.atendimento_falha_ia (obra_id, grupo_id, ultimo_erro)
      values (p_obra, p_grupo, left(p_erro, 300))
      on conflict (obra_id) where voltou_em is null
      do update set ultima_em = now(),
                    vezes = public.atendimento_falha_ia.vezes + 1,
                    ultimo_erro = excluded.ultimo_erro,
                    grupo_id = coalesce(excluded.grupo_id, public.atendimento_falha_ia.grupo_id)
      returning * into v;
    v_primeira := v.primeira_em;
    v_avisado := v.avisado_em;
    v_vezes := v.vezes;
  end if;
  return jsonb_build_object(
    'id', v.id,
    'simular', p_simular,
    'desde', v_primeira,
    'vezes', v_vezes,
    'minutos', floor(extract(epoch from now() - v_primeira) / 60)::integer,
    'avisar', (now() - v_primeira >= make_interval(mins => v_min))
              and (v_avisado is null or v_avisado < now() - interval '24 hours'));
end
$$;

-- carimba o aviso que saiu
create or replace function public.atendimento_falha_ia_avisada(p_id bigint)
returns void
language sql
security definer
set search_path = public
as $$
  update public.atendimento_falha_ia set avisado_em = now(), avisos = avisos + 1 where id = p_id;
$$;

-- fecha os episódios abertos destas obras: 'leu' (a IA voltou a ler) ou 'saiu_da_lista'
create or replace function public.atendimento_falha_ia_voltou(p_obras uuid[], p_como text)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  n integer;
begin
  update public.atendimento_falha_ia set voltou_em = now(), voltou_como = p_como
   where obra_id = any(p_obras) and voltou_em is null;
  get diagnostics n = row_count;
  return n;
end
$$;

revoke execute on function public.atendimento_falha_ia_registrar(uuid, text, text, boolean, integer) from public;
revoke execute on function public.atendimento_falha_ia_registrar(uuid, text, text, boolean, integer) from anon, authenticated;
grant execute on function public.atendimento_falha_ia_registrar(uuid, text, text, boolean, integer) to service_role;
revoke execute on function public.atendimento_falha_ia_avisada(bigint) from public;
revoke execute on function public.atendimento_falha_ia_avisada(bigint) from anon, authenticated;
grant execute on function public.atendimento_falha_ia_avisada(bigint) to service_role;
revoke execute on function public.atendimento_falha_ia_voltou(uuid[], text) from public;
revoke execute on function public.atendimento_falha_ia_voltou(uuid[], text) from anon, authenticated;
grant execute on function public.atendimento_falha_ia_voltou(uuid[], text) to service_role;

-- Ensaio (rodado num bloco que termina em erro; nada fica gravado):
-- do $t$
-- declare o uuid := (select id from obras where contrato = '4483'); r jsonb; s text := '';
-- begin
--   r := atendimento_falha_ia_registrar(o, 'g', 'IA respondeu 400', false);          -- 1ª falha: avisar = false
--   update atendimento_falha_ia set primeira_em = now() - interval '50 minutes' where obra_id = o and voltou_em is null;
--   r := atendimento_falha_ia_registrar(o, 'g', 'IA respondeu 400', false);          -- 50 min: avisar = true
--   perform atendimento_falha_ia_avisada((r->>'id')::bigint);
--   r := atendimento_falha_ia_registrar(o, 'g', 'IA respondeu 400', false);          -- já avisado hoje: false
--   update atendimento_falha_ia set avisado_em = now() - interval '25 hours' where obra_id = o and voltou_em is null;
--   r := atendimento_falha_ia_registrar(o, 'g', 'IA respondeu 400', false);          -- 25 h depois: true
--   perform atendimento_falha_ia_voltou(array[o], 'leu');                            -- fecha
--   r := atendimento_falha_ia_registrar(o, 'g', 'IA respondeu 400', true);           -- simulado: não grava
--   raise exception 'ENSAIO: %', s;
-- end $t$;
