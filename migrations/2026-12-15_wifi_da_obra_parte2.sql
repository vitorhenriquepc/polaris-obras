-- 2026-12-15_wifi_da_obra_parte2.sql
--
-- A rede Wi-Fi do local (continuação de 2026-12-15_wifi_da_obra.sql):
--   1. a página do instalador recebe a rede e o que ele já respondeu (get_obra_instalador);
--   2. a lista das 8h e a aba Hoje ganham "wifi": instalação nos próximos 3 dias
--      (wifi_aviso_dias_antes) com a rede não conferida, para a pós-venda ligar. Não vai lembrete
--      automático ao cliente (proposta de 15/12: para não encher o grupo);
--   3. a conferência das 7h30 passa a cobrar o acesso sem login da função nova da página do
--      instalador (instalador_wifi), como cobra as outras quatro páginas (armadilha 26).
-- As duas trocas de função grande (pendencias_posvenda e conferir_saude_base) são por replace
-- na definição que está no banco, para não reescrever o resto; o bloco falha se o trecho mudou.

create or replace function public.get_obra_instalador(p_slug text, p_token text)
 returns json
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_obra record; v_result json;
begin
  select * into v_obra from obras where slug = p_slug and instalador_token = p_token and cancelada_em is null;
  if not found then return null; end if;
  select json_build_object(
    'obra', json_build_object(
      'id', v_obra.id, 'cliente', v_obra.cliente, 'contrato', v_obra.contrato,
      'potencia_kwp', v_obra.potencia_kwp, 'etapa_numero', v_obra.etapa_numero,
      'trilha', v_obra.trilha, 'tipo_manutencao', v_obra.tipo_manutencao,
      'data_instalacao', v_obra.data_instalacao, 'tem_grupo', v_obra.whatsapp_grupo_id is not null,
      'aceite_em', v_obra.aceite_em, 'aceite_nome', v_obra.aceite_nome,
      'optin_em', v_obra.optin_em,
      'relatorio_enviado_em', v_obra.relatorio_enviado_em,
      'tipo_telhado', v_obra.tipo_telhado, 'endereco', v_obra.endereco,
      'tem_estrutura', v_obra.tem_estrutura, 'tem_cabo', v_obra.tem_cabo,
      'qtd_modulos', v_obra.qtd_modulos, 'modelo_modulo', v_obra.modelo_modulo,
      'inversor_descricao', v_obra.inversor_descricao
    ),
    -- 15/12: a rede do local e o que o instalador já respondeu (só na trilha padrão)
    'wifi', case when coalesce(v_obra.trilha, 'padrao') = 'padrao' then (
      select json_build_object('nome', w.nome, 'situacao', w.situacao, 'motivo', w.motivo,
               'linha', public.wifi_linha_equipe(v_obra.id),
               'conectou', w.instalacao_conectou, 'motivo_instalacao', w.instalacao_motivo,
               'sinal', w.instalacao_sinal, 'respondido_em', w.instalacao_em)
      from (select 1) um left join obra_wifi w on w.obra_id = v_obra.id) end,
    'optin_texto', (select valor from config where chave = 'optin_texto'),
    'itens', (select coalesce(json_agg(json_build_object('id', c.id, 'titulo', c.titulo,
                'descricao', c.descricao,
                'obrigatorio', checklist_exige(c.obrigatorio, c.obrig_tipos, v_obra.tipo_manutencao))
                order by c.ordem), '[]'::json)
              from checklist_itens c where c.trilha = v_obra.trilha),
    'fotos', (select coalesce(json_agg(json_build_object('id', f.id, 'item_id', f.item_id, 'url', f.url, 'tipo', f.tipo, 'apontamento_id', f.apontamento_id) order by f.criado_em), '[]'::json) from fotos f where f.obra_id = v_obra.id),
    'apontamentos', (select coalesce(json_agg(json_build_object('id', a.id, 'descricao', a.descricao, 'criado_em', a.criado_em) order by a.criado_em), '[]'::json) from apontamentos a where a.obra_id = v_obra.id)
  ) into v_result;
  return v_result;
end; $function$;

do $do$
declare d text; n text;
begin
  -- 2. a lista das 8h: "wifi"
  d := pg_get_functiondef('public.pendencias_posvenda'::regproc);
  if position('''wifi''' in d) = 0 then
    if position(E'      limit 10) t)\n  );' in d) = 0 then
      raise exception 'pendencias_posvenda mudou: o trecho do fim não foi achado';
    end if;
    n := replace(d, E'      limit 10) t)\n  );', E'      limit 10) t),\n\n'
      || E'    -- Wi-Fi a conferir antes da instalação (15/12): instalação nos próximos\n'
      || E'    -- wifi_aviso_dias_antes (3) dias e a rede não conferida. A pós-venda liga; não vai\n'
      || E'    -- lembrete automático ao cliente.\n'
      || E'    ''wifi'', (select coalesce(json_agg(t order by t.data_instalacao, t.cliente), ''[]''::json) from (\n'
      || E'      select o.id as obra_id, o.cliente, o.contrato, o.data_instalacao,\n'
      || E'             public.dia_em_texto(o.data_instalacao) as quando,\n'
      || E'             w.nome, w.situacao, (w.pedido_em is not null) as perguntado,\n'
      || E'             case when w.situacao = ''nao_serve'' then ''mandou «'' || w.nome || ''», que não serve: '' || coalesce(w.motivo, '''')\n'
      || E'                  when w.situacao = ''sem_internet'' then ''disse que não tem internet no local''\n'
      || E'                  when w.pedido_em is not null then ''não mandou o nome da rede''\n'
      || E'                  when o.whatsapp_grupo_id is null then ''não foi perguntado (a obra não tem grupo)''\n'
      || E'                  else ''não foi perguntado no grupo'' end as frase\n'
      || E'      from obras o left join obra_wifi w on w.obra_id = o.id\n'
      || E'      where o.cancelada_em is null and coalesce(o.trilha, ''padrao'') = ''padrao''\n'
      || E'        and o.relatorio_enviado_em is null and o.data_instalacao is not null\n'
      || E'        and o.data_instalacao between (now() at time zone ''America/Sao_Paulo'')::date\n'
      || E'            and (now() at time zone ''America/Sao_Paulo'')::date\n'
      || E'                + coalesce((select nullif(valor, '''')::int from config where chave = ''wifi_aviso_dias_antes''), 3)\n'
      || E'        and coalesce(w.situacao, '''') not in (''ok'', ''atencao'')\n'
      || E'      limit 20) t)\n  );');
    execute n;
  end if;

  -- 3. a conferência das 7h30: a função nova da página do instalador
  d := pg_get_functiondef('public.conferir_saude_base'::regproc);
  if position('instalador_wifi' in d) = 0 then
    if position($x$'get_obra_instalador(text,text)','get_agenda(text)'$x$ in d) = 0 then
      raise exception 'conferir_saude_base mudou: a lista das páginas sem login não foi achada';
    end if;
    execute replace(d, $x$'get_obra_instalador(text,text)','get_agenda(text)'$x$,
                       $x$'get_obra_instalador(text,text)','get_agenda(text)','instalador_wifi(text,text,boolean,text,text)'$x$);
  end if;
end $do$;
