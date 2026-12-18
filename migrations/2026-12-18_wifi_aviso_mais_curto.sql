-- 2026-12-18 — O aviso do Wi-Fi no grupo do pós-venda, mais curto.
--
-- Pedido de 16/12 (o grupo cheio de mensagens) e aprovado com as recomendações da noite de 18/12. O aviso de cada
-- resposta do Wi-Fi (tipo 'recebido') tinha 6 linhas, e a última era sempre a mesma: "Para o cliente foi só um ✅ de
-- recebido. Converse com ele, passe a rede e a senha para a equipe e marque no card (📶 Rede Wi-Fi do local) que
-- conferiu as duas com o cliente." Agora:
--   - a senha e a regra da marca vão numa linha só ("🔑 A senha ainda não veio. Na Growatt, só letras e números...");
--   - a última linha é a instrução, curta: "👉 Converse com o cliente e marque no card (📶 Rede Wi-Fi do local) quando
--     conferir a rede e a senha.";
--   - saiu o caso da explicação automática ao cliente, desligada desde 18h47 de 15/12 (a wifi-resposta v6 nem lê a
--     chave wifi_aviso_auto_ativo).
-- No 'conferir' (a leitura em dúvida), a última linha ficou mais curta. Os outros tipos não mudaram.
-- Testado: as frases passam pela mascarar_credenciais(texto, true) sem mudar (armadilha 67).

create or replace function public.wifi_texto_equipe(p_obra uuid, p_tipo text, p_trecho text default null::text)
 returns text
 language plpgsql
 stable security definer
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
    -- 18/12: a senha e a regra da marca numa linha só, e a instrução curta no fim (era a mesma linha longa em todo aviso)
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
              else '🔑 A senha ainda não veio.' end
      || case when not v_regra then ''
              when v_marca is null then ' Sem a marca do inversor no card, vale a regra mais rígida: só letras e números (sem @, #, !, -).'
              else ' Na ' || v_marca || ', só letras e números (sem @, #, !, -).' end || E'\n'
      || '👉 Converse com o cliente e marque no card (📶 Rede Wi-Fi do local) quando conferir a rede e a senha.';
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
    -- 15/12 (parte 7): a leitura em dúvida; nada foi ao cliente. 18/12: a última linha mais curta
    return '📶 *Wi-Fi para conferir: ' || v_quem || '*' || E'\n' || v_inst || E'\n'
      || 'O cliente respondeu «' || left(coalesce(p_trecho, '?'), 80) || '», e não tenho certeza de que é o nome da rede.' || E'\n'
      || '👉 Se for, escreva no card (📶 Rede Wi-Fi do local), que diz na hora se serve. Se não for, pergunte de novo pelo 📣.';
  end if;
  return null;
end;
$function$;
