-- A rede Wi-Fi da obra, parte 9: duas frases nossas que a máscara escondia na cópia do grupo do pós-venda.
--
-- 15/12, 22h00: na primeira resposta de verdade pelo fluxo novo (3605), o aviso à pós-venda chegou inteiro ao
-- grupo, mas a cópia que gravamos (grupo_posvenda_gravar passa pela máscara) ficou com "marque no card: ✅ Rede
-- e senha *** com o cliente". Numa mensagem que fala de Wi-Fi, "senha" seguida de uma palavra de 8 letras ou
-- mais esconde a palavra (a máscara de 15/12 à noite). O mesmo com a frase da lista das 8h "e a senha: falta a
-- pós-venda conferir": depois de "senha:", a linha inteira some. Quem lê no WhatsApp leu certo; só a nossa
-- cópia mudava, e a Isabela lê essa cópia como conversa do grupo.
--
-- Mudam as frases, não a máscara: afrouxar a máscara deixaria passar senha de cliente.
--   1. wifi_texto_equipe ('recebido'): "marque no card (📶 Rede Wi-Fi do local) que conferiu as duas com o
--      cliente." A marca do card continua "Rede e senha conferidas com o cliente".
--   2. pendencias_posvenda: "mandou a rede «X» e a senha, falta a pós-venda conferir".
-- Conferido antes, com as obras de verdade: só essas duas frases mudavam pela máscara.

do $do$
declare d text;
  velho constant text := 'e marque no card: ✅ Rede e senha conferidas com o cliente.';
  novo constant text := 'e marque no card (📶 Rede Wi-Fi do local) que conferiu as duas com o cliente.';
begin
  d := pg_get_functiondef('public.wifi_texto_equipe(uuid, text, text)'::regprocedure);
  if position(novo in d) > 0 then return; end if;
  if position(velho in d) = 0 then raise exception 'wifi_texto_equipe mudou: a frase do card não foi achada'; end if;
  execute replace(d, velho, novo);
end $do$;

do $do$
declare d text;
  velho constant text := '» e a senha: falta a pós-venda conferir';
  novo constant text := '» e a senha, falta a pós-venda conferir';
begin
  d := pg_get_functiondef('public.pendencias_posvenda'::regproc);
  if position(novo in d) > 0 then return; end if;
  if position(velho in d) = 0 then raise exception 'pendencias_posvenda mudou: a frase da senha não foi achada'; end if;
  execute replace(d, velho, novo);
end $do$;
