-- 11/12: a ferramenta "pendencias" da Isabela diz de que tipo podem ser os avisos contados em avisos_enviados.
--
-- Depois da 2026-12-11_isabela_pendencias_explica_campos, a mesma pergunta em modo simular saiu certa, com
-- um deslize: "a Lucinei (4201) já recebeu os 3 avisos automáticos". Os três (10/09, 22/09 e 01/10) foram
-- escritos pela IA e aprovados pela equipe (usina_wifi); os automáticos de internet só existem desde 07/12.
-- O campo avisos_enviados conta os dois tipos e não diz qual é qual, então a observação passa a dizer isso.
-- Só muda o texto da observação; os campos e o aviso das 8h ficam iguais.

do $do$
declare
  d text := pg_get_functiondef('public.isabela_t_pendencias'::regproc);
  v text := $v$avisos_enviados = avisos de usina que saíram nesta queda.$v$;
begin
  if (length(d) - length(replace(d, v, ''))) / length(v) <> 1 then
    raise exception 'isabela_t_pendencias: o trecho de avisos_enviados não foi achado exatamente uma vez';
  end if;
  d := replace(d, v, $n$avisos_enviados = quantos avisos de usina a régua mandou nesta queda: os escritos pela IA e aprovados pela equipe e, desde 07/12, os automáticos de internet. O campo não diz de que tipo foram, então diga só "avisos".$n$);
  execute d;
end $do$;
