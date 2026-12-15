-- O Wi-Fi da obra, parte 5 (15/12): a senha da Growatt e a resposta do Wi-Fi fora da escada.
--
-- 1. A senha. Vitor, 15/12: "o Grovet, eu descobri que a senha, se tiver caractere especial, não
--    funciona também ... Num teste no campo, acabou acontecendo isso". A regra da senha (só letras e
--    números) valia para Solis e GoodWe; passa a valer também para Growatt e para a marca não lida
--    (a regra mais rígida). A senha nunca é pedida nem gravada: o sistema só avisa.
--      - a explicação do nome que não serve já dizia "nome e senha só com letras e números" quando a
--        regra vale (wifi_texto_cliente): agora vale para a Growatt também;
--      - o nome que serve, numa marca com a regra da senha: em vez de só a reação ✅, o cliente lê uma
--        vez (wifi_texto_senha) que a senha também tem de ser só letras e números. Sai sozinho, pela
--        mesma chave da explicação (wifi_aviso_auto_ativo), e não repete (obra_wifi.senha_avisada_em);
--        quem já recebeu a explicação do nome não recebe (ela já falou da senha);
--      - a véspera ganha a linha da senha (wifi_vespera), e a linha da equipe (agenda, página do
--        instalador) diz "senha só letras e números" (wifi_linha_equipe), pela coluna
--        obra_wifi.regra_senha, gravada com o nome.
--    Sem a marca no card, o texto não afirma: "na senha, o mais seguro também é só letras e números".
--
-- 2. A escada da Isabela. A resposta do cliente com o nome da rede é mensagem de cliente sem resposta
--    de gente da equipe: a escada avisaria o vendedor depois de 1 hora útil, e à noite a Isabela diria
--    "Recebemos sua mensagem! ... amanhã alguém retoma". Quando a wifi-resposta tratou a mensagem (gravou
--    o nome, ou avisou a equipe de "sem internet" ou do pedido de ligação) e ela não fala de outro
--    assunto, a mensagem ganha metodo = 'wifi' (wifi_resposta_tratada), como as do aceite, da pesquisa
--    e da autorização, e a escada não a conta (atendimento_candidatos). O método de antes fica no
--    histórico (obra_wifi_hist, evento 'resposta'). Mensagem que a wifi-resposta não tratou, ou que
--    traz outro assunto, segue com a escada como antes.
--
-- Aplicada em 15/12 em duas partes (wifi_da_obra_parte5_regra_senha e wifi_da_obra_parte5_funcoes): a
-- wifi_conferir e a atendimento_candidatos pela troca conferida de um trecho só (o trecho tem de aparecer
-- uma vez) na definição que estava no banco. Conferido pelo md5 do corpo de cada função contra este
-- arquivo aplicado num Postgres local: iguais. A wifi_conferir no banco não guarda os comentários de
-- dentro da função (desde a parte 1); sem eles, o md5 é o mesmo.

-- ---------------------------------------------------------------------------------------------
-- 1. As colunas

alter table public.obra_wifi add column if not exists regra_senha boolean;      -- a senha também só letras e números
alter table public.obra_wifi add column if not exists senha_avisada_em timestamptz; -- o aviso da senha ao cliente

-- ---------------------------------------------------------------------------------------------
-- 2. A regra do nome, com a senha da Growatt e da marca não lida

