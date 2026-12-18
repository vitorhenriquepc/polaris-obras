-- 18/12: a parcela marcada como recebida à mão na ficha do financeiro grava a data do recebimento.
--
-- Pedido do Vitor em 18/12 ("Pode corrigir a data da parcela recebida à mão também"), o defeito C7
-- da análise do financeiro de 18/12. A parcela casada com o extrato ganha a data do movimento
-- (casar_na_hora, receber_do_extrato), mas a marcada como recebida no botão "a receber / ✓ recebida"
-- da ficha não ganhava data nenhuma: a obra_financeiro_salvar só sabia manter a data que já estava.
-- Em 18/12, das 36 parcelas recebidas, as 32 casadas com o extrato tinham a data e as 4 marcadas à
-- mão não tinham (4631, 4657, 4985 e 5042). Sem a data, o recebimento não aparece na linha do tempo
-- da obra (linha_do_tempo só mostra a parcela com recebida_em) e ninguém sabe quando o dinheiro entrou.
--
-- Agora a tela manda a data do recebimento junto com a parcela (recebida_em), e o banco:
--   * grava a data que a tela mandou na parcela marcada à mão, e recusa data que ainda não chegou ou
--     antes de 2020 (a mesma faixa da trava de datas das obras), com o motivo em português;
--   * recusa a parcela recebida sem data, menos a que já estava recebida sem data (as 4 de antes):
--     ninguém inventa a data delas, e quem souber preenche na ficha;
--   * na parcela casada com o extrato, a data continua a do extrato, como antes;
--   * sem a chave recebida_em (a aba aberta antes da publicação da tela), vale o de antes: a data que
--     já estava fica, e a parcela nova ou marcada agora fica sem data;
--   * quem desmarca a baixa tira a data junto, como antes.
-- Nada mais muda: os valores da ficha, o "não teve", a renumeração e a trava da parcela casada.

CREATE OR REPLACE FUNCTION public.obra_financeiro_salvar(p_obra uuid, p_ficha jsonb, p_parcelas jsonb DEFAULT NULL::jsonb)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  v_tem_data boolean; v_dt date;
  v_hoje constant date := (now() at time zone 'America/Sao_Paulo')::date;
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

      -- a data do recebimento da parcela marcada à mão (a tela manda desde 18/12; a aba
      -- aberta antes não manda a chave, e aí vale a data que já estava). A da parcela casada
      -- com o extrato vem do extrato e não se confere aqui.
      if coalesce((v_e ->> 'recebida')::boolean, false) and v_e ? 'recebida_em'
         and not exists (select 1 from extrato_rateio r where r.parcela_id = v_id) then
        v_txt := btrim(v_e ->> 'recebida_em');
        if v_txt is null or v_txt = '' then
          -- sem data, só a que já estava recebida sem data (as 4 de antes de 18/12)
          if not exists (select 1 from obra_parcelas p
                          where p.id = v_id and p.obra_id = p_obra and p.recebida and p.recebida_em is null) then
            raise exception 'A %ª parcela está marcada como recebida sem a data do recebimento. Informe o dia em que o dinheiro entrou.',
              v_i using errcode = 'P0001';
          end if;
        else
          begin
            v_dt := v_txt::date;
          exception when others then
            raise exception 'A data do recebimento da %ª parcela não é uma data: %', v_i, v_txt using errcode = 'P0001';
          end;
          if v_dt > v_hoje then
            raise exception 'A %ª parcela está como recebida em %, e esse dia ainda não chegou. Informe o dia em que o dinheiro entrou.',
              v_i, to_char(v_dt, 'DD/MM/YYYY') using errcode = 'P0001';
          elsif v_dt < date '2020-01-01' then
            raise exception 'Data do recebimento impossível na %ª parcela: %. Confira o ano.',
              v_i, to_char(v_dt, 'DD/MM/YYYY') using errcode = 'P0001';
          end if;
        end if;
      end if;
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
      v_tem_data := v_e ? 'recebida_em';
      v_dt := null;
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
        if v_receb and v_tem_data and not v_ant.conciliada then
          v_dt := nullif(btrim(v_e ->> 'recebida_em'), '')::date;
        end if;
        update obra_parcelas set
          numero = v_i, valor = v_val, vencimento = v_venc, recebida = v_receb,
          -- a data do recebimento: a do extrato na casada; a que a tela mandou na marcada à mão;
          -- sem a chave (a aba aberta antes de 18/12), a que já estava. Quem desmarca a baixa
          -- tira a data junto.
          recebida_em = case when not v_receb then null
                             when v_ant.conciliada or not v_tem_data then recebida_em
                             else v_dt end
         where id = v_ant.id;
      else
        if v_receb and v_tem_data then
          v_dt := nullif(btrim(v_e ->> 'recebida_em'), '')::date;
        end if;
        insert into obra_parcelas (obra_id, numero, valor, vencimento, recebida, recebida_em)
        values (p_obra, v_i, v_val, v_venc, v_receb, v_dt);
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
end $function$
;

revoke execute on function public.obra_financeiro_salvar(uuid, jsonb, jsonb) from public;
revoke execute on function public.obra_financeiro_salvar(uuid, jsonb, jsonb) from anon;
grant  execute on function public.obra_financeiro_salvar(uuid, jsonb, jsonb) to authenticated;
