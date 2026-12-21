-- 21/12 (pente fino): zeros do SolarView antes da data de instalação contam como "sem medição"
--
-- Problema: o SolarView importa até 70 dias de zeros antes de a usina existir.
-- Esses zeros vinham com status "operando", e a usina_dias os tratava como
-- "usina ligada gerando 0%". Isso derrubava a média da queda_geracao e
-- disparava avisos falsos de geração baixa (Celia 5049, Humberto 4970, Wilson 5034).
--
-- Correção: na condição sem_med da CTE linha, tratar dia zerado anterior à
-- data_instalacao da usina como sem_medicao = true. Protege tudo que passa
-- pela usina_dias (25 funções) de uma vez.

create or replace function usina_dias(p_usina uuid, p_dias integer default 30)
returns table(
  dia date, kwh numeric, kwh_kwp numeric, indice numeric, esperado numeric,
  razao numeric, anormal boolean, fim_de_semana boolean, chuva_mm numeric,
  sol_horas numeric, tempo text, sem_medicao boolean, base_usada text
)
language sql stable security definer set search_path to 'public'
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
  -- 15/12: o que o SolarView disse em cada dia (Brasília). Uma leitura de "datalogger" no dia
  -- quer dizer que a geração daquele dia pode não ter chegado.
  lei as (
    select (l.lida_em at time zone 'America/Sao_Paulo')::date as dia,
           bool_or(l.status ilike 'datalogger%') as mudo
    from usina_leitura l
    where l.usina_id = p_usina
      and l.lida_em >= ((current_date - greatest(p_dias, 60) - 20)::timestamp at time zone 'America/Sao_Paulo')
    group by 1
  ),
  -- 15/12: o dia zerado sem internet, antes e depois de a usina voltar. Sem leitura nenhuma no
  -- dia (de 24/11 a 02/12 o nosso sistema ficou parado, armadilha 50), vale a leitura de logo
  -- antes ou de logo depois, como no resumo do mês. Zerado com "operando" é usina desligada.
  zero_mudo as (
    select z.dia,
           coalesce((select x.mudo from lei x where x.dia = z.dia),
                    coalesce((select x.mudo from lei x where x.dia < z.dia order by x.dia desc limit 1), false)
                    or coalesce((select x.mudo from lei x where x.dia > z.dia order by x.dia limit 1), false)) as mudo
    from usina_dia z
    where z.usina_id = p_usina and z.dia >= current_date - greatest(p_dias, 60)
      and coalesce(z.kwh, 0) <= 0.5
  ),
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
  -- o fator dela contra as vizinhas: só dia com geração (15/12; o zero é falta de internet ou
  -- usina desligada, e não o quanto ela rende)
  base as (
    select percentile_cont(0.5) within group (order by d.kwh_kwp / nullif(i.mediana,0)) as fator_dia
    from usina_dia d join idx i on i.dia = d.dia
    where d.usina_id = p_usina and d.dia >= current_date - 60
      and d.kwh_kwp > 0.05 and i.mediana > 0.5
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
           (coalesce(i.base, 'carteira') <> 'cidade' and r.kwh_m2 is not null and br.pr is not null) as usa_sol,
           -- sem medição: zerado num dia sem internet (15/12), ou zerado depois da última
           -- geração com a usina sem comunicar agora,
           -- ou zerado antes da data de instalação (21/12: o SolarView importa zeros antigos)
           (coalesce(m.d_kwh,0) <= 0.5
            and (coalesce(zm.mudo, false)
                 or (md.sem_medir and (o.ultimo is null or m.d_dia > o.ultimo))
                 or m.d_dia < (select data_instalacao from u)
                )) as sem_med
    from meu m
    cross join base b cross join base_rad br cross join mudo md cross join ok o
    left join zero_mudo zm on zm.dia = m.d_dia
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
    (not l.sem_med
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
    l.sem_med,
    case when l.usa_sol then 'sol_local' else l.base end
  from linha l
  cross join rm cross join radmax rx cross join no_ponto_do_clima np
  order by l.d_dia;
$function$;

-- Grants (regra: dois revokes e grant a authenticated)
revoke all on function usina_dias(uuid, integer) from public;
revoke all on function usina_dias(uuid, integer) from anon;
grant execute on function usina_dias(uuid, integer) to authenticated;
grant execute on function usina_dias(uuid, integer) to service_role;
