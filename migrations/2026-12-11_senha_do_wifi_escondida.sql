-- 11/12: a senha do Wi-Fi não fica mais gravada nem vai para a IA.
-- Vitor, 11/12: "pode corrigir a máscara da senha do Wi-Fi".
--
-- Como era: a mascarar_credenciais (02/12) só via o valor logo depois de "senha", com
-- no máximo um complemento de uma palavra ("senha do app: X"). Em "A senha do Wi-Fi é:
-- X" ela lia o complemento até o hífen ("do Wi"), tomava "Fi" como a senha e, com 2
-- letras, não escondia nada: a senha ficava gravada inteira. A máscara das funções
-- (webhook e escada da Isabela) escondia a palavra seguinte, "do", e a senha ia inteira
-- para a IA e para o aviso à equipe ("A senha *** Wi-Fi é: X"). Visto em 11/12 no
-- replay da escada (4875, 07/12). E "A senha é padrão: Xxxx9999", que a equipe mandou a um
-- cliente, também passava pelas duas: a palavra entre o "é" e os dois-pontos.
--
-- Como fica (a mesma regra no banco e nas duas funções):
--   · entre "senha" e o valor podem vir até 4 complementos, com preposição ("do Wi-Fi",
--     "da rede", "do app da CPFL", "wi fi" com espaço) ou sem ("senha wifi", "senha da
--     rede wifi", "senha nova", "senha padrão do app");
--   · o separador pode ser ":", "=", "-", "é", "eh", "e", "era", "seria", "fica", "padrão",
--     "a seguinte", "abaixo" e as combinações ("é:", "é padrão:"); entre o complemento e o
--     valor tem de haver espaço ou separador, senão uma palavra seria partida ao meio;
--   · o valor é escondido como antes: depois de ":" ou "=", ou com cara de senha
--     (número, símbolo ou maiúscula no meio, 4 letras ou mais). E, novo, depois de "é"
--     quando é a senha do Wi-Fi, da internet, da rede ou do roteador ("a senha do wifi é
--     polaris"), menos as palavras comuns ("é a mesma", "é diferente", "é nova").
--   · "aparece senha incorreta", "esqueci a senha do wifi", "qual a senha do wi-fi?",
--     "a senha do wifi está no roteador" e o lembrete da véspera da instalação ("A senha
--     do Wi-Fi (para conectar o monitoramento)") ficam como estão;
--   · o login que vem junto da senha só é escondido quando a palavra é inteira: antes,
--     "senha do app da CPFL: X" virava "da CPF*** ***" (o "CPF" de "CPFL").
--
-- As que já estão gravadas: regravar texto e transcrição dispara o gatilho de UPDATE
-- (trg_mascara_credencial_upd), que esconde o valor e anota em mensagem_mascarada. A
-- anotação de quem já tinha sido mascarada em 02/12 ganha " · de novo em 11/12".
-- Também o privado da Isabela (contato_privado) e o grupo do pós-venda
-- (grupo_posvenda_mensagens.texto), que gravam com esta mesma função.
--
-- Simulado antes de gravar (11/12), numa função temporária, nas 242 mensagens com
-- "senha" (186 textos e 56 transcrições): mudam 2, e nenhuma máscara de antes se desfaz.
--   · 10904 (4875, 07/12): "A senha do Wi-Fi é: ***";
--   · 641 (da equipe): "A senha é padrão: *** (...)".
-- Das 25 com "senha do Wi-Fi", 23 são a cópia do nosso lembrete da véspera e 1 é pergunta
-- ("Qual a senha da rede?"): ficam como estão. Nenhuma cópia nas outras tabelas: o
-- parecer da escada que cita a senha do Wi-Fi é a sugestão de resposta ("Anotamos a
-- senha do Wi-Fi..."), sem a senha. 60 frases de teste no Postgres local: a regra nova
-- acerta as 60, a de antes 39.
-- A senha continua no WhatsApp do grupo: aqui é só o que o sistema guarda.

create or replace function public.mascarar_credenciais(p_texto text)
 returns text
 language plpgsql
 immutable
 set search_path to 'public'
as $function$
-- Esconde senha (e o login que vem junto) num texto, sem apagar o resto da conversa
-- (02/12, item 9; 11/12, a senha do Wi-Fi). "senha: Polaris@24", "senha do app: abc123",
-- "A senha do Wi-Fi é: casa1234", "senha da internet: abc", "Password Xy9kq" e
-- "pin 4821" viram "...: ***". "aparece senha incorreta", "alterar a senha do app" e
-- "qual a senha do wi-fi?" ficam como estão. A mesma regra está na mascara() do
-- webhook-whatsapp-v2 e da isabela-atendimento: mudou aqui, mude lá.
declare
  t text := p_texto;
  m text[];
  v text;
  achou boolean := false;
  -- 1: a palavra · 2: do que é a senha · 3: o separador · 4: o valor
  c_re constant text :=
       '(senha|password|passw\w*|\mpwd\M|\mpin\M|\mpass\M)'
    || '((?:\s+(?:d[oa]s?|de|pra|para|pro|no|na)\s+(?:wi\s*-?\s*fi|[^\s:=]+)'
    ||    '|\s+(?:wi\s*-?\s*fi|wifi|internet|rede|roteador|app|aplicativo|cpfl|portal|site|conta'
    ||    '|dele|dela|nova|novo|atual|antiga|antigo|correta|certa|padr[aã]o|provis[oó]ri[ao]'
    ||    '|tempor[aá]ri[ao]|inicial)(?=[\s:=]|$)){0,4})'
    || '((?:\s*(?:(?:é|eh|e|era|seria|fica|[ao]\s+seguinte|seguinte|padr[aã]o|abaixo)(?=[\s:=])'
    ||    '|[:=–-]))+\s*|\s+)'
    || '(\S+)';
  -- o que vem depois de "é" e não é senha: "a senha do wifi é a mesma"
  c_comum constant text :=
       '^(a|o|as|os|um|uma|mesma|mesmo|nova|novo|outra|outro|diferente|essa|esse|esta|este'
    || '|isso|isto|aquela|aquele|igual|errada|errado|certa|certo|correta|correto|minha|meu'
    || '|sua|seu|dele|dela|nossa|nosso|antiga|antigo|atual|qual|ainda|tambem|também|so|só'
    || '|muito|muita|grande|pequena|facil|fácil|dificil|difícil|simples|forte|fraca|segura'
    || '|aqui|ali|la|lá|trocada|alterada|nome|numero|número|padrao|padrão|que|de|do|da|no|na'
    || '|para|pra|com|sem|por|pelo|pela|uma|duas|tres|três|ok|isso)$';
begin
  if t is null or t !~* '(senha|password|passw|\mpwd\M|\mpin\M|\mpass\M)' then return t; end if;
  for m in select regexp_matches(t, c_re, 'gi') loop
    v := regexp_replace(m[4], '[.,;!?)]+$', '');
    if length(v) >= 3 and v !~* '^https?://' and v !~ '^\*+$'
       and (m[3] ~ '[:=]'
            or (length(v) >= 4 and (v ~ '[0-9]' or v ~ '[@#$%&*!?_]' or v ~ '^.+[A-Z]'))
            or (m[2] ~* '(wi\s*-?\s*fi|wifi|internet|rede|roteador)'
                and m[3] ~* '(é|eh|era|seria|fica)'
                and length(v) >= 4 and lower(v) !~ c_comum)) then
      t := replace(t, m[1] || m[2] || m[3] || v, m[1] || m[2] || m[3] || '***');
      achou := true;
    end if;
  end loop;
  if achou then
    -- o login que veio junto da senha (palavra inteira: "CPF" de "app da CPFL" não é login)
    t := regexp_replace(t, '(\m(login|usu[aá]rio|usuario|username|user|e-?mail|cpf)\M\s*(:|=|-|é|eh)?\s*)([^\s]+)', '\1***', 'gi');
    t := regexp_replace(t, '[[:alnum:]._%+-]+@[[:alnum:].-]+\.[[:alpha:]]{2,}', '***@***', 'g');
  end if;
  return t;
end $function$;

revoke execute on function public.mascarar_credenciais(text) from public;
revoke execute on function public.mascarar_credenciais(text) from anon;
grant  execute on function public.mascarar_credenciais(text) to authenticated, service_role;

-- As que já estão gravadas. A anotação vem antes, para dizer que foi a regra de 11/12
-- (o gatilho anota "senha escondida (02/12)" e não regrava quem já está anotado).
insert into public.mensagem_mascarada (id, obra_id, motivo, tamanho_original)
select m.id, m.obra_id, 'senha escondida (regra de 11/12)',
       length(coalesce(m.transcricao, m.texto))
  from public.mensagens_recebidas m
 where (public.mascarar_credenciais(m.texto) is distinct from m.texto
        or public.mascarar_credenciais(m.transcricao) is distinct from m.transcricao)
on conflict (id) do update
   set motivo = public.mensagem_mascarada.motivo || ' · de novo em 11/12 (regra nova)'
 where public.mensagem_mascarada.motivo not like '%11/12%';

update public.mensagens_recebidas m
   set texto = m.texto, transcricao = m.transcricao
 where public.mascarar_credenciais(m.texto) is distinct from m.texto
    or public.mascarar_credenciais(m.transcricao) is distinct from m.transcricao;

update public.contato_privado c
   set ultimo_texto = public.mascarar_credenciais(c.ultimo_texto)
 where public.mascarar_credenciais(c.ultimo_texto) is distinct from c.ultimo_texto;

update public.grupo_posvenda_mensagens g
   set texto = public.mascarar_credenciais(g.texto)
 where public.mascarar_credenciais(g.texto) is distinct from g.texto;
