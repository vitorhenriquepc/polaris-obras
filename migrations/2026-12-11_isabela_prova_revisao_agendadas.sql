-- 11/12 (noite): a prova fixa e a revisão da semana da Isabela entram no horário (Vitor, 11/12: "pode fazer tudo").
--
-- * Toda sexta, das 15h às 15h55 (de 5 em 5 minutos), a prova fixa: cada chamada do isabela-grupo ({prova: {semanal:
--   true}}) continua a rodada do dia (isabela_prova_semanal) e faz o que cabe em ~1 minuto; as 24 perguntas cabem em 4
--   ou 5 chamadas, e as outras devolvem "já terminou". É simulada: nada vai ao grupo nem a cliente.
-- * Toda sexta às 16h05, a revisão da semana ({revisao: {}}): lê as perguntas de verdade da semana e a prova das 15h,
--   posta o resumo no grupo do pós-venda e uma mensagem por lição proposta (até 3), que só vale com o "sim" do Vitor ou
--   da pós-venda, em até 72 horas. Sem pergunta na semana e com a prova sem falha, não posta nada. Uma de verdade a
--   cada 20 horas: se o vigia dos crons (armadilha 55) refizer a chamada, ela não posta de novo.
-- * Feriado vale como fim de semana (hoje_e_dia_util): em 25/12 e 01/01, que caem numa sexta, não roda.
-- * Desliga sem mexer no agendamento: isabela_prova_semanal_ativa = 0 e isabela_revisao_ativa = 0.
--
-- E a proposta vencida dizia "Essa proposta passou de 2 horas e expirou", que não vale para a lição da revisão (vale 72
-- horas). O texto passa a não dizer o prazo.

insert into public.config (chave, valor) values ('isabela_prova_semanal_ativa', '1'), ('isabela_revisao_ativa', '1')
on conflict (chave) do update set valor = excluded.valor;

do $do$
declare
  d text := pg_get_functiondef('public.isabela_acao_decidir'::regproc);
  v text := $v$'Essa proposta passou de 2 horas e expirou. Nada foi feito: peça de novo, que eu confiro os dados de agora.'$v$;
begin
  if position(v in d) = 0 then
    if position('Essa proposta expirou' in d) > 0 then return; end if;
    raise exception 'isabela_acao_decidir: o texto da proposta vencida não foi achado';
  end if;
  d := replace(d, v, $n$'Essa proposta expirou (passou do prazo para o sim). Nada foi feito: peça de novo, que eu confiro os dados de agora.'$n$);
  execute d;
end $do$;

-- Os agendamentos (aplicados à parte, pelo execute_sql, às 22h21 de 11/12, depois de a v8 do isabela-grupo estar no
-- ar, a revisão simulada e a rodada 2 da prova fechada: jobid 50 e 51; como os outros, pelo cron_registrar e com
-- 160 s de espera). Ficam comentados aqui para o arquivo dizer o que rodou; rodar de novo só troca o job de mesmo nome:
--
-- select cron.schedule('isabela-prova', '*/5 18 * * 5', $cron$
-- select public.cron_registrar('isabela-prova', (
--   net.http_post(
--     url := 'https://dakubhcgohiwzyqiegqf.supabase.co/functions/v1/isabela-grupo',
--     headers := jsonb_build_object('Content-Type','application/json'),
--     body := jsonb_build_object('token',(select valor from config where chave='cron_token'),'prova',jsonb_build_object('semanal',true)),
--     timeout_milliseconds := 160000)
-- ))
-- where public.hoje_e_dia_util();
-- $cron$);
--
-- select cron.schedule('isabela-revisao', '5 19 * * 5', $cron$
-- select public.cron_registrar('isabela-revisao', (
--   net.http_post(
--     url := 'https://dakubhcgohiwzyqiegqf.supabase.co/functions/v1/isabela-grupo',
--     headers := jsonb_build_object('Content-Type','application/json'),
--     body := jsonb_build_object('token',(select valor from config where chave='cron_token'),'revisao',jsonb_build_object('simular',false)),
--     timeout_milliseconds := 160000)
-- ))
-- where public.hoje_e_dia_util();
-- $cron$);
