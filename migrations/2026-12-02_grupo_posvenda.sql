-- 2026-12-02 — O grupo interno do pós-venda
--
-- Por quê: o Vitor criou em 02/12 o grupo "Polaris - Pós venda" para concentrar os avisos
-- da equipe, que hoje chegam no privado de cada um. A divisão aprovada: começar pelos
-- avisos fixos do dia (7h30, 8h, 10h40 e 11h) durante uma semana, depois o resto, com
-- menção à Lívia no que pede ação dela. O aviso de 1 h ao vendedor continua no privado.
-- A revisão de quem recebe o quê está em https://claude.ai/artifact/14aH4BeZm52NSuRxk62zf8.
--
-- O que faz: cria a chave config.posvenda_grupo_id. O id do grupo foi gravado na config em
-- 02/12 e não vai neste arquivo, porque o repositório é público. O link de convite também
-- não vai: com ele, qualquer um entra no grupo. Nenhuma função lê a chave ainda.
--
-- Conferido no mesmo dia pelo resolver-grupos-lote ({convite, membros: true}, só leitura).
-- Às 21h a v8 disse que o grupo tinha 4 pessoas, a Isabela fora. Estava errado: a Isabela
-- vem no grupo pelo LID, não pelo telefone (CLAUDE.md, armadilha 54), e o "final 3075" sem
-- cadastro era ela. A v10 procura pelos dois. Às 23h27 eram 5 pessoas: Lívia, Vitor
-- (administrador), Ana Claudia, a Isabela e um número fora do cadastro da equipe (final
-- 0335). Antes de ligar qualquer aviso, rode de novo:
--   select net.http_post(url := '<projeto>/functions/v1/resolver-grupos-lote',
--     headers := jsonb_build_object('Content-Type', 'application/json'),
--     body := jsonb_build_object('token', (select valor from config where chave = 'cron_token'),
--                                'convite', '<link do grupo>', 'membros', true));
-- e leia a resposta em net._http_response.

insert into config (chave, valor)
select 'posvenda_grupo_id', ''
 where not exists (select 1 from config where chave = 'posvenda_grupo_id');
