-- 2026-12-16 — O grupo do pós-venda grava a enquete e o voto como texto
--
-- Por quê: no teste da enquete do brinde e do Google no grupo do pós-venda (21h18 de 16/12), a enquete e o voto do
-- Vitor ficaram gravados em grupo_posvenda_mensagens como tipo 'outro' e texto vazio. A grupo_posvenda_gravar só
-- conhecia texto, reação, imagem, áudio, documento, vídeo e figurinha. Sem texto, a Isabela vê "[outro]" na conversa
-- recente do grupo (isabela_conversa_abrir) e não sabe que houve uma enquete nem quem votou no quê.
--
-- O que muda:
--   1. a enquete e o voto viram texto legível, o mesmo que o webhook (v22) grava nos grupos de cliente, com o tipo
--      'enquete': "📊 Enquete: pergunta" e uma linha "○ opção" por opção; "🗳️ Votou na enquete: opção" (as opções
--      separadas por " · "); "🗳️ Tirou o voto da enquete" quando as opções vêm vazias;
--   2. o voto nunca conta como chamar a Isabela (isabela_grupo_chamada), mesmo que a opção comece por "Isabela";
--   3. as 9 linhas gravadas antes (as duas enquetes de teste de 16/12 e os 7 votos) ganham o texto, lido do corpo da
--      Z-API guardado na própria linha. Nada é apagado: só o texto vazio é preenchido (regra 3.6).
--
-- Nada muda para cliente nem para a aprovação pelo grupo (aprovacao_grupo_responder lê o corpo cru, à parte).
-- Os leitores da tabela (isabela_conversa_abrir, isabela_grupo_contexto, isabela_grupo_continua e
-- isabela_revisao_dados) só excluem o tipo 'reacao', e a coluna não tem restrição de valores.
--
-- Simulado antes, num bloco que terminava em erro (nada gravado): a enquete, o voto, o voto tirado, o voto com a
-- opção "Isabela, ...", a conversa que chama a Isabela e a imagem.
-- Aplicada às 21h28 de 16/12. A função no ar é a testada (md5 a058e228...), com as mesmas permissões, e as 9 linhas
-- foram preenchidas.

do $do$
declare
  d  text;
  o1 text := $a$      elsif p ? 'sticker' then v_tipo := 'figurinha';
      else v_tipo := 'outro';$a$;
  n1 text := $a$      elsif p ? 'sticker' then v_tipo := 'figurinha';
      -- 16/12: a enquete e o voto, com o mesmo texto que o webhook grava nos grupos de cliente
      elsif jsonb_typeof(p->'pollVote') = 'object' then
        v_tipo := 'enquete';
        select string_agg(btrim(o->>'name'), ' · ' order by ord) into v_txt
          from jsonb_array_elements(case when jsonb_typeof(p#>'{pollVote,options}') = 'array'
                                         then p#>'{pollVote,options}' else '[]'::jsonb end) with ordinality e(o, ord)
         where btrim(coalesce(o->>'name', '')) <> '';
        v_txt := coalesce('🗳️ Votou na enquete: ' || v_txt, '🗳️ Tirou o voto da enquete');
      elsif jsonb_typeof(p->'poll') = 'object' then
        v_tipo := 'enquete';
        select string_agg(E'\n○ ' || btrim(o->>'name'), '' order by ord) into v_txt
          from jsonb_array_elements(case when jsonb_typeof(p#>'{poll,options}') = 'array'
                                         then p#>'{poll,options}' else '[]'::jsonb end) with ordinality e(o, ord)
         where btrim(coalesce(o->>'name', '')) <> '';
        v_txt := '📊 Enquete: ' || btrim(coalesce(p#>>'{poll,question}', '')) || coalesce(v_txt, '');
      else v_tipo := 'outro';$a$;
  o2 text := $a$  if not v_eu and v_rota = 'normal' and v_tipo <> 'reacao' then
    v_chamou := public.isabela_grupo_chamada(v_txt, v_ref);$a$;
  n2 text := $a$  if not v_eu and v_rota = 'normal' and v_tipo not in ('reacao', 'enquete') then
    v_chamou := public.isabela_grupo_chamada(v_txt, v_ref);$a$;
begin
  d := pg_get_functiondef('public.grupo_posvenda_gravar(jsonb)'::regprocedure);
  if position(o1 in d) = 0 then raise exception 'grupo_posvenda_gravar: trecho das mídias não achado'; end if;
  if position(o2 in d) = 0 then raise exception 'grupo_posvenda_gravar: trecho da chamada da Isabela não achado'; end if;
  execute replace(replace(d, o1, n1), o2, n2);
end $do$;

-- As linhas de antes: o texto lido do corpo guardado (zapi_corpo_mascarado, que mantém poll e pollVote)
update public.grupo_posvenda_mensagens g
   set tipo = 'enquete',
       texto = case
         when jsonb_typeof(g.payload->'pollVote') = 'object' then
           coalesce('🗳️ Votou na enquete: ' ||
             (select string_agg(btrim(o->>'name'), ' · ' order by ord)
                from jsonb_array_elements(case when jsonb_typeof(g.payload#>'{pollVote,options}') = 'array'
                                               then g.payload#>'{pollVote,options}' else '[]'::jsonb end) with ordinality e(o, ord)
               where btrim(coalesce(o->>'name', '')) <> ''),
             '🗳️ Tirou o voto da enquete')
         else
           '📊 Enquete: ' || btrim(coalesce(g.payload#>>'{poll,question}', '')) ||
           coalesce((select string_agg(E'\n○ ' || btrim(o->>'name'), '' order by ord)
                       from jsonb_array_elements(case when jsonb_typeof(g.payload#>'{poll,options}') = 'array'
                                                      then g.payload#>'{poll,options}' else '[]'::jsonb end) with ordinality e(o, ord)
                      where btrim(coalesce(o->>'name', '')) <> ''), '')
       end
 where g.tipo = 'outro' and g.texto is null
   and (jsonb_typeof(g.payload->'pollVote') = 'object' or jsonb_typeof(g.payload->'poll') = 'object');
