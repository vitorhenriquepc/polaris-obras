-- 11/12: as quatro funções de IA do dia a dia passam do Haiku 4.5 para o Haiku 5.5, pensando pouco.
-- Vitor, 11/12: "pode fazer o teste do modelo novo nas outras funções e bora colocar isso para rodar".
--
-- Quem lê estas duas chaves (e só elas, conferido no código das funções e no banco):
--   webhook-whatsapp-v2 (v16)  — classifica cada mensagem de cliente;
--   isabela-atendimento (v14)  — a triagem da escada (precisa de resposta? já foi respondida?);
--   nps-resposta (v11)         — lê a nota da pesquisa de satisfação;
--   mensagem-gerar (v9)        — escreve os textos de usina que vão para aprovação.
-- A sugestão de resposta da escada (atendimento_sugestao_modelo) e a Isabela do grupo do pós-venda
-- (isabela_grupo_modelo) têm modelo próprio e não mudam.
--
-- O pedido muda com o modelo (pedidoIA, igual nas quatro): no Haiku 4.5 é o de sempre; no Haiku 5.5
-- o pensamento fica ligado com o esforço de ia_esforco, o teto sobe para 4.000 tokens e a resposta
-- vem no formato fechado (JSON com os campos de cada função; o mensagem-gerar é texto livre).
-- Sem pensar ("sem_pensar"), o Haiku 5.5 respondeu ao cliente em vez de classificar em 13 de 42
-- mensagens; por isso o esforço é baixo, e não zero.
--
-- Testado antes com mensagens de verdade, pelos modos de teste de cada função (nada gravado nem
-- enviado), depois de quatro mudanças nas instruções, que valem para os dois modelos: o número
-- sozinho é a nota; citar outra pessoa não é indicação; cancelar outra coisa não é sair; o aviso
-- automático de horário não responde nada na escada. Os números estão no CLAUDE.md, §4, "O modelo
-- das funções de IA do dia a dia". Aplicada às 11h10 de 11/12 (versão 20261211141049).
--
-- Para voltar ao modelo de antes (o ia_esforco não pesa no Haiku 4.5):
--   update config set valor = 'claude-haiku-4-5-20251001' where chave = 'ia_modelo';

insert into config (chave, valor) values ('ia_esforco', 'low')
  on conflict (chave) do update set valor = excluded.valor;

update config set valor = 'claude-haiku-5-5' where chave = 'ia_modelo';
