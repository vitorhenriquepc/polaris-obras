-- 2026-12-06 — O lote de resumos de 07/12 passa pela regra da aprovação automática
--
-- Por quê: Vitor, 06/12 ("pode aplicar essa regra"). Os 64 resumos de novembro foram aprovados
-- por ele em 04/12, das 9h07 às 9h09, sem a tela mostrar se a geração estava boa. Pela regra
-- (2026-12-06_resumo_aprovacao_automatica.sql), três deles vão para a equipe decidir:
--   * IGREJA BATISTA (4810) — gerou 41% do esperado (todo dia 44 a 46% das vizinhas por kWp
--     desde 12/11: parece que só parte do sistema está no monitoramento);
--   * JACIR ZATT (4143)    — 18 dias sem dado (13/11 a 30/11); o texto já explica;
--   * TAYS (açougue)       — 136% do esperado: a potência cadastrada (20 kWp, a do SolarView,
--     decisão de 28/09) parece menor que a real (29,25 kWp); os números do texto estão certos.
-- "Primeiro resumo" não conta aqui: a aprovação do Vitor já foi a de uma pessoa.
--
-- O que faz: os três voltam para "aguardando", com o motivo na frase que a aba Hoje mostra e
-- quem tinha aprovado, e a avaliação fica em resumo_avaliacao (nada se apaga, regra 3.6).
-- Aprovando antes das 9h de 07/12, saem na leva; depois, às 9h do próximo dia útil (08/12 é
-- feriado em Araçatuba: 09/12). Os outros 61 seguem aprovados e não mudam.

do $x$
declare
  s jsonb; s0 jsonb; c record; a jsonb; v_mot jsonb; v_quem text;
begin
  select coalesce(jsonb_object_agg(usina_id::text, desempenho), '{}'::jsonb) into s from public.usinas_saude_calc('2026-11-30');
  select coalesce(jsonb_object_agg(usina_id::text, desempenho), '{}'::jsonb) into s0 from public.usinas_saude_calc('2026-10-31');
  for c in
    select rc.* from regua_contatos rc
     where rc.modelo = 'resumo_mensal' and rc.status = 'pendente' and rc.status_aprovacao = 'aprovada'
       and rc.data_programada = '2026-12-07'
  loop
    a := public.resumo_mensal_regra(c.obra_id, '2026-11-01', public.resumo_mensal_obra(c.obra_id, '2026-11-01'), s, s0, c.id);
    select coalesce(jsonb_agg(m), '[]'::jsonb) into v_mot
      from jsonb_array_elements_text(a->'motivos') m where m <> 'primeiro resumo deste cliente';
    if a->>'decisao' = 'automatico' or jsonb_array_length(v_mot) = 0 then
      continue;
    end if;
    select coalesce((select e.nome from equipe e where lower(e.email) = lower(c.aprovada_por) limit 1), c.aprovada_por) into v_quem;
    update regua_contatos
       set status_aprovacao = 'aguardando', aprovada_em = null, aprovada_por = null,
           bloqueio_motivo = public.resumo_mensal_motivo('2026-11-01', c.data_programada, jsonb_set(a, '{motivos}', v_mot), false)
                             || ' · devolvido pela regra em 06/12 (estava aprovado por ' || v_quem || ' em '
                             || to_char(c.aprovada_em at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI') || ')'
     where id = c.id;
    insert into resumo_avaliacao (contato_id, obra_id, mes, momento, decisao, motivos, atencao, desempenho,
                                  dias_sem_dado, primeiro, manual, visita, usinas, aplicada, efeito)
    values (c.id, c.obra_id, '2026-11-01', 'fila', 'equipe',
            array(select jsonb_array_elements_text(v_mot)), coalesce((a->>'atencao')::boolean, false),
            (a->>'desempenho')::int, (a->>'dias_sem_dado')::int, (a->>'primeiro')::boolean, (a->>'manual')::boolean,
            a->'visita', a->'usinas', true,
            'devolvido à equipe em 06/12; estava aprovado por ' || v_quem || ' em '
            || to_char(c.aprovada_em at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI'));
  end loop;
end $x$;

-- Os dois que já esperavam a equipe (Júnior, número do app; THALES, primeiro resumo) ganham o
-- motivo da regra na frase da aba Hoje. Nada mais muda neles.
do $x$
declare
  s jsonb; s0 jsonb; c record; a jsonb;
begin
  select coalesce(jsonb_object_agg(usina_id::text, desempenho), '{}'::jsonb) into s from public.usinas_saude_calc('2026-11-30');
  select coalesce(jsonb_object_agg(usina_id::text, desempenho), '{}'::jsonb) into s0 from public.usinas_saude_calc('2026-10-31');
  for c in select rc.* from regua_contatos rc
            where rc.modelo = 'resumo_mensal' and rc.data_programada = '2026-12-07'
              and rc.status = 'pendente' and rc.status_aprovacao = 'aguardando'
              and not exists (select 1 from resumo_avaliacao ra where ra.contato_id = rc.id) loop
    a := public.resumo_mensal_regra(c.obra_id, '2026-11-01', public.resumo_mensal_obra(c.obra_id, '2026-11-01'), s, s0, c.id);
    if a->>'decisao' <> 'equipe' then continue; end if;
    update regua_contatos set bloqueio_motivo = public.resumo_mensal_motivo('2026-11-01', c.data_programada, a, false) where id = c.id;
    insert into resumo_avaliacao (contato_id, obra_id, mes, momento, decisao, motivos, atencao, desempenho,
                                  dias_sem_dado, primeiro, manual, visita, usinas, aplicada, efeito)
    values (c.id, c.obra_id, '2026-11-01', 'fila', 'equipe', array(select jsonb_array_elements_text(a->'motivos')),
            coalesce((a->>'atencao')::boolean, false), (a->>'desempenho')::int, (a->>'dias_sem_dado')::int,
            (a->>'primeiro')::boolean, (a->>'manual')::boolean, a->'visita', a->'usinas', false,
            'já esperava a equipe; o motivo da regra foi para a aba Hoje (06/12)');
  end loop;
end $x$;
