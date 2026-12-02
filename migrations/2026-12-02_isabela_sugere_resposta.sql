-- 02/12 (item 10): a Isabela sugere a resposta no aviso que vai para a equipe.
--
-- Quando a escada avisa o vendedor ou a pós-venda que um cliente está esperando, ela
-- passa a mandar, logo depois do aviso, uma mensagem só com a SUGESTÃO de resposta —
-- para a pessoa copiar, ajustar e mandar ela mesma. Nada vai para o cliente sem gente
-- (regra 3.5). A sugestão:
--   * só pode citar o que vem de atendimento_fatos(obra) — etapa, prazo da etapa,
--     datas da instalação e da vistoria, se o relatório já saiu, o link da obra, o
--     estado da usina — ou da própria conversa (regra 3.1). Número que não está em
--     nenhum dos dois derruba a sugestão (isabela-atendimento confere);
--   * aprende o tom com respostas que a equipe já deu a perguntas parecidas, em outros
--     grupos, nos últimos 180 dias (atendimento_respostas_parecidas): palavras em comum
--     em português, as 3 primeiras mensagens de pessoa da equipe em até 6 h (não a
--     automática nem o que sai pelo número da Isabela), com a senha escondida.
-- Liga e desliga por atendimento_sugestao_ativa; o modelo é atendimento_sugestao_modelo.

create or replace function public.atendimento_fatos(p_obra uuid)
 returns json
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  with o as (select * from obras where id = p_obra),
  dia as (select array['domingo','segunda','terça','quarta','quinta','sexta','sábado'] as d)
  select json_build_object(
    'hoje', to_char(now() at time zone 'America/Sao_Paulo', 'DD/MM/YYYY')
            || ' (' || (select d from dia)[extract(dow from (now() at time zone 'America/Sao_Paulo'))::int + 1] || ')',
    'cliente', coalesce(nullif(cl.chamar_de, ''), initcap(split_part(o.cliente, ' ', 1))),
    'contrato', o.contrato,
    'tipo_de_obra', case coalesce(o.trilha, 'padrao')
                      when 'manutencao' then 'manutenção' || coalesce(' ' || o.tipo_manutencao, '')
                      when 'eletroposto' then 'eletroposto'
                      else 'instalação de energia solar' end,
    'etapa_atual', e.nome,
    'etapa_descricao', e.descricao,
    'prazo_da_etapa', e.prazo_texto,
    'proxima_etapa', e2.nome,
    'sistema_ligado', coalesce(public.obra_ativa(o.id), false),
    'cancelada', o.cancelada_em is not null,
    'instalacao', case when o.data_instalacao is null then null
                       else to_char(o.data_instalacao, 'DD/MM/YYYY')
                            || ' (' || (select d from dia)[extract(dow from o.data_instalacao)::int + 1] || ')'
                            || case when o.data_fim is not null and o.data_fim > o.data_instalacao
                                    then ' a ' || to_char(o.data_fim, 'DD/MM/YYYY') else '' end end,
    'relatorio_da_instalacao', case when o.relatorio_enviado_em is null then 'ainda não enviado'
                                    else 'enviado em ' || to_char(o.relatorio_enviado_em at time zone 'America/Sao_Paulo', 'DD/MM/YYYY') end,
    'vistoria_concessionaria', case when o.cpfl_solicitado_em is null then null
                                    else coalesce(o.concessionaria, 'CPFL') || ' pedida em ' || to_char(o.cpfl_solicitado_em, 'DD/MM/YYYY')
                                         || coalesce(', prazo até ' || to_char(o.cpfl_prazo_em, 'DD/MM/YYYY')
                                            || ' (' || (select d from dia)[extract(dow from o.cpfl_prazo_em)::int + 1] || ')', '') end,
    'potencia_kwp', o.potencia_kwp,
    'cidade', o.cidade,
    'link_da_obra', (select valor from config where chave = 'cliente_base_url') || '?id=' || o.slug,
    'usinas', (select json_agg(json_build_object('usina', coalesce(u.apelido_cliente, u.apelido),
                                                 'estado', ue.estado, 'motivo', ue.motivo)
                               order by ou.principal desc nulls last)
                 from obra_usina ou
                 join usinas u on u.id = ou.usina_id
                 cross join lateral public.usina_estado(u.id) ue
                where ou.obra_id = o.id and ou.saiu_em is null)
  )
  from o
  left join clientes cl on cl.id = o.cliente_id
  left join etapas e on e.trilha = coalesce(o.trilha, 'padrao') and e.numero = o.etapa_numero
  left join etapas e2 on e2.trilha = coalesce(o.trilha, 'padrao') and e2.numero = o.etapa_numero + 1;
