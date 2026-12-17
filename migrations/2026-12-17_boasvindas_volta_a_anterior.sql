-- 2026-12-17 — As boas-vindas da régua (d2_boasvindas) voltam ao texto de antes
--
-- Por quê: o Vitor viu no grupo do pós-venda a versão curta (2026-12-16_boasvindas_curta.sql, no ar desde as 21h51 de
-- 16/12) e não gostou: "Não gostei dessa mensagem consegue enviar uma parecida com a anterior porém melhor ou algo
-- semelhante". Enquanto ele não escolhe a versão nova (mandada de exemplo ao grupo do pós-venda), volta o texto de antes,
-- para a boas-vindas da fila (18/12) não sair com o texto de que ele não gostou. Nenhuma boas-vindas saiu com a versão
-- curta: a única da fila é a de 18/12.
--
-- A trava só troca se o texto de hoje for o curto (md5 97c55c1e...) e confere que o texto que fica é o de antes (md5
-- 8ad7646e..., o mesmo das 55 boas-vindas que já saíram, refeito a partir delas).
--
-- Escrita na noite de 16/12 e aplicada às 07h47 de 17/12: o texto no ar é o de antes (md5 8ad7646e...), e a boas-vindas
-- da fila (18/12) volta a ter 643 caracteres. A versão nova (uns 590, as mesmas três dicas com a abertura "sua usina já
-- está gerando há alguns dias! Veja como aproveitar ao máximo:") foi ao grupo do pós-venda de exemplo no mesmo minuto.

do $do$
declare n int;
begin
  update public.regua_modelos
     set texto = '☀️ *{nome}, alguns dias de sistema gerando — e agora vale falar de como aproveitar ao máximo.*' || E'\n\n'
              || '🔌 *Use mais energia durante o dia* — máquina de lavar, ar-condicionado e bomba d''água rendem mais quando o sol está forte.' || E'\n\n'
              || '🧾 *A primeira conta já vem com desconto* — mas ainda não o total. A compensação leva um ou dois ciclos para entrar cheia, então não estranhe se a economia crescer nos próximos meses.' || E'\n\n'
              || '💧 *Não precisa limpar as placas agora* — a chuva dá conta nos primeiros meses. Avisamos quando for a hora.' || E'\n\n'
              || '📱 Qualquer dúvida no aplicativo, é só chamar aqui.' || E'\n\n'
              || 'Estamos neste grupo sempre que precisar. 🤝' || E'\n\n'
              || '*Equipe Polaris Energia Solar* ☀️'
   where codigo = 'd2_boasvindas' and md5(texto) = '97c55c1ee5fc2ecce6d2e99fe6c1bcd3';
  get diagnostics n = row_count;
  if n <> 1 then
    raise exception 'd2_boasvindas: o texto de hoje não é o curto (md5 diferente); nada foi trocado';
  end if;
  if (select md5(texto) from public.regua_modelos where codigo = 'd2_boasvindas') <> '8ad7646e07bf70aae6f0d5a71c957b98' then
    raise exception 'd2_boasvindas: o texto que ficaria não é o de antes; nada foi trocado';
  end if;
end $do$;
