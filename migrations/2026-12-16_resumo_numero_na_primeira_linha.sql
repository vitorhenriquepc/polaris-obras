-- 16/12: o resumo do mês com o número na primeira linha (item da proposta das mensagens curtas, aprovada
-- pelo Vitor em 15/12: "pode fazer todas as recomendações"; https://claude.ai/artifact/Q26oE7UM8HuF6iUgd6hRjC).
--
-- A primeira linha é o que aparece na lista de conversas e na notificação. Era:
--   ☀️ *Resumo de novembro — sua usina*
--
--   Olá, Maria! Aqui vai o resumo do mês:
--
--   ⚡ *Geração:* 605 kWh (+4% em relação a outubro)
--   💰 *Economia estimada:* *R$ 484*
-- Agora:
--   ☀️ *Maria, em novembro sua usina gerou 605 kWh: R$ 484 de economia*
--   ⚡ 4% a mais que em outubro.
-- O resto do resumo não muda. Os números são os mesmos de antes, do mesmo cálculo (com várias usinas, a
-- economia é a soma das linhas, como no "Total"; com número do app, "≈"). Sem a comparação com o mês
-- anterior (um dos meses incompleto), sai só a primeira linha. Empresa sem "chamar de" lê "Em novembro sua
-- usina gerou...". Igual ao mês anterior (menos de 0,5% de diferença): "Praticamente o mesmo que em outubro."
--
-- Simulado antes de gravar numa cópia temporária da função, nos 72 clientes que receberam o resumo de
-- novembro: nos 71 que têm resumo, tudo depois da abertura saiu igual, byte a byte, e o resto do json
-- também (o outro está sem o número de uma usina, nos dois). Os 40 que tinham a comparação continuam com
-- ela. A primeira linha tem de 64 a 84 caracteres, a máscara de senha não muda nada, e os 71 textos somam
-- 42.671 caracteres, contra 46.952. Outubro, nos mesmos clientes: 57 de 57 iguais depois da abertura.
-- O próximo resumo (dezembro) entra em 04/01 e sai em 05/01.

do $do$
declare v_def text; v_novo text; v_ancora text; v_n int;
begin
  select pg_get_functiondef('public.resumo_mensal_obra(uuid,date)'::regprocedure) into v_def;
  -- o fim da abertura de antes: a linha da economia. A abertura inteira é refeita logo depois dela.
  v_ancora := $x$else 'R$ ' || public._rm_num(v_kwh * v_tar, 0) end || '*' || E'\n';$x$;
  v_n := (length(v_def) - length(replace(v_def, v_ancora, ''))) / length(v_ancora);
  if v_n <> 1 then
    raise exception 'resumo_mensal_obra: o fim da abertura aparece % vez(es), esperava 1.', v_n;
  end if;
  v_novo := replace(v_def, v_ancora, v_ancora || $x$

  -- 16/12 (a proposta das mensagens curtas, aprovada em 15/12): a primeira linha traz o número do mês,
  -- que é o que aparece na lista de conversas e na notificação. A abertura de cima (o título "Resumo de
  -- novembro", o "Olá" e a geração e a economia em duas linhas) é trocada por esta; os números são os mesmos.
  t := '☀️ *' || coalesce(v_primeiro || ', em ', 'Em ') || v_nome_mes || ' '
       || case when v_n > 1 then 'suas ' || v_n || ' usinas geraram ' else 'sua usina gerou ' end
       || case when v_manual then '≈ ' || public._rm_num(round(v_kwh, -2), 0) else public._rm_num(v_kwh, 0) end
       || ' kWh: '
       || case when v_n > 1 then case when v_manual then '≈ R$ ' else 'R$ ' end || public._rm_num(v_eco_soma, 0)
               when v_manual then '≈ R$ ' || public._rm_num(round(v_kwh * v_tar, -1), 0)
               else 'R$ ' || public._rm_num(v_kwh * v_tar, 0) end
       || ' de economia*' || E'\n'
    || case when v_ant_cheio and coalesce(v_kwh_ant, 0) > 0 then
         '⚡ ' || case when round((v_kwh / v_kwh_ant - 1) * 100) = 0 then 'Praticamente o mesmo que em ' || v_nome_ant || '.'
                       else public._rm_num(abs(round((v_kwh / v_kwh_ant - 1) * 100)), 0) || '% '
                            || case when v_kwh > v_kwh_ant then 'a mais' else 'a menos' end
                            || ' que em ' || v_nome_ant || '.' end || E'\n'
       else '' end;$x$);
  execute v_novo;
end $do$;