$function$;
revoke execute on function public.atendimento_fatos(uuid) from public;
revoke execute on function public.atendimento_fatos(uuid) from anon;
revoke execute on function public.atendimento_fatos(uuid) from authenticated;
grant  execute on function public.atendimento_fatos(uuid) to service_role;

create or replace function public.atendimento_respostas_parecidas(p_texto text, p_obra uuid default null, p_limite integer default 5)
 returns json
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  -- As perguntas de cliente mais parecidas (palavras em comum, em português, pesando
  -- menos o texto comprido) e o que a equipe respondeu depois, na mesma conversa, em
  -- até 6 h: as primeiras 3 mensagens de pessoa da equipe, juntas (a primeira costuma
  -- ser só o "bom dia, tudo bem?").
  with q as (
    select tsvector_to_array(to_tsvector('portuguese', left(coalesce(p_texto, ''), 600))) as lx
  ), perg as (
    select m.grupo_id, m.recebida_em, coalesce(m.transcricao, m.texto) as t,
           tsvector_to_array(to_tsvector('portuguese', coalesce(m.transcricao, m.texto))) as lx
    from mensagens_recebidas m
    where not m.da_equipe
      and m.tipo in ('texto', 'audio')
      and coalesce(m.contexto, '') not in ('nps', 'autorizacao', 'automatica', 'sair')
      and length(coalesce(m.transcricao, m.texto)) between 15 and 400
      and m.recebida_em > now() - interval '180 days'
      and (p_obra is null or m.obra_id <> p_obra)
  ), sc as (
    select p.*, (select count(*) from unnest(p.lx) l where l = any(q.lx)) as comuns, cardinality(p.lx) as n
    from perg p, q
    where cardinality(q.lx) > 0 and p.lx && q.lx
  ), parecidas as (
    select sc.*, (sc.comuns / sqrt(greatest(sc.n, 1)))::numeric as r
    from sc, q
    where sc.comuns >= least(2, cardinality(q.lx))
    order by r desc
    limit 40
  ), pares as (
    select x.r, x.t as pergunta, a.resposta, a.recebida_em
    from parecidas x
    cross join lateral (
      select string_agg(y.txt, ' / ' order by y.recebida_em) as resposta, min(y.recebida_em) as recebida_em
      from (
        select coalesce(e.transcricao, e.texto) as txt, e.recebida_em
        from mensagens_recebidas e
        where e.grupo_id = x.grupo_id and e.da_equipe
          and coalesce(e.contexto, '') <> 'automatica'
          and coalesce(e.remetente_nome, '') <> 'Sistema/Polaris'
          and e.tipo in ('texto', 'audio')
          and e.recebida_em > x.recebida_em and e.recebida_em <= x.recebida_em + interval '6 hours'
        order by e.recebida_em
        limit 3
      ) y
    ) a
    where length(coalesce(a.resposta, '')) >= 25
  )
  select coalesce(json_agg(json_build_object(
      'pergunta', public.mascarar_credenciais(left(pergunta, 300)),
      'resposta', public.mascarar_credenciais(left(resposta, 400)),
      'quando', to_char(recebida_em at time zone 'America/Sao_Paulo', 'DD/MM/YYYY')) order by r desc), '[]'::json)
  from (select * from pares order by r desc limit greatest(coalesce(p_limite, 5), 1)) z;
