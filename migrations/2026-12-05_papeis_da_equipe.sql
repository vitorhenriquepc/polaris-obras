-- 2026-12-05 — O papel de cada um no cadastro da equipe
--
-- Por quê: decisão 4 da revisão "Responsáveis e avisos" (02/12), com o ok do Vitor em 05/12.
-- A Lívia estava como "Engenharia" e cuida do pós-venda. A Ana Claudia estava como "Vendedor"
-- e cuida do financeiro (o login dela já é do nível financeiro).
--
-- O que faz: o papel "Financeiro" entra na lista aceita; a Lívia passa a "Pós-venda" e a Ana a
-- "Financeiro", com "também vende" marcado. Ela é a vendedora de 12 obras (3 em andamento, a
-- última fechada em 26/11) e continua na lista de vendedores do card e do financeiro, que
-- aceita quem tem o papel "Vendedor" ou a marca `vende`.
--
-- O papel não escolhe aviso nenhum (CLAUDE.md §4, "Quem recebe o quê"): quem recebe sai de
-- resp_posvenda, resp_alertas, do vendedor da obra e da equipe de campo. No banco, só a
-- equipe_por_fone devolve o papel, para mostrar. Nada muda em quem recebe o quê.
--
-- O painel ganhou "Financeiro" na lista de papéis no mesmo dia. Com o painel de antes, abrir
-- a Ana em 👥 Equipe e salvar a devolveria a "Vendedor" (a lista não tinha a opção).

alter table public.equipe drop constraint equipe_papel_check;
alter table public.equipe add constraint equipe_papel_check
  check (papel = any (array['Vendedor', 'Instalador', 'Diretor', 'Pós-venda', 'Engenharia', 'Financeiro', 'Outro']));

update public.equipe set papel = 'Pós-venda'
 where id = '5183844d-90c1-43b2-bf92-e57b633a3af2' and papel = 'Engenharia';       -- Livia de Paula

update public.equipe set papel = 'Financeiro', vende = true
 where id = 'f70fb7a5-584c-4d43-bc96-0b349f879798' and papel = 'Vendedor';         -- Ana Claudia
