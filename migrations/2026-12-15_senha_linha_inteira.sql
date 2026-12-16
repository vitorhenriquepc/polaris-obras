-- 2026-12-15_senha_linha_inteira.sql
-- A senha inteira depois de "Senha:", a senha sem ":" numa conversa de Wi-Fi, e a nossa mensagem
-- automática gravada como saiu.
--
-- Vitor, 15/12 à noite: "a gente tem que ter a senha e a rede ... quando o cliente passar o nome da
-- rede e a senha, o pós-venda, ele mesmo já assuma a liderança". À proposta (a pergunta do agendamento
-- pede rede e senha, com "Rede:" e "Senha:" para o cliente preencher, e a máscara esconde a linha
-- inteira da senha): "Pode sim, pode colocar isso já junto com o agendamento de obra".
--
-- Como era (2026-12-15_senha_do_modem_escondida.sql):
--   · depois de "Senha:", só a primeira palavra: "Senha: Maria 2024" ficava "Senha: *** 2024";
--   · sem ":", a senha só se escondia com número, símbolo ou maiúscula no meio, ou depois de "é" com o
--     Wi-Fi escrito logo depois de "senha" ("a senha do wifi é X"). "rede CasaSilva senha joaozinho" e
--     "A rede é CasaSilva e a senha é joaozinho" ficavam inteiras;
--   · o modelo da pergunta nova seria escondido na nossa própria cópia: o "Senha:" vazio pegava a linha
--     de baixo ("Rede:" virava "***").
--
-- Como fica. Na regra (mascarar_credenciais, e a mesma mascara() do webhook-whatsapp-v2 e da
-- isabela-atendimento):
--   · depois de "Senha:" (ou "="), a linha inteira, até outro rótulo na mesma linha ("..., Rede: X").
--     "Senha: *** 2024", gravada antes, também fica "Senha: ***";
--   · o valor que termina em ":" é outro rótulo, e a nossa assinatura não é senha ("Senha:" vazio com
--     "Rede:" ou "*Equipe Polaris Energia Solar*" embaixo);
--   · numa conversa de Wi-Fi, "senha é X" esconde o X que não é palavra comum (a lista cresceu: "mudou",
--     "funciona", "precisa", "filho"...), e "senha X", sem "é", esconde o X de 8 letras ou mais (o mínimo
--     de uma senha de Wi-Fi). É conversa de Wi-Fi quando a mensagem fala de rede, wi-fi, internet,
--     roteador, modem ou net, ou quando a pergunta do Wi-Fi está aberta na obra
--     (mascarar_credenciais(texto, true));
--   · as operadoras (vivo, claro, tim, net, oi) entram no "do que é a senha": "a senha da rede vivo é X".
-- Em volta da regra:
--   · o gatilho (mascara_credencial) não mexe na nossa mensagem automática (Sistema/Polaris, contexto
--     'automatica'): é texto nosso, e o modelo "Rede:/Senha:" fica gravado como saiu. E pergunta à
--     obra_wifi_em_conversa se a pergunta do Wi-Fi está aberta;
--   · o webhook manda à IA o texto mascarado pela mascarar_credenciais_obra (com a obra);
--   · o grupo do pós-venda guarda o corpo da Z-API (payload) também com a senha escondida
--     (zapi_corpo_mascarado): a pós-venda pode passar a senha à equipe por ali.
--
-- Testado: 387.173 frases no Postgres 16 e no JavaScript, iguais com e sem a pergunta aberta. Simulado
-- em produção (15/12, 19h30): das 200 mensagens gravadas com a palavra senha, 35 são nossas
-- automáticas (ficam como estão) e só uma muda: a de 13/08 no grupo do 4582, que ainda tinha um resto
-- depois do "***" (14 letras). Ela é regravada no fim (o gatilho de UPDATE esconde).
-- Fica de fora: a senha mandada sem a palavra "senha" ("CasaSilva" e, embaixo, "abc12345"), e a
-- segunda palavra de "a senha é maria 2024" ("a senha é *** 2024").

create or replace function public.mascarar_credenciais(p_texto text, p_wifi boolean)
 returns text
 language plpgsql
 immutable
 set search_path to 'public'
