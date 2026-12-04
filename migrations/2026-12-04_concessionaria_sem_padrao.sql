-- 2026-12-04 — Desfaz o padrão CPFL da concessionária (aplicado às 12h28)
--
-- Por quê: o padrão 'CPFL' de obras.concessionaria (2026-12-04_concessionaria_padrao_cpfl.sql,
-- das 10h49) foi desfeito a pedido do Vitor: "não precisa deixar padrão CPFL, não estou
-- utilizando essa informação". O campo sai do card do mesmo jeito.
--
-- O que muda: a obra nova nasce com a concessionária em branco, e as mensagens dizem
-- "concessionária de energia" no lugar do nome (cpfl_texto, nome_concessionaria,
-- regua_texto, o nomeConc do painel e o foto-obra). O quadro, a agenda e a
-- atendimento_fatos mostram CPFL quando está em branco. A obra que já existe guarda o
-- que tinha.
--
-- Nenhuma obra nasceu do padrão: as 13 cadastradas entre 10h49 e 12h28 vieram pelo card,
-- que manda o campo junto (12 com CPFL e a 5109, de São Paulo, com Enel).
--
-- "set default null" no lugar de "drop default", que o MCP segura (armadilha 32). O efeito é
-- o mesmo: insert sem a coluna grava nulo.

alter table public.obras alter column concessionaria set default null;
