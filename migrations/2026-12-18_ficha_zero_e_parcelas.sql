-- 2026-12-18 · Ficha do financeiro: o zero digitado vale zero, e o Salvar não quebra
-- com parcela conciliada
--
-- O CASO (Vitor, 18/12). A ficha da 4067 (retirar e reinstalar, R$ 3.500) dizia
-- "Prejuízo de R$ 14.279,80 · 408%". A equipe tinha digitado R$ 0 em 11 itens (kit,
-- cabo, material CA, deslocamento, imposto, comissão...): os registros de acesso
-- mostram os dois salvamentos pela tela, às 11h13 e às 11h14, e a tela só grava 0
-- quando alguém digita 0 (campo em branco vai como nulo desde 16/09). Mas a tela
-- mostrava o 0 gravado como campo em branco, e a margem lia o zero como "ninguém
-- preencheu": no lugar dele entrava o orçamento de uma venda inteira (kit de
-- R$ 12.496,91 e mais três itens: R$ 15.009,80), que o "Calcular orçado de todas as
-- obras do mês" tinha gravado às 10h55.
--
-- POR QUE UMA COLUNA. Não dá para ler todo 0 do banco como "não teve": as colunas de
-- custo nascem com 0 (default), e 33 fichas nunca foram salvas pela tela, todas com 0
-- em tudo. É o caso do Gilson (4678, armadilha 16), que já apareceu com "margem 100%".
-- Medido em 18/12, das 97 fichas ativas: 29 salvas pela tela desde 16/09 (os 11 zeros
-- delas são todos da 4067, de hoje), 35 salvas antes (239 zeros, que podem ser o
-- default de antes ou digitados) e 33 nunca salvas (396 zeros, todos default).
-- Por isso o "não teve" passa a ser gravado: obra_financeiro.sem_custo guarda os
-- itens em que alguém digitou 0. O zero sem a marca continua sendo "ninguém
-- preencheu", e a ficha continua usando o orçamento nele.
--
-- O SALVAR. A tela apagava todas as parcelas e gravava de novo. Parcela casada com o
-- extrato (extrato_rateio.parcela_id) não pode ser apagada, então o Salvar das obras
-- com parcela conciliada dava erro, em inglês, depois de já ter gravado a ficha: a
-- 4914 tentou 4 vezes às 10h54 de 18/12. São 26 obras e 32 parcelas. E, nas outras,
-- apagar e regravar jogava fora a data do recebimento (recebida_em) e a observação de
-- cada parcela. A obra_financeiro_salvar grava a ficha e as parcelas numa transação
-- só: atualiza a parcela que já existe, cria a nova, apaga a que saiu, recusa apagar
-- ou mudar o valor e a baixa da parcela conciliada, e diz o motivo em português.
--
-- O ORÇADO × REAL (get_desvios). Só entra o item com valor lançado na ficha: item em
-- branco (ou que a obra não teve) contava como gasto zero contra o orçado inteiro, e o
-- mês parecia ter economizado o que ninguém tinha lançado. A obra cancelada sai da conta,
-- como no resto do financeiro (get_dre_obras).

-- 1. a marca do "não teve" ----------------------------------------------------------
alter table public.obra_financeiro
  add column if not exists sem_custo text[] not null default '{}';

comment on column public.obra_financeiro.sem_custo is
  'Itens de custo em que alguém digitou 0 na ficha: a obra não teve esse custo. O 0 sem esta marca é o default da coluna ("ninguém preencheu"), e a ficha usa o orçamento nele. Quem grava é a obra_financeiro_salvar.';

do $x$
begin
  if not exists (select 1 from pg_constraint
                  where conname = 'obra_financeiro_sem_custo_valido'
                    and conrelid = 'public.obra_financeiro'::regclass) then
    alter table public.obra_financeiro
      add constraint obra_financeiro_sem_custo_valido check (sem_custo <@ array[
        'valor_kit','material_ca','material_eletrico','cabo','instalacao','deslocamento',
        'art','seguro','frete','custo_operacional','provisao_posvenda','imposto_valor',
        'comissao_valor','estrutura_carport','carregador','obra_civil','pecas']::text[]);
  end if;
end $x$;

