-- 16/12: os pedidos da conta de 30 e 150 dias e a revisão de 6 meses, curtos e com o pedido na primeira
-- linha (item 3 da proposta das mensagens curtas, aprovada pelo Vitor em 15/12: "pode fazer todas as
-- recomendações"; https://claude.ai/artifact/Q26oE7UM8HuF6iUgd6hRjC).
--
-- Os números da proposta (mensagens de 15/10 a 13/12):
--   - mandaram a foto da conta em até 3 dias: 10 de 17 no pedido de 75 dias (288 caracteres, o pedido na
--     1ª linha), 7 de 21 no de 150 (328, o pedido no 2º parágrafo) e 6 de 20 no de 30 (584, com 4 tópicos);
--   - escreveram no grupo em 24 h depois da revisão de 6 meses (989 caracteres): 8 de 28.
--
-- Simulado antes de gravar nas mensagens que esperam na fila (nenhuma tem texto_custom, então todas saem
-- com o texto novo):
--   d30_conta1       18 mensagens, de 582–587 caracteres para 255–281;
--   d150_conta3      56 mensagens, de 325–332 para 191–198;
--   d180_manutencao  62 mensagens, de 985–994 para 303–310.
-- Nenhuma ficou com {chave} sem trocar, todas têm a assinatura, e a máscara de senha não muda nenhuma.
--
-- A revisão de 6 meses: a proposta pedia "Responda *1* para agendar ou *2* para receber os valores". Não
-- foi assim por dois motivos, conferidos no banco:
--   - msg_trivial('1') e msg_trivial('2') são true: a escada da Isabela trata o número sozinho como
--     cortesia, e ninguém seria avisado da resposta;
--   - nos 10 dias depois da pesquisa de satisfação, o nps-resposta lê um número sozinho como nota.
-- Com palavras, msg_trivial('AGENDAR') e msg_trivial('VALOR') são false: a resposta vira espera da escada
-- (o vendedor com 1 hora útil, o grupo do pós-venda com 2), e a IA da triagem lê a pergunta na cópia da
-- régua que volta do grupo (ela vê os primeiros 300 caracteres de cada mensagem, e o pedido termina antes).
-- O preço saiu da mensagem, como na proposta: vai a quem responder VALOR. {plano_frase} continua no
-- regua_texto, sem uso na régua.
-- {revisao_pedido} é a última linha: quem tem plano com visita (o Completo) lê que a revisão já está
-- incluída; o resto, AGENDAR ou VALOR. Em 16/12 nenhuma das 62 da fila tinha plano com visita.

update public.regua_modelos set texto =
  '📄 *{nome}, manda uma foto da sua primeira conta de luz depois da instalação?*' || E'\n'
  || 'Conferimos, sem custo, se a {concessionaria} lançou certo os créditos da usina e comparamos a geração com o projeto. Se houver erro, a gente resolve com ela.' || E'\n'
  || '*Equipe Polaris Energia Solar* ☀️'
where codigo = 'd30_conta1';

update public.regua_modelos set texto =
  '📄 *{nome}, manda uma foto da conta de luz deste mês?*' || E'\n'
  || 'Com ela montamos o comparativo dos seus 5 meses de economia e vemos se a usina está gerando o que deveria.' || E'\n'
  || '*Equipe Polaris Energia Solar* ☀️'
where codigo = 'd150_conta3';

update public.regua_modelos set texto =
  '🔧 *{nome}, seu sistema fez 6 meses: é hora da primeira revisão.*' || E'\n'
  || 'Conferimos placas, conexões e estrutura, e você recebe um laudo com fotos, que é o que o fabricante pede se um dia precisar da garantia.' || E'\n'
  || '{revisao_pedido}' || E'\n'
  || '*Equipe Polaris Energia Solar* ☀️'
where codigo = 'd180_manutencao';

CREATE OR REPLACE FUNCTION public.regua_texto(p_obra uuid, p_modelo text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_o record; v_m record; v_t text; v_g record;
  v_c record; v_cp record; v_achou boolean; v_end int; v_adic numeric; v_anual numeric; v_frase text;
begin
  select * into v_o from obras where id = p_obra;
  select * into v_m from regua_modelos where codigo = p_modelo;
  if v_o is null or v_m is null then return null; end if;

  v_t := replace(v_m.texto, '{nome}', public.nome_tratamento(v_o.cliente, v_o.categoria));
  v_t := replace(v_t, '{link_relatorio}',
      'https://obras.polarisenergiasolar.com/relatorio.html?id=' || coalesce(v_o.slug,''));
  v_t := replace(v_t, '{concessionaria}',
      coalesce(nullif(trim(v_o.concessionaria),''), 'concessionária de energia'));

  if v_t like '%{kwh}%' or v_t like '%{economia}%' or v_t like '%{arvores}%' or v_t like '%{desempenho}%' then
    select * into v_g from public.obra_geracao_total(p_obra);
    v_t := replace(v_t, '{kwh}',
             coalesce(replace(to_char(v_g.kwh,'FM999G999G999'), ',', '.'), '—'));
    v_t := replace(v_t, '{economia}',
             coalesce(replace(to_char(v_g.economia,'FM999G999G999'), ',', '.'), '—'));
    v_t := replace(v_t, '{desempenho}', coalesce(v_g.desempenho::text,'—'));
    v_t := replace(v_t, '{arvores}', coalesce(round(coalesce(v_g.kwh,0) * 0.0385 / 22)::text,'—'));
  end if;

  -- {plano_frase}: o plano que o cliente tem hoje e o Completo para o porte dele,
  -- tudo do banco (d180, 15/10). Nunca afirma preço que a tabela não tem.
  if v_t like '%{plano_frase}%' then
    select pc.plano_codigo, pc.fim, coalesce(pc.valor, 0) as valor,
           split_part(coalesce(pl.nome, pc.plano_codigo), ' — ', 1) as nome,
           coalesce(pl.inclui_visita, false) as visita
      into v_c
      from plano_contratos pc left join planos pl on pl.codigo = pc.plano_codigo
     where pc.obra_id = p_obra and pc.status = 'ativo' and (pc.fim is null or pc.fim >= current_date)
     order by pc.inicio desc nulls last limit 1;

    if v_c.plano_codigo is not null and v_c.visita then
      v_frase := 'Seu *plano ' || v_c.nome || '* já inclui essa visita — é só me dizer o melhor dia que a gente agenda.';
    else
      v_frase := case when v_c.plano_codigo is null then ''
                      else 'Hoje você já tem o *plano ' || v_c.nome || '*'
                           || case when v_c.valor = 0 and v_c.fim is not null
                                   then ' de cortesia até *' || to_char(v_c.fim, 'DD/MM/YYYY') || '*' else '' end
                           || ': a gente acompanha a geração e avisa se a usina parar. ' end
                 || 'A revisão presencial faz parte do *plano Completo*';

      select pl.preco_anual, pl.preco_mensal, pl.desconto_servicos into v_cp
        from planos pl
       where pl.ativo and pl.nivel = 3
         and coalesce(v_o.qtd_modulos, 0) between coalesce(pl.mod_min, 0) and coalesce(pl.mod_max, 9999)
       order by pl.mod_min limit 1;
      v_achou := found;
      v_end := greatest(1, coalesce((select count(distinct coalesce(nullif(btrim(coalesce(u.endereco,'')),''), u.cidade))
                                       from obra_usina ou join usinas u on u.id = ou.usina_id
                                      where ou.obra_id = p_obra and u.ativa and ou.saiu_em is null), 1));
      v_adic := coalesce((select valor::numeric from config where chave = 'plano_endereco_adicional'), 0) * (v_end - 1);

      if coalesce(v_o.qtd_modulos, 0) = 0 or not v_achou then
        v_frase := v_frase || ', com a visita técnica anual, a limpeza e o laudo — te mando o valor para o seu sistema.';
      elsif v_cp.preco_anual is null then
        v_frase := v_frase || ': para o seu sistema, com *' || v_o.qtd_modulos || ' módulos*, o valor é sob consulta, '
                   || 'e ele inclui a visita técnica anual, com a limpeza e o laudo.';
      else
        v_anual := v_cp.preco_anual + v_adic;
        v_frase := v_frase || ': para o seu sistema, com *' || v_o.qtd_modulos || ' módulos*, ele sai por *R$ '
                   || public._rm_num(v_anual, case when v_anual = round(v_anual) then 0 else 2 end) || '/ano*'
                   || case when v_end = 1 and v_cp.preco_mensal is not null
                           then ' (ou R$ ' || public._rm_num(v_cp.preco_mensal, 2) || '/mês)'
                           when v_end > 1 then ' (já com ' || (v_end - 1) || ' endereço' || case when v_end > 2 then 's' else '' end
                                               || ' além do primeiro — a visita é em cada um)'
                           else '' end
                   || ' e inclui a visita técnica anual, com a limpeza e o laudo'
                   || case when coalesce(v_cp.desconto_servicos, 0) > 0
                           then ', e *' || public._rm_num(v_cp.desconto_servicos, 0) || '% de desconto* em outros serviços'
                           else '' end || '.';
      end if;
    end if;
    v_t := replace(v_t, '{plano_frase}', v_frase);
  end if;

  -- {revisao_pedido} (16/12): a última linha da revisão de 6 meses. Quem tem plano com visita (o Completo)
  -- lê que a revisão já está incluída; o resto responde AGENDAR ou VALOR. Palavra, e não número: o número
  -- sozinho é cortesia para a escada (msg_trivial) e nota para a pesquisa de satisfação.
  if v_t like '%{revisao_pedido}%' then
    select split_part(coalesce(pl.nome, pc.plano_codigo), ' — ', 1) as nome,
           coalesce(pl.inclui_visita, false) as visita
      into v_c
      from plano_contratos pc left join planos pl on pl.codigo = pc.plano_codigo
     where pc.obra_id = p_obra and pc.status = 'ativo' and (pc.fim is null or pc.fim >= current_date)
     order by pc.inicio desc nulls last limit 1;
    v_t := replace(v_t, '{revisao_pedido}',
             case when coalesce(v_c.visita, false)
                  then 'Seu *plano ' || v_c.nome || '* já inclui essa revisão: responda *AGENDAR* e marcamos a visita.'
                  else 'Responda *AGENDAR* para marcar a visita ou *VALOR* para saber o preço.' end);
  end if;

  return v_t;
end; $function$;
