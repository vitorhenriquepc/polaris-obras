-- 16/12: correção da isabela_t_planos (migração isabela_planos_banco, aplicada às 16h47 do mesmo dia).
-- Sem obra_id, a função quebrava: o objeto final citava v_o.cliente dentro de um "case when v_obra is null",
-- e o PL/pgSQL recusa campo de um record que nunca foi lido, mesmo no ramo que não roda ("record v_o is not
-- assigned yet"). A porta (isabela_ferramenta) pegava o erro e devolvia {erro}, então "quanto custa o Completo
-- para 20 placas?" não tinha resposta. Nada chamava a ferramenta ainda: a edge function não a declara.
--
-- Agora o bloco da obra é montado dentro do "if v_obra is not null", numa variável própria (v_obra_j), e a
-- obra que não existe é conferida com "not found". O resto não mudou.

create or replace function public.isabela_t_planos(a jsonb)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_obra uuid; v_o record; v_mod int; v_end int; v_adic_un numeric; v_cp record; v_contrato jsonb;
        v_completo jsonb; v_obra_j jsonb;
begin
  v_adic_un := coalesce((select nullif(valor, '')::numeric from config where chave = 'plano_endereco_adicional'), 0);
  begin
    v_obra := nullif(a->>'obra_id', '')::uuid;
  exception when others then
    return jsonb_build_object('erro', 'obra_id inválido: use o id que a busca devolveu');
  end;
  if v_obra is not null then
    select * into v_o from obras where id = v_obra;
    if not found then return jsonb_build_object('erro', 'obra não achada'); end if;
    v_mod := v_o.qtd_modulos;
    v_end := greatest(1, coalesce((select count(distinct coalesce(nullif(btrim(coalesce(u.endereco,'')),''), u.cidade))
                                     from obra_usina ou join usinas u on u.id = ou.usina_id
                                    where ou.obra_id = v_obra and u.ativa and ou.saiu_em is null), 1));
    select jsonb_build_object('plano', pc.plano_codigo, 'nome', split_part(coalesce(pl.nome, pc.plano_codigo), ' — ', 1),
             'status', pc.status, 'valor', pc.valor, 'forma', pc.forma, 'inicio', pc.inicio, 'fim', pc.fim,
             'cortesia', coalesce(pc.valor, 0) = 0, 'inclui_visita', coalesce(pl.inclui_visita, false))
      into v_contrato
      from plano_contratos pc left join planos pl on pl.codigo = pc.plano_codigo
     where pc.obra_id = v_obra and pc.status in ('ativo', 'aguardando_pagamento')
       and (pc.fim is null or pc.fim >= current_date)
     order by (pc.status = 'ativo') desc, pc.inicio desc nulls last limit 1;
    v_obra_j := jsonb_build_object('obra_id', v_obra, 'cliente', v_o.cliente, 'contrato', v_o.contrato,
                  'modulos', v_o.qtd_modulos, 'enderecos', v_end, 'plano_atual', v_contrato,
                  'frase_do_plano', public.plano_frase_obra(v_obra));
  end if;
  begin
    v_mod := coalesce(nullif(a->>'modulos', '')::int, v_mod);
    v_end := greatest(1, coalesce(nullif(a->>'enderecos', '')::int, v_end, 1));
  exception when others then
    return jsonb_build_object('erro', 'modulos e enderecos são números inteiros');
  end;
  if coalesce(v_mod, 0) > 0 then
    select pl.codigo, pl.nome, pl.preco_anual, pl.preco_mensal, pl.desconto_servicos into v_cp
      from planos pl
     where pl.ativo and pl.nivel = 3 and v_mod between coalesce(pl.mod_min, 0) and coalesce(pl.mod_max, 9999)
     order by pl.mod_min limit 1;
    v_completo := jsonb_build_object('modulos', v_mod, 'enderecos', v_end, 'plano', v_cp.codigo, 'faixa', v_cp.nome,
      'sob_consulta', v_cp.preco_anual is null,
      'preco_anual', case when v_cp.preco_anual is not null then v_cp.preco_anual + v_adic_un * (v_end - 1) end,
      'preco_mensal', case when v_end = 1 then v_cp.preco_mensal end,
      'adicional_enderecos_ano', v_adic_un * (v_end - 1),
      'desconto_servicos_pct', v_cp.desconto_servicos);
  end if;
  return jsonb_build_object(
    'tabela', (select jsonb_agg(jsonb_build_object('plano', p.codigo, 'nome', p.nome, 'modulos_de', p.mod_min, 'modulos_ate', p.mod_max,
                 'preco_anual', p.preco_anual, 'preco_mensal', p.preco_mensal, 'inclui_visita', p.inclui_visita,
                 'desconto_servicos_pct', p.desconto_servicos) order by p.nivel, p.mod_min nulls first)
                 from planos p where p.ativo),
    'endereco_adicional_ano', v_adic_un,
    'obra', v_obra_j,
    'completo_para', v_completo,
    'como_ler', 'Só o Completo tem a visita técnica anual (com a limpeza e o laudo com fotos). O preço do Completo é o da faixa de módulos; com mais de um endereço, soma o adicional por endereço além do primeiro (a visita é em cada um) e o mensal não vale. Acima de 125 módulos é sob consulta: não diga preço. O Essencial e o Ativo acompanham a geração e avisam se a usina parar, sem visita. frase_do_plano é o texto que a régua mandava ao cliente na revisão de 6 meses, com o plano de agora e o Completo para o porte dele.');
end $function$;
