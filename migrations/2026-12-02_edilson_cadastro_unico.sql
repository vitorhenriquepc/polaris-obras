-- 2026-12-02 — Edilson Cavassana: um cadastro só
--
-- Por quê: na criação automática dos clientes (2026-12-02_clientes_das_obras.sql) o card
-- de manutenção "EDILSON CAVASANA" (sem contrato, aberto em 13/11, agendado para 18/11,
-- Rua João Marques, 52) ganhou um cadastro próprio, porque o telefone dele é diferente do
-- da obra 3344 (Edilson Cavassana, instalada em 12/11, Rua João Marques, 59). O Vitor
-- confirmou em 02/12: "é a mesma obra do Edilson 3344".
--
-- O que faz: o card de manutenção passa para o cadastro da 3344, e o cadastro avulso,
-- criado na mesma noite e sem mais nada ligado, sai. O card em si não muda (continua na
-- etapa 1, "Agendada" para 18/11): concluir ou cancelar é da equipe.

update obras o
   set cliente_id = (select o2.cliente_id from obras o2 where o2.contrato = '3344')
 where o.trilha = 'manutencao' and o.contrato is null and o.cliente = 'EDILSON CAVASANA'
   and o.cliente_id is distinct from (select o2.cliente_id from obras o2 where o2.contrato = '3344');

delete from clientes c
 where c.nome = 'EDILSON CAVASANA'
   and c.observacoes = 'Criado a partir da obra sem contrato em 02/12/2026.'
   and not exists (select 1 from obras o where o.cliente_id = c.id)
   and not exists (select 1 from usinas u where u.cliente_id = c.id);
