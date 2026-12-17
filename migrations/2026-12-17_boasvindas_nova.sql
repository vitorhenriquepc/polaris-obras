-- 2026-12-17 — As boas-vindas da régua (d2_boasvindas) ganham a versão nova, parecida com a de antes
--
-- Por quê: o Vitor não gostou da versão curta (2026-12-16_boasvindas_curta.sql) e pediu "uma parecida com a anterior
-- porém melhor". O texto de antes voltou às 07h47 de 17/12 (2026-12-17_boasvindas_volta_a_anterior.sql), e a versão nova
-- foi ao grupo do pós-venda de exemplo no mesmo minuto. Ele aprovou: "pode colocar essa no lugar".
--
-- Ficam as três dicas separadas, como na de antes (usar energia de dia, a primeira conta com desconto, não limpar as
-- placas agora), o aplicativo e o grupo. Muda:
--   - a abertura diz logo que a usina está gerando ("sua usina já está gerando há alguns dias! Veja como aproveitar ao
--     máximo:"; era "alguns dias de sistema gerando — e agora vale falar de como aproveitar ao máximo.");
--   - a dica do dia diz que ligar os aparelhos com o sol forte "dá mais economia": o kWh usado na hora vale mais que o
--     compensado (CLAUDE.md §7, economia_por_kwh). Era "rendem mais quando o sol está forte";
--   - a da conta diz o mesmo em menos palavras;
--   - a linha do aplicativo e a do grupo viram uma só ("Estamos sempre por perto! 🤝").
-- Com o nome "Vitor", 588 caracteres (a de antes, 641; a curta, 285). Empresa sem nome lê "Olá, sua usina já está
-- gerando..." (nome_tratamento). Testado antes, num bloco desfeito no fim, com a boas-vindas da fila (18/12): 591
-- caracteres, nenhuma {chave} sobrando, e a máscara de senha não muda nada.
--
-- O texto é montado na hora do envio (regua_texto): a troca vale para a boas-vindas da fila (18/12). As que já saíram
-- ficam como saíram. A trava só troca se o texto de hoje for o de antes (md5 8ad7646e...) e confere que o texto que fica
-- é o testado (md5 0cd3e679...).
--
-- Aplicada às 07h54 de 17/12: o texto no ar é o testado (md5 0cd3e679...), e a boas-vindas da fila (18/12) já sai com
-- ele (591 caracteres, nenhuma {chave} sobrando, a máscara de senha sem mudar nada).

do $do$
declare n int;
begin
  update public.regua_modelos
     set texto = '☀️ *{nome}, sua usina já está gerando há alguns dias!* Veja como aproveitar ao máximo:' || E'\n\n'
              || '🔌 *Use mais energia durante o dia* — ligar a máquina de lavar, o ar-condicionado e a bomba d''água com o sol forte dá mais economia.' || E'\n\n'
              || '🧾 *A primeira conta já vem com desconto* — e a economia cresce nas próximas 1 ou 2 contas, até a compensação entrar inteira.' || E'\n\n'
              || '💧 *Não precisa limpar as placas agora* — a chuva dá conta nos primeiros meses. Avisamos quando for a hora.' || E'\n\n'
              || '📱 Qualquer dúvida no aplicativo ou na conta, é só chamar aqui no grupo. Estamos sempre por perto! 🤝' || E'\n\n'
              || '*Equipe Polaris Energia Solar* ☀️'
   where codigo = 'd2_boasvindas' and md5(texto) = '8ad7646e07bf70aae6f0d5a71c957b98';
  get diagnostics n = row_count;
  if n <> 1 then
    raise exception 'd2_boasvindas: o texto de hoje não é o de antes (md5 diferente); nada foi trocado';
  end if;
  if (select md5(texto) from public.regua_modelos where codigo = 'd2_boasvindas') <> '0cd3e679095425271748a169143963ea' then
    raise exception 'd2_boasvindas: o texto que ficaria não é o testado; nada foi trocado';
  end if;
end $do$;
