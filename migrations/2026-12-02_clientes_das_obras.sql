-- 2026-12-02 — Toda obra ganha cliente, sozinha
--
-- Por quê: a tela grava `obras.cliente` (texto) e o `cliente_id` nunca veio depois. Os
-- 68 clientes foram criados numa carga única em 06/09 (mais a Tays e o UNI AUTO POSTO,
-- pelo cadastro de plano), e nenhuma obra criada depois de 10/09 ganhou cliente: 39 em
-- 02/12, 25 delas no pós-venda. Foi assim que quatro usinas ficaram ligadas e sem
-- leitura desde outubro (armadilha 53), e sem cliente a obra também fica sem
-- `chamar_de` e com o NPS por obra. Decisão do Vitor em 02/12: "pode criar automático",
-- porque são muitas.
--
-- A regra de "mesma pessoa" (cliente_da_obra_achar): o mesmo telefone (fone_nucleo, com
-- ou sem o 9) E pelo menos uma palavra do nome em comum. Nunca só pelo nome. O telefone
-- sozinho não basta: a manutenção da Fatima Rino (3067) usa o telefone da ELOANA (4147),
-- e são pessoas diferentes. Sem par, nasce um cliente novo com os dados da obra (nome,
-- telefone, cidade e aniversário — como na carga de 06/09).
--
-- O que faz:
--   1. nomes_tem_palavra_comum(a, b) e cliente_da_obra_achar(nome, telefone);
--   2. gatilho trg_obra_cliente_auto: obra nova (ou alterada) sem cliente_id ganha o
--      cliente na hora. Uma falha nunca derruba a gravação da obra (fica sem cliente,
--      como antes, e com um aviso no log);
--   3. clientes_criar_das_obras(simular): as obras que já existem, uma de cada vez (a
--      trava de campos obrigatórios pode recusar uma, e as outras seguem), as da trilha
--      padrão primeiro, para o cadastro ter o nome da venda e não o da manutenção. Põe o
--      cliente também nas usinas dessas obras. Simula por padrão.

create or replace function public.nomes_tem_palavra_comum(a text, b text)
returns boolean
language sql
immutable
set search_path to 'public'
as $function$
  with pa as (
    select distinct w from unnest(string_to_array(regexp_replace(lower(translate(coalesce(a, ''),
      'áàâãäéèêëíìîïóòôõöúùûüçÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ', 'aaaaaeeeeiiiiooooouuuucaaaaaeeeeiiiiooooouuuuc')),
      '[^a-z0-9 ]', ' ', 'g'), ' ')) w
     where length(w) > 2 and w not in ('dos', 'das', 'ltda', 'epp', 'mei', 'eireli', 'sra', 'dra')),
  pb as (
    select distinct w from unnest(string_to_array(regexp_replace(lower(translate(coalesce(b, ''),
      'áàâãäéèêëíìîïóòôõöúùûüçÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ', 'aaaaaeeeeiiiiooooouuuucaaaaaeeeeiiiiooooouuuuc')),
      '[^a-z0-9 ]', ' ', 'g'), ' ')) w
     where length(w) > 2 and w not in ('dos', 'das', 'ltda', 'epp', 'mei', 'eireli', 'sra', 'dra'))
  select exists (select 1 from pa join pb using (w));
$function$;

create or replace function public.cliente_da_obra_achar(p_nome text, p_telefone text)
returns uuid
language sql
stable
security definer
set search_path to 'public'
as $function$
  select c.id from clientes c
   where public.fone_nucleo(p_telefone) is not null
     and public.fone_nucleo(c.telefone) = public.fone_nucleo(p_telefone)
     and public.nomes_tem_palavra_comum(c.nome, p_nome)
   order by c.criado_em
   limit 1;
$function$;

create or replace function public.obra_cliente_auto()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_cli uuid;
begin
  if new.cliente_id is not null or coalesce(btrim(new.cliente), '') = '' then return new; end if;
  begin
    v_cli := public.cliente_da_obra_achar(new.cliente, new.telefone);
    if v_cli is null then
      insert into clientes (nome, telefone, cidade, nascimento_dia, nascimento_mes, observacoes)
      values (btrim(new.cliente), nullif(btrim(new.telefone), ''), new.cidade, new.nascimento_dia, new.nascimento_mes,
              'Criado com a obra ' || coalesce(nullif(btrim(new.contrato::text), ''), 'sem contrato') || ' em '
              || to_char(now() at time zone 'America/Sao_Paulo', 'DD/MM/YYYY') || '.')
      returning id into v_cli;
    end if;
    new.cliente_id := v_cli;
  exception when others then
    raise warning 'obra_cliente_auto: cliente não criado para a obra % (%)',
      coalesce(nullif(btrim(new.contrato::text), ''), new.id::text), sqlerrm;
  end;
  return new;
