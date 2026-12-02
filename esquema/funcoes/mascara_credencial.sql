CREATE OR REPLACE FUNCTION public.mascara_credencial()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
-- security definer: a anotação em mensagem_mascarada (só admin) não pode derrubar a
-- gravação de quem não é admin
declare t text; v_texto text; v_transc text;
begin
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

  -- 02/12: esconde só o valor da senha (e o login junto), sem apagar a conversa
  v_texto := public.mascarar_credenciais(new.texto);
  v_transc := public.mascarar_credenciais(new.transcricao);
  if v_texto is distinct from new.texto or v_transc is distinct from new.transcricao then
    insert into mensagem_mascarada (id, obra_id, motivo, tamanho_original)
    values (new.id, new.obra_id, 'senha escondida (02/12)', length(t))
    on conflict (id) do nothing;
    new.texto := v_texto;
    new.transcricao := v_transc;
  end if;
  return new;
end $function$
