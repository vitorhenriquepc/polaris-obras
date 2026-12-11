-- 2026-12-10_isabela_aprende.sql
-- A Isabela aprende com a equipe (Vitor, 10/12: "que ele se desenvolva"). Até aqui ela só melhorava
-- quando alguém mudava o código ou o texto fixo dela. Agora:
--   * LIÇÃO: quando alguém corrige a Isabela ou ensina como a Polaris trabalha, ela propõe, com
--     propor_acao, "Aprender, para as próximas vezes: ..." (acao 'aprender'). A lição só vale com o
--     "sim" do Vitor ou da pós-venda (aprovacao_grupo_pode), como as outras ações. Ela fica em
--     isabela_licao, entra em toda pergunta seguinte (no cache, junto do texto fixo) e se desliga com
--     "esquecer" (acao 'esquecer'), que também passa pelo "sim". Nada se apaga (regra 3.6): a lição
--     desligada fica com quem desligou, quando e por quê. Lição é jeito de trabalhar, não dado de
--     cliente (isso é anotação na obra). No máximo isabela_licoes_max (40) ativas;
--   * LACUNA: quando ela não consegue responder porque falta uma ferramenta ou um dado no sistema,
--     registra o que faltou (isabela_lacuna_registrar). É a lista do que construir a seguir. Na
--     simulação não grava.
-- A edge function isabela-grupo v5 põe as lições no prompt e tem a ferramenta da lacuna.
-- Testado antes no Postgres local (propor, sim, lição repetida, limite, esquecer, quem não confirma).

-- 1. Os dois tipos novos de ação
alter table public.isabela_acao
  drop constraint isabela_acao_tipo_check,
  add constraint isabela_acao_tipo_check check (tipo in ('anotar_causa', 'segurar_mensagem', 'fechar_espera',
    'anotar_obra', 'indicacao_telefone', 'marcar_google', 'brinde_entregue', 'aprender', 'esquecer'));

-- 2. As lições e as lacunas
create table if not exists public.isabela_licao (
  id                bigserial primary key,
  texto             text not null,
  origem_conversa   bigint references public.isabela_conversa(id),
  origem_acao       bigint references public.isabela_acao(id),
  pedida_por        text,                 -- quem ensinou
  aprovada_por      text,                 -- quem confirmou com o "sim"
  criada_em         timestamptz not null default now(),
  ativa             boolean not null default true,
  desativada_em     timestamptz,
  desativada_por    text,
  desativada_motivo text
);
create index if not exists isabela_licao_ativa on public.isabela_licao (ativa, id);

create table if not exists public.isabela_lacuna (
  id              bigserial primary key,
  conversa_id     bigint references public.isabela_conversa(id),
  o_que_faltou    text not null,
  criada_em       timestamptz not null default now(),
  resolvida_em    timestamptz,
  resolvida_como  text
);
create index if not exists isabela_lacuna_aberta on public.isabela_lacuna (criada_em desc) where resolvida_em is null;

alter table public.isabela_licao enable row level security;
alter table public.isabela_lacuna enable row level security;
create policy ler_autorizado on public.isabela_licao for select to authenticated using (public.is_autorizado());
create policy ler_autorizado on public.isabela_lacuna for select to authenticated using (public.is_autorizado());
revoke all on public.isabela_licao, public.isabela_lacuna from anon;
revoke insert, update, delete on public.isabela_licao, public.isabela_lacuna from authenticated;
grant select on public.isabela_licao, public.isabela_lacuna to authenticated;

insert into public.config (chave, valor) values ('isabela_licoes_max', '40') on conflict (chave) do nothing;

-- 3. O contexto de cada pergunta leva as lições ativas
create or replace function public.isabela_grupo_contexto(p_conversa bigint)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  c       public.isabela_conversa%rowtype;
  v_hoje  date := (now() at time zone 'America/Sao_Paulo')::date;
  v_dias  text[] := array['domingo', 'segunda-feira', 'terça-feira', 'quarta-feira', 'quinta-feira', 'sexta-feira', 'sábado'];
  v_ate   timestamptz;
  v_ref   jsonb;
  v_extra jsonb;
  v_ag    public.aprovacao_grupo%rowtype;
  v_conv  jsonb;
  v_quem  jsonb;
  v_acoes jsonb;
  v_licoes jsonb;
