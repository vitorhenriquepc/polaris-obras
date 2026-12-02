-- 02/12 (item 22): sol e chuva do LUGAR de cada usina, não de Araçatuba.
--
-- Até hoje usina_dias (e, por ela, queda_geracao e o card de aprovação da IA,
-- geracao_contexto) lia o tempo de clima_dia, que é UM ponto só: Araçatuba. E a
-- vizinhança da comparação só separa cidade com 5+ usinas no dia, então as usinas das
-- outras 18 cidades eram comparadas com um balde único ("regiao"): choveu em Guarulhos e
-- fez sol no interior, a razão dela caía sem culpa (Jaqueline, 22/09). Desde 26/09 existe
-- radiacao_dia (Open-Meteo, 21 pontos da grade, um por lugar de usina), que a saúde da
-- usina e o resumo do mês já usam. Agora:
--   * chuva e tipo do dia (sol, sol entre nuvens, nublado, chuva) saem do lugar da
--     usina; as horas de sol (que só existem em clima_dia) só aparecem para quem fica
--     no ponto de Araçatuba;
--   * a usina que NÃO tem grupo da própria cidade (base "regiao") deixa de ser
--     comparada com o balde e passa a ser comparada com ela mesma, pelo sol do lugar:
--     esperado = radiação do dia × o rendimento dela (kWh/kWp por kWh/m², mediana de 60
--     dias com sol). base_usada = 'sol_local'. Quem tem grupo da cidade (Araçatuba)
--     continua como era;
--   * dia nublado no lugar da usina (radiação < saude_rad_min) não conta como dia de sol
--     na queda de geração, e não é "anormal";
--   * geracao_contexto diz de onde veio o tempo e só mantém o aviso de "clima de
--     outro lugar" para usina sem radiação do próprio lugar.
-- O formato das funções não muda (mesmas colunas), então as telas seguem iguais.