as $function$
-- Esconde senha (e o login que vem junto) num texto, sem apagar o resto da conversa
-- (02/12, item 9; 11/12, a senha do Wi-Fi; 15/12, a do modem; 15/12 à noite, a linha inteira
-- depois de "Senha:" e a senha sem ":" numa conversa de Wi-Fi). "senha: Polaris@24",
-- "Senha: Maria 2024" (a linha inteira, até outro rótulo como "Rede:"), "senha do app: abc123",
-- "A senha do Wi-Fi é: casa1234", "a senha do modem é joaozinho", "rede CasaSilva senha
-- joaozinho", "Password Xy9kq" e "pin 4821" escondem o valor ("... ***"). "aparece senha
-- incorreta", "alterar a senha do app", "a senha do wifi mudou" e "qual a senha do wi-fi?"
-- ficam como estão. A mesma regra está na mascara() do webhook-whatsapp-v2 e da
-- isabela-atendimento: mudou aqui, mude lá.
declare
  t text := p_texto;
  m text[];
  v text;
  pre text;
  p int;
  resto text;
  linha text;
  oculto text;
  rotulo boolean;
  wifi_msg boolean;
  achou boolean := false;
  -- 1: a palavra · 2: do que é a senha · 3: o separador · 4: o valor
  c_re constant text :=
       '(senha|password|passw\w*|\mpwd\M|\mpin\M|\mpass\M)'
    || '((?:\s+(?:d[oa]s?|de|pra|para|pro|no|na)\s+(?:wi\s*-?\s*fi|[^\s:=]+)'
    ||    '|\s+(?:wi\s*-?\s*fi|wifi|internet|rede|roteador|modem|app|aplicativo|cpfl|portal|site|conta'
    ||    '|dele|dela|nova|novo|atual|antiga|antigo|correta|certa|padr[aã]o|provis[oó]ri[ao]'
    ||    '|tempor[aá]ri[ao]|inicial|vivo|claro|tim|net|oi)(?=[\s:=]|$)){0,4})'
    || '((?:\s*(?:(?:é|eh|e|era|seria|fica|[ao]\s+seguinte|seguinte|padr[aã]o|abaixo)(?=[\s:=])'
    ||    '|[:=–-]))+\s*|\s+)'
    || '(\S+)';
  -- o que vem depois de "é" (ou só de um espaço) e não é senha: "a senha do wifi é a mesma"
  c_comum constant text :=
       '^(a|o|as|os|um|uma|mesma|mesmo|nova|novo|outra|outro|diferente|essa|esse|esta|este'
    || '|isso|isto|aquela|aquele|igual|errada|errado|certa|certo|correta|correto|minha|meu'
    || '|sua|seu|dele|dela|nossa|nosso|antiga|antigo|atual|qual|ainda|tambem|também|so|só'
    || '|muito|muita|grande|pequena|facil|fácil|dificil|difícil|simples|forte|fraca|segura'
    || '|aqui|ali|la|lá|trocada|alterada|nome|numero|número|padrao|padrão|que|de|do|da|no|na'
    || '|para|pra|com|sem|por|pelo|pela|uma|duas|tres|três|ok|isso'
    -- onde ela fica (15/12): "a senha do modem fica atrás dele"
    || '|atras|atrás|embaixo|debaixo|dentro|escrita|escrito|anotada|anotado|colada|colado'
    || '|impressa|impresso'
    -- 15/12 (noite): o que vem depois de "senha" sem ":" numa conversa de Wi-Fi ("a senha mudou")
    || '|está|estava|tinha|veio|chegou|mudou|mudei|muda|mudar|mudaram|trocou|troquei|troca|trocar'
    || '|trocaram|funciona|funcionou|funcionando|conecta|conectou|conectar|conectando|ficou|fica'
    || '|continua|continuou|apareceu|aparece|aparecendo|pede|pediu|pedindo|esqueci|esqueceu|lembro'
    || '|mandei|mando|manda|mandar|envio|enviei|enviar|passei|passo|passa|passar|coloquei|coloca'
    || '|colocar|digitei|digita|digitar|certinha|certinho|incorreta|incorreto|invalida|inválida'
    || '|invalido|inválido|bloqueada|bloqueado|numerica|numérica|longa|curta|complicada|complicado'
    || '|pequeno|mais|meio|tipo|assim|sempre|nunca|super|bastante|ontem|hoje|amanha|amanhã|agora'
    || '|depois|antes|logo|cedo|tarde|então|entao|porque|pois|quando|onde|como|caso|obrigado'
    || '|obrigada|valeu|beleza|pronto|deles|delas|desse|dessa|deste|desta|nesse|nessa|neste|nesta'
    || '|precisa|precisam|preciso|esteja|estiver|contém|contem|possui|usava|serve|servir|deve|devo|pode'
    || '|podem|posso|consigo|consegue|lembrar|lembra|sabe|saber|tenho|temos|tava|estão|estao|vamos'
    || '|atualizada|atualizado|cadastrada|cadastrado|configurada|configurado|resetada|resetado|salva|salvo'
    || '|filho|filha|marido|esposa|mulher|mãe|mae|pai|irmão|irmao|irmã|irma|neto|neta|genro|nora|vizinho|vizinha'
    || '|pros|pras|vocês|voces|você|voce|eles|elas|k+|(ha)+|(rs)+)$';
  -- 15/12 (noite): o fim do valor de "Senha:" na mesma linha é outro rótulo ("..., Rede: X")
  c_fim constant text :=
       '[\s,;/|]+(?:e\s+)?(?:(?:a|o)\s+)?'
    || '(?:nome|rede|wi\s*-?\s*fi|wifi|ssid|login|usu[aá]rio|usuario|username|user|e-?mail|cpf|senha|password)'
    || '[^:=]{0,25}[:=]';