-- 2. a marca e o valor andam juntos, por qualquer caminho ------------------------------
-- Item com valor maior que zero teve custo: sai da marca. Item marcado e sem valor
-- (a aba aberta antes desta mudança mostra o 0 em branco e grava nulo) volta a 0.
create or replace function public.ficha_sem_custo_coerente()
returns trigger
language plpgsql
set search_path to 'public'
as $function$
declare v_c text; v_fica text[] := '{}'; v_zera jsonb := '{}'; v_val numeric;
begin
  if coalesce(cardinality(new.sem_custo), 0) = 0 then
    new.sem_custo := '{}';
    return new;
  end if;
  foreach v_c in array new.sem_custo loop
    v_val := (to_jsonb(new) ->> v_c)::numeric;
    if coalesce(v_val, 0) > 0 or v_c = any(v_fica) then continue; end if;
    v_fica := v_fica || v_c;
    if v_val is null then v_zera := v_zera || jsonb_build_object(v_c, 0); end if;
  end loop;
  if v_zera <> '{}'::jsonb then new := jsonb_populate_record(new, v_zera); end if;
  new.sem_custo := v_fica;
  return new;
end $function$;

create or replace trigger tg_ficha_sem_custo
  before insert or update on public.obra_financeiro
  for each row execute function public.ficha_sem_custo_coerente();

-- 3. o Salvar da ficha -----------------------------------------------------------------
create or replace function public.obra_financeiro_salvar(p_obra uuid, p_ficha jsonb, p_parcelas jsonb default null)
returns json
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_campos constant text[] := array['valor_kit','material_ca','material_eletrico','cabo',
    'instalacao','deslocamento','art','seguro','frete','custo_operacional','provisao_posvenda',
    'imposto_valor','comissao_valor','estrutura_carport','carregador','obra_civil','pecas'];
  v_rotulo constant jsonb := '{"valor_kit":"Kit fotovoltaico","material_ca":"Material CA",
    "material_eletrico":"Material elétrico","cabo":"Cabo","instalacao":"Mão de obra",
    "deslocamento":"Deslocamento","art":"ART","seguro":"Seguro","frete":"Frete",
    "custo_operacional":"Custo operacional","provisao_posvenda":"Provisão de pós-venda",
    "imposto_valor":"Imposto","comissao_valor":"Comissão","estrutura_carport":"Estrutura do carport",
    "carregador":"Carregador","obra_civil":"Obra civil","pecas":"Peças",
    "preco_negociado":"Preço negociado"}';
  v_ficha jsonb := coalesce(p_ficha, '{}'::jsonb);
  v_c text; v_txt text; v_num numeric; v_set jsonb := '{}';
  v_sem text[]; v_novo text[];
  v_e jsonb; v_i int := 0; v_ids uuid[] := '{}'; v_bloq text; v_nbloq int;
  v_id uuid; v_val numeric; v_venc date; v_receb boolean; v_ant record;
  v_apagadas int := 0; v_tot int; v_rec int; v_status text;