-- A regra do nome (a mesma do conferidor da proposta de 15/12):
--   todas as marcas: até 32 bytes; sem acento, ç, emoji ou símbolo; e não a rede de 5 GHz;
--   Growatt, Hoymiles e marca não lida (a regra mais rígida): também sem espaço, hífen ou sublinhado;
--   as outras: o espaço é só atenção para a equipe (a marca não proíbe; a regra segura é sem).
-- A senha (regra_senha): só letras e números na Solis, GoodWe e Growatt (Vitor, 15/12: no campo, a
-- Growatt não conectou com símbolo na senha) e na marca não lida (a regra mais rígida).
-- Diferente do conferidor da página: letra de outro alfabeto (grega, cirílica) conta como símbolo.
create or replace function public.wifi_conferir(p_nome text, p_marcas text[])
returns jsonb language plpgsql immutable set search_path to 'public' as $$
declare
  v text := btrim(coalesce(p_nome, ''));
  rig boolean := coalesce(array_length(p_marcas, 1), 0) = 0 or p_marcas && array['growatt', 'hoymiles'];
  -- emoji e pictogramas, pelo número de cada caractere (U+1F000–1FAFF, setas, símbolos técnicos,
  -- círculos, formas e dingbats, setas suplementares, U+2B00–2BFF, 〰 〽 ㊗ ㊙, o seletor de emoji,
  -- o ZWJ, o keycap e © ® ™). chr() e não \u: o \u com 4 dígitos vira o caractere no envio (armadilha 64)
  emo constant text := '[' || chr(126976) || '-' || chr(129791) || chr(8592) || '-' || chr(8703)
    || chr(8960) || '-' || chr(9215) || chr(9312) || '-' || chr(9471) || chr(9632) || '-' || chr(10175)
    || chr(10496) || '-' || chr(10623) || chr(11008) || '-' || chr(11263) || chr(12336) || chr(12349)
    || chr(12951) || chr(12953) || chr(65039) || chr(8205) || chr(8419) || chr(169) || chr(174) || chr(8482) || ']';
  prob text[] := '{}'; aten text[] := '{}';
  sobra text; simbolos text := ''; c text; sug text;
  eq text[] := '{}'; cli text[] := '{}';
