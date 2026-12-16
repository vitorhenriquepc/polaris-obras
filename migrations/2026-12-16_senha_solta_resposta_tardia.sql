-- 16/12: a senha solta mandada horas depois do pedido também é escondida.
--
-- A regra (b) de 2026-12-16_senha_solta_so_pedido.sql (e do pedido em áudio) olhava só os últimos 60 minutos. A Lívia
-- pediu a senha ao Juliano (5147) e ao Mario (5172) às 08h27 de 16/12, e o cliente costuma responder horas depois:
-- passada uma hora, a senha solta voltaria a ficar gravada como veio. Hoje o pedido vale por 48 horas, com duas
-- condições que seguram o engano:
--   - o pedido tem de ser a última mensagem da equipe (ou nossa) no grupo: se a equipe falou de outra coisa depois,
--     não vale (como antes);
--   - a senha tem de vir entre as 5 primeiras mensagens escritas do cliente depois do pedido (no caso da 3605, foi a
--     terceira: "Bom dia", "Senha" e a senha; no da 4641, em 29/09, a quarta, depois de duas palavras e do e-mail).
-- No histórico inteiro, com 3, 4 ou 6 mensagens de folga, as escondidas seriam as mesmas duas senhas de verdade
-- (4767 e 4641); com 2, a da 4641 ficaria de fora.
-- A regra (a) (o rótulo "Senha" mandado pelo cliente, e a senha na mensagem seguinte) continua com 10 minutos.

create or replace function public.senha_solta_pedida(p_obra uuid, p_grupo text, p_antes timestamptz, p_excluir bigint default null)
returns boolean
language sql stable security definer
set search_path to 'public'
as $$
  with ant as (
    select m.recebida_em, coalesce(m.tipo, 'texto') as tipo,
           translate(lower(btrim(regexp_replace(coalesce(m.texto, ''), '^\s*\[(audio|áudio)\]\s*', '', 'i'))),
                     'áàâãäéèêëíìîïóòôõöúùûüç', 'aaaaaeeeeiiiiooooouuuuc') as t,
           (m.remetente_nome = 'Sistema/Polaris' or coalesce(m.via_api, false) or coalesce(m.da_equipe, false)) as nossa
      from mensagens_recebidas m
     where m.obra_id = p_obra
       and (p_grupo is null or m.grupo_id = p_grupo)
       and m.recebida_em <= p_antes and m.recebida_em > p_antes - interval '48 hours'
       and (p_excluir is null or m.id <> p_excluir)
       and coalesce(m.tipo, 'texto') in ('texto', 'audio')
       and btrim(coalesce(m.texto, '')) <> ''
  ),
  pedido as (
    -- a última mensagem da equipe (ou nossa), escrita ou áudio transcrito
    select a.recebida_em, a.t from ant a where a.nossa order by a.recebida_em desc limit 1
  )
  select p_obra is not null and (
    -- (a) a mensagem anterior do cliente (escrita), até 10 minutos antes, é só o rótulo ("Senha", "Senha:", "A senha é")
    coalesce((select a.tipo = 'texto'
                     and a.t ~ '^((e|a|minha|e a|segue a|segue|ai vai a|ai a)\s+)?(senha|password|pass)(\s+(do|da|de)\s+(wi-?fi|wifi|modem|roteador|internet|net|rede))?(\s+(e|eh|seria|fica))?\s*[:=.\-]*\s*$'
                from ant a
               where not a.nossa and a.recebida_em > p_antes - interval '10 minutes'
               order by a.recebida_em desc limit 1), false)
    or
    -- (b) a última mensagem da equipe, até 48 horas antes, PEDE a senha, sem pedir a rede, e o cliente escreveu no
    -- máximo 4 mensagens depois dela. Pergunta de sim ou não sobre a senha ("Vc tentou trocar a senha?") não pede
    coalesce((select p.t !~ '\m(rede|nome)\M' and (
                     p.t ~ '\m(qual|quais)\M[^?.!\n]{0,25}\msenha'
                  or p.t ~ '\m(passa|passar|passe|manda|mandar|mande|envia|enviar|envie|informa|informar|informe|fala|falar|fale|digita|digitar|digite|coloca|colocar|coloque|escreve|escrever|escreva|confirma|confirmar|confirme)\M[^?.!\n]{0,25}\msenha'
                  or p.t ~ '\m(preciso|precisamos|precisaria|precisava)\M[^?.!\n]{0,15}\msenha'
                  or p.t ~ '^((e|a|e a|e sua|sua|e qual|qual)\s+)?senha(\s+(do|da|de)\s+\S+)?\s*\?+$')
                and (select count(*) from ant c where not c.nossa and c.tipo = 'texto' and c.recebida_em > p.recebida_em) <= 4
                from pedido p), false)
  );
$$;
