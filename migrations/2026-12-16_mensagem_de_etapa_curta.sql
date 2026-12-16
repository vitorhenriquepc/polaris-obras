-- 16/12: a mensagem de etapa curta, com a notícia na primeira linha (item 2 da proposta das mensagens
-- curtas, aprovada pelo Vitor em 15/12: "pode fazer todas as recomendações"; a proposta é
-- https://claude.ai/artifact/Q26oE7UM8HuF6iUgd6hRjC).
--
-- Até aqui o painel (buildWA) mandava, em toda mudança de etapa:
--   Olá *MARIA RIBEIRO DOS SANTOS*! 👋
--   Estamos realizando a *compra dos equipamentos* do seu projeto!
--   📍 Etapa atual: *Compra do Material*
--   ⏱️ Prazo: 1 a 2 dias úteis
--   Você pode acompanhar sua obra em tempo real neste link:
--   (link)
--   *Equipe Polaris Energia Solar* ☀️
-- O nome completo do cadastro, em maiúsculas em 37 de 57 obras recentes, e a notícia na 3ª linha; só 54%
-- dos clientes escreviam no grupo em 24 h depois dela (contra 79% no agendamento, com a notícia em cima).
-- Agora:
--   🛒 *Marta, estamos comprando os equipamentos da sua usina.*
--   Prazo: 1 a 2 dias úteis. Por enquanto, nada para você fazer.
--   Acompanhe: (link)
--   *Equipe Polaris Energia Solar* ☀️
-- msg_curta é a notícia, escrita para vir depois do primeiro nome ("Marta, ..."; sem nome, a primeira
-- letra vira maiúscula), e msg_acao é o que vem depois do prazo (prazo_texto): o que o cliente faz, ou o
-- que vem a seguir. {concessionaria} vira o nome da concessionária da obra ou "concessionária de
-- energia" (nomeConc do painel). Etapa sem msg_curta segue com o texto de antes (mensagem_wa), que fica
-- como estava: a manutenção e o eletroposto, por enquanto, e a aba do painel aberta antes da troca.
-- A etapa 8 (a ativação) e a Execução com a instalação marcada têm texto próprio no painel.

alter table public.etapas add column if not exists msg_curta text;
alter table public.etapas add column if not exists msg_acao text;
comment on column public.etapas.msg_curta is
  'A notícia da mensagem de etapa, para vir depois do primeiro nome ("Marta, estamos comprando..."). {concessionaria} vira o nome da concessionária. Vazia: o painel usa mensagem_wa, no formato de antes (16/12).';
comment on column public.etapas.msg_acao is
  'O que vem depois do prazo na mensagem de etapa: o que o cliente faz, ou o próximo passo. {concessionaria} vira o nome da concessionária (16/12).';

update public.etapas e set msg_curta = v.curta, msg_acao = v.acao
from (values
  (0, 'seja bem-vindo(a) à Polaris Energia Solar!', 'Por aqui você recebe cada passo da sua obra.'),
  (1, 'seu contrato foi confirmado! Em breve começamos o projeto técnico.', 'Por enquanto, nada para você fazer.'),
  (2, 'estamos fazendo o projeto técnico e a documentação da sua usina.', 'Depois, enviamos para a aprovação da {concessionaria}.'),
  (3, 'seu projeto foi enviado para aprovação na {concessionaria}.', 'Avisamos aqui assim que for aprovado.'),
  (4, 'estamos comprando os equipamentos da sua usina.', 'Por enquanto, nada para você fazer.'),
  (5, 'os equipamentos da sua usina estão a caminho.', 'Avisamos aqui a data da instalação.'),
  (6, 'a instalação está em andamento no seu imóvel.', 'Ao terminar, mandamos aqui as fotos e o relatório.'),
  (7, 'a instalação terminou, e agora falta a vistoria da {concessionaria}.', 'Ela troca o medidor e libera a usina; avisamos aqui com a data.')
) as v(numero, curta, acao)
where e.trilha = 'padrao' and e.numero = v.numero;
