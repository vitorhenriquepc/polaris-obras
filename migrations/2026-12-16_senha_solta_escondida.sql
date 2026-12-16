-- 16/12: a senha mandada sozinha, numa mensagem só dela, também é escondida.
--
-- O caso (3605, 08h33 de 16/12). A pergunta do Wi-Fi que as 8 obras receberam às 17h35 de 15/12 pedia só o nome
-- da rede, e a Lívia passou a pedir a senha à mão no grupo ("E qual sua senha?"). O cliente respondeu em três
-- mensagens: "Bom dia", "Senha" e, 25 s depois, a senha, sozinha. A máscara só esconde o que vem depois da palavra
-- senha na MESMA mensagem ("Senha: X", "a senha é X"), então a senha ficou gravada como veio em
-- mensagens_recebidas (com 8 caracteres, ela não foi à IA da classificação, que só lê mensagem de 12 ou mais). Foi
-- escondida à mão às 08h37 (mensagem_mascarada, motivo
-- "senha mandada sozinha, logo depois de \"Senha\" (16/12)"), e o card ganhou "a senha veio" (obra_wifi_evento
-- 'senha_recebida'). Ela não foi para nenhum outro lugar: nem para o grupo do pós-venda, nem para a escada, nem
-- para o histórico do Wi-Fi; a trava do webhook (webhook_vistos) guardava o md5 dela, trocado pelo do texto
-- escondido.
--
-- O que muda: a mensagem do cliente que é uma palavra só, do tamanho de uma senha de Wi-Fi (8 a 63 caracteres),
-- vira "Senha: ***" quando o contexto diz que é a senha:
--   (a) a mensagem anterior do cliente no mesmo grupo, até 10 minutos antes, é só o rótulo: "Senha", "Senha:",
--       "A senha é", "senha do wifi:" (o caso de hoje); ou
--   (b) a última mensagem da equipe (ou nossa) no mesmo grupo, até 60 minutos antes, pede a senha sem pedir a rede
--       ("E qual sua senha?", "Qual a senha?", "manda a senha do Wi-Fi"). Com "rede" ou "nome" na mensagem (o
--       nosso modelo "Mande aqui o nome da rede e a senha"), a palavra solta pode ser o nome da rede e não é
--       escondida.
-- Não esconde: link, e-mail, risada ("kkkkkkkk"), as palavras de sempre ("obrigado", "perfeito", "combinado",
-- "entendido"...), mensagem da equipe ou nossa, e o que não tem letra nem número.
--
-- "Senha: ***" é o mesmo formato da máscara de sempre: a wifi-resposta reconhece a mensagem como a da senha
-- (wifi_contexto 'senha'), o card mostra "a senha veio" e a pós-venda recebe o aviso, como na senha com rótulo.
--
-- Onde vale: o gatilho mascara_credencial (o que fica gravado) e a mascarar_credenciais_obra (o texto que o webhook
-- manda à IA da classificação; o webhook v21 passa a chamá-la também para a palavra solta). A mascara() do
-- webhook e da escada, em JavaScript, não tem o contexto (as mensagens anteriores) e não muda.
--
-- Ficam de fora: a senha mandada junto com outra palavra sem o rótulo ("CasaSilva 12345678"), a senha que vem
-- depois de a equipe pedir a rede e a senha juntas, e a que vem em áudio.

create or replace function public.senha_solta_parece(p_texto text)
returns boolean
language sql immutable
set search_path to 'public'
as $$
  -- uma palavra só, do tamanho de uma senha de Wi-Fi (WPA2: de 8 a 63 caracteres), com letra ou número
  select coalesce(
        btrim(p_texto) ~ '^\S{8,63}$'
    and btrim(p_texto) ~ '[[:alnum:]]'
    and btrim(p_texto) !~ '\*\*\*'
    -- link
    and btrim(p_texto) !~* '(://|^www\.|\.(com|net|org|gov)(\.br)?(/|$)|\.br(/|$))'
    -- e-mail
    and btrim(p_texto) !~* '^[^@[:space:]]+@[^@[:space:]]+\.[a-z]{2,}$'
    -- risada
    and lower(btrim(p_texto)) !~ '^([kh]|ha|he|hi|rs|hua|ah|eh|ja)+[!?.]*$'
    -- as palavras de sempre (sem acento, sem a pontuação e o emoji do fim, com a letra repetida: "obrigadooo",
    -- "obrigada🙏🙏🙏")
    and regexp_replace(
          translate(lower(btrim(p_texto)), 'áàâãäéèêëíìîïóòôõöúùûüç', 'aaaaaeeeeiiiiooooouuuuc'),
          '[^[:alnum:]]+$', '')
        !~ '^(obrigad[oa]+s?|obg+|perfeit[oa]+|perfeitinh[oa]+|entendid[oa]+|entendi+|combinad[oa]+|certinh[oa]+|maravilh[oa]+|tranquil[oa]+|aguardando+|aguardo+|exatamente+|agradec[oa]+|agradecid[oa]+|excelente+|beleza+|blz+|ok+|okay+|sim+|show+|otimo+|top+|massa+|valeu+|bomdia+|boatarde+|boanoite+|certeza+|verdade+|confirmad[oa]+|recebid[oa]+|parabens+|amem+|gratidao+|abracos?|desculpa+|desculpe+|claro+|isso+|pronto+|feito+|enviad[oa]+|mandad[oa]+)$'
  , false);
