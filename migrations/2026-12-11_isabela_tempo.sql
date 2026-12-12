-- 11/12: a Isabela consulta o tempo (sol e chuva) de qualquer período, de um cliente, de uma cidade ou da
-- região inteira, junto com a geração e a bandeira tarifária.
--
-- Pedido do Vitor (11/12): "ela está vinculada ao banco meteorológico nosso ... a gente consegue pegar um
-- cliente, verificar a região que choveu, como que está a geração, quantos dias de sol, entre várias outras
-- questões com o tempo". Até aqui ela só via os últimos 7 dias de cada usina (ferramenta "usina"), a saúde de
-- 30 dias e o resumo do mês fechado. Na simulação das 16h46 ("como está o tempo e a geração do Gilberto em
-- dezembro?") ela disse, com razão, que não tinha o tempo de 01 a 03/12 nem o total de chuva do mês (114 mm),
-- e por falta de dado a pergunta subiu para o modelo maior (US$ 0,08 em vez de US$ 0,003).
--
-- isabela_t_tempo(a) só lê o que já existe:
--   * sol e chuva: radiacao_dia (Open-Meteo, um ponto da grade por lugar, desde 01/06/2026), o mesmo ponto
--     que a saúde e a usina_dias usam (latitude e longitude da usina arredondadas; sem coordenada, Araçatuba);
--   * tipo do dia: a regra do resumo do mês (dia de sol = sol do dia >= resumo_sol_pct% do melhor dia do mês
--     no lugar; nublado = abaixo de saude_rad_min kWh/m²; o resto, parcialmente nublado; dia de chuva = 1 mm ou
--     mais, e a chuva cai dentro dos três tipos);
--   * geração: a usina_dias (a mesma conta da ferramenta "usina": kWh, kWh por kWp e a mediana das vizinhas
--     por kWp no mesmo dia). Dia sem medição (datalogger offline) e dia em que o cliente desliga de propósito
--     ficam fora da comparação;
--   * bandeira: bandeira_tarifaria, dos meses do período e do mês seguinte.
-- Período: dia ("hoje", "ontem", DD/MM), mes ("atual", "anterior", AAAA-MM, MM/AAAA) ou de/ate; sem nada, os
-- últimos 7 dias. No máximo 93 dias. Não há previsão: o futuro não é guardado, e a ferramenta diz isso.
-- Com obra_id ou usina_id: o dia a dia no lugar da usina principal, os totais e cada usina. Com cidade: o tempo
-- e a geração das usinas daquela cidade. Sem nada: a região, cidade por cidade.
--
-- Aplicada em duas partes, às 21h04 e 21h05 de 11/12 (isabela_tempo e isabela_tempo_ajustes). A segunda, depois do
-- primeiro teste: "amanhã" passou a ser entendido (para ela dizer que não há previsão), a bandeira sai para cada mês
-- do período (com "a ANEEL ainda não publicou" quando falta), o dia a dia pula o dia sem sol medido e sem geração, e
-- cidade vazia ou "-" vira "sem cidade". Este arquivo é o estado final, igual ao banco pelo md5 das duas funções.

create or replace function public.isabela_sem_acento(p text)
returns text
language sql
immutable
as $function$
  select translate(lower(coalesce(p, '')), 'áàâãäéèêëíìîïóòôõöúùûüçñ', 'aaaaaeeeeiiiiooooouuuucn')
$function$;

create or replace function public.isabela_t_tempo(a jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_hoje     date := (now() at time zone 'America/Sao_Paulo')::date;
  v_radmin   numeric := coalesce((select valor::numeric from public.config where chave = 'saude_rad_min'), 2.5);
  v_solpct   numeric := coalesce((select valor::numeric from public.config where chave = 'resumo_sol_pct'), 75);
  v_dia      text := lower(btrim(coalesce(a->>'dia', '')));
  v_mes      text := public.isabela_sem_acento(btrim(coalesce(a->>'mes', '')));
  v_de       date;
  v_ate      date;
  v_obra     uuid;
  v_usina    uuid;
  v_cidade   text := nullif(btrim(coalesce(a->>'cidade', '')), '');
  v_avisos   text[] := '{}';
  v_usinas   uuid[];
  v_dados_ate date := (select max(r.dia) from public.radiacao_dia r);
  v_semana   text[] := array['dom', 'seg', 'ter', 'qua', 'qui', 'sex', 'sáb'];
  v_bandeira jsonb;
  v_res      jsonb;
  v_obs      text;
begin
  begin v_obra := nullif(a->>'obra_id', '')::uuid; exception when others then v_obra := null; end;
  begin v_usina := nullif(a->>'usina_id', '')::uuid; exception when others then v_usina := null; end;

  -- o período
  if v_dia <> '' then
    v_de := case v_dia when 'hoje' then v_hoje when 'ontem' then v_hoje - 1 when 'anteontem' then v_hoje - 2
                       when 'amanha' then v_hoje + 1 when 'amanhã' then v_hoje + 1
                       else public.isabela_parse_data(v_dia) end;
    if v_de is null then
      return jsonb_build_object('erro', 'dia no formato DD/MM, DD/MM/AAAA, AAAA-MM-DD, "ontem" ou "hoje"');
    end if;
    v_ate := v_de;
  elsif v_mes <> '' then
    if v_mes in ('atual', 'este', 'este mes', 'mes atual') then
      v_de := date_trunc('month', v_hoje)::date;
    elsif v_mes in ('anterior', 'passado', 'mes passado', 'ultimo', 'ultimo mes') then
      v_de := (date_trunc('month', v_hoje) - interval '1 month')::date;
    elsif v_mes ~ '^\d{4}-\d{1,2}$' then
      v_de := to_date(v_mes || '-01', 'YYYY-MM-DD');
    elsif v_mes ~ '^\d{1,2}/\d{4}$' then
      v_de := to_date('01/' || v_mes, 'DD/MM/YYYY');
    else
      return jsonb_build_object('erro', 'mes no formato AAAA-MM, MM/AAAA, "atual" ou "anterior"');
    end if;
    v_ate := (v_de + interval '1 month' - interval '1 day')::date;
  else
    v_de := public.isabela_parse_data(a->>'de');
    v_ate := public.isabela_parse_data(a->>'ate');
    if v_ate is null then v_ate := case when v_de is null then v_hoje - 1 else v_hoje end; end if;
    if v_de is null then v_de := v_ate - 6; end if;
  end if;
  if v_ate < v_de then
    return jsonb_build_object('erro', 'a data final vem antes da inicial');
  end if;
  if v_de > v_hoje then
    return jsonb_build_object('erro', 'não guardamos previsão do tempo, só o que já aconteceu (dados até '
                              || coalesce(public.isabela_dia(v_dados_ate), '?') || ')');
  end if;
  if v_ate > v_hoje then
    v_ate := v_hoje;
    v_avisos := v_avisos || 'o período foi cortado em hoje: não guardamos previsão do tempo'::text;
  end if;
  if v_ate - v_de > 92 then
    v_de := v_ate - 92;
    v_avisos := v_avisos || 'o período foi cortado nos últimos 93 dias'::text;
  end if;
  if v_ate > v_dados_ate then
    v_avisos := v_avisos || ('o sol e a chuva vão até ' || public.isabela_dia(v_dados_ate)
                             || ' (o dia de hoje entra amanhã, às 7h10)')::text;
  end if;

  -- a bandeira de cada mês do período (e a do mês seguinte, se a ANEEL já publicou)
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'mes', to_char(m.mes, 'MM/YYYY'),
           'bandeira', coalesce(b.bandeira, 'a ANEEL ainda não publicou nos dados abertos'),
           'adicional_r_mwh', b.adicional_r_mwh)) order by m.mes)
    into v_bandeira
    from (select generate_series(date_trunc('month', v_de), date_trunc('month', v_ate), interval '1 month')::date as mes
          union
          select b2.mes from public.bandeira_tarifaria b2
           where b2.mes = (date_trunc('month', v_ate) + interval '1 month')::date) m
    left join public.bandeira_tarifaria b on b.mes = m.mes;

  -- quais usinas
  if v_usina is not null then
    v_usinas := array[v_usina];
  elsif v_obra is not null then
    select array_agg(ou.usina_id order by ou.principal desc nulls last, ou.usina_id)
      into v_usinas
      from public.obra_usina ou
      join public.usinas u on u.id = ou.usina_id
     where ou.obra_id = v_obra and ou.saiu_em is null and coalesce(u.ativa, true);
    if v_usinas is null then
      select o.cidade into v_cidade from public.obras o where o.id = v_obra;
      if v_cidade is null then
        return jsonb_build_object('erro', 'essa obra não tem usina no monitoramento nem cidade no card');
      end if;
      v_avisos := v_avisos || ('essa obra não tem usina no monitoramento: abaixo vai o tempo de ' || v_cidade)::text;
    end if;
  end if;

  v_obs := 'sol_kwh_m2: o sol do dia no lugar (estimativa da Open-Meteo para o ponto da cidade, não é medidor do cliente). '
        || 'tipo: dia de sol = sol do dia de ' || v_solpct || '% ou mais do melhor dia do mês no lugar; nublado = menos de '
        || v_radmin || ' kWh/m²; o resto, parcialmente nublado (a mesma regra do resumo do mês). '
        || 'dia de chuva = 1 mm ou mais, e a chuva cai dentro dos três tipos. '
        || 'pct_das_vizinhas: o kWh por kWp do cliente dividido pela mediana das vizinhas no mesmo dia (100 = igual às vizinhas; '
        || 'como as vizinhas pegam o mesmo tempo, a chuva derruba as duas, e a diferença é da usina). '
        || 'media_kwh_por_kwp_por_tipo mostra quanto o tempo derrubou a geração do próprio cliente. '
        || 'Dia sem medição (sem internet) e dia em que o cliente desliga de propósito ficam fora da comparação. '
        || 'Usina sem localização no cadastro usa o ponto de Araçatuba. Não há previsão do tempo.';

  -- ===== de um cliente ou de uma usina =====
  if v_usinas is not null then
    with us as (
      select u.id, coalesce(nullif(u.apelido_cliente, ''), u.apelido) as nome, u.potencia_kwp as kwp,
             coalesce(vc.cidade, u.cidade) as cidade, coalesce(u.desliga_dias_semana, '{}')::int[] as desliga,
             round(coalesce(u.latitude, -21.2089), 1) as la, round(coalesce(u.longitude, -50.4328), 1) as lo,
             array_position(v_usinas, u.id) as ordem
        from public.usinas u
        left join public.v_usina_cidade vc on vc.usina_id = u.id
       where u.id = any(v_usinas)
    ),
    lug as (
      select us.la, us.lo, min(us.ordem) as ordem, string_agg(distinct us.cidade, ', ') as cidade
        from us group by us.la, us.lo
    ),
    mx as (
      select r.lat, r.lon, date_trunc('month', r.dia)::date as mes, max(r.kwh_m2) as v
        from public.radiacao_dia r
        join lug l on l.la = r.lat and l.lo = r.lon
       where r.dia >= date_trunc('month', v_de)::date
         and r.dia < (date_trunc('month', v_ate) + interval '1 month')::date
       group by 1, 2, 3
    ),
    clima as (
      select l.ordem, l.cidade, r.dia, r.kwh_m2, r.chuva_mm,
             case when r.kwh_m2 >= m.v * v_solpct / 100 then 'sol'
                  when r.kwh_m2 < v_radmin then 'nublado'
                  else 'parcialmente nublado' end as tipo
        from lug l
        join public.radiacao_dia r on r.lat = l.la and r.lon = l.lo and r.dia between v_de and v_ate
        join mx m on m.lat = r.lat and m.lon = r.lon and m.mes = date_trunc('month', r.dia)::date
    ),
    principal as (select min(ordem) as ordem from lug),
    ger as (
      select us.id, us.nome, us.kwp, us.cidade, us.ordem, d.dia, d.kwh, d.kwh_kwp, d.indice,
             coalesce(d.sem_medicao, false) as sem_medicao,
             (extract(dow from d.dia)::int = any(us.desliga) and coalesce(d.kwh, 0) <= 0.5) as desligada
        from us
        cross join lateral public.usina_dias(us.id, (v_hoje - v_de) + 1) d
       where d.dia between v_de and v_ate
    ),
    gconta as (
      select g.*, (not g.sem_medicao and not g.desligada and g.kwh_kwp is not null and g.indice > 0) as conta
        from ger g
    ),
    gdia as (
      select g.dia, sum(g.kwh) as kwh,
             sum(g.kwh) filter (where g.conta) as kwh_c,
             sum(g.kwp) filter (where g.conta) as kwp_c,
             sum(g.indice * g.kwp) filter (where g.conta) as viz_c,
             bool_or(g.sem_medicao) as sem_med, bool_or(g.desligada) as desl
        from gconta g group by g.dia
    ),
    dias as (
      select d::date as dia from generate_series(v_de, v_ate, interval '1 day') d
    ),
    linha as (
      select ds.dia, c.kwh_m2, c.chuva_mm, c.tipo, g.kwh, g.kwh_c, g.kwp_c, g.viz_c, g.sem_med, g.desl
        from dias ds
        left join clima c on c.dia = ds.dia and c.ordem = (select ordem from principal)
        left join gdia g on g.dia = ds.dia
    )
    select jsonb_strip_nulls(jsonb_build_object(
      'periodo', public.isabela_dia(v_de) || ' a ' || public.isabela_dia(v_ate),
      'lugar', (select cidade from lug where ordem = (select ordem from principal)),
      'tempo', (select jsonb_strip_nulls(jsonb_build_object(
                  'dias_com_dado', count(*) filter (where kwh_m2 is not null),
                  'dias_de_sol', count(*) filter (where tipo = 'sol'),
                  'dias_parcialmente_nublados', count(*) filter (where tipo = 'parcialmente nublado'),
                  'dias_nublados', count(*) filter (where tipo = 'nublado'),
                  'dias_de_chuva', count(*) filter (where chuva_mm >= 1),
                  'chuva_total_mm', round(sum(chuva_mm)),
                  'sol_medio_kwh_m2', round(avg(kwh_m2), 1),
                  'maior_chuva', (select jsonb_build_object('dia', public.isabela_dia(l2.dia), 'mm', round(l2.chuva_mm))
                                    from linha l2 where l2.chuva_mm >= 1 order by l2.chuva_mm desc, l2.dia limit 1)))
                  from linha),
      'geracao', (select jsonb_strip_nulls(jsonb_build_object(
                    'kwh_total', round(sum(kwh)),
                    'dias_com_leitura', count(*) filter (where kwh is not null),
                    'pct_das_vizinhas', round(100 * sum(kwh_c) / nullif(sum(viz_c), 0)),
                    'dias_sem_medicao', nullif(count(*) filter (where sem_med), 0),
                    'dias_desligada', nullif(count(*) filter (where desl), 0),
                    'media_kwh_por_kwp_por_tipo', (
                       select jsonb_object_agg(t.tipo, t.media)
                         from (select l3.tipo, round(sum(l3.kwh_c) / nullif(sum(l3.kwp_c), 0), 2) as media
                                 from linha l3 where l3.tipo is not null and l3.kwp_c > 0 group by l3.tipo) t)))
                    from linha),
      'por_usina', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                      'usina', x.nome, 'cidade', x.cidade, 'kwp', x.kwp, 'kwh', round(x.kwh),
                      'dias_com_leitura', x.dias, 'pct_das_vizinhas', x.pct,
                      'dias_sem_medicao', nullif(x.sem, 0), 'dias_desligada', nullif(x.desl, 0))) order by x.ordem)
                      from (select us.id, us.nome, us.cidade, us.kwp, us.ordem,
                                   sum(g.kwh) as kwh, count(g.dia) filter (where g.kwh is not null) as dias,
                                   round(100 * sum(g.kwh_kwp) filter (where g.conta)
                                             / nullif(sum(g.indice) filter (where g.conta), 0)) as pct,
                                   count(g.dia) filter (where g.sem_medicao) as sem,
                                   count(g.dia) filter (where g.desligada) as desl
                              from us left join gconta g on g.id = us.id
                             group by us.id, us.nome, us.cidade, us.kwp, us.ordem) x),
      'outros_lugares', (select jsonb_agg(jsonb_build_object(
                           'lugar', z.cidade, 'dias_de_sol', z.sol, 'dias_parcialmente_nublados', z.parc,
                           'dias_nublados', z.nub, 'dias_de_chuva', z.chuva, 'chuva_total_mm', z.mm) order by z.ordem)
                           from (select c.ordem, c.cidade,
                                        count(*) filter (where c.tipo = 'sol') as sol,
                                        count(*) filter (where c.tipo = 'parcialmente nublado') as parc,
                                        count(*) filter (where c.tipo = 'nublado') as nub,
                                        count(*) filter (where c.chuva_mm >= 1) as chuva,
                                        round(sum(c.chuva_mm)) as mm
                                   from clima c where c.ordem <> (select ordem from principal)
                                  group by c.ordem, c.cidade) z),
      'dia_a_dia', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                      'dia', to_char(l.dia, 'DD/MM') || ' ' || v_semana[extract(dow from l.dia)::int + 1],
                      'sol_kwh_m2', round(l.kwh_m2, 1),
                      'chuva_mm', case when l.chuva_mm >= 10 then round(l.chuva_mm) else round(l.chuva_mm, 1) end,
                      'tipo', l.tipo,
                      'kwh', round(l.kwh, 1),
                      'kwh_por_kwp', round(l.kwh_c / nullif(l.kwp_c, 0), 2),
                      'vizinhas_kwh_por_kwp', round(l.viz_c / nullif(l.kwp_c, 0), 2),
                      'pct_das_vizinhas', round(100 * l.kwh_c / nullif(l.viz_c, 0)),
                      'sem_medicao', case when l.sem_med then true end,
                      'desligada', case when l.desl then true end)) order by l.dia)
                      from linha l where l.kwh_m2 is not null or l.kwh is not null),
      'bandeira', v_bandeira,
      'dados_do_tempo_ate', public.isabela_dia(v_dados_ate),
      'avisos', case when cardinality(v_avisos) > 0 then to_jsonb(v_avisos) end,
      'observacao', v_obs))
      into v_res;
    return v_res;
  end if;

  -- ===== de uma cidade, ou da região inteira (cidade por cidade) =====
  if v_cidade is not null and not exists (
       select 1 from public.usinas u left join public.v_usina_cidade vc on vc.usina_id = u.id
        where coalesce(u.ativa, true)
          and public.isabela_sem_acento(coalesce(vc.cidade, u.cidade)) = public.isabela_sem_acento(v_cidade)) then
    return jsonb_build_object('erro', 'não temos usina em ' || v_cidade
                              || ': o tempo só é guardado nas cidades onde há usina. Sem cidade, a ferramenta mostra todas.');
  end if;

  with us as (
    select u.id, coalesce(nullif(nullif(btrim(coalesce(vc.cidade, u.cidade, '')), ''), '-'), 'sem cidade') as cidade,
           round(coalesce(u.latitude, -21.2089), 1) as la, round(coalesce(u.longitude, -50.4328), 1) as lo
      from public.usinas u
      left join public.v_usina_cidade vc on vc.usina_id = u.id
     where coalesce(u.ativa, true)
  ),
  usel as (
    select * from us
     where v_cidade is null or public.isabela_sem_acento(us.cidade) = public.isabela_sem_acento(v_cidade)
  ),
  pts as (select distinct cidade, la, lo from usel),
  cdia as (  -- o tempo da cidade no dia: a média dos pontos das usinas dela
    select p.cidade, r.dia, avg(r.kwh_m2) as kwh_m2, avg(r.chuva_mm) as chuva_mm
      from pts p
      join public.radiacao_dia r on r.lat = p.la and r.lon = p.lo
     where r.dia >= date_trunc('month', v_de)::date
       and r.dia < (date_trunc('month', v_ate) + interval '1 month')::date
     group by p.cidade, r.dia
  ),
  mx as (select cidade, date_trunc('month', dia)::date as mes, max(kwh_m2) as v from cdia group by 1, 2),
  clima as (
    select c.cidade, c.dia, c.kwh_m2, c.chuva_mm,
           case when c.kwh_m2 >= m.v * v_solpct / 100 then 'sol'
                when c.kwh_m2 < v_radmin then 'nublado'
                else 'parcialmente nublado' end as tipo
      from cdia c
      join mx m on m.cidade = c.cidade and m.mes = date_trunc('month', c.dia)::date
     where c.dia between v_de and v_ate
  ),
  -- a geração: kWh por kWp de cada usina nos dias com geração (o zero de quem não comunicou fica fora)
  gu as (
    select us.cidade, d.usina_id, avg(d.kwh_kwp) as kwp_dia
      from public.usina_dia d
      join us on us.id = d.usina_id
     where d.dia between v_de and v_ate and d.kwh > 0.5 and d.kwh_kwp is not null
     group by us.cidade, d.usina_id
  ),
  geral as (select percentile_cont(0.5) within group (order by kwp_dia) as med, count(*) as n from gu),
  gc as (
    select cidade, percentile_cont(0.5) within group (order by kwp_dia) as med, count(*) as n
      from gu group by cidade
  ),
  porc as (
    select c.cidade,
           count(*) filter (where c.kwh_m2 is not null) as dias,
           count(*) filter (where c.tipo = 'sol') as sol,
           count(*) filter (where c.tipo = 'parcialmente nublado') as parc,
           count(*) filter (where c.tipo = 'nublado') as nub,
           count(*) filter (where c.chuva_mm >= 1) as dchuva,
           sum(c.chuva_mm) as mm,
           avg(c.kwh_m2) as solm
      from clima c group by c.cidade
  )
  select jsonb_strip_nulls(jsonb_build_object(
    'periodo', public.isabela_dia(v_de) || ' a ' || public.isabela_dia(v_ate),
    'cidades', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                  'cidade', p.cidade,
                  'usinas', (select count(*) from usel u2 where u2.cidade = p.cidade),
                  'dias_com_dado', p.dias,
                  'dias_de_chuva', p.dchuva, 'chuva_total_mm', round(p.mm),
                  'maior_chuva', (select jsonb_build_object('dia', public.isabela_dia(c2.dia), 'mm', round(c2.chuva_mm))
                                    from clima c2 where c2.cidade = p.cidade and c2.chuva_mm >= 1
                                   order by c2.chuva_mm desc, c2.dia limit 1),
                  'sol_medio_kwh_m2', round(p.solm, 1),
                  'dias_de_sol', p.sol, 'dias_parcialmente_nublados', p.parc, 'dias_nublados', p.nub,
                  'kwh_por_kwp_por_dia_mediana', round(g.med::numeric, 2),
                  'usinas_com_geracao', g.n)) order by p.mm desc nulls last, p.cidade)
                  from porc p left join gc g on g.cidade = p.cidade),
    'kwh_por_kwp_por_dia_mediana_geral', case when v_cidade is null then (select round(med::numeric, 2) from geral) end,
    'dia_a_dia', case when v_cidade is not null then
                   (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                      'dia', to_char(c.dia, 'DD/MM') || ' ' || v_semana[extract(dow from c.dia)::int + 1],
                      'sol_kwh_m2', round(c.kwh_m2, 1),
                      'chuva_mm', case when c.chuva_mm >= 10 then round(c.chuva_mm) else round(c.chuva_mm, 1) end,
                      'tipo', c.tipo,
                      'kwh_por_kwp_mediana', (select round((percentile_cont(0.5) within group (order by d.kwh_kwp))::numeric, 2)
                                                from public.usina_dia d join usel u3 on u3.id = d.usina_id
                                               where d.dia = c.dia and d.kwh > 0.5 and d.kwh_kwp is not null)))
                      order by c.dia)
                      from clima c) end,
    'bandeira', v_bandeira,
    'dados_do_tempo_ate', public.isabela_dia(v_dados_ate),
    'avisos', case when cardinality(v_avisos) > 0 then to_jsonb(v_avisos) end,
    'observacao', 'Uma linha por cidade com usina (o tempo é guardado só onde temos usina), da que mais choveu para a que '
               || 'menos choveu. kwh_por_kwp_por_dia_mediana: a mediana das usinas da cidade, só nos dias em que geraram '
               || '(o zero de quem estava sem internet fica fora). ' || v_obs))
    into v_res;
  return v_res;
end $function$;

revoke execute on function public.isabela_t_tempo(jsonb) from public;
revoke execute on function public.isabela_t_tempo(jsonb) from anon;
revoke execute on function public.isabela_t_tempo(jsonb) from authenticated;
grant execute on function public.isabela_t_tempo(jsonb) to service_role;

-- a porta das ferramentas: 'tempo'
do $do$
declare
  d text := pg_get_functiondef('public.isabela_ferramenta'::regproc);
  v text := $v$    when 'equipe' then return public.isabela_t_equipe(v_a);$v$;
begin
  if position('''tempo''' in d) > 0 then
    return;
  end if;
  if (length(d) - length(replace(d, v, ''))) / length(v) <> 1 then
    raise exception 'isabela_ferramenta: o trecho da equipe não foi achado exatamente uma vez';
  end if;
  d := replace(d, v, v || E'\n    when ''tempo'' then return public.isabela_t_tempo(v_a);');
  execute d;
end $do$;