begin
  if not is_financeiro() then
    raise exception 'Sem permissão para o financeiro.' using errcode = '42501';
  end if;
  if p_obra is null or not exists (select 1 from obras where id = p_obra) then
    raise exception 'Obra não encontrada.' using errcode = 'P0001';
  end if;
  if jsonb_typeof(v_ficha) <> 'object' then
    raise exception 'Ficha inválida.' using errcode = 'P0001';
  end if;
  if p_parcelas is not null and jsonb_typeof(p_parcelas) <> 'array' then
    raise exception 'Parcelas inválidas.' using errcode = 'P0001';
  end if;

  -- os valores: só as colunas de custo e o preço; nada negativo
  foreach v_c in array v_campos || array['preco_negociado'] loop
    continue when not (v_ficha ? v_c);
    v_txt := btrim(v_ficha ->> v_c);
    if v_txt is null or v_txt = '' then
      v_num := null;
    else
      begin
        v_num := round(replace(v_txt, ',', '.')::numeric, 2);
      exception when others then
        raise exception 'Valor que não é número em %: %', v_rotulo ->> v_c, v_txt using errcode = 'P0001';
      end;
      if v_num < 0 then
        raise exception 'Valor negativo em %. Custo é sempre positivo; se a obra não teve esse custo, escreva 0.',
          v_rotulo ->> v_c using errcode = 'P0001';
      end if;
    end if;
    v_set := v_set || jsonb_build_object(v_c, v_num);
  end loop;

  -- as parcelas: confere tudo antes de mexer em qualquer uma
  if p_parcelas is not null then
    for v_e in select value from jsonb_array_elements(p_parcelas) loop
      v_i := v_i + 1;
      begin
        v_val := nullif(btrim(v_e ->> 'valor'), '')::numeric;
      exception when others then v_val := null;
      end;
      if v_val is null or v_val <= 0 then
        raise exception 'A %ª parcela está sem valor.', v_i using errcode = 'P0001';
      end if;
      begin
        v_venc := nullif(btrim(v_e ->> 'vencimento'), '')::date;
      exception when others then v_venc := null;
      end;
      if v_venc is null then
        raise exception 'A %ª parcela está sem data de vencimento.', v_i using errcode = 'P0001';
      end if;
      begin
        v_id := nullif(btrim(v_e ->> 'id'), '')::uuid;
      exception when others then v_id := null;
      end;
      if v_id is not null then v_ids := v_ids || v_id; end if;
    end loop;

    -- a que saiu da tela: apaga, menos a casada com o extrato
    select string_agg(p.numero || 'ª', ', ' order by p.numero), count(*) into v_bloq, v_nbloq
      from obra_parcelas p
     where p.obra_id = p_obra and not (p.id = any(v_ids))
       and exists (select 1 from extrato_rateio r where r.parcela_id = p.id);
    if v_nbloq = 1 then
      raise exception 'A % parcela já foi casada com um recebimento do extrato e não pode ser apagada. Para trocar, desfaça a conciliação no extrato primeiro.',
        v_bloq using errcode = 'P0001';
    elsif v_nbloq > 1 then
      raise exception 'As parcelas % já foram casadas com recebimentos do extrato e não podem ser apagadas. Para trocar, desfaça a conciliação no extrato primeiro.',
        v_bloq using errcode = 'P0001';
    end if;
    delete from obra_parcelas p where p.obra_id = p_obra and not (p.id = any(v_ids));
    get diagnostics v_apagadas = row_count;

    -- abre espaço para renumerar sem esbarrar no unique (obra, número)
    update obra_parcelas set numero = numero + 1000 where obra_id = p_obra;

    v_i := 0;
    for v_e in select value from jsonb_array_elements(p_parcelas) loop
      v_i := v_i + 1;
      v_val := round(nullif(btrim(v_e ->> 'valor'), '')::numeric, 2);
      v_venc := nullif(btrim(v_e ->> 'vencimento'), '')::date;
      v_receb := coalesce((v_e ->> 'recebida')::boolean, false);
      begin
        v_id := nullif(btrim(v_e ->> 'id'), '')::uuid;
      exception when others then v_id := null;
      end;
      select p.*, exists (select 1 from extrato_rateio r where r.parcela_id = p.id) as conciliada
        into v_ant
        from obra_parcelas p where p.id = v_id and p.obra_id = p_obra;
      if found then
        if v_ant.conciliada and (v_val <> v_ant.valor or v_receb <> coalesce(v_ant.recebida, false)) then
          raise exception 'A %ª parcela foi casada com um recebimento do extrato (R$ % em %): o valor e a baixa dela vêm do extrato.',
            v_i, translate(to_char(v_ant.valor, 'FM999,999,990.00'), ',.', '.,'),
            coalesce(to_char(v_ant.recebida_em, 'DD/MM'), 'data não registrada')
            using errcode = 'P0001';
        end if;
        update obra_parcelas set
          numero = v_i, valor = v_val, vencimento = v_venc, recebida = v_receb,
          -- a data do recebimento fica; quem desmarca a baixa tira a data junto
          recebida_em = case when v_receb then recebida_em end
         where id = v_ant.id;
      else
        insert into obra_parcelas (obra_id, numero, valor, vencimento, recebida)
        values (p_obra, v_i, v_val, v_venc, v_receb);
      end if;
    end loop;

    select count(*), count(*) filter (where recebida) into v_tot, v_rec
      from obra_parcelas where obra_id = p_obra;
    v_status := case when v_tot = 0 then 'aberto'
                     when v_rec = v_tot then 'quitado' else 'parcelado' end;
  end if;

  -- a ficha
  insert into obra_financeiro (obra_id) values (p_obra) on conflict (obra_id) do nothing;
  select coalesce(sem_custo, '{}') into v_sem from obra_financeiro where obra_id = p_obra for update;
  -- o "não teve": entra o item com 0 digitado, sai o item com valor ou em branco.
  -- Item que não veio na ficha (de outra trilha) fica como estava.
  v_novo := array(select x from unnest(v_sem) x where not (v_set ? x))
         || array(select c from unnest(v_campos) c where v_set ? c and (v_set ->> c)::numeric = 0);

  update obra_financeiro f set
    (valor_kit, material_ca, material_eletrico, cabo, instalacao, deslocamento, art, seguro,
     frete, custo_operacional, provisao_posvenda, imposto_valor, comissao_valor,
     estrutura_carport, carregador, obra_civil, pecas, preco_negociado)
    = (select r.valor_kit, r.material_ca, r.material_eletrico, r.cabo, r.instalacao,
              r.deslocamento, r.art, r.seguro, r.frete, r.custo_operacional,
              r.provisao_posvenda, r.imposto_valor, r.comissao_valor, r.estrutura_carport,
              r.carregador, r.obra_civil, r.pecas, r.preco_negociado
         from jsonb_populate_record(f, v_set) r),
    sem_custo = v_novo,
    status_pagamento = coalesce(v_status, f.status_pagamento),
    atualizado_em = now()
  where f.obra_id = p_obra;

  return json_build_object('ok', true,
    'sem_custo', (select sem_custo from obra_financeiro where obra_id = p_obra),
    'parcelas', v_tot, 'parcelas_apagadas', v_apagadas, 'status_pagamento', v_status);
