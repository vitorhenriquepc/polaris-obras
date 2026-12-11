-- 2026-12-10_aviso_da_noite.sql
-- O aviso de horário também para quem escreve depois das 18h num dia útil (Vitor, 10/12: "quando o
-- cliente manda mensagem depois das 18 horas, no meio da semana, a mensagem automática não está caindo
-- para ele, somente final de semana ... se ninguém responder ele em 2 horas, pode lançar essa mensagem
-- no grupo, falando que no próximo dia ... a partir do horário das 8 horas").
--
-- Quem decide é a isabela-atendimento (v10), a mesma escada do aviso de fim de semana: a IA lê a
-- conversa e só avisa o que precisa de resposta; a resposta de gente da equipe tira o cliente da
-- lista. É exceção à regra 3.5, como o aviso de fim de semana (texto fixo, chave própria).
--   * passadas 2 h (atendimento_noite_min) da mensagem mandada depois das 18h de um dia útil, e até
--     as 21h (atendimento_noite_hora_fim), sai o texto abaixo, com "amanhã (quinta-feira, 11/12)" ou,
--     na sexta e na véspera de feriado, "na segunda-feira (15/12)";
--   * a de sexta (ou de véspera de feriado) que passa das 21h sem resposta ganha o aviso de fim de
--     semana no dia seguinte, das 8h às 20h, como o de sábado;
--   * um aviso de horário por folga em cada grupo (da noite de um dia útil, ou do fim de semana); a
--     mensagem do expediente sem resposta continua com a escada (vendedor e pós-venda).
-- Medido nos 60 dias até 10/12: 69 noites de dia útil com mensagem de cliente depois das 18h; em 33 a
-- equipe respondeu em até 2 h; em 36 a resposta só veio no dia seguinte ou não veio (17 começaram às
-- 18h, 8 às 19h, 3 às 20h e 8 depois das 21h).
-- Nasce desligado (atendimento_noite_ativo = 0): liga depois da simulação.
insert into public.config (chave, valor) values
  ('atendimento_noite_ativo', '0'),
  ('atendimento_noite_min', '120'),
  ('atendimento_noite_hora_fim', '21'),
  ('atendimento_noite_texto', E'Olá! 👋 Aqui é a Isabela, da Polaris Energia Solar.\n\nRecebemos sua mensagem! Nosso atendimento é de segunda a sexta, das 8h às 18h — {quando}, a partir das 8h, alguém da nossa equipe retoma o contato com você por aqui. 🙏\n\n*Equipe Polaris Energia Solar* ☀️')
on conflict (chave) do nothing;
