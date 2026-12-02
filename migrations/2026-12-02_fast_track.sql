-- 02/12 (Vitor, "tem carta branca"): o Fast Track no fluxo da obra.
--
-- A regra, nas palavras dele: "se for autoconsumo local, potência do inversor até 7,5 [kW],
-- a gente já compra o material e já entra com o projeto; os dois andam simultaneamente.
-- Projetos que não se enquadram, a gente entra com o projeto na concessionária, espera a
-- aprovação e só depois compra o material." Comprar antes da aprovação "é proibida somente
-- para clientes que a potência do inversor é maior do que 7,5 ou que querem compensar a
-- energia em outro lugar". É o art. 73-A, III da REN 1.000 (REN 1.098/2024).
--
-- Para dar o mínimo de trabalho à equipe:
--   * a potência do inversor sai da descrição que já se escreve no card ("1x HUAWEI 5kW",
--     "2x HUAWEI 10kW" = 20 kW, "3x MICRO HOYMILES 2kW" = 6 kW; a bateria não conta).
--     Descrição sem potência legível deixa o Fast Track em aberto;
--   * a equipe só marca quando a energia vai para outro imóvel (autoconsumo remoto);
--   * o banco decide: obras.fast_track (true / false / nulo = não deu para saber).
-- O projeto enviado é anotado sozinho quando a obra entra em "Aprovação na
-- Concessionária" (ou na compra, no Fast Track). A aprovação a equipe preenche: é ela que
-- avisa o cliente (Vitor). Nenhuma mensagem nova: o "projeto enviado, em análise" continua
-- sendo a mensagem da etapa 3.
--
-- Sem Fast Track (ou sem saber), a obra não entra na Compra do Material (etapa 4) nem
-- depois sem a data de aprovação: o gatilho recusa, por qualquer caminho (quadro, card,
-- "Avançar"). Só vale na trilha padrão e só na passagem de antes da 4 para a 4 ou depois:
-- obra que já passou da compra não é afetada.
--
-- inversor_kw e fast_track são colunas calculadas (generated stored): aparecem no
-- select * do painel e não podem ser gravadas. Se a leitura da descrição mudar, as obras
-- antigas só recalculam quando a linha for alterada.

create or replace function public.inversor_kw_da_descricao(p text)
 returns numeric
 language plpgsql
 immutable
 set search_path to 'public'
as $function$
declare
  s text := '';
  g text;
  parte text;
  kws text[];
  n int;
  m text[];
  tot numeric := 0;
  achou boolean := false;
begin
  if p is null then return null; end if;
  -- 7,5 kW → 7.5 kW
  parte := regexp_replace(lower(p), '(\d),(\d)', '\1.\2', 'g');
  -- a bateria não é inversor ("1x GOODWE 6kW + 5kW de Bateria")
  foreach g in array regexp_split_to_array(parte, '\s*\+\s*') loop
    if g !~ 'bateri' then s := s || ' / ' || g; end if;
  end loop;
  -- cada grupo ("2 Inv de 8kW - 2 Inv de 3kW / 1 Inv de 10kW") soma quantidade × potência
  foreach parte in array regexp_split_to_array(s, '\s*/\s*|\s+-\s+') loop
    select array_agg(x.m[1]) into kws
      from regexp_matches(parte, '(\d+(?:\.\d+)?)\.?\s*kw(?!h)', 'g') as x(m);
    n := coalesce(array_length(kws, 1), 0);
    continue when n = 0;
    if n > 1 then return null; end if;   -- duas potências no mesmo grupo: não dá para saber
    m := regexp_match(parte, '^\s*(\d+)\s*(x|inv|micro)');
    tot := tot + coalesce(m[1]::int, 1) * kws[1]::numeric;
    achou := true;
  end loop;
  return case when achou and tot > 0 then tot end;
end $function$;
comment on function public.inversor_kw_da_descricao(text) is
  'A potência total dos inversores (kW) lida da descrição do card: "1x HUAWEI 5kW" = 5, "2x HUAWEI 10kW" = 20, "3x MICRO 2kW" = 6; bateria não conta; nulo quando não dá para ler. A mesma conta está no painel (inversorKw). 02/12.';

alter table public.obras add column if not exists autoconsumo_remoto boolean not null default false;
alter table public.obras add column if not exists projeto_enviado_em date;
alter table public.obras add column if not exists projeto_aprovado_em date;
alter table public.obras add column if not exists inversor_kw numeric
  generated always as (public.inversor_kw_da_descricao(inversor_descricao)) stored;