begin
  if t is null or t !~* '(senha|password|passw|\mpwd\M|\mpin\M|\mpass\M)' then return t; end if;
  -- a conversa é de Wi-Fi (a mensagem fala da rede, ou a pergunta do Wi-Fi está aberta na obra:
  -- p_wifi): "rede X senha Y" e "a senha é Y" também escondem o Y
  wifi_msg := coalesce(p_wifi, false) or t ~* '(wi\s*-?\s*fi|wifi|internet|\mrede|roteador|modem|\mnet\M)';
  for m in select regexp_matches(t, c_re, 'gi') loop
    v := regexp_replace(m[4], '[.,;!?)]+$', '');
    pre := m[1] || m[2] || m[3];
    rotulo := m[3] ~ '[:=]';
    if length(v) >= 3 and v !~* '^https?://'
       -- "Senha:" vazio com "Rede:" embaixo: o valor é outro rótulo
       and v !~ ':$'
       -- "Senha:" vazio com a nossa assinatura embaixo
       and not (lower(v) ~ '^[_*~]*equipe$' and t ~* 'polaris energia solar')
       and (rotulo
            or (v !~ '^\*+$'
                and ((length(v) >= 4 and (v ~ '[0-9]' or v ~ '[@#$%&*!?_]' or v ~ '^.+[A-Z]'))
                     or ((m[2] ~* '(wi\s*-?\s*fi|wifi|internet|rede|roteador|modem|\m(net|vivo|claro|tim|oi)\M)' or wifi_msg)
                         and (m[3] ~* '(é|eh|era|seria|fica)' or m[3] !~ '\S')
                         -- só o espaço, sem "é": 8 letras ou mais (o mínimo de uma senha de Wi-Fi)
                         and length(v) >= case when m[3] ~ '\S' then 4 else 8 end and lower(v) !~ c_comum)))) then
      if rotulo then
        -- "Senha: Maria 2024": esconde a linha inteira, até outro rótulo ("Rede:")
        p := strpos(t, pre || v);
        if p > 0 then
          resto := substr(t, p + length(pre));
          linha := split_part(resto, E'\n', 1);
          oculto := regexp_replace(linha, c_fim || '.*', '', 'i');
          t := left(t, p - 1) || pre || '***' || substr(resto, length(oculto) + 1);
        end if;
      else
        t := replace(t, pre || v, pre || '***');
      end if;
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

-- a de sempre (um argumento): sem saber da obra
create or replace function public.mascarar_credenciais(p_texto text)
 returns text
 language sql
 immutable
 set search_path to 'public'
as $function$
  select public.mascarar_credenciais(p_texto, false)
$function$;

-- a pergunta do Wi-Fi está aberta na obra (ou foi feita há pouco e a instalação não acabou): é nessa
-- conversa que o cliente manda a senha, com ou sem a palavra "Wi-Fi"
create or replace function public.obra_wifi_em_conversa(p_obra uuid)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from obra_wifi w join obras o on o.id = w.obra_id
                  where w.obra_id = p_obra and w.pedido_em > now() - interval '45 days'
                    and o.relatorio_enviado_em is null and o.cancelada_em is null);
$$;

