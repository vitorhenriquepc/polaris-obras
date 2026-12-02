-- 02/12: o resumo do mês não escreve "0 kWh" para usina sem o número do mês.
--
-- O resumo de outubro do Júnior (contato 777) dizia "0 kWh · R$ 0" nas duas usinas da
-- fazenda: são SolarEdge sem API, e ninguém tinha lançado o número do app
-- (usina_geracao_manual). A função usava coalesce(g.kwh, 0) e seguia. O 777 ficou
-- aguardando e venceu em 15/11 sem sair. Em 02/12 as duas continuavam sem outubro e
-- sem novembro, e o resumo de novembro entraria na régua em 03/12 com o mesmo zero.
--
-- Zero ali não é medição: é "não medi" (armadilha 5) ou o número que ninguém lançou
-- (armadilha 16). Regra 3.1: número que não está no banco não vai para o cliente.
-- Agora, se alguma usina do cliente está sem geração no mês (sem linha em
-- usina_geracao, ou com zero), a função devolve ok = false, o erro em português e a
-- lista `falta_geracao`. O resumo_mensal_enfileirar já pula quem volta com ok = false;
-- o resumo-mensal (v2) passa a contar à equipe quem ficou de fora e o que falta.
-- A rodada roda todo dia útil às 9h a partir do dia 2: quando o número entrar, o
-- resumo entra na régua na rodada seguinte.
--
-- Conferido antes de gravar (novembro): Gilberto e academia têm as usinas todas com
-- número e continuam iguais (o md5 do texto é o mesmo de antes); só o Júnior muda.
-- A primeira versão usava o alias `x`, que a função já tem como variável: a chamada
-- do Júnior deu "column reference x is ambiguous" (armadilha 30, plpgsql compila no
-- primeiro uso). Corrigido em seguida; este arquivo já traz a versão certa.

do $do$
declare
  v_def text := pg_get_functiondef('public.resumo_mensal_obra'::regproc);
  v_decl_velho text := E'  v_eco_soma numeric;\n';
  v_decl_novo  text := E'  v_eco_soma numeric;\n  v_faltam jsonb;\n';
  v_velho text := E'  left join usina_geracao ga on ga.usina_id = u.id and ga.referencia = v_ant;\n  if coalesce(v_kwh, 0) = 0 then';
  v_novo  text := E'  left join usina_geracao ga on ga.usina_id = u.id and ga.referencia = v_ant;\n'
    || E'  -- usina sem o número do mês não vira "0 kWh" (02/12): zero aqui é "não medi"\n'
    || E'  -- (armadilha 5) ou o número do app que ninguém lançou (armadilha 16)\n'
    || E'  select jsonb_agg(u.apelido order by u.apelido) into v_faltam\n'
    || E'  from public._rm_usinas(p_obra, v_fim) u\n'
    || E'  left join usina_geracao g on g.usina_id = u.id and g.referencia = v_mes\n'
    || E'  where coalesce(g.kwh, 0) = 0;\n'
    || E'  if v_faltam is not null then\n'
    || E'    return jsonb_build_object(''ok'', false, ''falta_geracao'', v_faltam,\n'
    || E'      ''erro'', ''Falta a geração de '' || v_nome_mes || '' de: ''\n'
    || E'        || (select string_agg(f.nome, '', '') from jsonb_array_elements_text(v_faltam) as f(nome))\n'
    || E'        || ''. Lance o número (do app do fabricante, se a usina não tem API) e o resumo entra na régua na rodada seguinte.'');\n'
    || E'  end if;\n'
    || E'  if coalesce(v_kwh, 0) = 0 then';
begin
  if (length(v_def) - length(replace(v_def, v_decl_velho, ''))) / length(v_decl_velho) <> 1 then
    raise exception 'resumo_mensal_obra: a declaração não está como esperado';
  end if;
  if (length(v_def) - length(replace(v_def, v_velho, ''))) / length(v_velho) <> 1 then
    raise exception 'resumo_mensal_obra: o trecho da geração não está como esperado';
  end if;
  execute replace(replace(v_def, v_decl_velho, v_decl_novo), v_velho, v_novo);
end $do$;

-- O resumo_mensal_enfileirar passa a devolver, no item pulado, o cliente e a lista
-- falta_geracao, para o resumo-mensal (v2) avisar a pós-venda até o dia 10.
do $do$
declare
  v_def text := pg_get_functiondef('public.resumo_mensal_enfileirar'::regproc);
  v_velho text := E'      itens := itens || jsonb_build_object(''obra_id'', v_o, ''pulado'', r->>''erro'');';
  v_novo  text := E'      itens := itens || jsonb_build_object(''obra_id'', v_o, ''pulado'', r->>''erro'', ''falta_geracao'', r->''falta_geracao'',\n'
               || E'                                           ''cliente'', (select ob.cliente from obras ob where ob.id = v_o));';
begin
  if (length(v_def) - length(replace(v_def, v_velho, ''))) / length(v_velho) <> 1 then
    raise exception 'resumo_mensal_enfileirar: o trecho do pulado não está como esperado';
  end if;
  execute replace(v_def, v_velho, v_novo);
end $do$;
