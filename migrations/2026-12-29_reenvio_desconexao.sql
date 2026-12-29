-- Reenvio de mensagens perdidas pela desconexao da Z-API em 28/12/2026.
-- A instancia POS-VENDA desconectou as 08:03 BRT. As mensagens enviadas
-- depois foram aceitas pela Z-API (HTTP 200) mas nao chegaram ao WhatsApp.

CREATE OR REPLACE FUNCTION reenvio_desconexao_lista()
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
AS $$
DECLARE
  desconexao timestamptz := '2026-12-28 11:03:00+00';
  resultado  jsonb;
BEGIN
  WITH relatorios AS (
    SELECT o.id AS obra_id, o.cliente, o.slug,
           o.whatsapp_grupo_id AS grupo,
           o.concessionaria, o.cpfl_solicitado_em, o.cpfl_prazo_em,
           o.aceite_em, o.aceite_pedido_em, o.trilha,
           o.relatorio_enviado_em,
           obra_chamar(o.id) AS chamar,
           (SELECT count(*)::int FROM fotos f
            WHERE f.obra_id = o.id AND f.tipo != 'video') AS n_fotos,
           (SELECT count(*)::int FROM fotos f
            WHERE f.obra_id = o.id AND f.tipo = 'video') AS n_videos
    FROM obras o
    WHERE o.relatorio_enviado_em >= desconexao
      AND o.etapa_numero = 7
      AND o.whatsapp_grupo_id IS NOT NULL
      AND o.whatsapp_grupo_id NOT LIKE 'http%'
      AND o.cancelada_em IS NULL
      AND o.trilha = 'padrao'
  ),
  envios AS (
    SELECT DISTINCT ON (eg.id)
      eg.id            AS envio_id,
      eg.grupo_id      AS grupo,
      eg.previa,
      eg.reservado_em,
      o.id             AS obra_id,
      o.cliente, o.slug, o.etapa_numero, o.trilha,
      o.concessionaria, o.data_instalacao, o.data_fim, o.endereco,
      o.data_fechamento, o.data_conclusao,
      o.aceite_em, o.relatorio_enviado_em,
      obra_chamar(o.id) AS chamar
    FROM envios_grupo eg
    JOIN obras o ON o.whatsapp_grupo_id = eg.grupo_id
                AND o.cancelada_em IS NULL
    WHERE eg.reservado_em >= desconexao
      AND eg.ok = true
    ORDER BY eg.id, o.etapa_numero DESC
  )
  SELECT jsonb_build_object(
    'desconexao', desconexao,
    'relatorios', COALESCE(
      (SELECT jsonb_agg(to_jsonb(r) ORDER BY r.relatorio_enviado_em)
       FROM relatorios r), '[]'::jsonb),
    'envios', COALESCE(
      (SELECT jsonb_agg(to_jsonb(e) ORDER BY e.reservado_em)
       FROM envios e), '[]'::jsonb)
  ) INTO resultado;

  RETURN resultado;
END;
$$;

REVOKE ALL ON FUNCTION reenvio_desconexao_lista() FROM public;
REVOKE ALL ON FUNCTION reenvio_desconexao_lista() FROM anon;
GRANT EXECUTE ON FUNCTION reenvio_desconexao_lista() TO authenticated;