create or replace function public.usina_dias(p_usina uuid, p_dias integer default 30)
 returns table(dia date, kwh numeric, kwh_kwp numeric, indice numeric, esperado numeric, razao numeric, anormal boolean, fim_de_semana boolean, chuva_mm numeric, sol_horas numeric, tempo text, sem_medicao boolean, base_usada text)
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  with u as (select * from usinas where id = p_usina),
  -- o lugar da usina na grade de radiação (o mesmo critério da usinas_saude_calc);
  -- sem coordenada, Araçatuba
  pt as (select round(coalesce(u.latitude, -21.2089), 1) as la, round(coalesce(u.longitude, -50.4328), 1) as lo from u),
  -- clima_dia é medido num ponto só (Araçatuba): as horas de sol só valem para quem fica lá
  no_ponto_do_clima as (select (pt.la = -21.2 and pt.lo = -50.4) as sim from pt),
  rm as (select coalesce((select valor::numeric from config where chave='saude_rad_min'), 2.5) as v),
  minha_cidade as (select coalesce(cidade,'sem cidade') as c from v_usina_cidade where usina_id = p_usina),
  liga as (select coalesce((select valor from config where chave='ger_vizinhanca_ativa'),'0')='1' as usar),
  ok as (select max(d.dia) as ultimo from usina_dia d where d.usina_id=p_usina and d.kwh > 0.5),
  mudo as (select (u.status_atual in ('datalogger offline','datalogger sem coletar')
                   or coalesce(cv.vigente and cv.causa = 'wifi', false)) as sem_medir
           from u, usina_causa_vigente(p_usina) cv),
  meu as (
    select d.dia as d_dia, d.kwh as d_kwh, d.kwh_kwp as d_kwp
    from usina_dia d where d.usina_id = p_usina and d.dia >= current_date - p_dias
  ),
  -- escolhe sozinho: cidade dela se tiver grupo no dia, senao o balde regional,
  -- e se nem isso existir volta para a carteira inteira
  idx as (
    select g.dia,
           coalesce(cid.mediana, reg.mediana, g.mediana_kwh_kwp) as mediana,
           case when cid.mediana is not null then 'cidade'
                when reg.mediana is not null then 'regiao'
                else 'carteira' end as base
    from v_indice_dia g
    cross join liga l cross join minha_cidade mc
    left join v_indice_regiao cid on l.usar and cid.dia=g.dia and cid.regiao = mc.c
    left join v_indice_regiao reg on l.usar and reg.dia=g.dia and reg.regiao = 'regiao'
  ),
  base as (
    select percentile_cont(0.5) within group (order by d.kwh_kwp / nullif(i.mediana,0)) as fator_dia
    from usina_dia d join idx i on i.dia = d.dia
    where d.usina_id = p_usina and d.dia >= current_date - 60
      and d.kwh_kwp is not null and i.mediana > 0.5
  ),
  -- o sol do lugar da usina (02/12)
  rad as (
    select r.dia, r.kwh_m2, r.chuva_mm
    from radiacao_dia r, pt
    where r.lat = pt.la and r.lon = pt.lo and r.dia >= current_date - greatest(p_dias, 60) - 15
  ),
  radmax as (select max(kwh_m2) as v from rad where dia >= current_date - p_dias - 15),
  -- o rendimento dela pelo sol do lugar: kWh/kWp por kWh/m², mediana dos dias de sol em 60 dias
  base_rad as (
    select percentile_cont(0.5) within group (order by d.kwh_kwp / r.kwh_m2) as pr
    from usina_dia d join rad r on r.dia = d.dia, rm
    where d.usina_id = p_usina and d.dia >= current_date - 60
      and d.kwh_kwp > 0.05 and r.kwh_m2 >= rm.v
  ),
  linha as (
    select m.*, i.mediana, i.base, b.fator_dia, br.pr, r.kwh_m2 as rad_local, r.chuva_mm as chuva_local,
           c.chuva_mm as chuva_base, c.sol_horas, c.nuvens_pct, c.dia as c_dia,
           -- sem grupo da própria cidade, ela se compara com ela mesma pelo sol do lugar
           (coalesce(i.base, 'carteira') <> 'cidade' and r.kwh_m2 is not null and br.pr is not null) as usa_sol
    from meu m
    cross join base b cross join base_rad br
    left join idx i on i.dia = m.d_dia
    left join rad r on r.dia = m.d_dia
    left join clima_dia c on c.dia = m.d_dia
  )
  select
    l.d_dia, l.d_kwh, l.d_kwp, l.mediana,
    case when l.usa_sol then round((l.rad_local * l.pr)::numeric, 3)
         else round((l.mediana * coalesce(l.fator_dia,1))::numeric, 3) end,
    case when l.usa_sol then
           case when l.rad_local * l.pr > 0.3 then round((l.d_kwp / (l.rad_local * l.pr))::numeric, 2) end
         when l.mediana * coalesce(l.fator_dia,1) > 0.3
           then round((l.d_kwp / (l.mediana * coalesce(l.fator_dia,1)))::numeric, 2) end,
    (not (md.sem_medir and coalesce(l.d_kwh,0) <= 0.5 and (o.ultimo is null or l.d_dia > o.ultimo))
     and (l.rad_local is null or l.rad_local >= rm.v)
     and case when l.usa_sol then l.d_kwp < l.rad_local * l.pr * 0.5
              else l.mediana > 1.5 and l.d_kwp < (l.mediana * coalesce(l.fator_dia,1) * 0.5) end),
    extract(dow from l.d_dia) in (0,6),
    coalesce(l.chuva_local, l.chuva_base),
    case when np.sim then l.sol_horas end,
    case
      when l.rad_local is not null then
        case when coalesce(l.chuva_local, 0) >= 5 then 'chuva'
             when l.rad_local < rm.v then 'nublado'
             when l.rad_local >= 0.75 * rx.v then 'sol'
             else 'sol entre nuvens' end
      when l.c_dia is null then null
      when coalesce(l.chuva_base,0) >= 5 then 'chuva'
      when coalesce(l.sol_horas,0) >= 9 and coalesce(l.nuvens_pct,0) <= 30 then 'sol'
      when coalesce(l.sol_horas,0) >= 6 then 'sol entre nuvens'
      else 'nublado' end,
    (md.sem_medir and coalesce(l.d_kwh,0) <= 0.5 and (o.ultimo is null or l.d_dia > o.ultimo)),
    case when l.usa_sol then 'sol_local' else l.base end
  from linha l
  cross join mudo md cross join ok o cross join rm cross join radmax rx cross join no_ponto_do_clima np
  order by l.d_dia;
$function$;

