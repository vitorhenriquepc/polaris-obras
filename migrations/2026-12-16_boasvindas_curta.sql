-- 2026-12-16 — As boas-vindas da régua (d2_boasvindas) ficam curtas
--
-- Por quê: a proposta das mensagens curtas, aprovada pelo Vitor em 15/12 ("pode fazer todas as recomendações"), pôs como
-- regra a notícia ou o pedido na 1ª linha e até uns 300 caracteres fora o link. As boas-vindas tinham ficado de fora do
-- encurtamento de 16/12: 640 caracteres, com três dicas, a do aplicativo e o "estamos neste grupo". O Vitor viu a
-- mensagem de exemplo no grupo do pós-venda (21h46 de 16/12), pediu a versão curta e aprovou: "pode trocar e mandar o
-- exemplo no grupo". Aplicada às 21h51 de 16/12; o modelo no ar é o testado (md5 97c55c1e...), e a boas-vindas da fila
-- (18/12) já sai com ele (288 caracteres, antes 643). O exemplo foi ao grupo do pós-venda às 21h51.
-- Desfeita às 07h47 de 17/12 (2026-12-17_boasvindas_volta_a_anterior.sql): o Vitor não gostou da versão curta e pediu
-- uma parecida com a de antes. Nenhuma boas-vindas saiu com ela.
--
-- Fica: a dica principal (usar mais energia de dia), agora na primeira linha, o aviso de que o desconto da conta cresce
-- nas primeiras contas e o convite para tirar dúvidas no grupo. Sai: a dica de não limpar as placas agora (a limpeza e a
-- revisão voltam na mensagem de 6 meses), a linha do aplicativo, o "estamos neste grupo" e a explicação dos ciclos da
-- compensação. Com o nome "Vitor", 285 caracteres; empresa sem nome lê "Olá, sua usina está gerando..." (nome_tratamento),
-- como nos pedidos da conta.
--
-- O texto é montado na hora do envio (regua_texto): a troca vale também para a boas-vindas que está na fila (18/12). As 55
-- que já saíram ficam como saíram (regua_contatos.texto_enviado). A trava abaixo só troca se o texto de hoje for o de
-- antes (md5 8ad7646e...), para não passar por cima de uma mudança feita depois.
--
-- O texto de antes:
--   ☀️ *{nome}, alguns dias de sistema gerando — e agora vale falar de como aproveitar ao máximo.*
--
--   🔌 *Use mais energia durante o dia* — máquina de lavar, ar-condicionado e bomba d'água rendem mais quando o sol está
--   forte.
--
--   🧾 *A primeira conta já vem com desconto* — mas ainda não o total. A compensação leva um ou dois ciclos para entrar
--   cheia, então não estranhe se a economia crescer nos próximos meses.
--
--   💧 *Não precisa limpar as placas agora* — a chuva dá conta nos primeiros meses. Avisamos quando for a hora.
--
--   📱 Qualquer dúvida no aplicativo, é só chamar aqui.
--
--   Estamos neste grupo sempre que precisar. 🤝
--
--   *Equipe Polaris Energia Solar* ☀️

do $do$
declare n int;
begin
  update public.regua_modelos
     set texto = '☀️ *{nome}, sua usina está gerando: use mais energia de dia.*' || E'\n'
              || 'Máquina de lavar, ar-condicionado e bomba d''água rendem mais com o sol forte.' || E'\n'
              || 'A primeira conta já vem com desconto, que aumenta nas próximas 1 ou 2 contas. Qualquer dúvida, é só chamar aqui.'
              || E'\n' || '*Equipe Polaris Energia Solar* ☀️'
   where codigo = 'd2_boasvindas' and md5(texto) = '8ad7646e07bf70aae6f0d5a71c957b98';
  get diagnostics n = row_count;
  if n <> 1 then
    raise exception 'd2_boasvindas: o texto de hoje não é o esperado (md5 diferente); nada foi trocado';
  end if;
end $do$;