alter table public.obras add column if not exists fast_track boolean
  generated always as (
    case when coalesce(trilha, 'padrao') <> 'padrao' then null
         when autoconsumo_remoto then false
         when public.inversor_kw_da_descricao(inversor_descricao) is null then null
         else public.inversor_kw_da_descricao(inversor_descricao) <= 7.5 end) stored;
comment on column public.obras.autoconsumo_remoto is
  'A energia vai para outro imóvel (autoconsumo remoto): não é Fast Track. A equipe só marca quando é o caso. 02/12.';
comment on column public.obras.fast_track is
  'Fast Track (REN 1.000, art. 73-A, III): inversor de até 7,5 kW e autoconsumo local. true = compra junto com o pedido; false = compra só depois da aprovação; nulo = não deu para saber. Calculada. 02/12.';
comment on column public.obras.projeto_enviado_em is
  'Dia em que o projeto foi para a concessionária: anotado sozinho quando a obra entra na Aprovação (ou na compra, no Fast Track). 02/12.';
comment on column public.obras.projeto_aprovado_em is
  'Dia em que a concessionária aprovou o projeto: a equipe preenche. Sem ela, obra sem Fast Track não entra na compra. 02/12.';

create or replace function public.trava_compra_sem_aprovacao()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
declare
  v_kw numeric;
  v_ft boolean;
  v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
begin
  if tg_op <> 'UPDATE' or coalesce(new.trilha, 'padrao') <> 'padrao' then return new; end if;
  -- as colunas calculadas ainda não existem no NEW de um gatilho BEFORE: a conta é refeita aqui
  v_kw := public.inversor_kw_da_descricao(new.inversor_descricao);
  v_ft := case when new.autoconsumo_remoto then false when v_kw is null then null else v_kw <= 7.5 end;
  -- entrou na Aprovação: o projeto foi enviado hoje
  if new.etapa_numero = 3 and coalesce(old.etapa_numero, 0) <> 3 and new.projeto_enviado_em is null then
    new.projeto_enviado_em := v_hoje;
  end if;
  if coalesce(old.etapa_numero, 0) < 4 and new.etapa_numero >= 4 then
    if new.projeto_aprovado_em is null and v_ft is not true then
      raise exception '%', case
        when new.autoconsumo_remoto then
          'Sem Fast Track: a energia vai para outro imóvel. A compra do material só depois da aprovação do projeto: preencha no card a data em que a concessionária aprovou.'
        when v_kw is null then
          'Não deu para saber se é Fast Track: escreva a potência do inversor na descrição (ex.: 1x HUAWEI 5kW) ou preencha no card a data em que a concessionária aprovou o projeto.'
        else
          'Sem Fast Track: o inversor tem ' || case when v_kw = trunc(v_kw) then trunc(v_kw)::text else replace(v_kw::text, '.', ',') end
          || ' kW, e o limite é 7,5 kW. A compra do material só depois da aprovação do projeto: preencha no card a data em que a concessionária aprovou.'
        end using errcode = 'P0001';
    end if;
    -- no Fast Track o pedido vai junto da compra
    if v_ft and new.projeto_enviado_em is null then new.projeto_enviado_em := v_hoje; end if;
  end if;
  return new;
end $function$;

create or replace trigger trg_trava_compra
  before update on public.obras
  for each row execute function public.trava_compra_sem_aprovacao();

-- as duas datas novas passam pela trava de data impossível (armadilha 52: a lista do gatilho)
do $do$
declare d text;
begin
  d := pg_get_functiondef('public.trava_datas_obra()'::regprocedure);
  if position('projeto_aprovado_em' in d) > 0 then return; end if;
  d := replace(d,
    $v$      ('entrega_material_em', 'data da entrega do material')) x(campo, rotulo)$v$,
    $v$      ('entrega_material_em', 'data da entrega do material'),
      ('projeto_enviado_em', 'data do envio do projeto'),
      ('projeto_aprovado_em', 'data da aprovação do projeto')) x(campo, rotulo)$v$);
  if position('projeto_aprovado_em' in d) = 0 then
    raise exception 'trava_datas_obra: trecho não encontrado';
  end if;
  execute d;
end $do$;
create or replace trigger trg_datas_obra
  before insert or update of data_fechamento, data_instalacao, data_fim, data_conclusao,
    cpfl_solicitado_em, cpfl_prazo_em, trava_em, entrega_material_em,
    projeto_enviado_em, projeto_aprovado_em
  on public.obras for each row execute function public.trava_datas_obra();
