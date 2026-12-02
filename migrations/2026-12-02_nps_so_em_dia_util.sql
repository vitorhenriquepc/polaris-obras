-- 02/12: a pesquisa de satisfação (NPS) sai só de segunda a sexta (Vitor, item 13).
--
-- O cron `nps-envio-v2-diario` rodava todo dia às 10h (0 13 * * * UTC), e a TANAKA
-- recebeu a pesquisa num sábado (17/10). Isso ia contra "fim de semana, mensagem
-- para cliente não" (§6). Quem ficaria para sábado ou domingo recebe na segunda às
-- 10h: o obras_para_nps() continua listando a obra até ela ser perguntada.
-- A resposta do cliente (nps-resposta) e o convite do Google (nps-google-fila)
-- seguem como eram: respondem ao que o próprio cliente acabou de mandar.

do $do$
declare v_id bigint;
begin
  select jobid into v_id from cron.job where jobname = 'nps-envio-v2-diario';
  if v_id is null then
    raise exception 'cron nps-envio-v2-diario não encontrado';
  end if;
  perform cron.alter_job(v_id, schedule := '0 13 * * 1-5');
end $do$;
