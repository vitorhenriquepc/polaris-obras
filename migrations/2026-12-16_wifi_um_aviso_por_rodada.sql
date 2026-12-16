-- 2026-12-16 · Wi-Fi: um aviso só por rodada no grupo do pós-venda
--
-- Pedido do Vitor (16/12, 7h30): "a Isabela manda mensagem no grupo e no pessoal e no grupo sai 2 mensagens,
-- consegue deixar somente 1 mensagem no grupo".
--
-- O caso: às 07:00:12 de 16/12 o Juliano (5147) mandou o nome da rede e, em seguida, mais dois textos (07:00:17
-- e 07:00:39). Cada mensagem chama a wifi-resposta, e cada chamada avisava na hora:
--   - a 1ª leu o nome (confiança alta), gravou e mandou o aviso "recebido" (a rede não serve, Growatt): 07:00:24;
--   - a 2ª leu a conversa de novo, achou o MESMO nome com confiança 5 (dois textos seguidos: um pode ser a
--     senha) e mandou "Wi-Fi para conferir ... não tenho certeza de que é o nome da rede": 07:00:27.
-- Duas mensagens no grupo do pós-venda em 3 segundos, uma desmentindo a outra, e as duas também no privado do
-- vendedor (o Vitor, que já está no grupo).
--
-- O que muda (com a wifi-resposta v7):
--   1. obra_wifi.leitura_msg: a mensagem do cliente mais nova cuja leitura começou. Cada chamada marca a sua
--      (obra_wifi_leitura) e lê como antes (o nome, a senha, o ✅, a escada), mas não avisa na hora. Depois,
--      espera o cliente parar de escrever (wifi_rodada_seg, 30 s sem mensagem nova dele; no máximo
--      wifi_rodada_max_seg, 75 s) e só a leitura da última mensagem manda o aviso, um só, com tudo o que ficou
--      para avisar desde o último (obra_wifi_rodada → pendentes). A rede numa mensagem e a senha na seguinte
--      viram um aviso só.
--   2. obra_wifi_rodada(obra): a hora da última mensagem do cliente (para saber quando ele parou de escrever),
--      a leitura mais nova e o que está para avisar: as reservas (equipe_recebido, conferir, sem_internet,
--      ligacao) dos últimos 15 minutos que ainda não entraram num aviso. O aviso que sai grava a lista das
--      reservas que levou (obra_wifi_hist 'aviso_equipe', detalhe->'eventos'); o aviso antigo (v6, um por
--      reserva, sem a lista) vale como já mandado para o que veio antes dele.
--   3. wifi_texto_equipe(obra, 'recebido', candidato): sem rede gravada, o nome em dúvida entra no mesmo aviso
--      ("O cliente escreveu «Vivo», e não tenho certeza de que é o nome da rede ..."), em vez de um segundo
--      aviso "para conferir". Com a rede gravada, o candidato é ignorado. O resto do texto não mudou.
--   4. config: wifi_rodada_seg (30) e wifi_rodada_max_seg (75).
--
-- Na wifi-resposta (v7, não aqui): o "conferir" só sai quando ainda não há rede gravada (a releitura da mesma
-- rede em dúvida era o segundo aviso de hoje; e, com a rede gravada, o texto em dúvida que vem depois costuma
-- ser a senha mandada sem a palavra "senha", que o aviso citaria); e o vendedor que já está no grupo do
-- pós-venda não recebe mais a cópia no privado.
--
-- Nada é apagado (regra 3.6): o histórico continua em obra_wifi_hist.

alter table public.obra_wifi add column if not exists leitura_msg bigint;
comment on column public.obra_wifi.leitura_msg is
  'A mensagem do cliente mais nova cuja leitura pela wifi-resposta começou (16/12). Só a leitura dela manda o aviso da rodada à pós-venda.';

create or replace function public.obra_wifi_leitura(p_obra uuid, p_mensagem bigint)
returns bigint
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v bigint;
begin
  if p_obra is null or p_mensagem is null then return null; end if;
  insert into obra_wifi (obra_id) values (p_obra) on conflict (obra_id) do nothing;
  update obra_wifi set leitura_msg = greatest(coalesce(leitura_msg, 0), p_mensagem)
   where obra_id = p_obra
  returning leitura_msg into v;
  return v;
end;
$function$;

