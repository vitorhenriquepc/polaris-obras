-- 2026-12-10_isabela_escada_de_modelos.sql
-- A Isabela do grupo do pós-venda passa a usar dois modelos: o Haiku 5.5 na consulta e o Opus 5.5 na
-- análise (Vitor, 10/12: "que seja o mais inteligente possível ... e que gaste o mínimo de crédito
-- possível"). Quem decide é a isabela-grupo v4:
--   * pergunta que pede análise ou escrita ("por que", "analisa", "compara", "escreve", "mensagem para",
--     "anota", "marca", "segura", "tira da fila", "aprende"... a regra PEDE_FORTE) vai direto ao Opus;
--   * o resto vai ao Haiku; se ele erra, ou põe número sem origem (regra 3.1), o Opus refaz do começo,
--     menos quando o Haiku já propôs ação ou escreveu rascunho (não duplica);
--   * o texto fixo (as regras e as ferramentas) fica no cache por 1 hora (isabela_grupo_cache_ttl; '5m'
--     volta ao cache de 5 minutos).
-- Medido em 10/12 às 20h37, as mesmas 14 perguntas de verdade nos três modelos, em modo simular (nada
-- foi ao grupo). Os erros foram 429 de pedidos simultâneos demais (42 de uma vez), não do modelo:
--   modelo        respondeu  custo médio por pergunta   tempo médio
--   Haiku 5.5     14 de 14   US$ 0,0013                 6,5 s
--   Sonnet 5.5    13 de 14   US$ 0,0225                 6,3 s
--   Opus 5.5      12 de 14   US$ 0,042                  9,0 s
-- Nas consultas (régua, usinas sem internet, geração do Alessandro, esperas, quadro, amanhã, a lista de
-- comandos) o Haiku acertou como o Opus. Errou onde é preciso pensar: no "por que a usina do Heitor está
-- parada" não achou a conversa de 12/11 e 17/11 no grupo do cliente (o Opus e o Sonnet acharam); no "anota
-- que o problema é o inversor" propôs anotar uma causa que não valeria (a usina está operando), e só o
-- Opus propôs a anotação na obra. As duas perguntas caem na regra PEDE_FORTE e vão direto ao Opus.
-- Estimativa com a escada: ~US$ 0,014 por pergunta, contra US$ 0,042 só com o Opus (dois terços a menos).
-- Para voltar a usar só o Opus: update public.config set valor = 'claude-opus-5-5'
--                                where chave = 'isabela_grupo_modelo';
update public.config set valor = 'claude-haiku-5-5' where chave = 'isabela_grupo_modelo';
insert into public.config (chave, valor) values
  ('isabela_grupo_modelo_forte', 'claude-opus-5-5'),
  ('isabela_grupo_cache_ttl', '1h')
on conflict (chave) do update set valor = excluded.valor;
