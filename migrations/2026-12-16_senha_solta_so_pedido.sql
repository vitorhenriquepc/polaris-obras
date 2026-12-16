-- 16/12: a regra (b) da senha solta vale só quando a equipe PEDE a senha.
--
-- Logo depois de aplicar 2026-12-16_senha_solta_escondida.sql, a simulação no histórico inteiro mostrou que a regra
-- (b) também valia para pergunta de sim ou não sobre a senha. Depois de "Vc tentou trocar a senha?" (3840, 15/09), a
-- resposta do cliente seria escondida, e uma delas é uma palavra comum, que aparece em outras 12 mensagens da obra.
-- Hoje a (b) vale só quando a última mensagem da equipe (ou nossa), até 60 minutos antes, pede a senha:
--   "qual a senha", "qual é a senha nova do aplicativo", "E qual sua senha?";
--   "me passa a senha", "consegue me passar o login e senha da CPFL?", "pode mandar a senha do Wi-Fi";
--   "preciso da senha"; "E a senha?", "Senha?".
-- Não pedem: "Vc tentou trocar a senha?", "Eles passaram essa senha?", "A senha funcionou?", "A senha precisa ser só
-- letras e números", "vai chegar pelo e-mail o link para criar o login e senha". Com "rede" ou "nome" na mensagem,
-- continua não valendo. A regra (a) (o cliente escreve "Senha" e manda a senha na mensagem seguinte) não muda.
--
-- No histórico inteiro, com esta regra, as mensagens escondidas seriam duas, as duas senhas de verdade, depois de um
-- pedido explícito: 4767 (22/09, "Qual a senha nova do aplicativo") e 4641 (29/09, "Consegue me passar o login e
-- senha da CPFL?"). As duas foram escondidas em 16/12 (mensagem_mascarada).
--
-- E as duas funções novas ficam só com o banco: o Supabase dá EXECUTE ao authenticated em toda função nova.

create or replace function public.senha_solta_pedida(p_obra uuid, p_grupo text, p_antes timestamptz, p_excluir bigint default null)
returns boolean
language sql stable security definer
set search_path to 'public'
as $$
  with ant as (
    select m.recebida_em,
           translate(lower(btrim(coalesce(m.texto, ''))), 'áàâãäéèêëíìîïóòôõöúùûüç', 'aaaaaeeeeiiiiooooouuuuc') as t,
           (m.remetente_nome = 'Sistema/Polaris' or coalesce(m.via_api, false) or coalesce(m.da_equipe, false)) as nossa
      from mensagens_recebidas m
     where m.obra_id = p_obra
       and (p_grupo is null or m.grupo_id = p_grupo)
       and m.recebida_em <= p_antes and m.recebida_em > p_antes - interval '60 minutes'
       and (p_excluir is null or m.id <> p_excluir)
       and coalesce(m.tipo, 'texto') = 'texto'
       and btrim(coalesce(m.texto, '')) <> ''
  )
  select p_obra is not null and (
    -- (a) a mensagem anterior do cliente, até 10 minutos antes, é só o rótulo ("Senha", "Senha:", "A senha é")
    coalesce((select a.t ~ '^((e|a|minha|e a|segue a|segue|ai vai a|ai a)\s+)?(senha|password|pass)(\s+(do|da|de)\s+(wi-?fi|wifi|modem|roteador|internet|net|rede))?(\s+(e|eh|seria|fica))?\s*[:=.\-]*\s*$'
                from ant a
               where not a.nossa and a.recebida_em > p_antes - interval '10 minutes'
               order by a.recebida_em desc limit 1), false)
    or
    -- (b) a última mensagem da equipe (ou nossa), até 60 minutos antes, PEDE a senha, sem pedir a rede. Pergunta de
    -- sim ou não sobre a senha ("Vc tentou trocar a senha?") não pede
    coalesce((select a.t !~ '\m(rede|nome)\M' and (
                     a.t ~ '\m(qual|quais)\M[^?.!\n]{0,25}\msenha'
                  or a.t ~ '\m(passa|passar|passe|manda|mandar|mande|envia|enviar|envie|informa|informar|informe|fala|falar|fale|digita|digitar|digite|coloca|colocar|coloque|escreve|escrever|escreva|confirma|confirmar|confirme)\M[^?.!\n]{0,25}\msenha'
                  or a.t ~ '\m(preciso|precisamos|precisaria|precisava)\M[^?.!\n]{0,15}\msenha'
                  or a.t ~ '^((e|a|e a|e sua|sua|e qual|qual)\s+)?senha(\s+(do|da|de)\s+\S+)?\s*\?+$')
                from ant a
               where a.nossa
               order by a.recebida_em desc limit 1), false)
  );
$$;

revoke execute on function public.senha_solta_parece(text) from authenticated;
revoke execute on function public.senha_solta_pedida(uuid, text, timestamptz, bigint) from authenticated;
