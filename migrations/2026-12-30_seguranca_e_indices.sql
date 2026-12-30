-- Migração: correções de segurança e índices de performance
-- Data: 2026-12-30
-- Origem: auditoria Supabase Advisors + análise de segurança

-- ============================================================
-- 1. SEGURANÇA: Policy ua_admin_del com (select auth.jwt())
--    Evita reavaliação de auth.jwt() por linha (initplan)
-- ============================================================
DROP POLICY IF EXISTS ua_admin_del ON public.usuarios_autorizados;
CREATE POLICY ua_admin_del ON public.usuarios_autorizados
  FOR DELETE TO authenticated
  USING (
    is_admin()
    AND lower(email) <> lower(coalesce(((select auth.jwt()) ->> 'email'::text), ''::text))
  );

-- ============================================================
-- 2. SEGURANÇA: search_path fixo em todas as funções sem ele
-- ============================================================
ALTER FUNCTION public.reenvio_desconexao_lista() SET search_path TO 'public';
ALTER FUNCTION public.casar_na_hora() SET search_path TO 'public';
ALTER FUNCTION public.checklist_exige(boolean, text[], text) SET search_path TO 'public';
ALTER FUNCTION public.dia_util_ate(date) SET search_path TO 'public';
ALTER FUNCTION public.isabela_dia(date) SET search_path TO 'public';
ALTER FUNCTION public.isabela_fone(text) SET search_path TO 'public';
ALTER FUNCTION public.isabela_norm(text) SET search_path TO 'public';
ALTER FUNCTION public.isabela_parse_data(text) SET search_path TO 'public';
ALTER FUNCTION public.isabela_prova_numeros(text) SET search_path TO 'public';
ALTER FUNCTION public.isabela_quando(timestamptz) SET search_path TO 'public';
ALTER FUNCTION public.isabela_sem_acento(text) SET search_path TO 'public';
ALTER FUNCTION public.plano_nota_tipo(text) SET search_path TO 'public';
ALTER FUNCTION public.trg_equipe_papeis_sync() SET search_path TO 'public';

-- ============================================================
-- 3. PERFORMANCE: índices em foreign keys sem índice
--    (top 10 por tamanho da tabela)
-- ============================================================

-- grupo_posvenda_mensagens (808 kB) — consultada em toda leitura de mensagens
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_gpm_equipe
  ON public.grupo_posvenda_mensagens (equipe_id);

-- fotos (680 kB) — usada no relatório e no checklist
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_fotos_item
  ON public.fotos (item_id);
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_fotos_apontamento
  ON public.fotos (apontamento_id);

-- isabela_conversa (456 kB) — consultada em todo atendimento
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_isabela_conversa_equipe
  ON public.isabela_conversa (equipe_id);

-- cron_chamada (352 kB) — self-reference para vigia
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_cron_chamada_origem
  ON public.cron_chamada (origem_id);

-- plano_visita — consultada nos planos
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_plano_visita_usina
  ON public.plano_visita (usina_id);
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_plano_visita_obra
  ON public.plano_visita (obra_id);
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_plano_visita_equipe
  ON public.plano_visita (equipe_id);

-- apontamentos — usado no card da obra
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_apontamentos_obra
  ON public.apontamentos (obra_id);

-- enquete_voto — consultada nas enquetes
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_enquete_voto_obra
  ON public.enquete_voto (obra_id);