end;
$function$;

create or replace trigger trg_obra_cliente_auto
before insert or update on public.obras
for each row
when (new.cliente_id is null)
execute function public.obra_cliente_auto();

create or replace function public.clientes_criar_das_obras(p_simular boolean default true)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  o record; v_cli uuid; v_novo boolean; v_nome text;
  itens jsonb := '[]'::jsonb; n_novos int := 0; n_juntados int := 0; n_recusadas int := 0; n_usinas int := 0;
begin
  begin
    for o in select ob.id, ob.contrato::text as contrato, ob.cliente, ob.telefone, ob.cidade,
                    ob.nascimento_dia, ob.nascimento_mes, coalesce(ob.trilha, 'padrao') as trilha
               from obras ob
              where ob.cliente_id is null and coalesce(btrim(ob.cliente), '') <> ''
              order by (coalesce(ob.trilha, 'padrao') <> 'padrao'), ob.criado_em loop
      begin
        v_cli := public.cliente_da_obra_achar(o.cliente, o.telefone);
        v_novo := v_cli is null;
        if v_novo then
          insert into clientes (nome, telefone, cidade, nascimento_dia, nascimento_mes, observacoes)
          values (btrim(o.cliente), nullif(btrim(o.telefone), ''), o.cidade, o.nascimento_dia, o.nascimento_mes,
                  'Criado a partir da obra ' || coalesce(nullif(btrim(o.contrato), ''), 'sem contrato') || ' em '
                  || to_char(now() at time zone 'America/Sao_Paulo', 'DD/MM/YYYY') || '.')
          returning id into v_cli;
        end if;
        update obras set cliente_id = v_cli where id = o.id;
        select c.nome into v_nome from clientes c where c.id = v_cli;
        if v_novo then n_novos := n_novos + 1; else n_juntados := n_juntados + 1; end if;
        itens := itens || jsonb_build_object('contrato', o.contrato, 'obra', o.cliente, 'trilha', o.trilha,
                   'cliente', case when v_novo then 'novo' else 'junto com: ' || v_nome end,
                   'sem_telefone', public.fone_nucleo(o.telefone) is null);
      exception when others then
        n_recusadas := n_recusadas + 1;
        itens := itens || jsonb_build_object('contrato', o.contrato, 'obra', o.cliente, 'trilha', o.trilha,
                   'nao_gravou', sqlerrm);
      end;
    end loop;

    update usinas u set cliente_id = ob.cliente_id
      from obra_usina ou join obras ob on ob.id = ou.obra_id
     where ou.usina_id = u.id and ou.saiu_em is null and u.cliente_id is null and ob.cliente_id is not null;
    get diagnostics n_usinas = row_count;

    if p_simular then raise exception using errcode = 'P0001', message = '__simulacao__'; end if;
  exception when sqlstate 'P0001' then
    if sqlerrm <> '__simulacao__' then raise; end if;
  end;
  return jsonb_build_object('simulado', p_simular, 'clientes_novos', n_novos,
                            'juntados_a_cliente_existente', n_juntados, 'nao_gravadas', n_recusadas,
                            'usinas', n_usinas, 'obras', itens);
end;
$function$;

revoke execute on function public.nomes_tem_palavra_comum(text, text) from public, anon, authenticated;
revoke execute on function public.cliente_da_obra_achar(text, text) from public, anon, authenticated;
revoke execute on function public.obra_cliente_auto() from public, anon, authenticated;
revoke execute on function public.clientes_criar_das_obras(boolean) from public, anon, authenticated;

-- Rodado em 02/12 à noite, depois da simulação (clientes_criar_das_obras(true): 38 novos,
-- 1 junto, 0 recusadas, 4 usinas) e de um ensaio do gatilho desfeito no fim (5 casos: o
-- mesmo telefone e nome junta; o mesmo telefone com outro nome cria; pessoa nova cria;
-- obra que já tem cliente fica como está; obra antiga ganha o cliente ao ser salva).
-- Resultado: 70 → 108 clientes, nenhuma obra nem usina sem cliente. A manutenção
-- "CONFIGURAÇÃO HUAWEI - Luciana" ficou no cadastro da Luciana Babetto (4973); a Fatima
-- Rino (3067), que usa o telefone da ELOANA (4147), ficou com cadastro próprio. Medido
-- antes e depois, sem mudança: 94 obras no pós-venda, 75 usinas lidas, 64 resumos de
-- novembro para 03/12, as mesmas saudações.
select public.clientes_criar_das_obras(false);