create or replace function public.obra_wifi_rodada(p_obra uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare w record; v_desde timestamptz; v_ult record; v_v6 bigint; v_pend jsonb;
begin
  select * into w from obra_wifi where obra_id = p_obra;
  if w.obra_id is null then return jsonb_build_object('ok', false, 'erro', 'sem a linha do Wi-Fi'); end if;
  v_desde := coalesce(w.pedido_em, now() - interval '1 day');
  -- a última mensagem do cliente desde a pergunta (texto, áudio, foto): enquanto ele escreve, o aviso espera
  select m.id, m.recebida_em into v_ult
    from mensagens_recebidas m
   where m.obra_id = p_obra and m.recebida_em >= v_desde
     and not coalesce(m.da_equipe, false) and not coalesce(m.via_api, false)
     and coalesce(m.remetente_nome, '') <> 'Sistema/Polaris'
   order by m.recebida_em desc, m.id desc
   limit 1;
  -- o último aviso no jeito antigo (v6: um por reserva, sem a lista 'eventos'): o que veio antes dele já saiu
  select max(h.id) into v_v6
    from obra_wifi_hist h
   where h.obra_id = p_obra and h.evento = 'aviso_equipe'
     and not (coalesce(h.detalhe, '{}'::jsonb) ? 'eventos');
  select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'evento', h.evento, 'detalhe', h.detalhe,
                                               'mensagem_id', h.mensagem_id, 'em', h.criado_em) order by h.id), '[]'::jsonb)
    into v_pend
    from obra_wifi_hist h
   where h.obra_id = p_obra
     and h.evento in ('equipe_recebido', 'conferir', 'sem_internet', 'ligacao')
     and h.criado_em > now() - interval '15 minutes'
     and h.id > coalesce(v_v6, 0)
     and not exists (select 1 from obra_wifi_hist a
                      where a.obra_id = p_obra and a.evento = 'aviso_equipe'
                        and a.criado_em > now() - interval '1 hour'
                        and coalesce(a.detalhe->'eventos', '[]'::jsonb) @> jsonb_build_array(h.id));
  return jsonb_build_object('ok', true, 'leitura_msg', w.leitura_msg, 'ultima_cliente_id', v_ult.id,
                            'ultima_cliente_em', v_ult.recebida_em, 'pendentes', v_pend,
                            'nome', w.nome, 'situacao', w.situacao);
end;
$function$;

