-- 09/12/2026 — a régua volta a mandar até 15 mensagens por dia.
--
-- O `regua_por_dia` estava em 6 desde 02/12, só para a fila represada pelo bloqueio do
-- Supabase (24/11 a 02/12, armadilha 50) sair aos poucos. A volta para 15 estava marcada
-- para 09/12 (CLAUDE.md §7 e §10, "Régua espaçada").
--
-- A fila às 9h de 09/12 (regua_fila, a mesma ordem do disparo das 17h): 22 mensagens.
-- Uma tem bloqueio ("cliente já indicou") e não sai; as outras 21 saem.
-- Dez valem só até 14/12: os 5 avisos de Wi-Fi escritos pela IA e aprovados pelo grupo em
-- 07/12, e os 5 avisos automáticos de internet de 08/12 (JACIR, SOLANGE, OLIONI, Zuleica e
-- SANDRA). Os 6 marcos de retorno valem até 16/12.
--
-- Com 15 por dia, o disparo de 09/12 manda as 15 primeiras sem bloqueio (os 6 marcos, os 2
-- pedidos de indicação, os 5 avisos de Wi-Fi da IA, o JACIR e a SOLANGE) e o de 10/12, as
-- outras 6 (OLIONI, Zuleica, SANDRA e as 3 de calendário de 09/12), mais o que entrar.
-- Todas as que vencem em 14/12 saem antes.
--
-- O disparo lê a chave a cada rodada (regua-disparo: `regua_fila(porDia * 3)`, pula o que tem
-- bloqueio e para em `porDia` enviados), e a `regua_resumo_dia` das 11h também. Nada mais muda.

do $x$
declare
  v_antes text;
begin
  select valor into v_antes from public.config where chave = 'regua_por_dia';
  if v_antes is distinct from '6' then
    raise notice 'regua_por_dia já não estava em 6 (está em %); nada mudou', v_antes;
    return;
  end if;
  update public.config set valor = '15' where chave = 'regua_por_dia';
  raise notice 'regua_por_dia: 6 -> 15';
end
$x$;
