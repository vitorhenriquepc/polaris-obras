-- 16/12 (à noite): a ficha do cliente diz de onde veio a avaliação do Google (nps.avaliou_origem).
--
-- Com a enquete do brinde (migrations/2026-12-16_enquete_brinde_google.sql), o "já avaliei" do cliente marca a
-- avaliação como dita por ele (avaliou_origem = 'enquete'), e a pós-venda confere no Google antes de entregar o brinde
-- (o Google não avisa o sistema de quem avaliou; Vitor: "Libera, equipe confere"). A tela "Brinde e Google" já recebia o
-- campo (get_brinde_google); a ficha (get_ficha_cliente) não, e mostraria "✓ avaliou no Google" como se a equipe tivesse
-- conferido. Só acrescenta o campo ao objeto nps da ficha: o resto da função não muda.
--
-- A troca é feita no texto da função (pg_get_functiondef), e só se o trecho aparece uma vez. Conferir depois, numa
-- chamada separada, que o trecho novo está lá (armadilha 2).
--
-- Aplicada às 20h59 de 16/12; conferido numa chamada separada que o campo está na função, e as permissões não mudaram.
do $do$
declare
  d text := pg_get_functiondef('public.get_ficha_cliente(uuid)'::regprocedure);
  velho text := '''avaliou_google_em'', n.avaliou_google_em';
  novo text := '''avaliou_google_em'', n.avaliou_google_em, ''avaliou_origem'', n.avaliou_origem';
begin
  if position('''avaliou_origem'', n.avaliou_origem' in d) > 0 then
    raise notice 'get_ficha_cliente já devolve avaliou_origem';
    return;
  end if;
  if (length(d) - length(replace(d, velho, ''))) / length(velho) <> 1 then
    raise exception 'get_ficha_cliente: o trecho do nps não aparece uma vez só';
  end if;
  execute replace(d, velho, novo);
end
$do$;
