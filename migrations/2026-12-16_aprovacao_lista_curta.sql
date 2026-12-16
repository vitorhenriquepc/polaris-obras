-- A lista de aprovação no grupo do pós-venda, mais curta (16/12)
--
-- Pedido do Vitor (16/12): "otimizar ao máximo as mensagens que a gente fica mandando no grupo, para
-- não ficar um grupo cheio de mensagens sem entender nada". A primeira lista do dia
-- (aprovacao_grupo_montar) abria com 8 linhas de instrução (ok, não, texto:, ok todos, ok 1 3 5,
-- lista, quem aprova, o teto da régua) antes dos nomes: 725 letras na de 15/12 para 4 mensagens. E
-- cada mensagem logo abaixo já termina com "Responda aqui: ok manda · não não manda · texto: e o
-- texto novo". Agora a primeira lista do dia é: o título com quando sai, os nomes e uma linha de
-- instrução no fim. As outras listas do dia (as "Mais N para aprovar") não mudam, menos o título da
-- lista pedida ("N para aprovar", no lugar de "N mensagens esperando aprovação").
--
-- Aplica sobre a versão no ar (09/12) trocando o trecho do cabeçalho, entre duas âncoras exatas; se
-- uma delas não estiver lá, para sem mudar nada.

do $mig$
declare
  d text := pg_get_functiondef('public.aprovacao_grupo_montar(text, bigint[])'::regprocedure);
  ini text := '  if p_modo = ''novas'' and not v_primeira then';
  fim text := '  v_cab := v_cab || E''\n\n'' || array_to_string(v_linhas, E''\n'');';
  novo text := $novo$  if p_modo = 'novas' and not v_primeira then
    v_cab := '📝 *Mais ' || v_total || ' para aprovar*';
  else
    v_cab := '📝 *' || v_total || ' para aprovar*';
  end if;
  -- 16/12: a primeira lista do dia leva os nomes primeiro e a instrução numa linha só, no fim (eram 8
  -- linhas de instrução antes dos nomes); as outras listas do dia continuam como eram
  if v_primeira then
    v_cab := v_cab || ' (saem na régua das 17h, até ' || v_pordia || ' por dia'
      || case when v_resumo then '; o resumo do mês sai às 9h' else '' end || ')'
      || E'\n\n' || array_to_string(v_linhas, E'\n')
      || E'\n\n' || 'Cada uma vem logo abaixo, com o texto que o cliente vai ler. Responda em cima dela: *ok* manda, '
      || '*não* não manda, *texto:* e o texto novo. Todas de uma vez: *ok todos*; algumas: *ok 1 3* ou *ok 1 a 10*; '
      || '*lista* manda de novo. Quem aprova: ' || public.aprovacao_grupo_quem() || '.';
  else
    v_cab := v_cab || E'\n\n';
    if v_ja = 0 then
      v_cab := v_cab || case when v_total = 1 then 'Mando logo abaixo.' else 'Mando cada uma logo abaixo.' end
        || ' Responda em cima com *ok*, *não* ou *texto:*; *ok todos* aprova todas as que já vieram para cá.';
    elsif v_ja = v_total then
      v_cab := v_cab || 'Acabaram de vir, logo acima (↑). Responda em cima com *ok*, *não* ou *texto:*; '
        || '*ok todos* aprova todas as que já vieram para cá.';
    else
      v_cab := v_cab || 'Mando de novo logo abaixo as que não vieram agora há pouco (as com ↑ estão logo acima). '
        || 'Responda em cima com *ok*, *não* ou *texto:*; *ok todos* aprova todas as que já vieram para cá.';
    end if;
    v_cab := v_cab || E'\n\n' || array_to_string(v_linhas, E'\n');
  end if;$novo$;
  a int;
  b int;
begin
  a := position(ini in d);
  b := position(fim in d);
  if a = 0 or b = 0 or b < a then
    raise exception 'aprovacao_grupo_montar: as âncoras do cabeçalho não estão na versão no ar; nada foi mudado';
  end if;
  if position(ini in substr(d, a + 1)) > 0 or position(fim in substr(d, b + 1)) > 0 then
    raise exception 'aprovacao_grupo_montar: uma âncora aparece mais de uma vez; nada foi mudado';
  end if;
  d := substr(d, 1, a - 1) || novo || substr(d, b + length(fim));
  execute d;
end
$mig$;
