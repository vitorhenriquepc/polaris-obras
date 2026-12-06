-- 2026-12-06 — Aprovação automática do resumo do mês, pela regra que o Vitor aprovou
--
-- Por quê: Vitor, 06/12 ("vamos seguir sua recomendação referente aos relatórios. Pode aplicar
-- essa regra"). Todo mês são ~65 resumos, e a aprovação de hoje não segura nada: os 64 de
-- novembro foram aprovados em 2 minutos, e o texto não diz se a geração está boa. A regra
-- (pesquisa e números em CLAUDE.md §10, "Aprovação automática do resumo do mês"):
--
--   sai sozinho  — desempenho de 70% a 130% do esperado (a usina contra as vizinhas nos mesmos
--                  dias de sol, `usinas_saude_calc`, ponderado pelo kWp), até 15 dias sem dado;
--   para vocês   — abaixo de 70% ou acima de 130% (no total ou numa usina), sem como medir,
--   decidirem      16 a 29 dias sem dado, primeiro resumo do cliente, número do app do
--                  fabricante (usina sem API);
--   não vai      — 30 dias ou mais sem dado (o mês inteiro, em fevereiro) em todas as usinas:
--                  vira tarefa de ligar;
--   atenção      — de 70% a 85% sai, mas vai na lista da pós-venda; dois meses seguidos abaixo
--                  de 85% numa usina sem causa anotada (`nota_geracao` ou causa vigente) vira
--                  sugestão de visita.
--
-- Onde age:
--   * resumo_mensal_regra()        — só avalia, não grava. Devolve decisão, motivos, desempenho,
--                                    dias sem dado e a visita sugerida.
--   * resumo_mensal_enfileirar()   — ao pôr o resumo na régua (dia 2 em diante), grava a
--                                    avaliação em resumo_avaliacao e, com resumo_auto_ativo = 1,
--                                    já aprova o automático (aprovada_por 'regra automática').
--                                    O motivo de quem fica para a equipe vai no bloqueio_motivo,
--                                    que é o que a aba Hoje mostra junto do texto.
--   * resumo_mensal_conferir_envio() — na hora de mandar (dia 5, 9h), refaz o texto e a regra
--                                    do que a regra aprovou: se mudou de lado (a usina caiu, o
--                                    dado chegou diferente), volta para a equipe e não sai.
--                                    O que uma pessoa aprovou sai como ela aprovou.
--   Desligar: update config set valor = '0' where chave = 'resumo_auto_ativo' (tudo volta a
--   esperar aprovação; a avaliação continua sendo gravada e avisada).
--
-- Os limites são parâmetros (resumo_auto_*), para ajustar depois de 2 ou 3 meses.
-- Simulado antes em novembro (06/12): dos 66 resumos, 62 sairiam sozinhos se não fossem o
-- primeiro de cada cliente; para a equipe: IGREJA (41%), JACIR (18 dias sem dado), THALES
-- (primeiro) e Júnior (número do app).

insert into public.config (chave, valor) values
  ('resumo_auto_ativo', '1'),
  ('resumo_auto_min_pct', '70'),
  ('resumo_auto_max_pct', '130'),
  ('resumo_auto_atencao_pct', '85'),
  ('resumo_auto_dias_sem_dado', '15')
on conflict (chave) do nothing;

-- cada avaliação fica guardada (regra 3.6): na fila e de novo na hora do envio
create table if not exists public.resumo_avaliacao (
  id          bigserial primary key,
  contato_id  bigint references public.regua_contatos(id) on delete set null,
  obra_id     uuid not null references public.obras(id) on delete cascade,
  mes         date not null,
  momento     text not null check (momento in ('fila', 'envio')),
  avaliado_em timestamptz not null default now(),
  decisao     text not null check (decisao in ('automatico', 'equipe', 'nao_envia')),
  motivos     text[] not null default '{}',
  atencao     boolean not null default false,
  desempenho  integer,
  dias_sem_dado integer,
  primeiro    boolean,
  manual      boolean,
  visita      jsonb,
  usinas      jsonb,
  aplicada    boolean not null default false,
  efeito      text
);
create index if not exists resumo_avaliacao_contato on public.resumo_avaliacao (contato_id, avaliado_em desc);
create index if not exists resumo_avaliacao_obra_mes on public.resumo_avaliacao (obra_id, mes);
alter table public.resumo_avaliacao enable row level security;
create policy resumo_avaliacao_ler on public.resumo_avaliacao for select to authenticated using (public.is_autorizado());
revoke all on public.resumo_avaliacao from anon;
comment on table public.resumo_avaliacao is
  'Cada avaliação do resumo do mês pela regra automática (06/12): na fila e na hora do envio. Só as funções gravam.';

create or replace function public.resumo_mensal_regra(
  p_obra uuid, p_mes date, p_resumo jsonb,
  p_saude jsonb default null, p_saude_ant jsonb default null, p_contato bigint default null)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare
  v_mes   date := date_trunc('month', p_mes)::date;
  v_fim   date := (date_trunc('month', p_mes) + interval '1 month' - interval '1 day')::date;
  v_dias_mes int;
  v_min   int := coalesce((select nullif(valor, '')::int from config where chave = 'resumo_auto_min_pct'), 70);
  v_max   int := coalesce((select nullif(valor, '')::int from config where chave = 'resumo_auto_max_pct'), 130);
  v_aten  int := coalesce((select nullif(valor, '')::int from config where chave = 'resumo_auto_atencao_pct'), 85);
  v_lim   int := coalesce((select nullif(valor, '')::int from config where chave = 'resumo_auto_dias_sem_dado'), 15);
  u jsonb;
  v_id text; v_ap text;
  v_d int; v_d_ant int; v_dias int; v_kwp numeric; v_periodo text;
  v_soma numeric := 0; v_peso numeric := 0; v_total numeric := 0; v_n int := 0;
  v_desemp int; v_cob numeric;
  v_us jsonb := '[]'::jsonb;
  v_visita jsonb := '[]'::jsonb;
  v_motivos text[] := '{}';
  v_baixa_ap text; v_baixa int;
  v_alta_ap text; v_alta int;
  v_dias_max int := 0; v_dias_max_txt text;
  v_todas_sem_dado boolean := true;
  v_primeiro boolean;
  v_manual boolean := coalesce((p_resumo->>'manual')::boolean, false);
  v_nota text; v_causa boolean;
  v_decisao text;
  v_atencao boolean := false;
  dd text;
begin
  v_dias_mes := extract(day from v_fim)::int;
  if p_resumo is null or not coalesce((p_resumo->>'ok')::boolean, false) then
    return jsonb_build_object('decisao', 'equipe', 'atencao', false,
      'motivos', to_jsonb(array['o resumo não ficou pronto: ' || coalesce(p_resumo->>'erro', 'sem texto')]));
  end if;
  if p_saude is null then
    select coalesce(jsonb_object_agg(s.usina_id::text, s.desempenho), '{}'::jsonb) into p_saude
      from public.usinas_saude_calc(v_fim) s;
  end if;
  if p_saude_ant is null then
    select coalesce(jsonb_object_agg(s.usina_id::text, s.desempenho), '{}'::jsonb) into p_saude_ant
      from public.usinas_saude_calc(v_mes - 1) s;
  end if;

  for u in select * from jsonb_array_elements(coalesce(p_resumo->'usinas', '[]'::jsonb)) loop
    v_n := v_n + 1;
    v_id := u->>'usina_id';
    v_ap := coalesce(nullif(u->>'apelido', ''), 'usina');
    v_kwp := coalesce(nullif(u->>'kwp', '')::numeric, 0);
    v_d := nullif(p_saude->>v_id, '')::int;
    v_d_ant := nullif(p_saude_ant->>v_id, '')::int;
    -- dias sem dado da usina no mês: as interrupções que o resumo já mostra ao cliente
    -- (sem comunicação e sem registro de geração; os dias desligados pelo cliente não entram)
    select coalesce(sum(nullif(i->>'dias_no_mes', '')::int), 0),
           string_agg(to_char((i->>'de')::date, 'DD/MM') || ' a ' || to_char((i->>'ate')::date, 'DD/MM'), ', '
                      order by i->>'de')
      into v_dias, v_periodo
      from jsonb_array_elements(coalesce(p_resumo->'interrupcoes', '[]'::jsonb)) i
     where i->>'usina_id' = v_id;
    -- "mais de 30 dias desconectado" (Vitor): 30 dias, ou o mês inteiro se ele for menor
    if v_dias < least(30, v_dias_mes) then v_todas_sem_dado := false; end if;
    if v_dias > v_dias_max then
      v_dias_max := v_dias;
      v_dias_max_txt := v_dias || ' dias sem dado' || case when v_n > 1 or jsonb_array_length(p_resumo->'usinas') > 1
                          then ' em ' || v_ap else '' end || coalesce(' (' || v_periodo || ')', '');
    end if;
    v_total := v_total + v_kwp;
    if v_d is not null then
      v_soma := v_soma + v_d * v_kwp;
      v_peso := v_peso + v_kwp;
      if v_d < v_min and (v_baixa is null or v_d < v_baixa) then v_baixa := v_d; v_baixa_ap := v_ap; end if;
      if v_d > v_max and (v_alta is null or v_d > v_alta) then v_alta := v_d; v_alta_ap := v_ap; end if;
    end if;
    -- sugestão de visita: dois meses seguidos abaixo da atenção, sem causa anotada
    if v_d is not null and v_d_ant is not null and v_d < v_aten and v_d_ant < v_aten then
      v_nota := null; v_causa := false;
      select nullif(btrim(x.nota_geracao), '') into v_nota from usinas x where x.id = v_id::uuid;
      select coalesce(c.vigente, false) into v_causa from public.usina_causa_vigente(v_id::uuid) c;
      if v_nota is null and not coalesce(v_causa, false) then
        v_visita := v_visita || jsonb_build_object('usina_id', v_id, 'apelido', v_ap,
                                                   'desempenho', v_d, 'desempenho_ant', v_d_ant);
      end if;
    end if;
    v_us := v_us || jsonb_build_object('usina_id', v_id, 'apelido', v_ap, 'kwp', v_kwp,
                                       'desempenho', v_d, 'desempenho_ant', v_d_ant, 'dias_sem_dado', v_dias);
  end loop;

  v_desemp := case when v_peso > 0 then round(v_soma / v_peso)::int end;
  v_cob := case when v_total > 0 then v_peso / v_total end;
  v_primeiro := not exists (select 1 from regua_contatos c
                             where c.obra_id = p_obra and c.modelo = 'resumo_mensal' and c.status = 'enviado'
                               and c.id is distinct from p_contato);

  if v_manual then
    v_motivos := v_motivos || 'número do app do fabricante (usina sem API)'::text;
  end if;
  if v_primeiro then
    v_motivos := v_motivos || 'primeiro resumo deste cliente'::text;
  end if;
  if v_desemp is null or coalesce(v_cob, 0) < 0.5 then
    if not v_manual then
      v_motivos := v_motivos || 'sem como comparar a geração com as vizinhas'::text;
    end if;
  elsif v_desemp < v_min then
    v_motivos := v_motivos || ('gerou ' || v_desemp || '% do esperado')::text;
  elsif v_baixa is not null then
    v_motivos := v_motivos || (v_baixa_ap || ' gerou ' || v_baixa || '% do esperado')::text;
  end if;
  if v_desemp > v_max then
    v_motivos := v_motivos || (v_desemp || '% do esperado, acima do normal: confira se a usina ligada é a certa')::text;
  elsif v_alta is not null and v_desemp is not null and v_desemp <= v_max then
    v_motivos := v_motivos || (v_alta_ap || ' com ' || v_alta || '% do esperado, acima do normal: confira a usina ligada')::text;
  end if;
  if v_dias_max > v_lim and not v_todas_sem_dado then
    v_motivos := v_motivos || v_dias_max_txt;
  end if;

  v_atencao := v_desemp is not null and v_desemp >= v_min and v_desemp < v_aten;
  v_decisao := case when v_n > 0 and v_todas_sem_dado then 'nao_envia'
                    when array_length(v_motivos, 1) > 0 then 'equipe'
                    else 'automatico' end;
  if v_decisao = 'nao_envia' then
    v_motivos := array[v_dias_max || ' dias sem dado no mês: o resumo não vai, ligar para o cliente'];
  end if;

  return jsonb_build_object(
    'decisao', v_decisao, 'motivos', to_jsonb(v_motivos), 'atencao', v_atencao,
    'desempenho', v_desemp, 'cobertura', round(coalesce(v_cob, 0), 2),
    'dias_sem_dado', v_dias_max, 'primeiro', v_primeiro, 'manual', v_manual,
    'visita', v_visita, 'usinas', v_us,
    'limites', jsonb_build_object('min', v_min, 'max', v_max, 'atencao', v_aten, 'dias', v_lim));
end $function$;

revoke execute on function public.resumo_mensal_regra(uuid, date, jsonb, jsonb, jsonb, bigint) from public;
revoke execute on function public.resumo_mensal_regra(uuid, date, jsonb, jsonb, jsonb, bigint) from anon;
grant  execute on function public.resumo_mensal_regra(uuid, date, jsonb, jsonb, jsonb, bigint) to authenticated, service_role;

-- a frase que a aba Hoje mostra junto do texto (bloqueio_motivo)
create or replace function public.resumo_mensal_motivo(p_mes date, p_envio date, p_aval jsonb, p_auto boolean)
returns text
language sql
immutable
set search_path to 'public'
as $function$
  select 'Resumo de ' || (array['janeiro','fevereiro','março','abril','maio','junho','julho','agosto',
                                'setembro','outubro','novembro','dezembro'])[extract(month from p_mes)::int]
    || case
         when p_aval->>'decisao' = 'nao_envia' then ' · não vai: ' || coalesce(p_aval->>'dias_sem_dado', '30') || ' dias sem dado no mês. Ligar para o cliente.'
         when p_aval->>'decisao' = 'automatico' and p_auto then
           ' · aprovado pela regra (' || coalesce(p_aval->>'desempenho', '?') || '% do esperado'
           || case when (p_aval->>'atencao')::boolean then ', abaixo de ' || (p_aval->'limites'->>'atencao') || '%: vale olhar' else '' end
           || ') · sai às 9h de ' || to_char(p_envio, 'DD/MM')
         else
           ' · para vocês decidirem: '
           || coalesce((select string_agg(m, '; ') from jsonb_array_elements_text(p_aval->'motivos') m), 'confira')
           || ' · sai às 9h de ' || to_char(p_envio, 'DD/MM')
           || ' se aprovado (se não, às 9h do próximo dia útil depois da aprovação)'
       end;
$function$;

revoke execute on function public.resumo_mensal_motivo(date, date, jsonb, boolean) from public;
revoke execute on function public.resumo_mensal_motivo(date, date, jsonb, boolean) from anon;
grant  execute on function public.resumo_mensal_motivo(date, date, jsonb, boolean) to authenticated, service_role;

create or replace function public.resumo_mensal_enfileirar(p_mes date default null::date, p_envio date default null::date, p_simular boolean default true)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_mes   date := date_trunc('month', coalesce(p_mes, (current_date - interval '1 month')::date))::date;
  v_prox  date;
  v_dia   int  := coalesce((select valor::int from config where chave = 'resumo_mensal_dia'), 5);
  v_envio date;
  v_obras uuid[];
  v_o     uuid;
  r       jsonb;
  a       jsonb;
  v_id    bigint;
  v_auto  boolean := coalesce((select valor from config where chave = 'resumo_auto_ativo'), '0') = '1';
  v_saude jsonb;
  v_saude_ant jsonb;
  v_aprova boolean;
  v_nomes text[] := array['janeiro','fevereiro','março','abril','maio','junho','julho','agosto',
                          'setembro','outubro','novembro','dezembro'];
  itens   jsonb := '[]'::jsonb;
begin
  if session_user = 'authenticator' and coalesce(auth.role(), '') <> 'service_role' and not is_autorizado() then
    return jsonb_build_object('ok', false, 'erro', 'Sem permissão.');
  end if;
  v_prox := (v_mes + interval '1 month')::date;
  if p_envio is not null then
    if public.proximo_dia_util(p_envio) <> p_envio then
      return jsonb_build_object('ok', false, 'erro', to_char(p_envio, 'DD/MM') || ' não é dia útil.');
    end if;
    v_envio := p_envio;
  else
    -- nunca hoje: precisa sobrar tempo para alguém aprovar antes das 9h
    v_envio := public.proximo_dia_util(greatest(v_prox + (v_dia - 1), current_date + 1));
  end if;
  if v_envio <= current_date then
    return jsonb_build_object('ok', false, 'erro', 'O envio precisa ser depois de hoje, para dar tempo de aprovar.');
  end if;

  select coalesce(array_agg(x::uuid), '{}') into v_obras
  from unnest(string_to_array(replace(coalesce((select valor from config where chave = 'resumo_mensal_obras'), ''), ' ', ''), ',')) x
  where x <> '';
  -- 02/12 (Vitor: "pode estender para os outros clientes"): todo cliente do pós-venda com
  -- usina no mês, depois dos clientes modelo
  if coalesce((select valor from config where chave = 'resumo_mensal_todos'), '0') = '1' then
    v_obras := v_obras || coalesce((select array_agg(o.id order by o.cliente) from obras o
                                     where public.obra_no_posvenda(o.id) and not (o.id = any(v_obras))
                                       and exists (select 1 from public._rm_usinas(o.id, (v_prox - 1)))), '{}');
  end if;

  foreach v_o in array v_obras loop
    if exists (select 1 from regua_contatos c
               where c.obra_id = v_o and c.modelo = 'resumo_mensal'
                 and c.data_programada >= v_prox and c.data_programada < (v_prox + interval '1 month')::date) then
      itens := itens || jsonb_build_object('obra_id', v_o, 'pulado', 'já existe o resumo de ' || v_nomes[extract(month from v_mes)::int]);
      continue;
    end if;
    r := public.resumo_mensal_obra(v_o, v_mes);
    if not coalesce((r->>'ok')::boolean, false) then
      itens := itens || jsonb_build_object('obra_id', v_o, 'pulado', r->>'erro', 'falta_geracao', r->'falta_geracao',
                                           'cliente', (select ob.cliente from obras ob where ob.id = v_o));
      continue;
    end if;
    if not (r->>'grupo')::boolean or (r->>'optout')::boolean then
      itens := itens || jsonb_build_object('obra_id', v_o, 'cliente', r->>'cliente',
                                           'pulado', case when (r->>'optout')::boolean then 'cliente pediu para sair' else 'sem grupo no WhatsApp' end);
      continue;
    end if;
    -- 06/12: a regra da aprovação automática. A saúde das usinas é lida uma vez por rodada.
    if v_saude is null then
      select coalesce(jsonb_object_agg(s.usina_id::text, s.desempenho), '{}'::jsonb) into v_saude
        from public.usinas_saude_calc((v_prox - 1)) s;
      select coalesce(jsonb_object_agg(s.usina_id::text, s.desempenho), '{}'::jsonb) into v_saude_ant
        from public.usinas_saude_calc((v_mes - 1)) s;
    end if;
    a := public.resumo_mensal_regra(v_o, v_mes, r, v_saude, v_saude_ant, null);
    v_aprova := v_auto and a->>'decisao' = 'automatico';
    v_id := null;
    if not p_simular then
      insert into regua_contatos (obra_id, modelo, data_programada, data_limite, status, status_aprovacao,
                                  aprovada_em, aprovada_por, texto_custom, bloqueio_motivo)
      values (v_o, 'resumo_mensal', v_envio, v_envio + 10,
              case when a->>'decisao' = 'nao_envia' then 'pulado' else 'pendente' end,
              case when v_aprova then 'aprovada' when a->>'decisao' = 'nao_envia' then null else 'aguardando' end,
              case when v_aprova then now() end,
              case when v_aprova then 'regra automática' end,
              r->>'texto',
              public.resumo_mensal_motivo(v_mes, v_envio, a, v_auto))
      returning id into v_id;
      insert into resumo_avaliacao (contato_id, obra_id, mes, momento, decisao, motivos, atencao, desempenho,
                                    dias_sem_dado, primeiro, manual, visita, usinas, aplicada, efeito)
      values (v_id, v_o, v_mes, 'fila', a->>'decisao',
              array(select jsonb_array_elements_text(a->'motivos')), coalesce((a->>'atencao')::boolean, false),
              (a->>'desempenho')::int, (a->>'dias_sem_dado')::int, (a->>'primeiro')::boolean, (a->>'manual')::boolean,
              a->'visita', a->'usinas', v_aprova or a->>'decisao' = 'nao_envia',
              case when v_aprova then 'aprovado pela regra'
                   when a->>'decisao' = 'nao_envia' then 'não vai (pulado)'
                   else 'esperando a equipe' end);
    end if;
    -- os parênteses importam: sem eles, "array || objeto || '{}'" põe um item vazio na lista
    itens := itens || (jsonb_build_object('obra_id', v_o, 'cliente', r->>'cliente', 'contato_id', v_id,
                                          'envio', v_envio, 'texto', r->>'texto',
                                          'sem_comunicacao', r->'sem_comunicacao',
                                          'decisao', a->>'decisao', 'aprovado', v_aprova, 'motivos', a->'motivos',
                                          'atencao', a->'atencao', 'desempenho', a->'desempenho',
                                          'dias_sem_dado', a->'dias_sem_dado', 'visita', a->'visita')
             || case when a->>'decisao' = 'nao_envia' then jsonb_build_object('pulado', 'sem dado no mês') else '{}'::jsonb end);
  end loop;

  return jsonb_build_object('ok', true, 'simular', p_simular, 'mes', v_mes, 'envio', v_envio,
                            'auto', v_auto, 'itens', itens);
end $function$;

-- Na hora do envio (dia 5, 9h): o que a REGRA aprovou é refeito e reavaliado antes de sair.
-- Continua automático: o texto novo vai para o contato e ele sai. Mudou de lado: volta para
-- a equipe (aguardando, com o motivo) e não sai. O que uma pessoa aprovou não passa aqui.
create or replace function public.resumo_mensal_conferir_envio(p_ids bigint[], p_simular boolean default true)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  c record;
  v_mes date;
  r jsonb;
  a jsonb;
  v_saude jsonb;
  v_saude_ant jsonb;
  v_mes_saude date;
  v_auto boolean := coalesce((select valor from config where chave = 'resumo_auto_ativo'), '0') = '1';
  v_envia boolean;
  itens jsonb := '[]'::jsonb;
begin
  if session_user = 'authenticator' and coalesce(auth.role(), '') <> 'service_role' then
    return jsonb_build_object('ok', false, 'erro', 'Sem permissão.');
  end if;
  for c in
    select rc.* from regua_contatos rc
     where rc.id = any(coalesce(p_ids, '{}'))
       and rc.modelo = 'resumo_mensal' and rc.status = 'pendente'
       and rc.status_aprovacao = 'aprovada' and rc.aprovada_por = 'regra automática'
     order by rc.id
  loop
    v_mes := coalesce((select ra.mes from resumo_avaliacao ra where ra.contato_id = c.id order by ra.avaliado_em desc limit 1),
                      date_trunc('month', c.data_programada - interval '1 month')::date);
    if v_mes_saude is distinct from v_mes then
      select coalesce(jsonb_object_agg(s.usina_id::text, s.desempenho), '{}'::jsonb) into v_saude
        from public.usinas_saude_calc((v_mes + interval '1 month' - interval '1 day')::date) s;
      select coalesce(jsonb_object_agg(s.usina_id::text, s.desempenho), '{}'::jsonb) into v_saude_ant
        from public.usinas_saude_calc(v_mes - 1) s;
      v_mes_saude := v_mes;
    end if;
    r := public.resumo_mensal_obra(c.obra_id, v_mes);
    a := public.resumo_mensal_regra(c.obra_id, v_mes, r, v_saude, v_saude_ant, c.id);
    v_envia := v_auto and a->>'decisao' = 'automatico' and coalesce(r->>'texto', '') <> '';
    if not p_simular then
      if v_envia then
        update regua_contatos set texto_custom = r->>'texto'
         where id = c.id and texto_custom is distinct from r->>'texto';
      else
        update regua_contatos
           set status_aprovacao = 'aguardando', aprovada_em = null, aprovada_por = null,
               bloqueio_motivo = public.resumo_mensal_motivo(v_mes, c.data_programada, a, false)
                                 || ' · voltou da regra na hora do envio'
         where id = c.id;
      end if;
      insert into resumo_avaliacao (contato_id, obra_id, mes, momento, decisao, motivos, atencao, desempenho,
                                    dias_sem_dado, primeiro, manual, visita, usinas, aplicada, efeito)
      values (c.id, c.obra_id, v_mes, 'envio', a->>'decisao',
              array(select jsonb_array_elements_text(a->'motivos')), coalesce((a->>'atencao')::boolean, false),
              (a->>'desempenho')::int, (a->>'dias_sem_dado')::int, (a->>'primeiro')::boolean, (a->>'manual')::boolean,
              a->'visita', a->'usinas', true,
              case when v_envia then case when c.texto_custom is distinct from r->>'texto' then 'sai com o texto refeito' else 'sai' end
                   else 'voltou para a equipe' end);
    end if;
    itens := itens || jsonb_build_object('id', c.id, 'obra_id', c.obra_id, 'enviar', v_envia,
                                         'texto', case when v_envia then r->>'texto' end,
                                         'texto_mudou', c.texto_custom is distinct from r->>'texto',
                                         'decisao', a->>'decisao', 'motivos', a->'motivos');
  end loop;
  return jsonb_build_object('ok', true, 'simular', p_simular, 'itens', itens);
end $function$;

revoke execute on function public.resumo_mensal_conferir_envio(bigint[], boolean) from public;
revoke execute on function public.resumo_mensal_conferir_envio(bigint[], boolean) from anon;
revoke execute on function public.resumo_mensal_conferir_envio(bigint[], boolean) from authenticated;
grant  execute on function public.resumo_mensal_conferir_envio(bigint[], boolean) to service_role;
