-- 2026-12-02 — Usina de obra sem cliente_id volta a ser lida
--
-- Por quê: a v_usinas_monitoradas (de onde a leitura diária, a mensal, o status do
-- SolarView, as mensagens de usina e a página do cliente tiram a lista) fazia
-- `JOIN clientes c ON c.id = u.cliente_id`. A tela grava `cliente` (texto) e o
-- cliente_id nunca veio: os 68 clientes foram criados numa carga única em 06/09, e
-- nenhuma obra criada depois de 10/09 ganhou cliente (39 obras em 02/12, 25 delas já
-- no pós-venda). O vinculador cria a usina com o cliente_id da obra — vazio —, e a
-- usina ficava fora da visão: ligada e nunca lida, sem erro nenhum.
--   Em 02/12 eram quatro, ligadas em outubro e sem um dia gravado nem uma leitura de
--   status: RODRIGO JUNCAL (4402, desde 02/10), JOSE AILTON TOGNON (4847, 14/10),
--   Alessandro Taparo (4865, 17/10) e Patrick e Bruna (4872, 28/10). Toda usina que o
--   vinculador ligar para as outras 19 obras sem cliente cairia no mesmo buraco.
--
-- O que faz:
--   1. a visão passa a `LEFT JOIN clientes`, e o nome vem da obra quando não há
--      cliente (os leitores usam `cliente` só como nome nos avisos e registros);
--   2. o limite de usinas por rodada dos crons de geração sobe de 80 para 150. A lista
--      vem sem ordem: passando de 80, algumas usinas ficariam sem leitura a cada dia,
--      também sem aviso. Com as 4 de agora são 75.
--
-- Não cria cliente para as 39 obras: juntar cada obra com um cliente que já existe
-- (a mesma pessoa com duas obras) é decisão, e fica no CLAUDE.md §10.

create or replace view public.v_usinas_monitoradas
with (security_invoker = true) as
 SELECT u.id AS usina_id,
    u.apelido,
    u.potencia_kwp,
    u.cliente_id,
    COALESCE(c.nome, o.cliente) AS cliente,
    o.id AS obra_id,
    o.contrato,
    o.whatsapp_grupo_id,
    o.optout_em,
    ou.papel,
    m.plataforma,
    m.id_externo,
    u.status_atual,
    u.status_desde,
    u.alerta_parada_em
   FROM usinas u
     LEFT JOIN clientes c ON c.id = u.cliente_id
     JOIN obra_usina ou ON ou.usina_id = u.id AND ou.saiu_em IS NULL
     JOIN obras o ON o.id = ou.obra_id
     JOIN usina_monitoramento m ON m.usina_id = u.id AND m.ativo
  WHERE u.ativa;

select cron.alter_job(j.jobid, command := replace(j.command, '''limite'',80', '''limite'',150'))
  from cron.job j
 where j.jobname in ('geracao-diaria', 'geracao-mensal', 'geracao-parcial')
   and j.command like '%''limite'',80%';