create or replace function public.wifi_texto_equipe(p_obra uuid, p_tipo text, p_trecho text default null::text)
returns text
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare o record; w record; v_inst text; v_quem text; v_auto text; v_marcas text[]; v_marca text; r jsonb; v_regra boolean;
begin
  select o2.*, e.nome as inst_nome into o from obras o2 left join equipe e on e.id = o2.instalador_id where o2.id = p_obra;
  if o is null then return null; end if;
  select * into w from obra_wifi where obra_id = p_obra;
  select valor into v_auto from config where chave = 'wifi_aviso_auto_ativo';
  v_quem := o.cliente || coalesce(' #' || nullif(btrim(o.contrato::text), ''), '');
  v_inst := case when o.data_instalacao is null then 'Instalação sem data.'
                 else 'Instalação ' || public.dia_em_texto(o.data_instalacao)
                      || coalesce(', equipe ' || o.inst_nome, '') || '.' end;
  if p_tipo = 'recebido' then
    -- 15/12 (parte 8): cada resposta com a rede ou a senha; a pós-venda conduz
    -- 16/12: sem rede gravada, o nome em dúvida (p_trecho) vai neste mesmo aviso, e não num segundo
    v_marcas := public.inversor_marcas(o.inversor_descricao);
    v_marca := nullif(public.inversor_marcas_texto(v_marcas), 'marca não lida');
    r := public.wifi_conferir(coalesce(w.nome, 'Rede'), v_marcas);
    v_regra := coalesce((r->>'regra_senha')::boolean, false);
    return '📶 *Wi-Fi da instalação: ' || v_quem || '*' || E'\n' || v_inst || E'\n'
      || case when w.nome is null and nullif(btrim(coalesce(p_trecho, '')), '') is not null
                then 'O cliente escreveu «' || left(btrim(p_trecho), 80) || '», e não tenho certeza de que é o nome da rede: se for, escreva no card (📶 Rede Wi-Fi do local), que diz na hora se serve para o inversor.'
              when w.nome is null then 'O cliente ainda não mandou o nome da rede.'
              when w.situacao = 'ok' then 'Rede «' || w.nome || '»: serve para o inversor' || coalesce(' (' || v_marca || ')', '') || '.'
              when w.situacao = 'atencao' then 'Rede «' || w.nome || '»: serve, com atenção: ' || coalesce(w.motivo, '') || '.'
              when w.situacao = 'nao_serve' then 'Rede «' || w.nome || '»: não serve para o inversor' || coalesce(' (' || v_marca || ')', '')
                   || ': ' || coalesce(w.motivo, '') || '.' || coalesce(' Um nome que serve: «' || nullif(r->>'sugestao', '') || '».', '')
              else 'Rede «' || w.nome || '».' end || E'\n'
      || case when w.senha_recebida_em is not null then '🔑 A senha veio na mensagem do cliente: veja no grupo dele.'
              else '🔑 A senha ainda não veio.' end || E'\n'
      || case when not v_regra then ''
              when v_marca is null then 'Sem a marca do inversor no card, vale a regra mais rígida: a senha só com letras e números (sem @, #, !, -).' || E'\n'
              else 'Na ' || v_marca || ', a senha tem de ser só letras e números (sem @, #, !, -).' || E'\n' end
      || case when coalesce(v_auto, '0') = '1' and w.cliente_avisado_em is not null and w.situacao = 'nao_serve'
              then 'O cliente recebeu no grupo como acertar o nome. '
              else 'Para o cliente foi só um ✅ de recebido. ' end
      || 'Converse com ele, passe a rede e a senha para a equipe e marque no card (📶 Rede Wi-Fi do local) que conferiu as duas com o cliente.';
  elsif p_tipo = 'nao_serve' then
    return '📶 *Wi-Fi que não serve: ' || v_quem || '*' || E'\n' || v_inst || E'\n'
      || 'Rede informada: «' || coalesce(w.nome, '?') || '», ' || coalesce(w.motivo, 'não serve') || ' (' || coalesce(public.inversor_marcas_texto(w.marcas), '') || ').' || E'\n'
      || case when coalesce(v_auto, '0') = '1' then 'O cliente já recebeu no grupo como acertar. Se pedir ajuda, é ligar.'
              else 'A explicação automática está desligada: avise o cliente você.' end;
  elsif p_tipo = 'sem_internet' then
    return '📶 *Sem internet no local: ' || v_quem || '*' || E'\n' || v_inst || E'\n'
      || coalesce('No grupo: “' || left(p_trecho, 160) || '”' || E'\n', '')
      || 'Sem Wi-Fi o inversor não manda a geração: combinar com o cliente antes da instalação.';
  elsif p_tipo = 'ligacao' then
    return '📞 *' || v_quem || ' pediu que a gente ligue para acertar o Wi-Fi*' || E'\n' || v_inst || E'\n'
      || coalesce('Rede informada: «' || w.nome || '», ' || coalesce(w.motivo, '') || '.', '');
  elsif p_tipo = 'conferir' then
    -- 15/12 (parte 7): a leitura em dúvida; nada foi ao cliente
    return '📶 *Wi-Fi para conferir: ' || v_quem || '*' || E'\n' || v_inst || E'\n'
      || 'O cliente respondeu «' || left(coalesce(p_trecho, '?'), 80) || '», e não tenho certeza de que é o nome da rede.' || E'\n'
      || 'Se for, escreva no card (📶 Rede Wi-Fi do local): o card diz na hora se serve para o inversor. Se não for, pergunte de novo pelo 📣.';
  end if;
  return null;
end;
$function$;

revoke execute on function public.obra_wifi_leitura(uuid, bigint) from public;
revoke execute on function public.obra_wifi_leitura(uuid, bigint) from anon;
revoke execute on function public.obra_wifi_leitura(uuid, bigint) from authenticated;
grant execute on function public.obra_wifi_leitura(uuid, bigint) to service_role;
revoke execute on function public.obra_wifi_rodada(uuid) from public;
revoke execute on function public.obra_wifi_rodada(uuid) from anon;
revoke execute on function public.obra_wifi_rodada(uuid) from authenticated;
grant execute on function public.obra_wifi_rodada(uuid) to service_role;

insert into public.config (chave, valor) values ('wifi_rodada_seg', '30'), ('wifi_rodada_max_seg', '75')
  on conflict (chave) do nothing;
