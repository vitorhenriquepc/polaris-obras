-- 2026-12-03 — Os quatro avisos fixos do dia vão ao grupo do pós-venda
--
-- Por quê: primeira fase da divisão aprovada em 02/12 (os avisos fixos do dia no grupo
-- "Polaris - Pós venda", com menção à Lívia; o resto depois). O Vitor mandou ligar em 03/12
-- ("liga tudo"), sem dizer quem é o número de final 0335 que está no grupo sem cadastro.
--
-- O que faz: cria config.avisos_destino, que diz para onde vai cada aviso fixo da equipe,
-- em pares "tipo:destino":
--   conferencia  → conferencia-diaria (7h30)
--   pendencias   → alerta-pendencias (8h)
--   vinculo      → solarview-vincular (10h40, "obras sem usina no monitoramento")
--   regua_resumo → regua-resumo (11h)
-- O destino pode ser "grupo" (config.posvenda_grupo_id, com menção a quem age), "privado"
-- (como sempre foi) ou "ambos". Tipo fora da lista vai no privado. Se o envio ao grupo falha,
-- o aviso vai no privado. O código é o avisar_equipe.ts, o mesmo arquivo nas quatro funções
-- (supabase/functions/<função>/avisar_equipe.ts): conferencia-diaria v2, alerta-pendencias
-- v11, solarview-vincular v9 e regua-resumo v3, todas publicadas em 03/12 com verify_jwt
-- desligado e conferidas com token errado (403) e com o modo simular ("destino": "grupo").
--
-- Ligado às 10h52 de 03/12. Para voltar ao privado:
--   update config set valor = '' where chave = 'avisos_destino';

insert into config (chave, valor)
select 'avisos_destino', 'conferencia:grupo,pendencias:grupo,vinculo:grupo,regua_resumo:grupo'
 where not exists (select 1 from config where chave = 'avisos_destino');
