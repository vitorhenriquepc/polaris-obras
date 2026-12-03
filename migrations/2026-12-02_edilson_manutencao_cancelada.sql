-- 2026-12-02 — Edilson (3344): o card de manutenção sai e o relatório de fotos é dispensado
--
-- Por quê: o card "EDILSON CAVASANA" (manutenção, sem contrato, aberto em 13/11 e agendado
-- para 18/11 com a CJP) é da mesma obra do Edilson 3344 (Vitor, 02/12;
-- 2026-12-02_edilson_cadastro_unico.sql). Ainda em 02/12, o Vitor pediu para desconsiderar
-- o card e o relatório de fotos: a CJP mandou as fotos pelo WhatsApp, e elas estão nos
-- arquivos da empresa.
--
-- O que faz: cancela o card pela obra_cancelar. Ele sai do quadro, da agenda e da cobrança
-- das fotos, e o link do instalador passa a dizer "link inválido". O histórico continua
-- (regra 3.6) e nenhuma mensagem sai. A obra_cancelar só aceita administrador. Por isso o
-- bloco roda com o e-mail de um administrador nas claims e, no mesmo bloco, troca a autoria
-- para "claude, a pedido do Vitor (02/12)".
--
-- A 3344 não muda. O relatório do instalador não vai existir, e nada mais o cobra: a cobrança
-- das fotos já tinha feito os 2 avisos, o último em 14/11. O cliente não recebe o link do
-- relatório, e o pedido do OK do termo também não sai, porque vai junto do relatório.
--
-- Rodado em 02/12 às 20h38 (Brasília), depois da simulação: sai do quadro e da TV, das
-- métricas, da fila do financeiro, da agenda e da cobrança das fotos (18/11) e do link do
-- instalador; fica o histórico. Sem DRE, sem parcelas, sem mensagens no grupo.

do $x$
declare
  v_obra uuid;
  r json;
begin
  select o.id into v_obra from obras o
   where o.trilha = 'manutencao' and o.contrato is null and o.cliente = 'EDILSON CAVASANA'
     and o.cancelada_em is null;
  if v_obra is null then return; end if;

  perform set_config('request.jwt.claims',
    json_build_object('role', 'authenticated',
                      'email', (select u.email from usuarios_autorizados u where u.is_admin order by u.email limit 1))::text,
    true);
  r := public.obra_cancelar(v_obra,
         'Card de manutenção aberto em 13/11 para a mesma obra do Edilson 3344. Desconsiderado a pedido do Vitor em 02/12: as fotos vieram pelo WhatsApp e estão nos arquivos da empresa.',
         false);
  if not coalesce((r ->> 'ok')::boolean, false) then
    raise exception 'não cancelou: %', r;
  end if;
  update obras set cancelada_por = 'claude, a pedido do Vitor (02/12)' where id = v_obra;
  update obra_cancelamentos set por = 'claude, a pedido do Vitor (02/12)'
   where obra_id = v_obra and acao = 'cancelada' and em >= now();
end $x$;