end $function$;

revoke execute on function public.obra_financeiro_salvar(uuid, jsonb, jsonb) from public;
revoke execute on function public.obra_financeiro_salvar(uuid, jsonb, jsonb) from anon;
grant  execute on function public.obra_financeiro_salvar(uuid, jsonb, jsonb) to authenticated;

-- 4. orçado × real só com o que foi lançado ---------------------------------------------
-- Até aqui, item sem valor na ficha entrava como gasto zero contra o orçado inteiro.
-- Dezembro dizia "custaram 19% abaixo do orçado": R$ 199.892 orçados contra R$ 161.169
-- lançados, mas R$ 48.872 do orçado eram itens sem nada lançado (duas fichas nunca
-- preenchidas, a 4067 sem kit) e R$ 6.840 eram homologação e pós-venda, que não têm item
-- na ficha. Setembro dizia "100% abaixo" com a ficha do Gilson zerada. Agora cada grupo só
-- entra quando a ficha tem valor nele, e o orçado que ficou de fora vai em orcado_fora.
-- O kit vem com a estrutura e o cabo (a dica do campo diz "módulos, inversor e
-- estrutura"), então o orçado da estrutura entra junto com o kit lançado.
-- Medido em 18/12 (antes → depois): maio −5,0% → −0,9%; junho +27,4% → +31,9%;
-- julho +17,2% → +19,0%; agosto −18,6% → −3,4%; setembro −100% → sem comparação;
-- dezembro −19,4% → +2,9%. A obra cancelada sai, como no resto do financeiro.
create or replace function public.get_desvios(p_ini date, p_fim date)
 returns json
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v json; d_ant int;
begin
  if not is_financeiro() then return null; end if;
  d_ant := (p_fim - p_ini) + 1;
  with f0 as (
    select o.id, o.cliente, o.qtd_modulos, o.tipo_telhado,
      coalesce(o.data_conclusao,o.data_instalacao,o.data_fechamento) dref,
      f.previsto_total, f.previsto_kit, f.previsto_estrutura, f.previsto_material_ca,
      f.previsto_instalacao, f.previsto_deslocamento,
      coalesce(f.valor_kit,0) kit, coalesce(f.cabo,0)+coalesce(f.material_eletrico,0) estr,
      coalesce(f.material_ca,0) mca, coalesce(f.instalacao,0) inst, coalesce(f.deslocamento,0) desl
    from obras o join obra_financeiro f on f.obra_id=o.id
    where f.preco_negociado>0 and f.previsto_total is not null and o.cancelada_em is null),
  f1 as (
    select f0.*, kit > 0 tk, (kit > 0 or estr > 0) te, mca > 0 tm, inst > 0 ti, desl > 0 td from f0),
  b as (
    select id, cliente, qtd_modulos, tipo_telhado, dref,
      (tk or te or tm or ti or td) comparada,
      case when tk then coalesce(previsto_kit,0) else 0 end
        + case when te then coalesce(previsto_estrutura,0) else 0 end p_equip,
      case when tm then coalesce(previsto_material_ca,0) else 0 end p_mca,
      case when ti then coalesce(previsto_instalacao,0) else 0 end p_inst,
      case when td then coalesce(previsto_deslocamento,0) else 0 end p_desl,
      case when te then kit + estr else 0 end r_equip,
      case when tm then mca else 0 end r_mca,
      case when ti then inst else 0 end r_inst,
      case when td then desl else 0 end r_desl,
      -- o orçado dos itens sem valor lançado (homologação e pós-venda nunca têm item na ficha)
      case when not tk then coalesce(previsto_kit,0) else 0 end
        + case when not te then coalesce(previsto_estrutura,0) else 0 end
        + case when not tm then coalesce(previsto_material_ca,0) else 0 end
        + case when not ti then coalesce(previsto_instalacao,0) else 0 end
        + case when not td then coalesce(previsto_deslocamento,0) else 0 end p_fora
    from f1),
  c as (select b.*, p_equip+p_mca+p_inst+p_desl p_tot, r_equip+r_mca+r_inst+r_desl r_tot from b),
  periodo as (select * from c where dref between p_ini and p_fim),
  atual as (select * from periodo where comparada),
  ante as (select * from c where comparada and dref between (p_ini-d_ant) and (p_ini-1)),
  linhas as (
    select 'Equipamento e estrutura' item,1 ord,sum(p_equip) prev,sum(r_equip) rea from atual
    union all select 'Material CA',2,sum(p_mca),sum(r_mca) from atual
    union all select 'Instalação',3,sum(p_inst),sum(r_inst) from atual
    union all select 'Deslocamento',4,sum(p_desl),sum(r_desl) from atual)
  select json_build_object(
    'obras',(select count(*) from atual),'obras_anterior',(select count(*) from ante),
    'previsto_total',(select coalesce(sum(p_tot),0) from atual),
    'realizado_total',(select coalesce(sum(r_tot),0) from atual),
    'desvio_total',(select coalesce(sum(r_tot),0)-coalesce(sum(p_tot),0) from atual),
    'desvio_pct',(select case when coalesce(sum(p_tot),0)>0 then round((sum(r_tot)-sum(p_tot))/sum(p_tot),4) else 0 end from atual),
    'desvio_pct_anterior',(select case when coalesce(sum(p_tot),0)>0 then round((sum(r_tot)-sum(p_tot))/sum(p_tot),4) else null end from ante),
    'linhas',(select coalesce(json_agg(json_build_object('item',item,'previsto',prev,'realizado',rea,
        'desvio',rea-prev,'desvio_pct',case when prev>0 then round((rea-prev)/prev,4) else 0 end
      ) order by ord),'[]'::json) from linhas where coalesce(prev,0)>0 or coalesce(rea,0)>0),
    'piores',(select coalesce(json_agg(x),'[]'::json) from (
        select id,cliente,qtd_modulos modulos,round(p_tot,2) prev,round(r_tot,2) rea,
               round(r_tot-p_tot,2) desvio,
               case when p_tot>0 then round((r_tot-p_tot)/p_tot,4) else 0 end pct
        from atual where r_tot>p_tot order by (r_tot-p_tot) desc limit 5) x),
    'sem_telhado',(select count(*) from atual where tipo_telhado is null),
    'orcado_fora',(select coalesce(round(sum(p_fora),2),0) from periodo),
    'obras_sem_lancamento',(select count(*) from periodo where not comparada)
  ) into v; return v;
end; $function$;
