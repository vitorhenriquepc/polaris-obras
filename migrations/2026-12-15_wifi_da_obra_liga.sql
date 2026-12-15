-- O Wi-Fi da obra: liga a explicação automática (15/12).
--
-- Vitor, 15/12, à pergunta "ligo a explicação automática do nome da rede que não serve?": "ficou ótimo
-- suas recomendações, pode seguir isso". Com a chave em 1, quando o nome da rede que o cliente mandou
-- não serve para o inversor, a wifi-resposta manda a explicação no grupo, em cima da mensagem dele,
-- sem esperar aprovação (exceção à regra 3.5, como o aviso de fim de semana da Isabela: texto fixo,
-- montado no banco, wifi_texto_cliente). A mesma chave manda, uma vez, o aviso de que a senha também
-- tem de ser só letras e números (Growatt, Solis, GoodWe e a marca não lida; wifi_texto_senha). Quando
-- a rede não serve, o vendedor e a pós-venda são avisados com a chave ligada ou desligada.
--
-- Para desligar: valor '0'. Aí só a equipe é avisada, e o aviso diz que a explicação não saiu.

update public.config set valor = '1' where chave = 'wifi_aviso_auto_ativo';
