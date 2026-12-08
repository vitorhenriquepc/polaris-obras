-- 2026-12-08 — "Pediu para sair?" e "número desconhecido no privado" também no grupo do pós-venda
--
-- Por quê: é o fim da segunda fase da divisão aprovada em 02/12 (Vitor, 07/12: "pode continuar
-- com a segunda etapa já"). Na noite de 07/12 doze tipos de aviso foram ao grupo; estes dois
-- ficaram no privado até o webhook-whatsapp-v2 v9 (publicado às 20h03 de 07/12, o primeiro com
-- o avisar_equipe.ts) provar com mensagem de verdade. Conferido às 11h05 de 08/12: das 20h14 de
-- 07/12 às 11h00 de 08/12, 134 chamadas da Z-API ao webhook, todas com a versão 9 e status 200
-- (as duas com 403, às 20h03, foram o teste de token errado), e 76 mensagens gravadas, 68 delas
-- de 08/12. Nenhum dos dois avisos aconteceu nesse tempo, então eles ainda não passaram pelo
-- grupo de verdade: o primeiro de cada um é a prova.
--
-- O que muda: acrescenta optout:grupo e privado_desconhecido:grupo em config.avisos_destino.
-- Como a chave ficou desde 03/12 (só as duas primeiras mudanças tinham migração):
--   03/12 10h52  conferencia, pendencias, vinculo, regua_resumo  (2026-12-03_avisos_no_grupo.sql)
--   07/12 10h07  resumo  (resumo-mensal v4)
--   07/12 20h08  indicacao, aniversario, autoleitura, entrega, marcos, ia_aprovar, regua_disparo,
--                tarifa, transcricao, usinas, escada, nps
--   08/12        optout, privado_desconhecido  (esta)
-- Se o envio ao grupo falha, o aviso cai no privado de quem está no pós-venda, como antes.
--
-- Para voltar estes dois ao privado:
--   update config set valor = regexp_replace(valor, ',(optout|privado_desconhecido):grupo', '', 'g')
--    where chave = 'avisos_destino';

update config
   set valor = valor || ',optout:grupo'
 where chave = 'avisos_destino'
   and valor !~ '(^|,)optout:';

update config
   set valor = valor || ',privado_desconhecido:grupo'
 where chave = 'avisos_destino'
   and valor !~ '(^|,)privado_desconhecido:';
