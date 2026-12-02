-- 02/12 (Vitor): "criar um campo para poder programar as entregas dos materiais para poder
-- mostrar na nossa agenda da empresa". A obra ganha a data marcada da entrega do material e
-- uma nota curta (de quem vem, o que vem). Ela aparece:
--   * na agenda geral (o link do escritório: get_agenda → entregas), no dia da entrega. A
--     agenda de cada equipe não mostra, como a vistoria (decisão de 29/10);
--   * no cartão do quadro, enquanto a obra não chegou à Execução (painel.html).
-- Ninguém é avisado: não sai mensagem ao cliente nem à equipe.
-- A data passa pela trava de data impossível (trava_datas_obra), como as outras do card.
-- O banco sobe antes da tela: o painel antigo lê obras com select * e não grava os campos novos.

alter table public.obras add column if not exists entrega_material_em date;
alter table public.obras add column if not exists entrega_material_obs text;
comment on column public.obras.entrega_material_em is
  'Dia marcado para a entrega do material na obra. Aparece na agenda do escritório (get_agenda → entregas) e no cartão do quadro. Não avisa ninguém. 02/12.';
comment on column public.obras.entrega_material_obs is
  'Nota curta da entrega do material: de quem vem, o que vem (até 160 caracteres). 02/12.';
do $c$
begin
  if not exists (select 1 from pg_constraint where conname = 'obras_entrega_material_obs_tam'
                   and conrelid = 'public.obras'::regclass) then
    alter table public.obras add constraint obras_entrega_material_obs_tam
      check (entrega_material_obs is null or char_length(entrega_material_obs) <= 160);
  end if;
end $c$;

-- a data passa pela trava de data impossível (antes de 2020 ou a mais de 3 anos)
do $do$
declare d text;
begin
  d := pg_get_functiondef('public.trava_datas_obra()'::regprocedure);
  if position('entrega_material_em' in d) > 0 then return; end if;
  d := replace(d,
    $v$      ('trava_em',           'data da trava')) x(campo, rotulo)$v$,
    $v$      ('trava_em',           'data da trava'),
      ('entrega_material_em', 'data da entrega do material')) x(campo, rotulo)$v$);
  if position('entrega_material_em' in d) = 0 then
    raise exception 'trava_datas_obra: trecho não encontrado';
  end if;
  execute d;
end $do$;

-- o gatilho só dispara quando muda uma das datas da lista: sem a coluna nova nela, a data
-- impossível passaria calada (visto na simulação de 02/12)
create or replace trigger trg_datas_obra
  before insert or update of data_fechamento, data_instalacao, data_fim, data_conclusao,
    cpfl_solicitado_em, cpfl_prazo_em, trava_em, entrega_material_em
  on public.obras for each row execute function public.trava_datas_obra();

-- a agenda do escritório mostra a entrega no dia marcado
do $do$
declare d text;
begin
  d := pg_get_functiondef('public.get_agenda(text)'::regprocedure);
  if position('''entregas''' in d) > 0 then return; end if;
  d := replace(d,
    $v$        and o.cpfl_prazo_em >= current_date - interval '30 days'
    )
  );$v$,
    $v$        and o.cpfl_prazo_em >= current_date - interval '30 days'
    ),
    -- a entrega do material, no dia marcado: só na agenda do escritório (02/12).
    -- ainda_esperando: a obra não chegou à Execução (padrão < 6, eletroposto < 4); com a
    -- data passada, a agenda diz que é para conferir.
    'entregas', (
      select coalesce(json_agg(json_build_object(
        'cliente', o.cliente, 'contrato', o.contrato,
        'entrega_material_em', o.entrega_material_em, 'obs', o.entrega_material_obs,
        'etapa_nome', (select e.nome from etapas e
                        where e.trilha = coalesce(o.trilha, 'padrao') and e.numero = o.etapa_numero),
        'ainda_esperando', case coalesce(o.trilha, 'padrao')
                             when 'padrao' then o.etapa_numero < 6
                             when 'eletroposto' then o.etapa_numero < 4
                             else false end,
        'data_instalacao', o.data_instalacao
      ) order by o.entrega_material_em, o.cliente), '[]'::json)
      from obras o
      where v_geral and o.cancelada_em is null
        and o.entrega_material_em is not null
        and o.entrega_material_em >= current_date - interval '30 days'
    )
  );$v$);
  if position('''entregas''' in d) = 0 then
    raise exception 'get_agenda: trecho não encontrado';
  end if;
  execute d;
end $do$;