-- o texto mascarado sabendo da obra: o webhook usa antes de mandar a mensagem do cliente à IA
create or replace function public.mascarar_credenciais_obra(p_texto text, p_obra uuid)
returns text language sql stable security definer set search_path to 'public' as $$
  select public.mascarar_credenciais(p_texto, p_obra is not null and public.obra_wifi_em_conversa(p_obra));
$$;

-- o corpo da Z-API com a senha escondida nos campos de texto (o grupo do pós-venda guarda o corpo)
create or replace function public.zapi_corpo_mascarado(p jsonb)
returns jsonb language plpgsql immutable set search_path to 'public' as $$
declare r jsonb := p; k text[];
begin
  if p is null or jsonb_typeof(p) <> 'object' then return p; end if;
  foreach k slice 1 in array array[array['text', 'message'], array['message', 'text'], array['image', 'caption'],
                                   array['video', 'caption'], array['document', 'caption']] loop
    if jsonb_typeof(r #> k) = 'string' then
      r := jsonb_set(r, k, to_jsonb(public.mascarar_credenciais(r #>> k)));
    end if;
  end loop;
  if jsonb_typeof(r -> 'text') = 'string' then
    r := jsonb_set(r, '{text}', to_jsonb(public.mascarar_credenciais(r ->> 'text')));
  end if;
  return r;
end $$;

create or replace function public.mascara_credencial()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
-- security definer: a anotação em mensagem_mascarada (só admin) não pode derrubar a
-- gravação de quem não é admin
declare t text; v_texto text; v_transc text; v_wifi boolean := false;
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
  if v_texto is distinct from new.texto or v_transc is distinct from new.transcricao then
    insert into mensagem_mascarada (id, obra_id, motivo, tamanho_original)
    values (new.id, new.obra_id, 'senha escondida (02/12)', length(t))
    on conflict (id) do nothing;
    new.texto := v_texto;
    new.transcricao := v_transc;
  end if;
  return new;
end $function$;

-- o grupo do pós-venda guarda o corpo da Z-API com a senha escondida
do $do$
declare d text; n text;
begin
  d := pg_get_functiondef('public.grupo_posvenda_gravar(jsonb)'::regprocedure);
  if position('public.zapi_corpo_mascarado(p)' in d) = 0 then
    if position($x$v_chamou or v_rota = 'acao', p)$x$ in d) = 0 then
      raise exception 'grupo_posvenda_gravar mudou: o trecho do payload não foi achado';
    end if;
    n := replace(d, $x$v_chamou or v_rota = 'acao', p)$x$, $x$v_chamou or v_rota = 'acao', public.zapi_corpo_mascarado(p))$x$);
    execute n;
  end if;
end $do$;

-- quem chama (armadilha 10)
revoke execute on function public.mascarar_credenciais(text, boolean) from public;
revoke execute on function public.mascarar_credenciais(text, boolean) from anon;
grant  execute on function public.mascarar_credenciais(text, boolean) to authenticated, service_role;
revoke execute on function public.mascarar_credenciais(text) from public;
revoke execute on function public.mascarar_credenciais(text) from anon;
grant  execute on function public.mascarar_credenciais(text) to authenticated, service_role;
do $do$
declare f text;
begin
  foreach f in array array['public.obra_wifi_em_conversa(uuid)', 'public.mascarar_credenciais_obra(text, uuid)',
                           'public.zapi_corpo_mascarado(jsonb)'] loop
    execute format('revoke execute on function %s from public', f);
    execute format('revoke execute on function %s from anon', f);
    execute format('revoke execute on function %s from authenticated', f);
    execute format('grant execute on function %s to service_role', f);
  end loop;
end $do$;

-- as que já estão gravadas: regravar o texto dispara o gatilho de UPDATE, que esconde com a regra nova
-- (na simulação de 15/12, uma só: a de 13/08 no grupo do 4582)
update mensagens_recebidas m
   set texto = m.texto, transcricao = m.transcricao
 where not (m.remetente_nome = 'Sistema/Polaris' and m.contexto = 'automatica')
   and (m.texto ~* '(senha|password|passw|\mpwd\M|\mpin\M|\mpass\M)'
        or m.transcricao ~* '(senha|password|passw|\mpwd\M|\mpin\M|\mpass\M)')
   and (public.mascarar_credenciais(m.texto, public.obra_wifi_em_conversa(m.obra_id)) is distinct from m.texto
        or public.mascarar_credenciais(m.transcricao, public.obra_wifi_em_conversa(m.obra_id)) is distinct from m.transcricao);
