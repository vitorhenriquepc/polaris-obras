-- Os 3 cards incompletos da conferência das 7h30 (Vitor, 17/12):
--   "os 3 cardes geralda joao paulo e ata são de araçatuba"
--   "vendedor da geralda é o Emerson do joao paulo e da ata é o Vitor"
-- Eles não aceitavam o km = 0 de 07/12 porque faltava o vendedor (trava_campos_obra). Os outros
-- campos obrigatórios já estavam preenchidos. Simulado antes (bloco que terminava em raise): os três
-- passam pela trava, e o número de lançamentos do DRE de cada obra não muda.
do $grava$
begin
  update obras set vendedor_id = '7d6183f8-1ae8-4e79-9d7c-f80485cf0160', distancia_km = 0  -- Emerson
   where contrato::text = '4420' and vendedor_id is null and distancia_km is null;
  update obras set vendedor_id = '744f325f-c450-43cf-8f1e-afb59e754077', distancia_km = 0  -- Vitor
   where contrato::text in ('4483', '4563') and vendedor_id is null and distancia_km is null;
end $grava$;
