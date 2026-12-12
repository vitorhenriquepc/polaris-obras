-- 11/12: nas ferramentas "usina" e "regua" (por obra) da Isabela, o aviso que saiu da fila não aparece mais
-- como "aguardando aprovação".
--
-- Na simulação das 16h40 ("a Lucinei e a Solange já foram avisadas da usina?") a resposta saiu certa no
-- principal, mas disse que a Lucinei (4201) tinha "um aviso de 03/11 parado e aguardando aprovação" e que o da
-- Solange (4390) de 05/11 estava "aguardando aprovação". Os dois (781 e 819) saíram da fila em novembro
-- (status = 'pulado': "esta queda já teve aviso") e não vão sair. A aprovação ficou 'aguardando' porque ninguém
-- decidiu antes. As ferramentas mandavam o status e a aprovação lado a lado, e a IA leu a aprovação.
--
-- Agora a aprovação 'aguardando' só aparece com a mensagem ainda na fila (status = 'pendente'). A recusada e a
-- aprovada continuam aparecendo, porque dizem o que aconteceu. A ferramenta "usina" passa a dizer o motivo de
-- quem saiu da fila ou foi cancelado (a "regua" já dizia).
--
-- A primeira tentativa de gravar foi recusada; aplicada depois do ok do Vitor (11/12: "pode fazer tudo").

do $do$
declare
  d text := pg_get_functiondef('public.isabela_t_usina'::regproc);
  v text := $v$'aprovacao', rc.status_aprovacao,$v$;
begin
  if (length(d) - length(replace(d, v, ''))) / length(v) <> 1 then
    raise exception 'isabela_t_usina: o trecho da aprovação não foi achado exatamente uma vez';
  end if;
  d := replace(d, v, $n$'aprovacao', case when rc.status <> 'pendente' and rc.status_aprovacao = 'aguardando' then null else rc.status_aprovacao end,
                                              'motivo', case when rc.status in ('pulado', 'cancelado') then rc.bloqueio_motivo end,$n$);
  execute d;
end $do$;

do $do$
declare
  d text := pg_get_functiondef('public.isabela_t_regua'::regproc);
  v text := $v$'status', c.status, 'aprovacao', c.status_aprovacao,$v$;
begin
  if (length(d) - length(replace(d, v, ''))) / length(v) <> 1 then
    raise exception 'isabela_t_regua: o trecho da aprovação não foi achado exatamente uma vez';
  end if;
  d := replace(d, v, $n$'status', c.status, 'aprovacao', case when c.status <> 'pendente' and c.status_aprovacao = 'aguardando' then null else c.status_aprovacao end,$n$);
  execute d;
end $do$;
