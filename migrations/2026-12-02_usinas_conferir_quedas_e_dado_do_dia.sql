-- 02/12 (item 21): as propostas da pesquisa de 14/11 sobre usinas, aprovadas pelo Vitor.
--
-- 1) "Conferir agora" na aba Usinas: usina_conferir_agora() pede ao usina-status o modo
--    "voltou?" (o mesmo do cron de hora em hora: só registra a volta, nunca queda nova
--    nem alerta). Uma vez a cada 5 minutos, e o token do cron não sai do banco.
-- 2) Cada queda como ocorrência: usina_quedas(dias) monta, das leituras do SolarView
--    (usina_leitura), as quedas de comunicação de cada usina — começo, volta e quantas
--    horas —, para saber quem cai mais e quanto tempo leva para voltar. Não é tabela
--    nova: as leituras já guardam tudo, e uma tabela à parte ia divergir delas. A hora
--    é aproximada: a queda é vista na leitura completa (9h15, 13h15, 16h15) e a volta, no
--    "voltou?" de hora em hora. Queda que começa num dia em que o cliente desliga a
--    usina de propósito (desliga_dias_semana) não conta, como na conexão instável.
-- 3) O dado do dia de quem está sem comunicar: o "voltou?" lê, para cada usina ainda
--    "sem comunicar", a geração de hoje no SolarView. Se chegou dado, a tela mostra
--    ("mas o dado de hoje está chegando: 12,3 kWh") — sinal de que o inversor voltou a
--    falar antes do status mudar. Fica em usinas.geracao_hoje_kwh / _em / _dia.

alter table public.usinas add column if not exists geracao_hoje_kwh numeric;
alter table public.usinas add column if not exists geracao_hoje_em timestamptz;
alter table public.usinas add column if not exists geracao_hoje_dia date;
comment on column public.usinas.geracao_hoje_kwh is
  'A geração de hoje lida no SolarView pelo "voltou?" (usina-status) enquanto a usina está sem comunicar; com geracao_hoje_em (quando foi lida) e geracao_hoje_dia (de que dia é). 02/12.';

create or replace function public.usina_conferir_agora()
 returns json
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_ult timestamptz;
  v_ped timestamptz;
  v_id bigint;
begin
  if not public.is_autorizado() then return json_build_object('ok', false, 'erro', 'sem permissão'); end if;
  -- dois cliques ao mesmo tempo: só um passa
  if not pg_try_advisory_xact_lock(hashtext('usina_conferir_agora')) then
    return json_build_object('ok', false, 'erro', 'Já estou conferindo. Espere um minuto.');
  end if;
  select nullif(valor, '')::timestamptz into v_ult from config where chave = 'usina_status_conferido_em';
  select nullif(valor, '')::timestamptz into v_ped from config where chave = 'usina_conferir_pedido_em';
  if v_ped is not null and v_ped > now() - interval '2 minutes' then
    return json_build_object('ok', false, 'erro', 'Já pedi a conferência há pouco. Espere um minuto e recarregue.');
  end if;
  if v_ult is not null and v_ult > now() - interval '5 minutes' then
    return json_build_object('ok', false, 'recente', true, 'conferido_em', v_ult,
      'erro', 'O SolarView foi conferido há ' || greatest(1, round(extract(epoch from now() - v_ult) / 60))::int
              || ' min. Tente de novo daqui a pouco.');
  end if;
  insert into config (chave, valor) values ('usina_conferir_pedido_em', now()::text)
  on conflict (chave) do update set valor = excluded.valor;
  select net.http_post(
    url := 'https://dakubhcgohiwzyqiegqf.supabase.co/functions/v1/usina-status',
    body := jsonb_build_object('token', (select valor from config where chave = 'cron_token'),
                               'so_voltou', true, 'forcar', true, 'pedido_pela_tela', true),
    headers := '{"Content-Type":"application/json"}'::jsonb,
    timeout_milliseconds := 120000) into v_id;
  return json_build_object('ok', true, 'pedido', v_id);
end $function$;
revoke execute on function public.usina_conferir_agora() from public;
revoke execute on function public.usina_conferir_agora() from anon;
grant  execute on function public.usina_conferir_agora() to authenticated, service_role;

