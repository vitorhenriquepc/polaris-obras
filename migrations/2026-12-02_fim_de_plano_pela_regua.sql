-- 02/12 (item 16): o aviso de fim de cortesia / vencimento de plano passa pela
-- aprovação (Vitor: "não pode enviar direto").
--
-- A plano-vencimento (9h, seg–sex) mandava o aviso direto ao cliente, com preço e
-- oferta, sem passar pela Lívia (§4, "Fim da cortesia"). Desde a v7 ela põe o texto
-- na régua como `aguardando`, no modelo novo plano_vencimento: aparece em Pós-venda ›
-- Régua (get_regua_aprovacoes), conta no selo e, aprovado, sai no disparo das 17h no
-- grupo do cliente (regua_fila usa o texto_custom). Sem grupo, a régua não manda e a
-- equipe recebe "avisar à mão". Ainda não disparou para ninguém: o primeiro
-- vencimento é 17/04/2027.
--
-- O modelo é de evento (repetivel): um contrato tem o aviso D-30 e o D-7, e um
-- cliente renova ano a ano. condicao = 'sempre' (não pede autorização de marketing:
-- é aviso de contrato); a régua respeita opt-out e o "pediu para sair?".

insert into regua_modelos (codigo, nome, icone, dia, tipo, condicao, texto, ativo, ordem,
                           janela_dias, precisa_aprovacao, gerado_por_ia, repetivel, envio_proprio)
values ('plano_vencimento', 'Fim da cortesia / vencimento do plano (D-30 e D-7)', '🔔', 0, 'da',
        'sempre', '{texto_custom}', true, 97, 7, true, false, true, false)
on conflict (codigo) do nothing;
