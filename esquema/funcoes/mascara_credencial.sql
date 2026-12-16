CREATE OR REPLACE FUNCTION public.mascara_credencial()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
end $function$
