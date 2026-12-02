-- 02/12: o pedido do OK do termo sai junto do relatório, e a janela do OK só abre
-- quando há relatório (decisão do Vitor em 17/10; item 7 de 02/12).
--
-- Como era: o trg_marcar_aceite_pedido abria a janela (aceite_pedido_em) quando a
-- obra chegava na etapa 8, com ou sem relatório. O processar_aceite_whatsapp aceita
-- qualquer "ok", "beleza", "show"... do cliente por 30 dias depois disso. Em 02/12, a
-- KELLY CRISTINA (5042) e o LUIZ CARLOS VIEIRA (4985) foram para a 8 às 13h38 sem
-- relatório, e a ALINE VASQUE (4975) e o Edilson Cavassana (3344) estavam na janela
-- desde 18/11 e 16/11, também sem relatório: um "beleza" no grupo viraria a aprovação
-- de um relatório que não existe (armadilha 21).
--
-- Como fica:
--  * o foto-obra (v18), ao enviar o relatório de obra sem termo assinado, manda logo
--    abaixo "✅ Pode conferir com calma ... responda OK aqui no grupo" e abre a janela;
--  * o gatilho só abre a janela na etapa 8 se o relatório já saiu (é o caso em que a
--    mensagem da etapa 8 do painel pede o OK junto do link do relatório);
--  * a janela das quatro obras acima é fechada (aceite_pedido_em volta a vazio). Ela
--    reabre quando o relatório delas for enviado. As outras 32 obras sem relatório com
--    aceite_pedido_em são de 27/08 (cadastro antigo) e já estão fora dos 30 dias.
-- Sem lembrete depois (obras_para_cobrar_aceite continua sem chamador, de propósito).

create or replace function public.trg_marcar_aceite_pedido()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  -- a janela do OK abre quando o pedido sai: com relatório, a mensagem da etapa 8 do
  -- painel pede o OK (blocoRelatorio); sem relatório, quem pede é o foto-obra ao
  -- enviar o relatório (02/12). Sem relatório não há o que aprovar.
  if new.etapa_numero >= 8 and coalesce(old.etapa_numero,0) < 8
     and new.aceite_pedido_em is null and new.aceite_em is null
     and new.relatorio_enviado_em is not null then
    new.aceite_pedido_em := current_date;
  end if;
  return new;
end; $function$;

update obras
   set aceite_pedido_em = null
 where aceite_em is null
   and relatorio_enviado_em is null
   and aceite_pedido_em is not null
   and aceite_pedido_em >= current_date - 30
   and contrato in ('5042', '4985', '4975', '3344');
