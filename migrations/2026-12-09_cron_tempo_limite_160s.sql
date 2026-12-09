-- 09/12/2026 — os crons vigiados esperam até 160 s pela resposta da função (armadilha 55).
--
-- O que aconteceu: às 17h00 de 08/12 a chamada do `regua-disparo` chegou à função, que rodou
-- 45,8 s e mandou 6 mensagens (log da edge function: 200 às 20:00:48 UTC, pg_net). O pg_net
-- desistiu em 30 s e anotou "Timeout of 30000 ms reached ... (DNS time: 30000.97 ms, TCP/SSL
-- handshake time: 0 ms, HTTP Request/Response time: 0 ms)". O `cron_vigiar` lê "tempo de HTTP
-- zero" como "nem saiu do banco" e refez a chamada às 17h05: a função rodou de novo (40,7 s) e
-- mandou mais 6. Nenhum cliente recebeu mensagem repetida (cada uma é marcada como enviada),
-- mas o teto do dia dobrou (12 em vez de 6). A `radiacao-diaria` foi refeita do mesmo jeito em
-- 06/12 e 07/12 (60 s); ali não fez mal, porque ela só regrava o mesmo dado.
--
-- O porquê: quando a chamada estoura o tempo limite numa conexão nova, o pg_net pode anotar o
-- tempo todo como DNS e zero de HTTP, tenha a chamada chegado ou não. Em 03/12 essa mesma
-- assinatura era de DNS parado de verdade (as funções não rodaram); em 08/12 a chamada chegou.
-- Pela assinatura não dá para separar os dois casos.
--
-- A correção: a função que não responde em 150 s leva 504 do Supabase ("Request idle timeout:
-- 150s", docs de limites das Edge Functions). Esperando 160 s, a chamada que chegou sempre volta
-- com uma resposta (200, 504...), e o vigia não refaz resposta. Sobra o estouro de 160 s sem
-- resposta nenhuma, que é a chamada que não saiu do banco: essa o vigia continua refazendo.
-- Com 15 mensagens por dia (desde 09/12), a régua leva ~100 s e estouraria os 30 s todo dia.
--
-- Muda só o número do `timeout_milliseconds` nos 18 crons vigiados (com `cron_registrar`) que
-- esperavam menos de 160 s. Os 9 que já esperam 180 s ou mais ficam como estão. Simulado antes:
-- 18 comandos, e em cada um só o número muda.

do $x$
declare
  r record;
  n int := 0;
begin
  for r in
    select jobid, jobname, command
      from cron.job
     where command ~ 'cron_registrar'
       and (select count(*) from regexp_matches(command, 'timeout_milliseconds', 'g')) = 1
       and substring(command from 'timeout_milliseconds\s*:=\s*(\d+)')::int < 160000
  loop
    perform cron.alter_job(r.jobid,
      command := regexp_replace(r.command, 'timeout_milliseconds\s*:=\s*\d+', 'timeout_milliseconds := 160000'));
    n := n + 1;
  end loop;
  raise notice '% crons passaram a esperar 160 s', n;
end
$x$;