create or replace function public.usina_quedas(p_dias integer default 90)
 returns json
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  if not public.is_autorizado() then return json_build_object('erro', 'sem permissão'); end if;
  return (
  with l as (
    select usina_id, lida_em, (status in ('datalogger offline', 'datalogger sem coletar')) as off
    from usina_leitura
    where lida_em > now() - make_interval(days => greatest(coalesce(p_dias, 90), 1) + 30)
  ), mud as (
    select l.*, case when off is distinct from lag(off) over (partition by usina_id order by lida_em) then 1 else 0 end as muda
    from l
  ), g as (
    select mud.*, sum(muda) over (partition by usina_id order by lida_em) as grupo from mud
  ), blocos as (
    select usina_id, grupo, bool_and(off) as off, min(lida_em) as ini
    from g group by usina_id, grupo
  ), ep as (   -- cada queda: começa na primeira leitura sem comunicar, acaba na primeira que voltou
    select b.usina_id, b.ini, b.off,
           lead(b.ini) over (partition by b.usina_id order by b.grupo) as voltou_em
    from blocos b
  ), quedas as (
    select e.usina_id, e.ini, e.voltou_em,
           round((extract(epoch from coalesce(e.voltou_em, now()) - e.ini) / 3600)::numeric, 1) as horas
    from ep e join usinas u on u.id = e.usina_id
    where e.off and e.ini > now() - make_interval(days => greatest(coalesce(p_dias, 90), 1))
      and u.ativa
      and not coalesce(extract(dow from e.ini at time zone 'America/Sao_Paulo')::int
                       = any (coalesce(u.desliga_dias_semana, '{}')::int[]), false)
  ), por_usina as (
    select q.usina_id,
           count(*)::int as quedas,
           round(sum(q.horas), 1) as horas_total,
           round((percentile_cont(0.5) within group (order by q.horas) filter (where q.voltou_em is not null))::numeric, 1) as mediana_horas,
           max(q.horas) as maior_horas,
           max(q.ini) as ultima_ini,
           bool_or(q.voltou_em is null) as em_curso
    from quedas q group by q.usina_id
  )
  select json_build_object(
    'dias', greatest(coalesce(p_dias, 90), 1),
    'quedas', (select count(*) from quedas),
    'mediana_horas', (select round((percentile_cont(0.5) within group (order by horas))::numeric, 1)
                        from quedas where voltou_em is not null),
    'voltaram_em_48h_pct', (select round(100.0 * count(*) filter (where voltou_em is not null and horas <= 48)
                                         / nullif(count(*) filter (where voltou_em is not null), 0)) from quedas),
    'usinas', coalesce((
      select json_agg(json_build_object(
               'usina_id', p.usina_id, 'apelido', u.apelido, 'cidade', u.cidade,
               'cliente', o.cliente, 'contrato', o.contrato, 'obra_id', o.id,
               'quedas', p.quedas, 'horas_total', p.horas_total, 'mediana_horas', p.mediana_horas,
               'maior_horas', p.maior_horas, 'ultima_ini', p.ultima_ini, 'em_curso', p.em_curso)
             order by p.quedas desc, p.horas_total desc)
      from por_usina p
      join usinas u on u.id = p.usina_id
      left join lateral (select ob.id, ob.cliente, ob.contrato from obra_usina ou join obras ob on ob.id = ou.obra_id
                          where ou.usina_id = p.usina_id and ou.saiu_em is null
                          order by ou.principal desc nulls last limit 1) o on true
      ), '[]'::json)
  ));
end $function$;
revoke execute on function public.usina_quedas(integer) from public;
revoke execute on function public.usina_quedas(integer) from anon;
grant  execute on function public.usina_quedas(integer) to authenticated, service_role;

-- 4) A aba Usinas mostra o dado de hoje (get_posvenda_usinas → hoje_kwh / hoje_em). Só o
--    do dia: o que foi lido ontem não diz nada sobre hoje. A tela diz que o inversor voltou
--    a falar só quando a queda começou antes de hoje; queda de hoje pode ter dado de antes.
do $do$
declare d text;
begin
  d := pg_get_functiondef('public.get_posvenda_usinas()'::regprocedure);
  if position('geracao_hoje_kwh' in d) > 0 then return; end if;
  d := replace(d,
    'u.status_atual, u.status_desde, u.nota_geracao, u.data_instalacao,',
    'u.status_atual, u.status_desde, u.nota_geracao, u.data_instalacao,
           u.geracao_hoje_kwh, u.geracao_hoje_em, u.geracao_hoje_dia,');
  d := replace(d,
    '''status'', status_atual, ''status_desde'', status_desde, ''ultima_geracao'', ultima_geracao,',
    '''status'', status_atual, ''status_desde'', status_desde, ''ultima_geracao'', ultima_geracao,
        -- 02/12: o que o "voltou?" leu hoje enquanto a usina está sem comunicar
        ''hoje_kwh'', case when geracao_hoje_dia = (now() at time zone ''America/Sao_Paulo'')::date then geracao_hoje_kwh end,
        ''hoje_em'', case when geracao_hoje_dia = (now() at time zone ''America/Sao_Paulo'')::date then geracao_hoje_em end,');
  if position('''hoje_kwh''' in d) = 0 or position('u.geracao_hoje_dia' in d) = 0 then
    raise exception 'get_posvenda_usinas: trecho não encontrado';
  end if;
  execute d;
end $do$;