begin
  if v = '' then return jsonb_build_object('situacao', null); end if;
  if octet_length(v) > 32 then prob := prob || 'longo'::text; end if;
  if v ~ '[çÇ]' then prob := prob || 'cedilha'::text; end if;
  if regexp_replace(v, '[çÇ]', '', 'g') ~ '[À-ÖØ-öø-ÿĀ-ſ]' then prob := prob || 'acento'::text; end if;
  if v ~ emo then prob := prob || 'emoji'::text; end if;
  -- o que sobra depois das letras sem acento, números, espaço, _ e -, acentos e emoji é símbolo
  sobra := regexp_replace(regexp_replace(v, emo, '', 'g'), '[A-Za-z0-9 _çÇÀ-ÖØ-öø-ÿĀ-ſ-]', '', 'g');
  if sobra <> '' then
    prob := prob || 'simbolo'::text;
    for c in select distinct ch from regexp_split_to_table(sobra, '') ch loop
      if length(simbolos) < 12 then simbolos := simbolos || case when simbolos = '' then '' else ' ' end || c; end if;
    end loop;
  end if;
  if v ~* '(^|[^0-9])5 ?g(hz)?([^a-z]|$)' then prob := prob || '5ghz'::text; end if;
  if rig then
    if v ~ '\s' then prob := prob || 'espaco'::text; end if;
    if v ~ '-' then prob := prob || 'hifen'::text; end if;
    if v ~ '_' then prob := prob || 'sublinhado'::text; end if;
  elsif v ~ '\s' then
    aten := aten || 'espaco'::text;
  end if;

  -- as frases: a do cliente ("o nome tem acento e emoji") e a da equipe ("tem acento e emoji, e
  -- parece a rede de 5 GHz")
  if 'acento' = any(prob) then cli := cli || 'acento'::text; end if;
  if 'cedilha' = any(prob) then cli := cli || 'ç'::text; end if;
  if 'emoji' = any(prob) then cli := cli || 'emoji'::text; end if;
  if 'simbolo' = any(prob) then cli := cli || ('símbolo (' || simbolos || ')'); end if;
  if 'espaco' = any(prob) then cli := cli || 'espaço'::text; end if;
  if 'hifen' = any(prob) then cli := cli || 'hífen'::text; end if;
  if 'sublinhado' = any(prob) then cli := cli || 'sublinhado (_)'::text; end if;
  if array_length(cli, 1) > 0 then eq := eq || ('tem ' || public.lista_pt(cli)); end if;
  if 'longo' = any(prob) then eq := eq || 'passa de 32 bytes'::text; end if;
  if '5ghz' = any(prob) then eq := eq || 'parece a rede de 5 GHz'::text; end if;

  -- um nome que serve: o mesmo, só com letras sem acento e números
  sug := regexp_replace(translate(v, 'áàâãäåéèêëíìîïóòôõöúùûüçñýÿÁÀÂÃÄÅÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑÝ',
                                     'aaaaaaeeeeiiiiooooouuuucnyyAAAAAAEEEEIIIIOOOOOUUUUCNY'), '[^A-Za-z0-9]', '', 'g');
  sug := left(sug, 24);
  if length(sug) < 4 then sug := 'Casa2026'; end if;

  return jsonb_build_object(
    'situacao', case when array_length(prob, 1) > 0 then 'nao_serve' when array_length(aten, 1) > 0 then 'atencao' else 'ok' end,
    'problemas', to_jsonb(prob),
    'atencoes', to_jsonb(aten),
    'rigida', rig,
    'regra', case when coalesce(array_length(p_marcas, 1), 0) = 0 then 'marca não lida: a regra mais rígida'
                  else 'a regra da ' || public.inversor_marcas_texto(p_marcas) end,
    'motivo', case when array_length(prob, 1) > 0 then public.lista_pt(eq)
                   when array_length(aten, 1) > 0 then
                     'tem espaço (a ' || public.inversor_marcas_texto(p_marcas) || ' aceita, mas a regra segura é sem; se não conectar, é isso)'
              end,
    'frase_cliente', case when array_length(cli, 1) > 0 then public.lista_pt(cli) end,
    'so_5ghz', prob = array['5ghz'],
    'sugestao', case when prob = array['5ghz'] then null else sug end,
    'regra_senha', coalesce(array_length(p_marcas, 1), 0) = 0 or p_marcas && array['solis', 'goodwe', 'growatt']
  );
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- 3. O aviso da senha, quando o nome serve (sai uma vez, pela chave wifi_aviso_auto_ativo)

create or replace function public.wifi_texto_senha(p_obra uuid, p_nome text default null)
returns text language plpgsql stable security definer set search_path to 'public' as $$
declare o record; w record; r jsonb; v_nome text; v_marcas text[]; v_chamar text; v_sem_marca boolean;
begin
  select * into o from obras where id = p_obra;
  if o is null or coalesce(o.trilha, 'padrao') <> 'padrao' then return null; end if;
  select * into w from obra_wifi where obra_id = p_obra;
  v_nome := coalesce(p_nome, w.nome);
  if v_nome is null then return null; end if;
  v_marcas := public.inversor_marcas(o.inversor_descricao);
  r := public.wifi_conferir(v_nome, v_marcas);
  if coalesce(r->>'situacao', '') not in ('ok', 'atencao') or not coalesce((r->>'regra_senha')::boolean, false) then
    return null;
  end if;
  v_chamar := public.obra_chamar(p_obra);
  v_sem_marca := coalesce(array_length(v_marcas, 1), 0) = 0;
  return '✅ *' || coalesce(v_chamar || ', a', 'A') || ' rede «' || v_nome || '» serve para o inversor.*' || E'\n'
    || case when v_sem_marca then 'Só um cuidado: na senha, o mais seguro também é só letras e números. '
                             || 'Se a sua tiver símbolo (@, #, !, -), vale trocar antes da instalação ou avisar aqui que a gente ajuda. '
            else 'Só um cuidado: a senha também precisa ser só letras e números. '
                 || 'Se a sua tiver símbolo (@, #, !, -), troque antes da instalação ou avise aqui que a gente ajuda. ' end
    || 'Não precisa mandar a senha.' || E'\n'
    || '*Equipe Polaris Energia Solar* ☀️';
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- 4. A linha da equipe (agenda da véspera, página do instalador) diz a regra da senha

create or replace function public.wifi_linha_equipe(p_obra uuid)
returns text language sql stable security definer set search_path to 'public' as $$
  select case
    when w.situacao = 'ok' then '📶 Wi-Fi: ' || w.nome || ' ✅'
                                || case when coalesce(w.regra_senha, false) then ' · senha só letras e números' else '' end
    when w.situacao = 'atencao' then '📶 Wi-Fi: ' || w.nome || ' ⚠️ ' || coalesce(w.motivo, '')
                                || case when coalesce(w.regra_senha, false) then ' · senha só letras e números' else '' end
    when w.situacao = 'nao_serve' then '📶 Wi-Fi: «' || w.nome || '» ❌ ' || coalesce(w.motivo, 'não serve')
                                     || case when w.cliente_avisado_em is not null then ' (o cliente foi avisado)' else '' end
    when w.situacao = 'sem_internet' then '📶 Wi-Fi: o cliente disse que não tem internet no local'
    when w.pedido_em is not null then '📶 Wi-Fi: o cliente não mandou o nome'
    else '📶 Wi-Fi: não perguntado ao cliente'
  end
  from obras o left join obra_wifi w on w.obra_id = o.id
  where o.id = p_obra and coalesce(o.trilha, 'padrao') = 'padrao';
$$;

-- ---------------------------------------------------------------------------------------------
-- 5. Gravar o nome: guarda a regra da senha e devolve o aviso da senha

create or replace function public.obra_wifi_registrar(p_obra uuid, p_nome text, p_origem text,
  p_mensagem bigint default null, p_por text default null, p_simular boolean default false)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare o record; w record; r jsonb; v_nome text := btrim(coalesce(p_nome, '')); v_marcas text[];
  v_mudou boolean; v_explicar boolean; v_senha boolean; v_regra_senha boolean;
begin
  select * into o from obras where id = p_obra;
  if o is null then return jsonb_build_object('ok', false, 'erro', 'obra não encontrada'); end if;
  if v_nome = '' then return jsonb_build_object('ok', false, 'erro', 'nome vazio'); end if;
  if length(v_nome) > 64 then return jsonb_build_object('ok', false, 'erro', 'nome longo demais para ser de rede'); end if;
  v_marcas := public.inversor_marcas(o.inversor_descricao);
  r := public.wifi_conferir(v_nome, v_marcas);
  v_regra_senha := coalesce((r->>'regra_senha')::boolean, false);
  if not p_simular then
    insert into obra_wifi (obra_id) values (p_obra) on conflict (obra_id) do nothing;
  end if;
  select * into w from obra_wifi where obra_id = p_obra for update;
  v_mudou := w.nome is distinct from v_nome or w.situacao is distinct from r->>'situacao';
  v_explicar := v_mudou and r->>'situacao' = 'nao_serve' and p_origem = 'cliente'
                and w.cliente_avisado_nome is distinct from v_nome;
  -- a senha: o nome serve, a marca tem a regra da senha, veio do cliente, e ninguém falou da senha com
  -- ele ainda (nem este aviso, nem a explicação do nome que não servia, que já diz "nome e senha")
  v_senha := v_mudou and r->>'situacao' in ('ok', 'atencao') and p_origem = 'cliente' and v_regra_senha
             and w.senha_avisada_em is null and w.cliente_avisado_em is null;
  if not p_simular and v_mudou then
    update obra_wifi set nome = v_nome, situacao = r->>'situacao', motivo = r->>'motivo',
      problemas = array(select jsonb_array_elements_text(r->'problemas')), marcas = v_marcas,
      regra_senha = v_regra_senha,
      informado_em = now(), informado_por = coalesce(p_por, p_origem), mensagem_id = p_mensagem,
      sem_internet_em = null, atualizado_em = now()
    where obra_id = p_obra;
    insert into obra_wifi_hist (obra_id, evento, nome, situacao, motivo, origem, mensagem_id, detalhe, criado_por)
      values (p_obra, 'nome', v_nome, r->>'situacao', r->>'motivo', p_origem, p_mensagem, r, coalesce(p_por, p_origem));
  end if;
  return jsonb_build_object('ok', true, 'mudou', v_mudou, 'simulado', p_simular,
    'nome', v_nome, 'situacao', r->>'situacao', 'motivo', r->>'motivo', 'regra', r->>'regra',
    'marcas', to_jsonb(v_marcas), 'sugestao', r->>'sugestao', 'explicar', v_explicar,
    'regra_senha', v_regra_senha,
    'texto_cliente', case when r->>'situacao' = 'nao_serve' then public.wifi_texto_cliente(p_obra, v_nome) end,
    'texto_senha', case when v_senha then public.wifi_texto_senha(p_obra, v_nome) end);
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- 6. Os eventos: mais "senha" (reserva o aviso antes de mandar: duas mensagens ao mesmo tempo não
--    mandam dois) e "senha_falhou" (a Z-API recusou: solta a reserva)

create or replace function public.obra_wifi_evento(p_obra uuid, p_evento text, p_mensagem bigint default null,
  p_detalhe jsonb default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare w record;
begin
  insert into obra_wifi (obra_id) values (p_obra) on conflict (obra_id) do nothing;
  select * into w from obra_wifi where obra_id = p_obra for update;
  if p_evento = 'explicacao' then
    update obra_wifi set cliente_avisado_em = now(), cliente_avisado_nome = w.nome, atualizado_em = now() where obra_id = p_obra;
  elsif p_evento = 'aviso_equipe' then
    update obra_wifi set equipe_avisada_em = now(), atualizado_em = now() where obra_id = p_obra;
  elsif p_evento = 'ligacao' then
    if w.ligacao_pedida_em > now() - interval '20 hours' then
      return jsonb_build_object('ok', true, 'repetido', true);
    end if;
    update obra_wifi set ligacao_pedida_em = now(), atualizado_em = now() where obra_id = p_obra;
  elsif p_evento = 'sem_internet' then
    if w.situacao = 'sem_internet' then return jsonb_build_object('ok', true, 'repetido', true); end if;
    update obra_wifi set situacao = 'sem_internet', motivo = 'o cliente disse que não tem internet no local',
      sem_internet_em = now(), informado_em = now(), informado_por = 'cliente', mensagem_id = p_mensagem,
      atualizado_em = now() where obra_id = p_obra;
  elsif p_evento = 'senha' then
    if w.senha_avisada_em is not null then return jsonb_build_object('ok', true, 'repetido', true); end if;
    update obra_wifi set senha_avisada_em = now(), atualizado_em = now() where obra_id = p_obra;
  elsif p_evento = 'senha_falhou' then
    update obra_wifi set senha_avisada_em = null, atualizado_em = now() where obra_id = p_obra;
  else
    return jsonb_build_object('ok', false, 'erro', 'evento desconhecido');
  end if;
  insert into obra_wifi_hist (obra_id, evento, nome, situacao, origem, mensagem_id, detalhe, criado_por)
    values (p_obra, p_evento, w.nome, case when p_evento = 'sem_internet' then 'sem_internet' else w.situacao end,
            'sistema', p_mensagem, p_detalhe, 'wifi-resposta');
  return jsonb_build_object('ok', true, 'repetido', false);
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- 7. A resposta tratada sai da escada da Isabela

-- A wifi-resposta chama quando tratou a mensagem (gravou o nome, ou avisou a equipe) e ela não fala de
-- outro assunto. Não mexe em mensagem da equipe nem nas que já têm tratamento próprio (aceite,
-- autorização, pesquisa).
create or replace function public.wifi_resposta_tratada(p_mensagem bigint, p_motivo text default null,
  p_simular boolean default false)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare m record;
begin
  select id, obra_id, metodo, da_equipe, remetente_nome into m from mensagens_recebidas where id = p_mensagem;
  if m.id is null or m.obra_id is null then return jsonb_build_object('ok', false, 'erro', 'mensagem sem obra'); end if;
  if coalesce(m.da_equipe, false) or m.remetente_nome = 'Sistema/Polaris' then
    return jsonb_build_object('ok', false, 'erro', 'mensagem da equipe');
  end if;
  if coalesce(m.metodo, '') in ('aceite', 'optin', 'nps', 'equipe', 'wifi') then
    return jsonb_build_object('ok', true, 'mudou', false, 'metodo', m.metodo);
  end if;
  if not p_simular then
    update mensagens_recebidas set metodo = 'wifi' where id = p_mensagem;
    insert into obra_wifi_hist (obra_id, evento, origem, mensagem_id, detalhe, criado_por)
      values (m.obra_id, 'resposta', 'sistema', p_mensagem,
              jsonb_build_object('metodo_antes', m.metodo, 'motivo', p_motivo), 'wifi-resposta');
  end if;
  return jsonb_build_object('ok', true, 'mudou', true, 'metodo_antes', m.metodo, 'simulado', p_simular);
end;
$$;

create or replace function public.atendimento_candidatos(p_agora timestamptz default now(), p_desde_min timestamptz default null)
 returns json
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  with m as (
    select mr.id, mr.obra_id, mr.grupo_id as chat, mr.recebida_em, coalesce(mr.da_equipe, false) as eq, mr.contexto,
           mr.tipo, mr.metodo, coalesce(mr.transcricao, mr.texto) as conteudo, mr.remetente_nome
    from mensagens_recebidas mr
    where mr.recebida_em <= p_agora and mr.recebida_em > p_agora - interval '7 days'
  ), ult_eq as (
    -- a última resposta de GENTE da equipe em cada conversa: o grupo ou o privado da
    -- Isabela (02/12). Responder numa não fecha a espera da outra.
    select obra_id, chat, max(recebida_em) as em,
           (array_agg(remetente_nome order by recebida_em desc))[1] as quem
    from m where eq and coalesce(contexto, '') <> 'automatica'
    group by obra_id, chat
  ), ult_eq_obra as (
    select obra_id, max(em) as em, (array_agg(quem order by em desc))[1] as quem
    from ult_eq group by obra_id
  ), pend as (
    select m.obra_id, min(m.recebida_em) as desde, max(m.recebida_em) as ultima, count(*) as n,
           (array_agg(left(m.conteudo, 160) order by m.recebida_em desc))[1] as trecho,
           (array_agg(m.chat order by m.recebida_em desc))[1] as chat
    from m left join ult_eq u on u.obra_id = m.obra_id and u.chat = m.chat
    where not m.eq
      and m.recebida_em > coalesce(u.em, '-infinity'::timestamptz)
      -- o corte vale por mensagem (16/10): recado antigo sem resposta não esconde o novo
      and (p_desde_min is null or m.recebida_em >= p_desde_min)
      and m.tipo not in ('reacao', 'figurinha', 'outro')
      and coalesce(m.contexto, '') not in ('nps', 'autorizacao', 'sair', 'aceite_relatorio', 'automatica')
      -- 'wifi' (15/12): a resposta com o nome da rede, já tratada pela wifi-resposta
      and coalesce(m.metodo, '') not in ('aceite', 'optin', 'nps', 'wifi')
      and (m.tipo in ('imagem', 'documento', 'video', 'audio') or not public.msg_trivial(m.conteudo))
    group by m.obra_id
  )
  select coalesce(json_agg(json_build_object(
      'obra_id', o.id, 'cliente', o.cliente, 'contrato', o.contrato,
      -- onde o cliente escreveu por último: o grupo, ou o privado da Isabela (o telefone)
      'grupo', p.chat, 'privado', p.chat not like '%-group',
      'vendedor_id', o.vendedor_id, 'trilha', coalesce(o.trilha, 'padrao'), 'etapa', o.etapa_numero,
      'desde', p.desde, 'ultima', p.ultima, 'msgs', p.n, 'trecho', p.trecho,
      'ult_equipe_em', u.em, 'ult_equipe_quem', u.quem,
      'min_uteis', public.minutos_uteis(p.desde, p_agora),
      'min_corridos', floor(extract(epoch from (p_agora - p.desde)) / 60)::int
    ) order by p.desde), '[]'::json)
  from pend p
  join obras o on o.id = p.obra_id
  left join ult_eq_obra u on u.obra_id = p.obra_id
  where o.optout_em is null;
$function$;

-- ---------------------------------------------------------------------------------------------
-- 8. A véspera: a linha da senha quando a rede serve

create or replace function public.wifi_vespera(p_obra uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare o record; w record; r jsonb; v_frase text; v_marcas text[]; v_senha jsonb := '{}'::jsonb;
begin
  select * into o from obras where id = p_obra;
  if o is null or coalesce(o.trilha, 'padrao') <> 'padrao' then return null; end if;
  select * into w from obra_wifi where obra_id = p_obra;
  v_marcas := public.inversor_marcas(o.inversor_descricao);
  if w.situacao in ('ok', 'atencao') and coalesce((public.wifi_conferir(w.nome, v_marcas)->>'regra_senha')::boolean, false) then
    v_senha := jsonb_build_object('linha', case when coalesce(array_length(v_marcas, 1), 0) = 0
      then '🔑 Na senha, o mais seguro também é só letras e números: se tiver símbolo, troque ou avise aqui hoje.'
      else '🔑 A senha também precisa ser só letras e números: se tiver símbolo, troque ou avise aqui hoje.' end);
  end if;
  if w.situacao = 'ok' then
    return jsonb_build_object('sufixo', ', e tenha à mão a senha da rede *' || w.nome || '* ✅') || v_senha;
  elsif w.situacao = 'atencao' then
    return jsonb_build_object('sufixo', ', e tenha à mão a senha da rede *' || w.nome || '*.') || v_senha;
  elsif w.situacao = 'sem_internet' then
    return '{}'::jsonb;
  elsif w.situacao = 'nao_serve' and w.nome is not null then
    r := public.wifi_conferir(w.nome, v_marcas);
    if coalesce((r->>'so_5ghz')::boolean, false) then
      return jsonb_build_object('linha', '📶 A rede «' || w.nome || '» parece ser a de 5 GHz, e o inversor só conecta na de 2,4 GHz: responda só o nome da outra.');
    end if;
    v_frase := case when r->>'frase_cliente' is not null then 'o nome tem ' || (r->>'frase_cliente')
                    when 'longo' = any(array(select jsonb_array_elements_text(r->'problemas'))) then 'o nome é longo demais'
               end;
    return jsonb_build_object('linha', '📶 A rede «' || w.nome || '» '
      || case when coalesce(array_length(v_marcas, 1), 0) = 0
                   and coalesce(public.wifi_conferir(w.nome, array['huawei'])->>'situacao', '') <> 'nao_serve'
              then 'pode não servir' else 'não serve' end
      || ' para o inversor' || coalesce(': ' || v_frase, '') || '. Se já criou outra, responda só o nome dela.');
  end if;
  return jsonb_build_object('linha', '📶 Falta o nome da rede Wi-Fi da casa: responda só o nome, do jeito que aparece no celular.');
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- 9. Quem chama (armadilha 10): só o service_role. create or replace mantém a ACL das que já
--    existiam; os revokes de novo, por garantia. A atendimento_candidatos fica como estava (a ACL dela
--    tem authenticated desde antes, e o create or replace não mexe).

do $$
declare f text;
begin
  foreach f in array array[
    'public.wifi_conferir(text, text[])', 'public.wifi_texto_senha(uuid, text)', 'public.wifi_linha_equipe(uuid)',
    'public.obra_wifi_registrar(uuid, text, text, bigint, text, boolean)',
    'public.obra_wifi_evento(uuid, text, bigint, jsonb)', 'public.wifi_resposta_tratada(bigint, text, boolean)',
    'public.wifi_vespera(uuid)']
  loop
    execute format('revoke execute on function %s from public', f);
    execute format('revoke execute on function %s from anon', f);
    execute format('revoke execute on function %s from authenticated', f);
  end loop;
end $$;
