-- 2026-12-02 — Alessandro da Silva Taparo (4865): o id do SolarView é de outra usina
--
-- Por quê: o vinculador ligou a usina dele ao id 960238 em 17/10. A usina ficou fora da
-- v_usinas_monitoradas até 02/12 (obra sem cliente_id; migração
-- 2026-12-02_usinas_sem_cliente_monitoradas.sql), então nada tinha sido lido. Na
-- primeira leitura (02/12, solarview-diario com usina_id, 75 dias) o id devolveu
-- geração em todos os dias desde 17/09 — um mês antes da instalação (16/10) — e
-- 18 kWh/kWp por dia em novembro, quatro vezes o que cabe nos 2,5 kWp da obra. As
-- outras três usinas lidas junto (4402, 4847 e 4872) começam a gerar depois da
-- instalação e fazem de 4,4 a 4,7 kWh/kWp, como as vizinhas. É a armadilha 27 de novo.
--
-- O que faz: desliga o vínculo (ativo = false; a linha fica, com o id que estava) e
-- tira os dias gravados por essa leitura. Antes dela a usina não tinha dia nenhum, e
-- nada mais foi gravado (nem status, nem mês). Sem o vínculo, a usina sai da visão e
-- o vinculador não a liga de novo sozinho (ele só procura obra sem usina).
--
-- Falta: achar no SolarView a usina de verdade do Alessandro (comparando endereço e
-- data de instalação, armadilha 27) e religar. CLAUDE.md §10.

update usina_monitoramento m
   set ativo = false
  from obra_usina ou join obras o on o.id = ou.obra_id
 where ou.usina_id = m.usina_id and ou.saiu_em is null
   and o.contrato = '4865' and m.plataforma = 'solarview' and m.id_externo = '960238';

delete from usina_dia d
 using obra_usina ou join obras o on o.id = ou.obra_id
 where d.usina_id = ou.usina_id and ou.saiu_em is null
   and o.contrato = '4865' and d.origem = 'solarview'
   and d.lido_em >= timestamptz '2026-12-02 22:00:00+00';

-- Depois, no mesmo dia: o portfólio do SolarView mostrou de quem era cada id.
--   960238 "Alessandro da Silva Taparo" — 7,7 kWp, Araçatuba, instalada em 04/05/2024:
--          uma usina mais antiga do mesmo cliente, que não é obra deste sistema;
--   986525 "Alessandro da Silva Taparo 4865" — 2,48 kWp, instalada em 23/10/2026: a da
--          obra 4865 (2,50 kWp), com o contrato no nome. No SolarView a cidade dela está
--          como "Taboão da Serra", provável erro de cadastro lá.
-- O vinculador ligou a obra em 17/10 à antiga, pelo nome, antes de a nova existir no
-- SolarView; e não procura de novo obra que já tem usina. Liga-se aqui a 986525 pela
-- regra que o próprio vinculador trata como certa (contrato no nome). O vínculo com a
-- 960238 fica desligado, como registro. A usina de 2024 entrar como do cliente
-- (papel 'herdada' ou 'expansao') é decisão do Vitor (CLAUDE.md §10).

insert into usina_monitoramento (usina_id, plataforma, id_externo, ativo)
select ou.usina_id, 'solarview', '986525', true
  from obra_usina ou join obras o on o.id = ou.obra_id
 where o.contrato = '4865' and ou.saiu_em is null
   and not exists (select 1 from usina_monitoramento m where m.plataforma = 'solarview' and m.id_externo = '986525');
