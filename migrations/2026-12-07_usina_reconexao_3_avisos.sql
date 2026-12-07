-- Usina sem internet: 3 avisos automáticos ao cliente, um por semana, sem aprovação (Vitor, 07/12:
-- "vamos criar uma regra de 3 avisos uma por semana bem amigável para o cliente colocar no wifi ou
-- solicitar ajuda para nós; na 3ª avisamos caso o sistema dele acontecer algum alerta ou erro não
-- vamos saber e não poderemos avisar e a pessoa vai ser afetada sem geração. De forma automatizada
-- sem precisar ficar aprovando toda hora").
--
-- É exceção à regra 3.5 (nada sai sem aprovação), decidida pelo Vitor, com texto fixo e chave
-- própria (`usina_reconexao_ativa`). Até aqui, a IA escrevia um aviso de internet por queda e ele
-- esperava aprovação; das 49 escritas até 04/11, 29 foram recusadas à mão.
--
-- Como funciona:
--   * usina_reconexao_fila(simular): roda nos dias úteis às 10h25 (cron `usina-reconexao`, com a
--     trava de feriado). Para cada usina que o SolarView diz "datalogger offline" há 48 h ou mais
--     (`usina_aviso_horas_sem_comunicar`), de obra ligada e não cancelada, conta os avisos de
--     internet ENVIADOS nesta queda (o `usina_wifi` da IA conta como o 1º) e põe na régua o
--     próximo: o 1º com 48 h, o 2º e o 3º com `usina_reconexao_intervalo_dias` (7) depois do
--     anterior. Depois do 3º, para: é a equipe que liga. Aviso desta queda ainda na fila (inclusive
--     o da IA já aprovado) faz esperar. Uma mensagem por obra por dia. Sem grupo, opt-out ou
--     "pediu para sair?" não entra (regua_bloqueio).
--   * O texto é fixo (regua_modelos usina_wifi_1, _2 e _3), sem número nenhum além da data, e
--     sai às 17h com o resto da régua, com a assinatura que o webhook lê como automática.
--   * {desde} é o começo da queda. Quando a primeira leitura offline veio depois de um buraco de
--     mais de 24 h nas leituras (o nosso sistema parado de 24/11 a 02/12, armadilha 50), o começo
--     real é desconhecido: vale o dia seguinte ao último dia com geração, se for depois da última
--     leitura boa. Sem isso, as 7 usinas de 25/11 leriam "desde 02/12".
--   * A IA para de escrever aviso de internet (usina_aviso_cliente devolve `pula` com a chave
--     ligada); o aviso de usina PARADA (operando e sem gerar) continua com a IA e com aprovação.
--   * regua_usina_resolvidos tira da fila o aviso automático quando a usina volta a comunicar ou a
--     obra deixa de estar ligada (09h20, 13h20, 16h20 e antes do disparo das 17h).

insert into public.config (chave, valor) values
  ('usina_reconexao_ativa', '1'),
  ('usina_reconexao_intervalo_dias', '7'),
  ('usina_reconexao_max', '3')
on conflict (chave) do nothing;

insert into public.regua_modelos
  (codigo, nome, icone, dia, tipo, condicao, texto, ativo, ordem, janela_dias,
   precisa_aprovacao, gerado_por_ia, repetivel, envio_proprio)
values
  ('usina_wifi_1', 'Usina sem internet — 1º aviso (automático)', '📶', 0, 'da', 'sempre',
   E'📶 *{nome}, {usina_frase} está sem internet desde {desde}.*\n\nSem essa conexão, a gente não consegue acompanhar a geração dela por aqui. Isso costuma acontecer quando o Wi-Fi troca de senha, o roteador é trocado ou fica desligado.\n\nConsegue dar uma olhada no roteador? Se precisar de ajuda para reconectar o inversor, é só responder aqui que a nossa equipe te orienta. 😊\n\n*Equipe Polaris Energia Solar* ☀️',
   true, 92, 7, false, false, true, false),
  ('usina_wifi_2', 'Usina sem internet — 2º aviso (automático)', '📶', 0, 'da', 'sempre',
   E'📶 *{nome}, passando para lembrar: {usina_frase} continua sem internet desde {desde}.*\n\nPor isso, seguimos sem conseguir acompanhar a geração dela. Vale conferir se o roteador perto do inversor está ligado e com a mesma senha de antes.\n\nSe preferir, responda aqui que a gente te ajuda a reconectar, passo a passo. 🙂\n\n*Equipe Polaris Energia Solar* ☀️',
   true, 92, 7, false, false, true, false),
  ('usina_wifi_3', 'Usina sem internet — 3º aviso (automático)', '⚠️', 0, 'da', 'sempre',
   E'⚠️ *{nome}, {usina_frase} segue sem internet desde {desde}.*\n\nQueremos te avisar com cuidado: sem essa conexão, se o sistema apresentar algum alerta ou erro, nós não ficamos sabendo e não conseguimos te avisar. A usina pode ficar parada, sem gerar, e isso só apareceria na conta de luz.\n\nPara evitar, reconecte o Wi-Fi do inversor ou responda aqui que a nossa equipe te ajuda. Estamos à disposição! 🤝\n\n*Equipe Polaris Energia Solar* ☀️',
   true, 92, 7, false, false, true, false)
on conflict (codigo) do nothing;

create or replace function public.usina_reconexao_fila(p_simular boolean default true)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ativa  boolean := coalesce((select valor from config where chave = 'usina_reconexao_ativa'), '0') = '1';
  v_horas  int := coalesce((select nullif(valor, '')::int from config where chave = 'usina_aviso_horas_sem_comunicar'), 48);
  v_interv int := coalesce((select nullif(valor, '')::int from config where chave = 'usina_reconexao_intervalo_dias'), 7);
  v_max    int := coalesce((select nullif(valor, '')::int from config where chave = 'usina_reconexao_max'), 3);
  v_hoje   date := (now() at time zone 'America/Sao_Paulo')::date;
  r record; q jsonb; v_desde timestamptz; v_prev timestamptz; v_ult_ger date; v_desde_dia date;
  v_pend record; v_env int; v_ult timestamptz; v_etapa int; v_modelo text; v_texto text;
  v_frase text; v_n_usinas int; v_bloq text; v_id bigint;
  v_obras uuid[] := '{}'; v_itens jsonb := '[]'; v_pula jsonb := '[]';
begin
  if not v_ativa and not p_simular then
    return jsonb_build_object('ok', true, 'desligada', true);
  end if;

  for r in
    select u.id as usina_id, coalesce(nullif(trim(u.apelido_cliente), ''), u.apelido) as nome_usina,
           o.id as obra_id, o.cliente, o.contrato
      from usinas u
      join obra_usina ou on ou.usina_id = u.id and ou.saiu_em is null
      join obras o on o.id = ou.obra_id
     where u.ativa and u.status_atual ilike '%offline%' and o.cancelada_em is null
     order by o.contrato nulls last, u.id
  loop
    if r.obra_id = any(v_obras) then continue; end if;   -- uma mensagem por obra por dia

    if not coalesce(public.obra_ativa(r.obra_id), false) then
      v_pula := v_pula || jsonb_build_object('cliente', r.cliente, 'motivo', 'a obra ainda não foi ligada');
      continue;
    end if;

    q := public.usina_queda_atual(r.usina_id);
    if not coalesce((q->>'sem_comunicar')::boolean, false) then
      v_pula := v_pula || jsonb_build_object('cliente', r.cliente, 'motivo', 'o SolarView voltou a falar com o inversor');
      continue;
    end if;
    if coalesce((q->>'horas')::int, 0) < v_horas then
      v_pula := v_pula || jsonb_build_object('cliente', r.cliente,
        'motivo', 'sem comunicar há ' || coalesce(q->>'horas', '?') || ' h; o 1º aviso sai com ' || v_horas || ' h');
      continue;
    end if;
    v_desde := (q->>'desde')::timestamptz;

    -- aviso desta queda ainda na fila (o da IA aprovado, ou um automático): espera ele sair
    select c.id, c.modelo into v_pend from regua_contatos c
     where c.usina_id = r.usina_id and c.status = 'pendente'
       and c.modelo in ('usina_wifi', 'usina_wifi_1', 'usina_wifi_2', 'usina_wifi_3')
       and c.criado_em >= v_desde
     order by c.id desc limit 1;
    if found then
      v_pula := v_pula || jsonb_build_object('cliente', r.cliente, 'motivo', 'já tem aviso na fila (contato ' || v_pend.id || ')');
      continue;
    end if;

    select count(*), max(c.enviado_em) into v_env, v_ult from regua_contatos c
     where c.usina_id = r.usina_id and c.status = 'enviado'
       and c.modelo in ('usina_wifi', 'usina_wifi_1', 'usina_wifi_2', 'usina_wifi_3')
       and c.enviado_em >= v_desde;
    if v_env >= v_max then
      v_pula := v_pula || jsonb_build_object('cliente', r.cliente,
        'motivo', 'já recebeu ' || v_env || ' avisos nesta queda: agora é a equipe que liga');
      continue;
    end if;
    if v_env > 0 and v_ult > now() - make_interval(days => v_interv) then
      v_pula := v_pula || jsonb_build_object('cliente', r.cliente,
        'motivo', 'o aviso anterior saiu em ' || to_char(v_ult at time zone 'America/Sao_Paulo', 'DD/MM')
                  || '; o próximo sai a partir de ' || to_char((v_ult + make_interval(days => v_interv)) at time zone 'America/Sao_Paulo', 'DD/MM'));
      continue;
    end if;

    v_etapa := v_env + 1;
    v_modelo := 'usina_wifi_' || v_etapa;
    v_bloq := public.regua_bloqueio(r.obra_id, v_modelo);
    if v_bloq is not null then
      v_pula := v_pula || jsonb_build_object('cliente', r.cliente, 'motivo', v_bloq);
      continue;
    end if;

    -- o dia em que a internet caiu, como o cliente vai ler
    select max(l.lida_em) into v_prev from usina_leitura l
     where l.usina_id = r.usina_id and l.lida_em < v_desde;
    v_desde_dia := (v_desde at time zone 'America/Sao_Paulo')::date;
    if v_prev is null or v_desde - v_prev > interval '24 hours' then
      select max(d.dia) into v_ult_ger from usina_dia d
       where d.usina_id = r.usina_id and d.kwh > 0.5 and d.dia < v_desde_dia;
      if v_ult_ger is not null and (v_prev is null or v_ult_ger + 1 > (v_prev at time zone 'America/Sao_Paulo')::date) then
        v_desde_dia := least(v_desde_dia, v_ult_ger + 1);
      end if;
    end if;

    select count(*) into v_n_usinas from obra_usina ou2 join usinas u2 on u2.id = ou2.usina_id
     where ou2.obra_id = r.obra_id and ou2.saiu_em is null and u2.ativa;
    v_frase := case when v_n_usinas > 1 then 'a usina ' || r.nome_usina else 'a sua usina solar' end;

    v_texto := public.regua_texto(r.obra_id, v_modelo);
    v_texto := replace(v_texto, '{usina_frase}', v_frase);
    v_texto := replace(v_texto, '{desde}', to_char(v_desde_dia, 'DD/MM'));

    v_id := null;
    if not p_simular then
      insert into regua_contatos (obra_id, usina_id, modelo, data_programada, data_limite, status,
                                  texto_custom, aprovada_por, aprovada_em)
      values (r.obra_id, r.usina_id, v_modelo, v_hoje, v_hoje + 6, 'pendente',
              v_texto, 'regra automática (internet)', now())
      returning id into v_id;
    end if;
    v_obras := v_obras || r.obra_id;
    v_itens := v_itens || jsonb_build_object('id', v_id, 'cliente', r.cliente, 'contrato', r.contrato,
      'aviso', v_etapa, 'desde', to_char(v_desde_dia, 'DD/MM'), 'texto', v_texto);
  end loop;

  return jsonb_build_object('ok', true, 'simular', p_simular, 'ativa', v_ativa,
                            'n', jsonb_array_length(v_itens), 'itens', v_itens, 'pulados', v_pula);
end $$;

revoke execute on function public.usina_reconexao_fila(boolean) from public;
revoke execute on function public.usina_reconexao_fila(boolean) from anon;
revoke execute on function public.usina_reconexao_fila(boolean) from authenticated;
grant execute on function public.usina_reconexao_fila(boolean) to service_role;

-- a IA não escreve mais aviso de internet: quem avisa é a régua automática
create or replace function public.usina_aviso_cliente(p_usina uuid, p_obra uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  v_horas_min int := coalesce((select nullif(valor, '')::int from config where chave = 'usina_aviso_horas_sem_comunicar'), 48);
  v_dias_parada int := coalesce((select nullif(valor, '')::int from config where chave = 'msg_ia_min_dias_parada'), 3);
  e record;
  q jsonb;
  v_ja record;
begin
  if not coalesce(public.obra_ativa(p_obra), false) then
    return jsonb_build_object('tipo', null, 'segue', false,
      'pula', 'a obra ainda não foi ligada (etapa ' || coalesce((select etapa_numero::text from obras where id = p_obra), '?') || ')');
  end if;

  select * into e from public.usina_estado(p_usina);
  if e.estado = 'recém-ligada' then
    return jsonb_build_object('tipo', null, 'segue', false, 'estado', e.estado, 'pula', 'recém-ligada, em carência');
  end if;

  if e.estado = 'parada' then
    if coalesce(e.dias_sem_gerar, 0) < v_dias_parada then
      return jsonb_build_object('tipo', null, 'segue', false, 'estado', e.estado,
        'pula', 'parada há ' || coalesce(e.dias_sem_gerar, 0) || ' dia(s); o aviso sai com ' || v_dias_parada);
    end if;
    -- um aviso por parada
    select c.id, c.status, c.status_aprovacao into v_ja from regua_contatos c
     where c.usina_id = p_usina and c.modelo in ('usina_wifi', 'usina_parada')
       and c.criado_em >= (current_date - e.dias_sem_gerar)::timestamptz
     order by c.criado_em desc limit 1;
    if found then
      return jsonb_build_object('tipo', null, 'segue', false, 'estado', e.estado,
        'pula', 'esta parada já tem aviso (contato ' || v_ja.id || ', ' || v_ja.status || '/' || coalesce(v_ja.status_aprovacao, '-') || ')');
    end if;
    return jsonb_build_object('tipo', 'parada', 'segue', false, 'estado', e.estado, 'motivo', e.motivo);
  end if;

  if e.estado in ('sem comunicação', 'alerta', 'nunca gerou', 'sem dado') then
    q := public.usina_queda_atual(p_usina);
    if not coalesce((q->>'sem_comunicar')::boolean, false) then
      return jsonb_build_object('tipo', null, 'segue', false, 'estado', e.estado, 'queda', q,
        'pula', 'o SolarView fala com o inversor (' || coalesce(q->>'status', 'sem leitura') || '): não é internet');
    end if;
    -- 07/12: internet é com a régua automática (3 avisos, um por semana, usina_reconexao_fila)
    if coalesce((select valor from config where chave = 'usina_reconexao_ativa'), '0') = '1' then
      return jsonb_build_object('tipo', null, 'segue', false, 'estado', e.estado, 'queda', q,
        'pula', 'internet: quem avisa é a régua automática (3 avisos, um por semana)');
    end if;
    if coalesce((q->>'horas')::int, 0) < v_horas_min then
      return jsonb_build_object('tipo', null, 'segue', false, 'estado', e.estado, 'queda', q,
        'pula', 'sem comunicar há ' || coalesce(q->>'horas', '?') || ' h; o aviso só sai com ' || v_horas_min || ' h seguidas');
    end if;
    -- um aviso por queda: a queda longa não ganha um por semana
    select c.id, c.status, c.status_aprovacao into v_ja from regua_contatos c
     where c.usina_id = p_usina and c.modelo in ('usina_wifi', 'usina_parada')
       and c.criado_em >= (q->>'desde')::timestamptz
     order by c.criado_em desc limit 1;
    if found then
      return jsonb_build_object('tipo', null, 'segue', false, 'estado', e.estado, 'queda', q,
        'pula', 'esta queda já tem aviso (contato ' || v_ja.id || ', ' || v_ja.status || '/' || coalesce(v_ja.status_aprovacao, '-') || ')');
    end if;
    return jsonb_build_object('tipo', 'wifi', 'segue', false, 'estado', e.estado, 'queda', q,
      'motivo', 'sem comunicar desde ' || to_char(((q->>'desde')::timestamptz) at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI')
                || ' (' || (q->>'horas') || ' h)');
  end if;

  return jsonb_build_object('tipo', null, 'segue', true, 'estado', e.estado);
end $function$;

-- o aviso automático sai da fila quando a usina volta (o "uma por queda" continua só para o da IA)
create or replace function public.regua_usina_resolvidos(p_simular boolean default true)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  r record;
  v_motivo text;
  v_quando timestamptz;
  v_dia date;
  v_status_antes text;
  v_ini timestamptz;
  v_ant record;
  v_itens jsonb := '[]'::jsonb;
begin
  for r in
    select c.id, c.obra_id, c.usina_id, c.modelo, c.criado_em, c.status_aprovacao, o.cliente
      from regua_contatos c join obras o on o.id = c.obra_id
     where c.status = 'pendente'
       and c.modelo in ('usina_wifi', 'usina_parada', 'usina_wifi_1', 'usina_wifi_2', 'usina_wifi_3')
     order by c.id
  loop
    v_motivo := null;
    if not coalesce(public.obra_ativa(r.obra_id), false) then
      v_motivo := 'a obra ainda não foi ligada: aviso de usina não vale';
    elsif r.usina_id is not null and r.modelo in ('usina_wifi', 'usina_wifi_1', 'usina_wifi_2', 'usina_wifi_3') then
      select l.status into v_status_antes from usina_leitura l
       where l.usina_id = r.usina_id and l.lida_em <= r.criado_em order by l.lida_em desc limit 1;
      select min(l.lida_em) into v_quando from usina_leitura l
       where l.usina_id = r.usina_id and l.lida_em > r.criado_em and l.status is distinct from 'datalogger offline';
      if v_status_antes is distinct from 'datalogger offline' and v_status_antes is not null then
        v_motivo := 'quando o aviso foi escrito o SolarView falava com o inversor (' || v_status_antes || '): não era internet';
      elsif v_quando is not null then
        v_motivo := 'a usina voltou a comunicar em ' || to_char(v_quando at time zone 'America/Sao_Paulo', 'DD/MM "às" HH24:MI') || ': o aviso não vale mais';
      elsif r.modelo = 'usina_wifi' then
        -- ainda sem comunicar: um aviso da IA por queda. Se esta mesma queda já teve
        -- aviso (enviado ou recusado), este é repetição -- a LUCINEI teve 7.
        select min(l.lida_em) into v_ini from usina_leitura l
         where l.usina_id = r.usina_id and l.status = 'datalogger offline' and l.lida_em <= r.criado_em
           and l.lida_em > coalesce((select max(l2.lida_em) from usina_leitura l2
                                      where l2.usina_id = r.usina_id and l2.lida_em <= r.criado_em
                                        and l2.status is distinct from 'datalogger offline'), '-infinity'::timestamptz);
        select c2.id, c2.criado_em, c2.status into v_ant from regua_contatos c2
         where c2.usina_id = r.usina_id and c2.modelo in ('usina_wifi', 'usina_parada')
           and c2.id <> r.id and c2.criado_em < r.criado_em and c2.criado_em >= v_ini
         order by (c2.status = 'enviado') desc, c2.criado_em limit 1;
        if found then
          v_motivo := 'esta queda (desde ' || to_char(v_ini at time zone 'America/Sao_Paulo', 'DD/MM') || ') já teve aviso: contato '
                      || v_ant.id || ' de ' || to_char(v_ant.criado_em at time zone 'America/Sao_Paulo', 'DD/MM')
                      || case when v_ant.status = 'enviado' then ', enviado' else ', não enviado' end;
        end if;
      end if;
    elsif r.usina_id is not null and r.modelo = 'usina_parada' then
      select min(d.dia) into v_dia from usina_dia d
       where d.usina_id = r.usina_id and d.dia > (r.criado_em at time zone 'America/Sao_Paulo')::date and d.kwh > 0.5;
      if v_dia is not null then
        v_motivo := 'a usina voltou a gerar em ' || to_char(v_dia, 'DD/MM') || ': o aviso não vale mais';
      end if;
    end if;
    continue when v_motivo is null;
    if not p_simular then
      update regua_contatos set status = 'pulado', bloqueio_motivo = v_motivo
       where id = r.id and status = 'pendente';
    end if;
    v_itens := v_itens || jsonb_build_object('id', r.id, 'cliente', r.cliente, 'modelo', r.modelo,
                                             'aprovacao', r.status_aprovacao, 'motivo', v_motivo);
  end loop;
  return jsonb_build_object('ok', true, 'simular', p_simular, 'n', jsonb_array_length(v_itens), 'itens', v_itens);
end $function$;

-- 10h25 nos dias úteis (depois das mensagens da IA das 10h20); sai às 17h com a régua
select cron.schedule('usina-reconexao', '25 13 * * 1-5',
  $cmd$select public.usina_reconexao_fila(false) where public.hoje_e_dia_util();$cmd$);
