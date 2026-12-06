-- 2026-12-06 — Equipe de campo sem grupo recebe no WhatsApp do telefone dela
--
-- Por quê: decisão do Vitor em 06/12 ("quando não tem grupo... dispara a mensagem direto no
-- pessoal do instalador; quando tiver o grupo, aí prioriza a mensagem no grupo"). Bruno GGX
-- (São Carlos) e Guilherme Carvalho (Bauru) são instaladores com telefone e sem grupo: o
-- aviso de agendamento do painel, a "Agenda de amanhã", a cobrança das fotos e o "checklist
-- concluído" não saíam para eles (o painel dizia "cadastre o grupo"; os crons pulavam calados).
--
-- O que faz: a regra mora numa função só, `equipe_destino(equipe)`:
--   * a equipe tem grupo → o grupo, como sempre (ativa ou não, como antes);
--   * não tem grupo, está ativa e tem telefone → o telefone com o 55 (os da equipe já estão com
--     55; quem não tiver ganha);
--   * nada disso → nulo (ninguém recebe, como hoje).
-- As três funções que os crons leem passam a devolver esse destino na coluna `instalador_grupo`
-- (o nome ficou, para não mudar o retorno, que pediria drop — armadilha 32):
--   * obras_para_lembrete        → lembrete-instalacao ("Agenda de amanhã" da equipe)
--   * obras_cobranca_fotos       → cobranca-fotos (8h, seg–sáb); o filtro deixa de exigir grupo
--   * obra_para_instalador_grupo → foto-obra ("Checklist concluído" e 4 fotos)
-- As edge functions não mudam: elas já mandam para o que vem em `instalador_grupo`, e a Z-API
-- aceita grupo ou telefone no mesmo campo. O painel chama o notificar-grupo com `equipe_id`
-- (v19), que pergunta a esta mesma função.
--
-- Simulado antes (06/12): nenhuma obra amanhã na véspera; as duas obras das equipes sem grupo
-- não entram na cobrança (4905 com 11 de 11 fotos; 3067 ativada há mais de 30 dias). Nada sai
-- por causa desta mudança até haver obra nova marcada para elas.

create or replace function public.equipe_destino(p_equipe uuid)
returns text
language sql
stable security definer
set search_path to 'public'
as $function$
  select coalesce(
           nullif(btrim(e.whatsapp_grupo_id), ''),
           case when coalesce(e.ativo, true) then
             case when length(d.fone) in (12, 13) and left(d.fone, 2) = '55' then d.fone
                  when length(d.fone) in (10, 11) then '55' || d.fone
             end
           end)
    from equipe e
    cross join lateral (select regexp_replace(coalesce(e.telefone, ''), '\D', '', 'g') as fone) d
   where e.id = p_equipe;
$function$;

revoke execute on function public.equipe_destino(uuid) from public;
revoke execute on function public.equipe_destino(uuid) from anon;
revoke execute on function public.equipe_destino(uuid) from authenticated;
grant  execute on function public.equipe_destino(uuid) to service_role;

comment on function public.equipe_destino(uuid) is
  'Para onde vai o aviso da equipe de campo: o grupo dela; sem grupo, o telefone com 55 (só equipe ativa); nulo se nenhum. Decisão do Vitor em 06/12.';

create or replace function public.obras_para_lembrete()
 returns table(id uuid, cliente text, slug text, data_instalacao date, whatsapp_grupo_id text, endereco text, instalador text, instalador_id uuid, instalador_grupo text, instalador_token text, contrato text, potencia_kwp numeric, trilha text, tipo_manutencao text, telefone text)
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select o.id, o.cliente, o.slug, o.data_instalacao, o.whatsapp_grupo_id, o.endereco,
         e.nome, o.instalador_id, public.equipe_destino(e.id), o.instalador_token,
         o.contrato, o.potencia_kwp,
         coalesce(o.trilha,'padrao'), o.tipo_manutencao, o.telefone
  from obras o
  left join equipe e on e.id = o.instalador_id
  where o.data_instalacao = current_date + 1 and o.cancelada_em is null
    and (o.instalacao_lembrete_em is null or o.instalacao_lembrete_em <> o.data_instalacao)
  limit 30;
$function$;

create or replace function public.obras_cobranca_fotos()
 returns table(id uuid, cliente text, contrato text, slug text, data_instalacao date, instalador text, instalador_grupo text, instalador_token text, obrig bigint, feitos bigint, assinado boolean, faltantes text, cobranca_qtd smallint, dias_atraso integer)
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  with base as (
    select o.*,
      (select count(*) from checklist_itens ci
        left join obra_itens_relatorio ov on ov.item_id=ci.id and ov.obra_id=o.id
        where checklist_exige(ci.obrigatorio, ci.obrig_tipos, o.tipo_manutencao)
          and coalesce(ci.trilha,'padrao')=coalesce(o.trilha,'padrao')
          and not coalesce(ov.oculto,false)) as n_obrig,
      (select count(distinct f.item_id) from fotos f
        join checklist_itens ci on ci.id=f.item_id
        left join obra_itens_relatorio ov on ov.item_id=ci.id and ov.obra_id=o.id
        where f.obra_id=o.id
          and checklist_exige(ci.obrigatorio, ci.obrig_tipos, o.tipo_manutencao)
          and coalesce(ci.trilha,'padrao')=coalesce(o.trilha,'padrao')
          and not coalesce(ov.oculto,false)) as n_feitos,
      (select string_agg('• '||coalesce(ov.titulo,ci.titulo), chr(10) order by ci.ordem)
        from checklist_itens ci
        left join obra_itens_relatorio ov on ov.item_id=ci.id and ov.obra_id=o.id
        where checklist_exige(ci.obrigatorio, ci.obrig_tipos, o.tipo_manutencao)
          and coalesce(ci.trilha,'padrao')=coalesce(o.trilha,'padrao')
          and not coalesce(ov.oculto,false)
          and not exists (select 1 from fotos f where f.obra_id=o.id and f.item_id=ci.id)) as falta
    from obras o
  )
  select b.id, b.cliente, b.contrato, b.slug,
         coalesce(b.data_fim, b.data_instalacao),
         e.nome, public.equipe_destino(e.id), b.instalador_token,
         b.n_obrig, b.n_feitos, (b.aceite_em is not null), b.falta,
         b.cobranca_fotos_qtd,
         (current_date - coalesce(b.data_fim, b.data_instalacao))
  from base b
  join equipe e on e.id = b.instalador_id
  where b.data_instalacao is not null and b.cancelada_em is null
    and coalesce(b.data_fim, b.data_instalacao) < current_date
    and ((coalesce(b.trilha,'padrao')='manutencao' and b.etapa_numero between 2 and 3)
      or (coalesce(b.trilha,'padrao')<>'manutencao' and b.etapa_numero between 6 and 7)
      -- 16/10 (TANAKA 4745): a obra pode ser ATIVADA antes do relatório. Até aqui
      -- a cobrança parava na última etapa e o instalador nunca mais era cobrado.
      -- Continua por N dias depois da ativação (config, padrão 30).
      or (public.obra_ativa(b.id)
          and public.obra_ativa_em(b.id) >= current_date
              - coalesce((select nullif(c.valor,'')::int from config c where c.chave = 'cobranca_fotos_dias_pos_ativacao'), 30)))
    -- 06/12: sem grupo, a equipe ativa com telefone é cobrada no WhatsApp dela
    and public.equipe_destino(e.id) is not null
    and b.cobranca_fotos_qtd < 2
    and (b.cobranca_fotos_em is null or b.cobranca_fotos_em < current_date)
    and b.n_feitos < b.n_obrig
  order by coalesce(b.data_fim, b.data_instalacao)
  limit 20;
$function$;

create or replace function public.obra_para_instalador_grupo(p_obra uuid)
 returns json
 language sql
 security definer
 set search_path to 'public'
as $function$
  select json_build_object(
    'cliente', o.cliente, 'contrato', o.contrato, 'slug', o.slug,
    'potencia_kwp', o.potencia_kwp, 'qtd_modulos', o.qtd_modulos,
    'modelo_modulo', o.modelo_modulo, 'inversor_descricao', o.inversor_descricao,
    'tipo_telhado', o.tipo_telhado, 'endereco', o.endereco,
    'tem_estrutura', o.tem_estrutura, 'tem_cabo', o.tem_cabo,
    'data_instalacao', o.data_instalacao, 'trilha', o.trilha,
    'instalador_token', o.instalador_token,
    'instalador_nome', e.nome,
    -- 06/12: o grupo da equipe ou, sem grupo, o telefone dela (equipe_destino)
    'instalador_grupo', public.equipe_destino(e.id)
  )
  from obras o left join equipe e on e.id = o.instalador_id
  where o.id = p_obra;
$function$;