$function$;
revoke execute on function public.atendimento_respostas_parecidas(text, uuid, integer) from public;
revoke execute on function public.atendimento_respostas_parecidas(text, uuid, integer) from anon;
revoke execute on function public.atendimento_respostas_parecidas(text, uuid, integer) from authenticated;
grant  execute on function public.atendimento_respostas_parecidas(text, uuid, integer) to service_role;

-- Ligada depois de três simulações de 10 a 12/11 (replay, nada enviado): com o modelo
-- da triagem (o menor) saíram "boa noite" às 9h e promessa que ninguém fez ("já aviso o
-- motorista, ele chega em breve"); com um intermediário, 4 de 11 vieram cortadas (o
-- raciocínio conta no max_tokens); com o maior, em esforço baixo, as 10 saíram inteiras
-- e presas ao que está na conversa. O modelo da sugestão é config própria (a triagem
-- segue no ia_modelo).
insert into public.config (chave, valor) values
  ('atendimento_sugestao_ativa', '1'),
  ('atendimento_sugestao_modelo', 'claude-opus-5-5')
on conflict (chave) do update set valor = excluded.valor;

-- a aba Hoje mostra a sugestão na espera, para copiar
create or replace function public.atendimento_painel(p_dias integer default 14)
 returns json
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  v_dias int := greatest(coalesce(p_dias, 14), 1);
  v_ini timestamptz := now() - make_interval(days => greatest(coalesce(p_dias, 14), 1));
begin
  if not is_autorizado() then return json_build_object('erro', 'sem permissão'); end if;
  return json_build_object(
    'ativo', coalesce((select valor from config where chave = 'atendimento_ativo'), '0') = '1',
    'fds_ativo', coalesce((select valor from config where chave = 'atendimento_fds_ativo'), '0') = '1',
    'desde', (select valor from config where chave = 'atendimento_desde'),
    'vendedor_min', (select valor from config where chave = 'atendimento_vendedor_min'),
    'posvenda_min', (select valor from config where chave = 'atendimento_posvenda_min'),
    'posvenda', (select nome from equipe where resp_posvenda and ativo order by nome limit 1),
    'exemplos', (select count(*) from atendimento_exemplo where ativo),
    'dias', v_dias,
    'esperas', coalesce((
      select json_agg(x order by x.aberta desc, x.ordem desc)
      from (
        select e.id, e.obra_id, o.cliente, o.contrato, v.nome as vendedor,
               (e.fechado_em is null) as aberta,
               coalesce(e.fechado_em, e.criado_em) as ordem,
               case when coalesce(e.parecer ->> 'pendente_desde', '') ~ '^\d{4}-\d{2}-\d{2}'
                    then (e.parecer ->> 'pendente_desde')::timestamptz else e.desde end as escreveu_em,
               e.ultima_msg_em,
               coalesce(e.parecer ->> 'trecho', '') as trecho,
               e.resumo, e.parecer ->> 'motivo' as motivo, coalesce(e.urgente, false) as urgente,
               e.precisa_resposta, e.ja_respondida,
               e.vendedor_avisado_em, e.posvenda_avisado_em, e.fds_avisado_em,
               e.fechado_em, e.fechado_como, e.fechado_por, e.respondido_em,
               e.feedback, e.feedback_por, e.feedback_em,
               -- 02/12: 'privado' quando o cliente escreveu no privado da Isabela
               case when e.grupo_id like '%-group' then 'grupo' else 'privado' end as canal,
               -- 02/12: a sugestão de resposta que foi junto do aviso
               e.parecer ->> 'sugestao' as sugestao,
               e.parecer ->> 'sugestao_verificar' as sugestao_verificar
        from atendimento_espera e
        join obras o on o.id = e.obra_id
        left join equipe v on v.id = e.vendedor_id
        where e.fechado_em is null or coalesce(e.fechado_em, e.criado_em) >= v_ini
        order by (e.fechado_em is null) desc, coalesce(e.fechado_em, e.criado_em) desc
        limit 150
      ) x), '[]'::json)
  );
end $function$;
