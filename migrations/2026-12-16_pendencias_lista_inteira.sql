-- A lista das 8h com todos os clientes (16/12)
--
-- Pedido do Vitor (16/12): "quando tem vários clientes e a gente clica ali em mais, não consigo ver
-- todos os clientes". Eram dois cortes, um em cima do outro:
--   * o aviso das 8h (alerta-pendencias) parava cada seção em 5 a 8 nomes e escrevia "...e mais N";
--   * e a pendencias_posvenda() já devolvia só 10 promotores sem Google, 10 clientes sem pesquisa,
--     10 brindes, 10 usinas instáveis, 20 instalações sem o Wi-Fi conferido e 30 usinas. O `limit`
--     vinha antes da ordem (a ordem só vale no json_agg de fora, armadilha 63), então os 10 eram
--     quaisquer. Em 16/12 o aviso dizia "10 promotores sem avaliação no Google" com 22 na conta
--     (google_pendente) e "10 clientes sem pesquisa respondida" com 13 (sem_nps).
-- Aqui saem os `limit`: a lista vem inteira, para o aviso das 8h, a aba Hoje (posvenda_hoje) e a
-- Isabela (isabela_t_pendencias). São listas de dezenas, não de milhares.
--
-- E o "⚡ clientes sem geração registrada" só conta obra da trilha padrão com monitoramento. Em 16/12
-- a lista eram o eletroposto do Bassetto (4674) e a preventiva do Bruno (3655): nenhum dos dois tem
-- usina para medir, e os dois apareciam no aviso todo dia, de 31 a 60 dias depois da ativação, com
-- "a devolutiva da conta não pode ser enviada sem isso". A obra com obras.sem_monitoramento (a 4975)
-- também não tem o que medir.
--
-- Aplica sobre a versão no ar (a de 15/12, parte 8 do Wi-Fi) trocando trechos exatos; se um trecho não
-- estiver lá, para sem mudar nada.

do $mig$
declare
  d text := pg_get_functiondef('public.pendencias_posvenda()'::regprocedure);
  trocas text[][] := array[
    -- usinas: a ordem fica, o corte sai
    array[E'      order by avisado_ha desc nulls last, dias desc nulls last\n      limit 30) t),',
          E'      order by avisado_ha desc nulls last, dias desc nulls last\n      ) t),'],
    -- geração faltando: só obra que tem usina para medir
    array[E'        and (current_date - public.obra_ativa_em(o.id)) between 31 and 60\n',
          E'        and (current_date - public.obra_ativa_em(o.id)) between 31 and 60\n'
          || E'        -- 16/12: eletroposto, manutenção e obra sem monitoramento não têm usina para medir\n'
          || E'        and coalesce(o.trilha, ''padrao'') = ''padrao'' and o.sem_monitoramento is null\n'],
    -- as listas inteiras
    array[E'      limit 10) t),\n\n    ''brindes_pendentes''', E'      ) t),\n\n    ''brindes_pendentes'''],
    array[E'      limit 10) t),\n\n    ''google_pendente''',   E'      ) t),\n\n    ''google_pendente'''],
    array[E'      limit 10) t),\n\n    ''indicacoes_pendentes''', E'      ) t),\n\n    ''indicacoes_pendentes'''],
    array[E'      limit 10) t),\n\n    -- Wi-Fi a conferir', E'      ) t),\n\n    -- Wi-Fi a conferir'],
    array[E'      limit 20) t)\n  );', E'      ) t)\n  );']
  ];
  i int;
begin
  for i in 1 .. array_length(trocas, 1) loop
    if position(trocas[i][1] in d) = 0 then
      raise exception 'pendencias_posvenda: o trecho % não está na versão no ar; nada foi mudado', i;
    end if;
    if position(trocas[i][1] in substr(d, position(trocas[i][1] in d) + 1)) > 0 then
      raise exception 'pendencias_posvenda: o trecho % aparece mais de uma vez; nada foi mudado', i;
    end if;
    d := replace(d, trocas[i][1], trocas[i][2]);
  end loop;
  -- desempate pelo nome nas três listas ordenadas por dias: sem o corte, a ordem dos empates mudava
  if (length(d) - length(replace(d, 'json_agg(t order by t.dias desc)', ''))) / length('json_agg(t order by t.dias desc)') <> 3 then
    raise exception 'pendencias_posvenda: esperava 3 listas ordenadas por dias; nada foi mudado';
  end if;
  d := replace(d, 'json_agg(t order by t.dias desc)', 'json_agg(t order by t.dias desc, t.cliente)');
  execute d;
end
$mig$;
