-- 2026-12-14_aviso_de_horario_1h.sql
-- O aviso de horário da Isabela (a mensagem de fora do expediente, no grupo do cliente) sai
-- depois de 1 hora sem resposta, e o que vence no fim da janela não se perde mais.
--
-- Vitor, 14/12: "a Isabela não está falando do horário de funcionamento para os clientes,
-- cliente 5034. Deixei padrão depois do horário de funcionamento depois de 1 hora sem mensagem
-- dispara, já pode disparar agora para esses clientes".
--
-- O que aconteceu com o Wilson Neves (5034), segunda 14/12: depois das 18h ele mandou uma foto
-- (18h54) e duas perguntas sobre a instalação (18h55), e seguiu escrevendo até as 21h51. A
-- espera era de 2 h (atendimento_noite_min = 120), então o aviso venceu às 20h55. A Isabela
-- confere de 15 em 15 minutos, e o aviso da noite só sai até as 21h (atendimento_noite_hora_fim):
-- na rodada das 20h45 faltavam 10 minutos, e na das 21h00 a janela já tinha fechado. Nada saiu.
-- Era assim para todo aviso que vencia nos últimos 15 minutos da janela: das 20h45 às 21h na
-- noite de dia útil (não saía nunca) e das 19h45 às 20h no fim de semana (saía às 8h do dia
-- seguinte).
--
-- 1) A espera dos dois avisos de horário, o da noite de dia útil e o de fim de semana e feriado,
--    passa de 120 para 60 minutos. Aplicado às 22h02 de 14/12 pelo execute_sql; este arquivo
--    registra.
-- 2) A tolerância da borda: o aviso que vence dentro da janela sai na rodada seguinte, mesmo que
--    ela já caia depois do fim, até atendimento_aviso_tolerancia_min (20) minutos depois do
--    vencimento (isabela-atendimento v17, no ar às 22h17 de 14/12). A chave nasceu às 22h18; sem
--    ela, o código usa 20. Testado no Node com o index.ts de verdade e o banco, a IA e a Z-API de
--    mentira, em 23 cenários de horário e uma rodada fora do modo simulado (com a Z-API de
--    mentira): o código novo manda o aviso nos casos da borda e o de antes reproduz a falha do Wilson. As janelas não mudaram: das 18h às
--    21h na noite de dia útil e das 8h às 20h no fim de semana e no feriado.
--
-- O aviso do Wilson saiu às 22h02 de 14/12: a janela da noite foi aberta até as 23h
-- (atendimento_noite_hora_fim = 23) só para uma rodada de verdade da isabela-atendimento, que o
-- mandou a ele (era o único cliente nessa situação; a simulação leu os 23 grupos), e voltou a 21
-- antes da rodada das 22h15. A cópia voltou do grupo às 22h02m41.
--
-- Para voltar às 2 h: update public.config set valor = '120'
--   where chave in ('atendimento_noite_min', 'atendimento_fds_min');
update public.config set valor = '60' where chave in ('atendimento_noite_min', 'atendimento_fds_min');
update public.config set valor = '21' where chave = 'atendimento_noite_hora_fim';
insert into public.config (chave, valor) values ('atendimento_aviso_tolerancia_min', '20')
  on conflict (chave) do nothing;
