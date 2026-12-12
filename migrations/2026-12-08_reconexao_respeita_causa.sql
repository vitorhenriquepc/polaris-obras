-- 2026-12-08 — O aviso automático de internet respeita a causa que a equipe anota na queda
--
-- Por quê: o Vitor pediu para segurar o aviso do Edilson (3344): "a equipe vai ligar". A usina
-- dele parou de mandar dado em 12/11, o dia da instalação da expansão, e o mais provável é o
-- inversor não ter sido religado. A usina_reconexao_fila (07/12) não tinha como pular uma usina:
-- ela não olhava a causa anotada.
--
-- O que muda: com uma causa vigente nesta queda (usina_causa_vigente) que não seja 'wifi', o aviso
-- automático de internet não sai e vai para os pulados com o motivo. Anotar 'wifi' continua
-- deixando o aviso sair: é o caso das 10 usinas fora do ar em 08/12 com causa anotada, todas
-- 'wifi'. A anotação vale só para a queda: quando a usina volta a gerar, ela caduca e a regra
-- volta ao normal. Pela tela, quem segura uma usina é a aba Usinas: anotar a causa (outro,
-- defeito no inversor, desligado pelo cliente...).
-- ⚠️ Aviso que já está na fila não sai dela por isso: a anotação só segura o próximo.
--
-- A do Edilson: causa 'outro', com a nota, como o salvar_causa faria (sem causa anterior, nada vai
-- para o usina_causa_hist).
--
-- A função é alterada a partir da versão do banco, porque a do arquivo de 07/12 já não é igual a
-- ela: só entram a variável v_cv e o bloco novo, logo antes da conta das 48 h. Simulado antes, num
-- bloco que terminava em raise: com a função nova e sem causa, a fila saiu igual à de antes
-- (inclusive com uma leitura fictícia de 50 h sem comunicar no Edilson, que virava o 1º aviso); com
-- a causa anotada, ele foi para os pulados.

do $do$
declare
  d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p where p.proname = 'usina_reconexao_fila';
  if position('usina_causa_vigente' in d) > 0 then
    raise notice 'a usina_reconexao_fila já respeitava a causa';
    return;
  end if;
  d := replace(d, 'v_bloq text; v_id bigint;', 'v_bloq text; v_id bigint; v_cv record;');
  d := replace(d, E'    if coalesce((q->>''horas'')::int, 0) < v_horas then',
       E'    -- 08/12: a equipe anotou outra causa nesta queda (não é internet, ou ela mesma fala com o\n'
    || E'    -- cliente): o aviso automático de internet não sai enquanto a anotação valer\n'
    || E'    select cv.causa, cv.vigente into v_cv from public.usina_causa_vigente(r.usina_id) cv;\n'
    || E'    if coalesce(v_cv.vigente, false) and v_cv.causa is distinct from ''wifi'' then\n'
    || E'      v_pula := v_pula || jsonb_build_object(''cliente'', r.cliente,\n'
    || E'        ''motivo'', ''a equipe anotou outra causa nesta queda ('' || v_cv.causa || ''): o aviso de internet não sai'');\n'
    || E'      continue;\n'
    || E'    end if;\n'
    || E'    if coalesce((q->>''horas'')::int, 0) < v_horas then');
  execute d;
end $do$;

update usinas
   set causa = 'outro',
       causa_nota = 'Parou de mandar dado em 12/11, o dia da instalação da expansão (3344). A equipe vai ligar para o cliente; o aviso automático de internet fica segurado (Vitor, 08/12).',
       causa_em = now(),
       causa_por = 'claude, a pedido do Vitor (08/12)'
 where id = 'ffd628da-04dc-4d27-a751-b86506dc456e'
   and causa is null;
