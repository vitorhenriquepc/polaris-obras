-- 15/12: a senha do modem também se esconde, e "fica atrás dele" não é senha.
-- Vitor, 15/12: "pode corrigir a máscara da senha do Wi-Fi"; à pergunta de incluir "modem"
-- na máscara, no banco, no webhook do WhatsApp e na escada da Isabela: "Pode fazer suas
-- recomendações".
--
-- Como era: a regra de 11/12 (2026-12-11_senha_do_wifi_escondida.sql) esconde o valor que
-- vem depois de ":" ou "=", o que tem cara de senha (4 letras ou mais, com número, símbolo
-- ou maiúscula no meio) e, só na senha do Wi-Fi, o que vem depois de "é" (ou "era",
-- "fica"...) e não é palavra comum. Para ela, Wi-Fi eram wi-fi, wifi, internet, rede e
-- roteador. Na conferência de 15/12, de 15 frases de teste, só "a senha do modem é
-- joaozinho" passou sem máscara. E "a senha do wifi fica atrás do roteador" virava "fica ***
-- do roteador": a palavra de lugar era tomada pela senha.
--
-- Como fica:
--   · "modem" entra na lista do Wi-Fi, nos dois lugares em que ela aparece (o complemento
--     sem preposição, "senha modem é X", e a condição do "é");
--   · as palavras de onde a senha fica (atrás, embaixo, debaixo, dentro, escrita, anotada,
--     colada, impressa) entram nas palavras comuns, que não são senha.
-- Nada mais muda. A mesma regra está na mascara() do webhook-whatsapp-v2 e da
-- isabela-atendimento, que mudam junto.
--
-- Simulado antes de gravar (15/12), numa função temporária:
--   · passam a esconder: "a senha do modem é joaozinho", "senha modem é joaozinho", "a senha
--     do modem é admin" e "a senha do modem da vivo é joaozinho" ("... é ***");
--   · ficam como estão: "a senha do modem é a mesma", "é diferente", "é aquela da etiqueta",
--     "qual a senha do modem?", "esqueci a senha do modem", "o modem pede senha", "a senha
--     do modem está no roteador" e "Vou ter que mudar a senha primeiro";
--   · "a senha do modem fica atrás dele", "a senha do wifi fica atrás do roteador" e "a senha
--     do wifi fica escrita embaixo do roteador" ficam inteiras (antes, "fica *** ...");
--   · as que já escondiam continuam escondendo ("é: casa1234", "é Casa@2024", "senha do
--     modem: abc", "a senha do wi-fi é: atras123").
-- Nas mensagens gravadas (195 com "senha"), no privado da Isabela e no grupo do pós-venda,
-- nenhuma muda: nenhuma cita a senha do modem. Por isso não há o que regravar.
-- Fica de fora: "a senha do modem e do wifi é X" (o "e" é lido como separador, e o "do" como
-- o valor), como já era com "a senha do wifi e do modem é X".

create or replace function public.mascarar_credenciais(p_texto text)
 returns text
 language plpgsql
 immutable
 set search_path to 'public'
as $function$
-- Esconde senha (e o login que vem junto) num texto, sem apagar o resto da conversa
-- (02/12, item 9; 11/12, a senha do Wi-Fi; 15/12, a do modem). "senha: Polaris@24",
-- "senha do app: abc123", "A senha do Wi-Fi é: casa1234", "senha da internet: abc",
-- "a senha do modem é joaozinho", "Password Xy9kq" e "pin 4821" escondem o valor
-- ("... ***"). "aparece senha incorreta", "alterar a senha do app" e "qual a senha do
-- wi-fi?" ficam como estão. A mesma regra está na mascara() do webhook-whatsapp-v2 e da
-- isabela-atendimento: mudou aqui, mude lá.
declare
  t text := p_texto;
  m text[];
  v text;
  achou boolean := false;
  -- 1: a palavra · 2: do que é a senha · 3: o separador · 4: o valor
  c_re constant text :=
       '(senha|password|passw\w*|\mpwd\M|\mpin\M|\mpass\M)'
    || '((?:\s+(?:d[oa]s?|de|pra|para|pro|no|na)\s+(?:wi\s*-?\s*fi|[^\s:=]+)'
    ||    '|\s+(?:wi\s*-?\s*fi|wifi|internet|rede|roteador|modem|app|aplicativo|cpfl|portal|site|conta'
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
    || '|para|pra|com|sem|por|pelo|pela|uma|duas|tres|três|ok|isso'
    -- onde ela fica (15/12): "a senha do modem fica atrás dele"
    || '|atras|atrás|embaixo|debaixo|dentro|escrita|escrito|anotada|anotado|colada|colado'
    || '|impressa|impresso)$';
begin
  if t is null or t !~* '(senha|password|passw|\mpwd\M|\mpin\M|\mpass\M)' then return t; end if;
  for m in select regexp_matches(t, c_re, 'gi') loop
    v := regexp_replace(m[4], '[.,;!?)]+$', '');
    if length(v) >= 3 and v !~* '^https?://' and v !~ '^\*+$'
       and (m[3] ~ '[:=]'
            or (length(v) >= 4 and (v ~ '[0-9]' or v ~ '[@#$%&*!?_]' or v ~ '^.+[A-Z]'))
            or (m[2] ~* '(wi\s*-?\s*fi|wifi|internet|rede|roteador|modem)'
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
