CREATE OR REPLACE FUNCTION public.trg_marcar_aceite_pedido()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
end; $function$