-- a queda de geração descarta também o dia nublado no lugar da usina
create or replace function public.queda_geracao(p_usina uuid)
 returns table(caiu boolean, motivo text, razao_recente numeric, dias_bons integer, pct_mes numeric)
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  with cfg as (
    select coalesce((select valor::numeric from config where chave='ger_desvio_alerta'),0.25) as desvio,
           coalesce((select valor::int from config where chave='ger_queda_min_dias'),5) as min_dias
  ),
  -- so dias com sol de verdade (no lugar da usina, 02/12) e com medicao confiavel
  d as (
    select x.razao, x.dia
    from usina_dias(p_usina, 21) x
    where x.razao is not null and not x.sem_medicao
      and coalesce(x.indice,0) > 1.5
      and coalesce(x.tempo, '') <> 'nublado'
    order by x.dia desc limit 10
  ),
  agg as (select count(*)::int as n, round(avg(razao),2) as media from d),
  mes as (select m.pct from usina_meses(p_usina) m
          where m.completo and m.kwh>0 and m.referencia < date_trunc('month',current_date)
          order by m.referencia desc limit 1),
  est as (select e.estado from usina_estado(p_usina) e)
  select
    (a.n >= c.min_dias and a.media < (1 - c.desvio) and e.estado = 'normal'),
    case
      when e.estado <> 'normal' then 'usina em '||e.estado||' — outro tipo de aviso'
      when a.n < c.min_dias then 'poucos dias de sol para comparar ('||a.n||')'
      when a.media >= (1 - c.desvio) then 'dentro do padrao dela ('||round(a.media*100)||'%)'
      else 'gerando '||round(a.media*100)||'% do padrao dela nos ultimos '||a.n||' dias de sol'
    end,
    a.media, a.n, mes.pct
  from cfg c, agg a, est e left join mes on true;
$function$;

-- o card de aprovação diz de onde veio o tempo
create or replace function public.geracao_contexto(p_usina uuid)
 returns json
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  v_cidade text; v_base text; v_vale boolean; v_local boolean;
  d record; q record;
begin
  if not public.is_autorizado() then return null; end if;

  select u.cidade into v_cidade from usinas u where u.id = p_usina;
  select valor into v_base  from config where chave = 'clima_cidade_base';
  v_base := coalesce(v_base, 'Araçatuba');

  -- 02/12: o tempo sai do lugar da usina (radiacao_dia) quando há radiação de lá
  select exists (
    select 1 from usinas u
    join radiacao_dia r on r.lat = round(coalesce(u.latitude, -21.2089), 1)
                       and r.lon = round(coalesce(u.longitude, -50.4328), 1)
                       and r.dia >= current_date - 21
    where u.id = p_usina and u.latitude is not null) into v_local;

  select
    count(*) filter (where x.razao is not null and not x.sem_medicao
                       and coalesce(x.indice,0) > 1.5
                       and coalesce(x.tempo, '') <> 'nublado')         as usados,
    count(*) filter (where coalesce(x.indice,0) <= 1.5
                        or coalesce(x.tempo, '') = 'nublado')          as descartados,
    count(*) filter (where x.sem_medicao)                             as sem_medicao,
    round(sum(x.chuva_mm), 1)                                         as chuva_mm,
    round(avg(x.sol_horas), 1)                                        as sol_h,
    count(*) filter (where x.chuva_mm >= 1)                           as dias_chuva,
    count(*) filter (where x.tempo = 'sol')                           as dias_sol,
    (array_agg(distinct x.base_usada))[1]                             as base
  into d
  from usina_dias(p_usina, 21) x;

  select * into q from queda_geracao(p_usina);

  v_vale := v_local or lower(btrim(coalesce(v_cidade, ''))) = lower(btrim(v_base));

  return json_build_object(
    'dias_usados',      coalesce(d.usados, 0),
    'dias_descartados', coalesce(d.descartados, 0),
    'sem_medicao',      coalesce(d.sem_medicao, 0),
    'chuva_mm',         d.chuva_mm,
    'sol_horas_media',  d.sol_h,
    'dias_com_chuva',   coalesce(d.dias_chuva, 0),
    'dias_de_sol',      coalesce(d.dias_sol, 0),
    'razao_media',      q.razao_recente,
    'motivo',           q.motivo,
    -- o estado de AGORA. A mensagem foi escrita num dia e pode estar parada na
    -- fila há dias; se a usina já voltou ao normal, aprovar manda um alerta
    -- para cliente cujo problema acabou.
    'ainda_caida',      coalesce(q.caiu, false),
    'base_comparacao',  d.base,
    'clima_medido_em',  case when v_local then coalesce(v_cidade, 'no lugar da usina') else v_base end,
    'clima_local',      v_local,
    'usina_cidade',     v_cidade,
    'clima_vale',       v_vale,
    'aviso', case
      when not v_vale then
        'Esta usina não tem coordenada cadastrada: o tempo acima é o de ' || v_base ||
        ', e ela fica em ' || coalesce(v_cidade, 'cidade não informada') || '.'
      when d.base = 'regiao' then
        'A comparação usa o balde "regiao" (todas as cidades com menos de 5 usinas ' ||
        'juntas), então é mais frouxa que a de Araçatuba.'
      else null end
  );
end; $function$;