$$;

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
    -- (b) a última mensagem da equipe (ou nossa), até 60 minutos antes, PEDE a senha (pergunta, ou "manda",
    -- "passa", "qual"...) sem pedir a rede. "Vai chegar pelo e-mail o link para criar o login e senha" não pede
    coalesce((select a.t ~ '\msenha' and a.t !~ '\m(rede|nome)\M'
                     and (a.t ~ '\?' or a.t ~ '\m(qual|quais|passa|passar|passe|manda|mandar|mande|envia|enviar|envie|informa|informar|informe|digita|digitar|digite|confirma|confirmar|confirme|fala|falar|fale|coloca|colocar|coloque|escreve|escrever|escreva|preciso|precisamos|precisa)\M')
                from ant a
               where a.nossa
               order by a.recebida_em desc limit 1), false)
  );
$$;

create or replace function public.mascarar_credenciais_obra(p_texto text, p_obra uuid)
returns text
language sql stable security definer
set search_path to 'public'
as $$
  -- 16/12: a palavra solta logo depois do pedido da senha (senha_solta_pedida) é a senha
  select case
    when p_obra is not null and public.senha_solta_parece(p_texto)
         and public.senha_solta_pedida(p_obra, null, now(), null) then 'Senha: ***'
    else public.mascarar_credenciais(p_texto, p_obra is not null and public.obra_wifi_em_conversa(p_obra))
  end;
$$;

create or replace function public.mascara_credencial()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
-- security definer: a anotação em mensagem_mascarada (só admin) não pode derrubar a
-- gravação de quem não é admin
declare t text; v_texto text; v_transc text; v_wifi boolean := false; v_motivo text := 'senha escondida (02/12)';
begin
  -- 15/12 (noite): a nossa mensagem automática é texto nosso, sem a senha de ninguém. O modelo da
  -- pergunta do Wi-Fi ("Rede:" e "Senha:" vazios, para o cliente preencher) fica gravado como saiu.
  if new.remetente_nome = 'Sistema/Polaris' and new.contexto = 'automatica' then return new; end if;
  t := coalesce(new.transcricao, new.texto);
  if t is null then return new; end if;

  -- texto curto, com e-mail e uma linha que parece senha logo depois
  if length(t) < 220
     and t ~* '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
     and t ~ E'@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}\\s*\\n\\s*\\S{6,}'
     and t !~* '(https?://|apps\.apple|play\.google)'
  then
    insert into mensagem_mascarada (id, obra_id, motivo, tamanho_original)
    values (new.id, new.obra_id, 'possível credencial detectada na entrada', length(t))
    on conflict (id) do nothing;
    new.texto := '[credencial removida por segurança — mensagem com login e senha]';
    new.transcricao := null;
    return new;
  end if;

  -- 02/12: esconde só o valor da senha (e o login junto), sem apagar a conversa.
  -- 15/12 (noite): com a pergunta do Wi-Fi aberta na obra, "a senha é X" também esconde o X
  if new.obra_id is not null and t ~* '(senha|password|passw|\mpwd\M|\mpin\M|\mpass\M)' then
    v_wifi := public.obra_wifi_em_conversa(new.obra_id);
  end if;
  v_texto := public.mascarar_credenciais(new.texto, v_wifi);
  v_transc := public.mascarar_credenciais(new.transcricao, v_wifi);

  -- 16/12: a senha mandada sozinha, numa mensagem só dela, logo depois de "Senha" (do próprio cliente) ou de a
  -- equipe pedir a senha ("E qual a senha?"). Sem a palavra senha na mensagem, a regra de cima não a vê
  if new.obra_id is not null and new.texto is not null
     and coalesce(new.tipo, 'texto') = 'texto'
     and not coalesce(new.da_equipe, false)
     and coalesce(new.remetente_nome, '') <> 'Sistema/Polaris'
     and not coalesce(new.via_api, false)
     and public.senha_solta_parece(v_texto)
     and public.senha_solta_pedida(new.obra_id, new.grupo_id, coalesce(new.recebida_em, now()), new.id) then
    v_texto := 'Senha: ***';
    v_motivo := 'senha mandada sozinha, numa mensagem só dela (16/12)';
  end if;

  if v_texto is distinct from new.texto or v_transc is distinct from new.transcricao then
    insert into mensagem_mascarada (id, obra_id, motivo, tamanho_original)
    values (new.id, new.obra_id, v_motivo, length(t))
    on conflict (id) do nothing;
    new.texto := v_texto;
    new.transcricao := v_transc;
  end if;
  return new;
end $function$;

-- quem chama (armadilha 10): só o banco (o gatilho e a mascarar_credenciais_obra, que o webhook chama com o
-- service_role)
revoke execute on function public.senha_solta_parece(text) from public;
revoke execute on function public.senha_solta_parece(text) from anon;
grant  execute on function public.senha_solta_parece(text) to service_role;
revoke execute on function public.senha_solta_pedida(uuid, text, timestamptz, bigint) from public;
revoke execute on function public.senha_solta_pedida(uuid, text, timestamptz, bigint) from anon;
grant  execute on function public.senha_solta_pedida(uuid, text, timestamptz, bigint) to service_role;