begin
  select * into c from public.isabela_conversa where id = p_conversa;
  if not found then return jsonb_build_object('erro', 'conversa não encontrada'); end if;
  v_ate := coalesce((select recebida_em from public.grupo_posvenda_mensagens where zapi_message_id = c.pergunta_msg_id),
                    c.criada_em);

  select jsonb_strip_nulls(jsonb_build_object(
           'nome', e.nome, 'papel', e.papel,
           'funcao', nullif(concat_ws(', ', case when e.resp_posvenda then 'pós-venda' end,
                                            case when e.resp_alertas then 'alertas (dono da empresa)' end), ''),
           'pode_confirmar_acoes', public.aprovacao_grupo_pode(e.id)))
    into v_quem from public.equipe e where e.id = c.equipe_id;
  if v_quem is null then
    v_quem := jsonb_build_object('nome', coalesce(c.quem, 'não identificado'), 'pode_confirmar_acoes', false,
                                 'observacao', 'número fora do cadastro da equipe');
  end if;

  if c.referencia is not null then
    select jsonb_strip_nulls(jsonb_build_object(
             'quem', case when m.de_isabela then 'Isabela' else m.quem end,
             'hora', public.isabela_quando(m.recebida_em), 'texto', left(m.texto, 1500)))
      into v_ref from public.grupo_posvenda_mensagens m where m.zapi_message_id = c.referencia;
    select * into v_ag from public.aprovacao_grupo where zapi_message_id = c.referencia;
    if found then
      v_ref := coalesce(v_ref, jsonb_build_object('quem', 'Isabela', 'hora', public.isabela_quando(v_ag.postado_em)))
        || jsonb_strip_nulls(jsonb_build_object(
             'tipo', case v_ag.tipo when 'pedido' then 'pedido de aprovação de uma mensagem para cliente'
                                    when 'lista' then 'lista de mensagens para aprovar'
                                    when 'confirmacao' then 'confirmação de uma decisão de aprovação'
                                    else v_ag.tipo end,
             'numero_na_lista', case when v_ag.tipo = 'pedido' then v_ag.ordem end,
             'mensagens_da_regua', (
               select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                        'regua_id', rc.id, 'obra_id', rc.obra_id, 'cliente', o.cliente, 'contrato', o.contrato,
                        'tipo', m.nome, 'status', rc.status, 'aprovacao', rc.status_aprovacao,
                        'aprovada_por', rc.aprovada_por, 'vale_ate', public.isabela_dia(rc.data_limite),
                        'texto', left(coalesce(nullif(rc.texto_custom, ''), public.regua_texto(rc.obra_id, rc.modelo)),
                                      case when v_ag.tipo = 'lista' then 200 else 900 end))) order by rc.id)
                 from public.regua_contatos rc
                 join public.obras o on o.id = rc.obra_id
                 join public.regua_modelos m on m.codigo = rc.modelo
                where rc.id = any(v_ag.regua_ids))));
    end if;
    select jsonb_build_object('era_a_resposta_dela_a', left(ic.pergunta, 600))
      into v_extra from public.isabela_conversa ic where ic.resposta_msg_id = c.referencia and ic.id <> c.id limit 1;
    if v_extra is not null then v_ref := coalesce(v_ref, '{}'::jsonb) || v_extra; end if;
    v_extra := null;
    select jsonb_build_object('proposta', jsonb_agg(a.descricao || ' [' || a.status || ']'))
      into v_extra from public.isabela_acao a where a.proposta_msg_id = c.referencia having count(*) > 0;
    if v_extra is not null then v_ref := coalesce(v_ref, '{}'::jsonb) || v_extra; end if;
  end if;

  select coalesce(jsonb_agg(x.j order by x.recebida_em), '[]'::jsonb) into v_conv
    from (select m.recebida_em,
                 jsonb_strip_nulls(jsonb_build_object(
                   'hora', public.isabela_quando(m.recebida_em),
                   'quem', case when m.de_isabela then 'Isabela' else m.quem end,
                   'tipo', nullif(m.tipo, 'texto'),
                   'texto', left(m.texto, case when m.de_isabela then 350 else 600 end),
                   'em_resposta_a', (select left(r.texto, 80) from public.grupo_posvenda_mensagens r
                                      where r.zapi_message_id = m.referencia))) as j
            from public.grupo_posvenda_mensagens m
           where m.recebida_em < v_ate and m.recebida_em > v_ate - interval '48 hours'
             and m.tipo <> 'reacao' and m.zapi_message_id is distinct from c.pergunta_msg_id
           order by m.recebida_em desc
           limit 25) x;

  select coalesce(jsonb_agg(jsonb_build_object('descricao', a.descricao,
                                               'proposta_em', public.isabela_quando(coalesce(a.postada_em, a.criada_em)))
                            order by a.id), '[]'::jsonb)
    into v_acoes
    from public.isabela_acao a
   where a.status = 'proposta' and a.expira_em > now() and a.proposta_msg_id is not null;

  -- o que a equipe ensinou e o Vitor ou a pós-venda confirmaram (isabela_licao, 10/12)
  select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'licao', l.texto) order by l.id), '[]'::jsonb)
    into v_licoes from public.isabela_licao l where l.ativa;

  return jsonb_strip_nulls(jsonb_build_object(
    'agora', public.isabela_quando(now()) || ' (' || v_dias[extract(dow from v_hoje)::int + 1] || ')',
    'hoje_e_dia_util', public.hoje_e_dia_util(),
    'pergunta', jsonb_build_object('texto', c.pergunta, 'hora', public.isabela_quando(v_ate)),
    'quem_pergunta', v_quem,
    'respondendo_a', v_ref,
    'conversa_recente_do_grupo', v_conv,
    'acoes_esperando_confirmacao', v_acoes,
    'licoes_da_equipe', v_licoes));
