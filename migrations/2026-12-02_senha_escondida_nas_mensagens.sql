-- 02/12 (item 9): senha que o cliente (ou a equipe) mandou no grupo não fica gravada
-- aberta em mensagens_recebidas.
--
-- Como era: o gatilho trg_mascara_credencial (BEFORE INSERT) só pegava um formato —
-- texto curto com e-mail e, na linha de baixo, uma palavra de 6+ caracteres — e aí
-- trocava a mensagem inteira por "[credencial removida...]". Ficavam abertos "Senha:
-- X", "login CPF senha Y", o que a equipe mandava ao cliente ("Senha: ***" do app) e
-- a transcrição de áudio (que chega depois, por UPDATE). Em 14/10 eram 20 mensagens em
-- 16 grupos.
--
-- Como fica: mascarar_credenciais(texto) esconde só o valor ("Senha: ***", "login ***")
-- e deixa o resto da conversa. O valor depois de senha/password/pin só é escondido se
-- tem cara de senha (número, símbolo ou maiúscula no meio) ou veio depois de ":" ou
-- "=" — "aparece senha incorreta" e "alterar a senha do app" ficam como estão. Quando
-- esconde uma senha, esconde também o login/CPF/e-mail da mesma mensagem. A regra
-- antiga (mensagem inteira) continua para o caso dela. O gatilho passa a rodar também
-- no UPDATE de texto/transcricao (a transcrição do áudio), e cada mensagem mascarada
-- fica anotada em mensagem_mascarada (sem o conteúdo).
--
-- Simulado antes de gravar: 12 mensagens mudam (10 grupos, 2 da equipe); conferidas
-- as que NÃO mudam e têm "senha" (conversa comum: "Qual a senha para entrar no app?").
-- A senha continua no WhatsApp do grupo: aqui é só o que o sistema guarda.
--
-- Conferido depois de gravar (02/12): 12 anotadas em mensagem_mascarada como 'senha
-- escondida (02/12)', nenhuma mensagem que a regra ainda mudaria, os dois gatilhos
-- (insert e update) no lugar.

create or replace function public.mascarar_credenciais(p_texto text)
 returns text
 language plpgsql
 immutable
 set search_path to 'public'
as $function$
-- Esconde senha (e o login que vem junto) num texto, sem apagar o resto da conversa
-- (02/12, item 9). "senha: Polaris@24", "senha do app: abc123", "Password Xy9kq",
-- "pin 4821" viram "senha: ***". "aparece senha incorreta" e "alterar a senha do
-- app" ficam como estão: o que vem depois só é escondido se tem cara de senha
-- (número, símbolo ou maiúscula no meio) ou se veio depois de ":" ou "=".
declare
  t text := p_texto;
  m text[];
  v text;
  achou boolean := false;
begin
  if t is null or t !~* '(senha|password|passw|\mpwd\M|\mpin\M|\mpass\M)' then return t; end if;
  for m in select regexp_matches(t, '(senha|password|passw\w*|pwd|pin|pass)(\s+d[oa]s?\s+[[:alnum:]]+)?(\s*(:|=|-|é|eh)?\s*)([^\s]+)', 'gi') loop
    v := regexp_replace(m[5], '[.,;!?)]+$', '');
    if length(v) >= 3 and v !~* '^https?://' and v <> '***'
       and (m[4] in (':', '=')
            or (length(v) >= 4 and (v ~ '[0-9]' or v ~ '[@#$%&*!?_]' or v ~ '^.+[A-Z]'))) then
      t := replace(t, m[1] || coalesce(m[2], '') || m[3] || v, m[1] || coalesce(m[2], '') || m[3] || '***');
      achou := true;
    end if;
  end loop;
  if achou then
    -- o login que veio junto da senha
    t := regexp_replace(t, '((login|usu[aá]rio|usuario|user|e-?mail|cpf)\s*(:|=|-)?\s*)([^\s]+)', '\1***', 'gi');
    t := regexp_replace(t, '[[:alnum:]._%+-]+@[[:alnum:].-]+\.[[:alpha:]]{2,}', '***@***', 'g');
  end if;
  return t;
end $function$;

revoke execute on function public.mascarar_credenciais(text) from public;
revoke execute on function public.mascarar_credenciais(text) from anon;
grant  execute on function public.mascarar_credenciais(text) to authenticated, service_role;

create or replace function public.mascara_credencial()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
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
end $function$;

-- também no UPDATE: a transcrição do áudio chega depois (transcrever-fila)
create or replace trigger trg_mascara_credencial_upd
  before update of texto, transcricao on public.mensagens_recebidas
  for each row execute function public.mascara_credencial();

-- as que já estão gravadas: regravar texto e transcricao dispara o gatilho de UPDATE,
-- que esconde o valor e anota em mensagem_mascarada
update mensagens_recebidas m
   set texto = m.texto, transcricao = m.transcricao
 where public.mascarar_credenciais(m.texto) is distinct from m.texto
    or public.mascarar_credenciais(m.transcricao) is distinct from m.transcricao;
