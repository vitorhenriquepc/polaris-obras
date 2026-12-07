-- Feriado vale como fim de semana (Vitor, 07/12: "Segure o feriado como final de semana, confira
-- as datas para não acontecer esse erro novamente").
--
-- 1) hoje_e_dia_util(): hoje (Brasília) é segunda a sexta e não é feriado ativo em `feriados`.
-- 2) Os 9 agendamentos de dia útil (os de "1-5" no cron) só chamam a função em dia útil: no
--    feriado, como no fim de semana, a régua das 17h, a pesquisa de satisfação, a autoleitura,
--    o aviso de vencimento de plano, as mensagens da IA de usina, o lembrete de brinde, as
--    pendências das 8h e a régua das 11h não rodam. A vigilância (geração, status, clima, escada
--    da Isabela) continua todo dia. O resumo do mês já pulava feriado sozinho (proximo_dia_util).
--    A trava é um "where public.hoje_e_dia_util()" no fim do comando: com ele falso, o
--    net.http_post nem é avaliado (conferido: "select 1/(random()*0)::int where false" não dá erro),
--    e o cron_vigiar não vê chamada nenhuma, então não refaz nem acusa.
-- 3) Para uma data errada (como o 08/12, que estava como feriado e não é) não passar calada: a
--    conferência das 7h30 lista o feriado de dia útil dos próximos 3 dias, com quantos dias faltam.
--    Ele aparece como novidade no primeiro dia (3 dias antes), e a equipe tem tempo de avisar.
--
-- Conferido antes: feriados ativos de dez/2026 a dez/2027 batem com o calendário nacional, a data
-- estadual de SP (09/07) e a Páscoa de 2027 (28/03: Carnaval 08 e 09/02, Cinzas 10/02, Sexta-feira
-- Santa 26/03, Corpus Christi 27/05). O 08/12 foi desativado em
-- 2026-12-07_0812_nao_e_feriado.sql. Ficam para o Vitor: o aniversário de Araçatuba (02/12), que
-- não está na tabela, e o Carnaval e a Cinzas, que estão como feriado inteiro.

create or replace function public.hoje_e_dia_util()
returns boolean
language sql
stable
set search_path = public
as $$
  select extract(isodow from d) < 6
     and not exists (select 1 from feriados f where f.ativo and f.data = d)
    from (select (now() at time zone 'America/Sao_Paulo')::date as d) x
$$;

revoke execute on function public.hoje_e_dia_util() from public;
revoke execute on function public.hoje_e_dia_util() from anon;
grant execute on function public.hoje_e_dia_util() to authenticated, service_role;

-- 2) a trava nos agendamentos de dia útil (idempotente: não põe duas vezes)
select cron.alter_job(j.jobid,
         command := regexp_replace(j.command, ';\s*$', '') || E'\nwhere public.hoje_e_dia_util();')
  from cron.job j
 where j.jobname in ('alerta-pendencias', 'autoleitura-dia', 'autoleitura-vespera',
                     'mensagens-usina-auto', 'nps-envio-v2-diario', 'nps-lembretes',
                     'plano-vencimento-diario', 'regua-disparo', 'regua-resumo')
   and j.command not like '%hoje_e_dia_util%';

-- 3) o feriado dos próximos 3 dias na conferência das 7h30
create or replace function public.conferir_saude()
 returns json
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_base json; v_travas json; v_fin json; v_fer json;
begin
  v_base := conferir_saude_base();
  select coalesce(json_agg(json_build_object('achado',achado,'qtd',1,'detalhe',detalhe)),'[]'::json)
    into v_travas from conferir_travas();
  select coalesce(json_agg(json_build_object('achado',achado,'qtd',1,'detalhe',detalhe)),'[]'::json)
    into v_fin from conferir_financeiro();
  -- 07/12: feriado de dia útil nos próximos 3 dias. A régua e os avisos de dia útil não saem nele;
  -- se a data estiver errada (como o 08/12 estava), dá tempo de corrigir. qtd = dias que faltam.
  select coalesce(json_agg(json_build_object(
           'achado', '📅 Feriado: ' || f.nome || ', '
                     || (array['domingo','segunda','terça','quarta','quinta','sexta','sábado'])[extract(dow from f.data)::int + 1]
                     || ' ' || to_char(f.data, 'DD/MM')
                     || ' (nesse dia a régua e os avisos de dia útil não saem; se aqui não for feriado, avise). Faltam (dias)',
           'qtd', f.data - h.d,
           'detalhe', json_build_object('data', f.data, 'nome', f.nome, 'tipo', f.tipo)) order by f.data), '[]'::json)
    into v_fer
    from (select (now() at time zone 'America/Sao_Paulo')::date as d) h
    join feriados f on f.ativo and f.data between h.d + 1 and h.d + 3
   where extract(isodow from f.data) < 6;
  return (select json_agg(x) from (
    select * from json_array_elements(v_base)
    union all select * from json_array_elements(v_travas)
    union all select * from json_array_elements(v_fin)
    union all select * from json_array_elements(v_fer)) t(x));
end $function$;