end $f$;


-- 4. Propor: aprender e esquecer
create or replace function public.isabela_acao_propor(p_conversa bigint, p_tipo text, p_args jsonb, p_fone text,
                                                       p_simular boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  a        jsonb := coalesce(p_args, '{}'::jsonb);
  v_hoje   date := (now() at time zone 'America/Sao_Paulo')::date;
  v_causas jsonb := '{"wifi":"Wi-Fi desconectado","sem_energia":"Faltou energia no local","desligado_pelo_cliente":"Cliente desligou o sistema","obra_no_local":"Obra ou reforma no local","aguardando_concessionaria":"Aguardando a concessionária","defeito_inversor":"Defeito no inversor","cadastro_errado":"Cadastro errado na plataforma","outro":"Outro motivo"}';
  v_notas  jsonb := '{"visita":"Visita técnica","ligacao":"Ligação","combinado":"Combinado com o cliente","troca":"Troca de equipamento","observacao":"Observação"}';
  v_como   jsonb := '{"respondida":"respondida","resolvida_fora":"resolvida por fora (telefone ou pessoalmente)","nao_precisava":"não precisava de resposta"}';
  v_args   jsonb;
  v_desc   text;
  v_id     bigint;
  v_uuid   uuid;
  v_big    bigint;
  v_txt    text;
  v_data   date;
  v_quem   json;
  u        record;
  r        record;
  v_n      int;
  v_max    int := coalesce(nullif((select valor from public.config where chave = 'isabela_licoes_max'), '')::int, 40);
begin
  if p_tipo = 'anotar_causa' then
    begin v_uuid := (a->>'usina_id')::uuid; exception when others then v_uuid := null; end;
    select x.*, o.cliente, o.contrato into u
      from public.usinas x
      left join lateral (select y.obra_id from public.obra_usina y where y.usina_id = x.id and y.saiu_em is null
                          order by y.principal desc nulls last limit 1) ou on true
      left join public.obras o on o.id = ou.obra_id
     where x.id = v_uuid;
    if u.id is null then return jsonb_build_object('erro', 'usina não encontrada: use o usina_id que a ferramenta devolveu'); end if;
    if not v_causas ? coalesce(a->>'causa', '') then
      return jsonb_build_object('erro', 'causa inválida; use uma destas: ' || (select string_agg(k, ', ') from jsonb_object_keys(v_causas) k));
    end if;
    v_txt := nullif(btrim(coalesce(a->>'nota', '')), '');
    v_args := jsonb_build_object('usina_id', u.id, 'causa', a->>'causa', 'nota', v_txt,
                                 'cliente_avisado', case when a ? 'cliente_avisado' then (a->>'cliente_avisado')::boolean end);
    v_desc := 'Causa da usina *' || coalesce(u.apelido, u.apelido_cliente, '?') || '*'
           || coalesce(' (' || u.cliente || coalesce(' · ' || u.contrato, '') || ')', '')
           || ': *' || (v_causas->>(a->>'causa')) || '*'
           || coalesce(', nota "' || left(v_txt, 200) || '"', '')
           || case when (a->>'cliente_avisado') = 'true' then ', cliente já avisado' else '' end
           || case when u.causa is not null then ' (hoje está anotado: ' || coalesce(v_causas->>u.causa, u.causa) || ')' else '' end;

  elsif p_tipo = 'segurar_mensagem' then
    begin v_big := (a->>'regua_id')::bigint; exception when others then v_big := null; end;
    select c.*, m.nome as modelo_nome, o.cliente, o.contrato into r
      from public.regua_contatos c join public.regua_modelos m on m.codigo = c.modelo join public.obras o on o.id = c.obra_id
     where c.id = v_big;
    if r.id is null then return jsonb_build_object('erro', 'mensagem da régua não encontrada'); end if;
    if r.status <> 'pendente' then
      return jsonb_build_object('erro', 'essa mensagem não está mais na fila (status: ' || r.status || ')');
    end if;
    v_txt := nullif(btrim(coalesce(a->>'motivo', '')), '');
    v_args := jsonb_build_object('regua_id', r.id, 'motivo', v_txt);
    v_desc := 'Mensagem *' || r.modelo_nome || '* de ' || r.cliente || coalesce(' (' || r.contrato || ')', '')
           || ', programada para ' || public.isabela_dia(coalesce(r.adiado_para, r.data_programada))
           || ', fora da fila: não vai ao cliente' || coalesce(' (motivo: ' || left(v_txt, 200) || ')', '');

  elsif p_tipo = 'fechar_espera' then
    begin v_big := (a->>'espera_id')::bigint; exception when others then v_big := null; end;
    select e.*, o.cliente, o.contrato into r
      from public.atendimento_espera e join public.obras o on o.id = e.obra_id where e.id = v_big;
    if r.id is null then return jsonb_build_object('erro', 'espera não encontrada'); end if;
    if r.fechado_em is not null then return jsonb_build_object('erro', 'essa espera já foi fechada'); end if;
    if not v_como ? coalesce(a->>'como', 'resolvida_fora') then
      return jsonb_build_object('erro', 'como: respondida, resolvida_fora ou nao_precisava');
    end if;
    v_txt := nullif(btrim(coalesce(a->>'obs', '')), '');
    v_args := jsonb_build_object('espera_id', r.id, 'como', coalesce(a->>'como', 'resolvida_fora'), 'obs', v_txt);
    v_desc := 'Espera de ' || r.cliente || coalesce(' (' || r.contrato || ')', '') || ', aberta em '
           || public.isabela_quando(r.desde) || ', fechada como *' || (v_como->>coalesce(a->>'como', 'resolvida_fora')) || '*'
           || coalesce(' (obs.: ' || left(v_txt, 200) || ')', '');

  elsif p_tipo = 'anotar_obra' then
    begin v_uuid := (a->>'obra_id')::uuid; exception when others then v_uuid := null; end;
    select o.* into r from public.obras o where o.id = v_uuid;
    if r.id is null then return jsonb_build_object('erro', 'obra não encontrada'); end if;
    if not v_notas ? coalesce(a->>'tipo', 'observacao') then
      return jsonb_build_object('erro', 'tipo: visita, ligacao, combinado, troca ou observacao');
    end if;
    v_txt := btrim(coalesce(a->>'texto', ''));
    if length(v_txt) < 3 then return jsonb_build_object('erro', 'o texto da anotação está vazio'); end if;
    v_data := coalesce(public.isabela_parse_data(a->>'data'), v_hoje);
    if v_data > v_hoje then return jsonb_build_object('erro', 'a anotação é do que já aconteceu: data no futuro'); end if;
    v_args := jsonb_build_object('obra_id', r.id, 'tipo', coalesce(a->>'tipo', 'observacao'), 'texto', left(v_txt, 1000),
                                 'data', v_data);
    v_desc := 'Anotação na obra de ' || r.cliente || coalesce(' (' || r.contrato || ')', '') || ', em '
           || public.isabela_dia(v_data) || ', *' || (v_notas->>coalesce(a->>'tipo', 'observacao')) || '*: "'
           || left(v_txt, 300) || '"';

  elsif p_tipo = 'indicacao_telefone' then
    begin v_big := (a->>'indicacao_id')::bigint; exception when others then v_big := null; end;
    select i.*, o.cliente into r from public.indicacoes i left join public.obras o on o.id = i.indicador_obra_id
     where i.id = v_big;
    if r.id is null then return jsonb_build_object('erro', 'indicação não encontrada'); end if;
    v_txt := regexp_replace(coalesce(a->>'telefone', ''), '\D', '', 'g');
    if length(v_txt) not between 10 and 13 then return jsonb_build_object('erro', 'telefone com DDD, 10 ou 11 dígitos'); end if;
    v_args := jsonb_build_object('indicacao_id', r.id, 'telefone', v_txt);
    v_desc := 'Telefone ' || public.isabela_fone(v_txt) || ' na indicação de ' || coalesce(r.nome_indicado, '?')
           || coalesce(' (indicada por ' || r.cliente || ')', '');

  elsif p_tipo in ('marcar_google', 'brinde_entregue') then
    begin v_uuid := (a->>'obra_id')::uuid; exception when others then v_uuid := null; end;
    select n.*, o.cliente, o.contrato into r from public.nps n join public.obras o on o.id = n.obra_id where n.obra_id = v_uuid;
    if r.obra_id is null then return jsonb_build_object('erro', 'essa obra não tem resposta da pesquisa (NPS)'); end if;
    if p_tipo = 'marcar_google' then
      if r.avaliou_google_em is not null then
        return jsonb_build_object('erro', 'já está marcado que avaliou no Google em ' || public.isabela_quando(r.avaliou_google_em));
      end if;
      v_args := jsonb_build_object('obra_id', r.obra_id);
      v_desc := r.cliente || coalesce(' (' || r.contrato || ')', '') || ' marcado como quem avaliou a Polaris no Google';
    else
      if r.brinde is null then return jsonb_build_object('erro', 'esse cliente não escolheu brinde'); end if;
      if r.entregue_em is not null then
        return jsonb_build_object('erro', 'o brinde já está marcado como entregue em ' || public.isabela_quando(r.entregue_em));
      end if;
      v_data := coalesce(public.isabela_parse_data(a->>'data'), v_hoje);
      v_args := jsonb_build_object('obra_id', r.obra_id, 'data', v_data);
      v_desc := 'Brinde (' || r.brinde || ') de ' || r.cliente || coalesce(' (' || r.contrato || ')', '')
             || ' marcado como entregue em ' || public.isabela_dia(v_data);
    end if;

  elsif p_tipo = 'aprender' then
    -- uma regra de trabalho que vale para as próximas perguntas; dado de um cliente é anotação na obra
    v_txt := btrim(regexp_replace(coalesce(a->>'licao', a->>'texto', ''), '\s+', ' ', 'g'));
    if length(v_txt) < 15 then
      return jsonb_build_object('erro', 'escreva a lição numa frase completa: o que fazer e quando');
    end if;
    if length(v_txt) > 300 then
      return jsonb_build_object('erro', 'lição longa demais: no máximo 300 letras, uma regra por lição');
    end if;
    select l.id into v_big from public.isabela_licao l
     where l.ativa and public.isabela_norm(l.texto) = public.isabela_norm(v_txt) limit 1;
    if v_big is not null then return jsonb_build_object('erro', 'essa lição já existe (#' || v_big || ')'); end if;
    select count(*) into v_n from public.isabela_licao where ativa;
    if v_n >= v_max then
      return jsonb_build_object('erro', 'já são ' || v_n || ' lições ativas, o limite: para ensinar outra, proponha esquecer uma antes');
    end if;
    v_args := jsonb_build_object('licao', v_txt);
    v_desc := 'Aprender, para as próximas vezes: "' || v_txt || '"';

  elsif p_tipo = 'esquecer' then
    begin v_big := (a->>'licao_id')::bigint; exception when others then v_big := null; end;
    select l.* into r from public.isabela_licao l where l.id = v_big;
    if r.id is null then return jsonb_build_object('erro', 'lição não encontrada: use o número da lista de lições'); end if;
    if not r.ativa then
      return jsonb_build_object('erro', 'essa lição já está desligada desde ' || public.isabela_quando(r.desativada_em));
    end if;
    v_txt := nullif(btrim(coalesce(a->>'motivo', '')), '');
    v_args := jsonb_build_object('licao_id', r.id, 'motivo', v_txt);
    v_desc := 'Esquecer a lição #' || r.id || ': "' || left(r.texto, 200) || '"'
           || coalesce(' (motivo: ' || left(v_txt, 200) || ')', '');

  else
    return jsonb_build_object('erro', 'ação desconhecida: ' || coalesce(p_tipo, ''));
  end if;

  if p_simular then
    return jsonb_build_object('ok', true, 'simulada', true, 'descricao', v_desc);
  end if;
  v_quem := public.equipe_por_fone(p_fone);
  insert into public.isabela_acao (conversa_id, tipo, args, descricao, pedida_por, pedida_fone)
  values (p_conversa, p_tipo, v_args, v_desc, coalesce(v_quem->>'nome', p_fone), p_fone)
  returning id into v_id;
  return jsonb_build_object('ok', true, 'acao_id', v_id, 'descricao', v_desc);
end $f$;


-- 5. Decidir: grava ou desliga a lição, com quem confirmou
create or replace function public.isabela_acao_decidir(p_proposta_msg text, p_decisao text, p_fone text,
                                                        p_msg_id text default null)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  r        record;
  v_membro json;
  v_equipe uuid;
  v_nome   text;
  v_pnome  text;
  v_pode   boolean;
  v_email  text;
  v_quem   text := coalesce(public.aprovacao_grupo_quem(), 'o Vitor e a pós-venda');
  v_res    json;
  v_n      int := 0;
  v_ja     text;
  v_nota   int;
  v_feitas text[] := '{}';
  v_erros  text[] := '{}';
  v_resp   text;
begin
  v_membro := public.equipe_por_fone(p_fone);
  v_equipe := nullif(v_membro->>'id', '')::uuid;
  v_nome := coalesce(v_membro->>'nome', 'número final ' || right(regexp_replace(coalesce(p_fone, ''), '\D', '', 'g'), 4));
  v_pnome := split_part(btrim(v_nome), ' ', 1);
  v_pode := v_equipe is not null and public.aprovacao_grupo_pode(v_equipe);

  if not exists (select 1 from public.isabela_acao where proposta_msg_id = p_proposta_msg) then
    return jsonb_build_object('acao', 'nada');
  end if;
  if not exists (select 1 from public.isabela_acao where proposta_msg_id = p_proposta_msg and status = 'proposta') then
    select string_agg(distinct case status when 'feita' then 'feita' when 'cancelada' then 'cancelada'
                                           when 'expirada' then 'expirou' else status end
                               || coalesce(' por ' || split_part(decidida_por, ' ', 1), '')
                               || coalesce(' às ' || to_char(decidida_em at time zone 'America/Sao_Paulo', 'HH24:MI'), ''), '; ')
      into v_ja from public.isabela_acao where proposta_msg_id = p_proposta_msg;
    return jsonb_build_object('acao', 'ja_decidida',
                              'responder', 'Essa já foi decidida (' || coalesce(v_ja, '?') || '). Nada foi mudado.');
  end if;

  update public.isabela_acao
     set status = 'expirada', decidida_em = now(), decidida_por = v_nome, decidida_msg_id = p_msg_id
   where proposta_msg_id = p_proposta_msg and status = 'proposta' and expira_em < now();
  get diagnostics v_n = row_count;
  if v_n > 0 then
    return jsonb_build_object('acao', 'expirada', 'responder',
      'Essa proposta passou de 2 horas e expirou. Nada foi feito: peça de novo, que eu confiro os dados de agora.');
  end if;

  if p_decisao = 'nao' then
    if not v_pode and not exists (select 1 from public.isabela_acao
                                   where proposta_msg_id = p_proposta_msg
                                     and public.fone_nucleo(pedida_fone) = public.fone_nucleo(p_fone)) then
      return jsonb_build_object('acao', 'sem_permissao',
                                'responder', 'Quem pode cancelar: quem pediu, ' || v_quem || '. Nada foi mudado.');
    end if;
    update public.isabela_acao
       set status = 'cancelada', decidida_em = now(), decidida_por = v_nome, decidida_msg_id = p_msg_id
     where proposta_msg_id = p_proposta_msg and status = 'proposta';
    return jsonb_build_object('acao', 'cancelada', 'responder', 'Combinado, não fiz nada.');
  end if;

  if not v_pode then
    return jsonb_build_object('acao', 'sem_permissao',
                              'responder', 'Quem confirma ações por aqui: ' || v_quem || '. Nada foi feito.');
  end if;
  select e.email into v_email from public.equipe e where e.id = v_equipe;
  if v_email is null or not exists (select 1 from public.usuarios_autorizados u where lower(u.email) = lower(v_email)) then
    return jsonb_build_object('acao', 'sem_acesso',
                              'responder', 'Não achei o seu acesso ao sistema (o e-mail no cadastro da equipe). Nada foi feito.');
  end if;
  perform set_config('request.jwt.claims', jsonb_build_object('email', v_email, 'role', 'authenticated')::text, true);

  for r in select * from public.isabela_acao
            where proposta_msg_id = p_proposta_msg and status = 'proposta' order by id for update
  loop
    begin
      v_res := null;
      if r.tipo = 'anotar_causa' then
        v_res := public.salvar_causa((r.args->>'usina_id')::uuid, r.args->>'causa', r.args->>'nota',
                                     (r.args->>'cliente_avisado')::boolean);
      elsif r.tipo = 'segurar_mensagem' then
        update public.regua_contatos c
           set status = 'pulado',
               bloqueio_motivo = 'segurada no grupo do pós-venda' || coalesce(': ' || nullif(r.args->>'motivo', ''), ''),
               status_aprovacao = case when m.precisa_aprovacao then 'recusada' else c.status_aprovacao end,
               aprovada_em = case when m.precisa_aprovacao then now() else c.aprovada_em end,
               aprovada_por = case when m.precisa_aprovacao then v_nome || ' (grupo do pós-venda)' else c.aprovada_por end
          from public.regua_modelos m
         where c.id = (r.args->>'regua_id')::bigint and m.codigo = c.modelo and c.status = 'pendente';
        get diagnostics v_n = row_count;
        v_res := case when v_n = 1 then json_build_object('ok', true)
                      else json_build_object('erro', 'a mensagem já tinha saído da fila') end;
      elsif r.tipo = 'fechar_espera' then
        v_res := public.atendimento_fechar((r.args->>'espera_id')::bigint, r.args->>'como', r.args->>'obs');
      elsif r.tipo = 'anotar_obra' then
        insert into public.obra_nota (obra_id, tipo, texto, aconteceu_em, criado_por)
        values ((r.args->>'obra_id')::uuid, r.args->>'tipo', r.args->>'texto', (r.args->>'data')::date, v_email);
        v_res := json_build_object('ok', true);
      elsif r.tipo = 'indicacao_telefone' then
        v_res := public.indicacao_telefone((r.args->>'indicacao_id')::bigint, r.args->>'telefone');
      elsif r.tipo = 'aprender' then
        if exists (select 1 from public.isabela_licao l
                    where l.ativa and public.isabela_norm(l.texto) = public.isabela_norm(r.args->>'licao')) then
          v_res := json_build_object('erro', 'essa lição já existe');
        else
          insert into public.isabela_licao (texto, origem_conversa, origem_acao, pedida_por, aprovada_por)
          values (r.args->>'licao', r.conversa_id, r.id, r.pedida_por, v_nome)
          returning json_build_object('ok', true, 'licao_id', id) into v_res;
        end if;
      elsif r.tipo = 'esquecer' then
        update public.isabela_licao
           set ativa = false, desativada_em = now(), desativada_por = v_nome,
               desativada_motivo = nullif(r.args->>'motivo', '')
         where id = (r.args->>'licao_id')::bigint and ativa;
        get diagnostics v_n = row_count;
        v_res := case when v_n = 1 then json_build_object('ok', true)
                      else json_build_object('erro', 'a lição já estava desligada') end;
      elsif r.tipo in ('marcar_google', 'brinde_entregue') then
        select nota into v_nota from public.nps where obra_id = (r.args->>'obra_id')::uuid;
        v_res := public.registrar_nps_manual((r.args->>'obra_id')::uuid, v_nota, null,
                                             r.tipo = 'marcar_google', null, r.tipo = 'brinde_entregue',
                                             case when r.tipo = 'brinde_entregue' then (r.args->>'data')::date
                                                  else (now() at time zone 'America/Sao_Paulo')::date end);
      end if;
      if v_res is null or (v_res::jsonb ? 'erro') then
        update public.isabela_acao
           set status = 'erro', decidida_em = now(), decidida_por = v_nome, decidida_msg_id = p_msg_id,
               resultado = coalesce(v_res::jsonb, '{}'::jsonb)
         where id = r.id;
        v_erros := v_erros || (r.descricao || ': ' || coalesce(v_res::jsonb->>'erro', 'sem resposta'));
      else
        update public.isabela_acao
           set status = 'feita', decidida_em = now(), decidida_por = v_nome, decidida_msg_id = p_msg_id,
               resultado = v_res::jsonb
         where id = r.id;
        v_feitas := v_feitas || r.descricao;
      end if;
    exception when others then
      update public.isabela_acao
         set status = 'erro', decidida_em = now(), decidida_por = v_nome, decidida_msg_id = p_msg_id,
             resultado = jsonb_build_object('erro', sqlerrm)
       where id = r.id;
      v_erros := v_erros || (r.descricao || ': ' || sqlerrm);
    end;
  end loop;

  v_resp := case when cardinality(v_feitas) > 0 then '✅ Feito, ' || v_pnome || E':\n• ' || array_to_string(v_feitas, E'\n• ')
                 else '' end
         || case when cardinality(v_erros) > 0
                 then case when cardinality(v_feitas) > 0 then E'\n' else '' end
                      || E'⚠️ Não consegui:\n• ' || array_to_string(v_erros, E'\n• ')
                 else '' end;
  return jsonb_build_object('acao', 'feita', 'feitas', cardinality(v_feitas), 'erros', cardinality(v_erros),
                            'responder', v_resp);
end $f$;


-- 6. O que faltou para responder
create or replace function public.isabela_lacuna_registrar(p_conversa bigint, p_texto text, p_simular boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_txt text := left(btrim(regexp_replace(coalesce(p_texto, ''), '\s+', ' ', 'g')), 500);
  v_id  bigint;
begin
  if length(v_txt) < 8 then return jsonb_build_object('erro', 'diga em uma frase o que faltou'); end if;
  if p_simular then return jsonb_build_object('ok', true, 'simulada', true); end if;
  select id into v_id from public.isabela_lacuna where conversa_id = p_conversa and o_que_faltou = v_txt;
  if v_id is null then
    insert into public.isabela_lacuna (conversa_id, o_que_faltou) values (p_conversa, v_txt) returning id into v_id;
  end if;
  return jsonb_build_object('ok', true, 'lacuna_id', v_id);
end $f$;

-- 7. Permissões: as funções novas e trocadas, só o service_role (como as outras da Isabela)
do $g$
declare f record;
begin
  for f in select p.oid::regprocedure as sig
             from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public'
              and p.proname in ('isabela_grupo_contexto', 'isabela_acao_propor', 'isabela_acao_decidir',
                                'isabela_lacuna_registrar')
  loop
    execute format('revoke execute on function %s from public', f.sig);
    execute format('revoke execute on function %s from anon', f.sig);
    execute format('revoke execute on function %s from authenticated', f.sig);
    execute format('grant execute on function %s to service_role', f.sig);
  end loop;
end $g$;
