-- 16/12: o pedido de avaliação no Google, mais curto (Vitor: "otimizar melhor essa mensagem ...
-- depois que avaliar, me fale aqui no grupo se já deu tudo certo com a avaliação, pra gente separar
-- o nosso brinde para você ... sem um texto muito longo"). À pergunta de como o cliente que ainda
-- não escolheu o brinde escolhe, ele respondeu "Escolhe no grupo": sai o link da página do brinde, e
-- a equipe registra a escolha na ficha.
--
-- É o texto do botão "⭐ Cobrar no grupo" da ficha (a segunda cobrança, que a pessoa lê e manda). O
-- convite automático (nps-google-fila v3) passou a ter o mesmo texto. As travas não mudaram: nota 9 ou
-- 10, ainda não avaliou, tem grupo e a chave google_review_url.
--
-- Antes (de 327 a 452 caracteres nas 14 cobranças mandadas às 10h45 de 16/12):
--   💚 *Welton, posso te pedir 30 segundos?*
--   Sua avaliação no Google ajuda outras famílias daqui a encontrarem energia solar de confiança — vale
--   mais do que qualquer anúncio nosso. 🙏
--   ⭐ (link)
--   🎁 Depois de avaliar, é só escolher seu brinde: *fone Bluetooth* ou *copo térmico personalizado*.
--   👉 (link da página do brinde)
-- Agora (de 183 a 269 caracteres nos 22 promotores sem avaliação em 16/12):
--   ⭐ Welton, pode avaliar a Polaris no Google? Leva 30 segundos:
--   (link)
--   Depois de avaliar, avise aqui no grupo e diga qual brinde prefere, fone Bluetooth ou copo
--   térmico, que a gente separa para você. 🎁
--   *Equipe Polaris Energia Solar* ☀️
-- Com o brinde já escolhido: "avise aqui no grupo que a gente separa seu fone Bluetooth. 🎁". Com o
-- brinde já entregue: "avise aqui no grupo. 🙏". O nome vem da obra_chamar (o "chamar de" ou o
-- primeiro nome, só em residencial e rural); empresa lê "⭐ Pode avaliar a Polaris no Google?".

create or replace function public.nps_cobranca_google(p_obra uuid)
 returns json
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  v record; v_link text; v_nome text; v_txt text; v_nome_brinde text; v_brinde text;
begin
  if not public.pode_ver_posvenda(p_obra) then
    return json_build_object('erro','Sem permissão para este cliente.');
  end if;

  select o.cliente, o.whatsapp_grupo_id,
         n.nota, n.brinde, n.entregue_em, n.avaliou_google_em,
         coalesce(n.lembretes_google,0) as lembretes
    into v
  from obras o left join nps n on n.obra_id = o.id
  where o.id = p_obra;

  if not found then return json_build_object('erro','Obra não encontrada.'); end if;
  if v.nota is null then
    return json_build_object('erro','Este cliente ainda não respondeu a pesquisa.'); end if;
  if v.nota < 9 then
    return json_build_object('erro','A nota foi ' || v.nota || '. Convite para o Google só sai para 9 ou 10.'); end if;
  if v.avaliou_google_em is not null then
    return json_build_object('erro','Este cliente já avaliou no Google.'); end if;
  if coalesce(v.whatsapp_grupo_id,'') = '' then
    return json_build_object('erro','Esta obra não tem grupo no WhatsApp.'); end if;

  select valor into v_link from config where chave = 'google_review_url';
  if coalesce(v_link,'') = '' then
    return json_build_object('erro','Falta a chave google_review_url na config.'); end if;

  v_nome := nullif(btrim(public.obra_chamar(p_obra)), '');
  v_nome_brinde := case v.brinde when 'copo' then 'copo térmico'
                                 when 'fone' then 'fone Bluetooth' else null end;

  v_brinde := case
    when v.entregue_em is not null then 'Depois de avaliar, avise aqui no grupo. 🙏'
    when v_nome_brinde is not null then 'Depois de avaliar, avise aqui no grupo que a gente separa seu '
                                        || v_nome_brinde || '. 🎁'
    else 'Depois de avaliar, avise aqui no grupo e diga qual brinde prefere, fone Bluetooth ou copo '
         || 'térmico, que a gente separa para você. 🎁'
  end;

  v_txt := '⭐ ' || case when v_nome is null then 'Pode' else v_nome || ', pode' end
        || ' avaliar a Polaris no Google? Leva 30 segundos:' || E'\n' || v_link || E'\n\n'
        || v_brinde || E'\n\n'
        || '*Equipe Polaris Energia Solar* ☀️';

  return json_build_object(
    'ok', true,
    'cliente', v.cliente,
    'grupo_id', v.whatsapp_grupo_id,
    'nota', v.nota,
    'cobrancas', v.lembretes,
    'texto', v_txt
  );
end; $function$;
