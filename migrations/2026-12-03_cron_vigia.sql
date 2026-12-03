-- 2026-12-03 — O vigia dos crons: refaz a chamada que nem saiu do banco
--
-- Por quê: na madrugada e na manhã de 03/12, várias chamadas dos crons para as edge
-- functions morreram antes de sair do banco. O pg_net ficou preso procurando o endereço
-- do servidor (DNS) e desistiu no tempo limite. Aconteceu às 4h, 5h, 7h, 7h10 e 8h. O
-- aviso das 8h da Lívia (alerta-pendencias) e o sol e chuva (radiacao-diaria) só saíram
-- porque foram mandados de novo à mão, às 8h43 e 8h44. O cron.job_run_details diz
-- "succeeded" nesses casos, porque só registra que a chamada entrou na fila do pg_net
-- (armadilha 18). Quem sabe o que aconteceu é o net._http_response, por exemplo:
--   "Timeout of 5000 ms reached ... (DNS time: 5001 ms, TCP/SSL handshake time: 0 ms,
--    HTTP Request/Response time: 0.000000 ms)"
-- "HTTP Request/Response time: 0" quer dizer que nada foi enviado. A função nunca
-- recebeu a chamada, então refazer não manda nada em dobro.
--
-- Às 8h, as chamadas com tempo limite longo (entrega-conferir, isabela, nps) passaram,
-- só que 5 s atrasadas: o DNS respondeu na segunda tentativa. As que morreram tinham o
-- tempo limite padrão de 5 s. Por isso a migração também põe 30 s nos crons que não
-- tinham tempo limite.
--
-- O que faz (decisão do Vitor, 03/12: "liga tudo"):
--   1. cron_chamada: uma linha por chamada dos crons de horário fixo (job, request_id do
--      pg_net, tentativa). Só o banco lê a tabela (RLS sem política).
--   2. cron_registrar(job, request_id): grava a linha e devolve o request_id. Nunca
--      derruba a chamada: se a gravação falha, a chamada já foi feita e segue.
--   3. cron_vigiar(simular): roda de 5 em 5 minutos (cron "cron-vigia", SQL puro, sem
--      HTTP). Para cada chamada com resposta:
--        - com status HTTP: anota "http_<código>" e não refaz (a função recebeu);
--        - erro sem nada enviado (HTTP 0 ms, "could not resolve", "couldn't connect"):
--          roda de novo o comando do próprio cron.job, até cron_vigia_tentativas (3) e só
--          dentro de cron_vigia_janela_min (45) minutos da primeira tentativa;
--        - erro depois de enviar (demorou mais que o tempo limite): anota
--          "chegou_sem_resposta" e não refaz, porque a função rodou;
--        - sem resposta nenhuma depois de 30 minutos (o pg_net reiniciou): anota
--          "sem_registro" e não refaz.
--      Refazer roda o comando do cron.job. Se a automação foi desligada na config nesse
--      meio-tempo, o "case when" do comando já não chama nada.
--   4. Os crons de horário fixo passam a chamar pelo cron_registrar. Ficam de fora os de
--      minuto em minuto ou de hora em hora (nps-google-fila, nps-varredura,
--      transcrever-fila, entrega-conferir, isabela-atendimento, alerta-espera,
--      escalada-indicacao, resolver-grupos-link): a rodada seguinte já faz o papel do
--      vigia. Os comandos SQL puros (manutencao-usinas, regua-usina-voltou) não usam HTTP.
--   5. Quem não tinha tempo limite (os 5 s padrão) passa a 30 s.
--
-- Para desligar o vigia: update config set valor = '0' where chave = 'cron_vigia_ativo'.
-- Os crons continuam chamando normalmente: o cron_registrar só anota.

create table if not exists public.cron_chamada (
  id          bigserial primary key,
  job         text not null,
  request_id  bigint not null,
  tentativa   int not null default 1,
  origem_id   bigint references public.cron_chamada(id),
  criado_em   timestamptz not null default now(),
  conferida_em timestamptz,
  resultado   text,
  detalhe     text
);
create index if not exists cron_chamada_aberta on public.cron_chamada (id) where conferida_em is null;
create index if not exists cron_chamada_job on public.cron_chamada (job, criado_em desc);
alter table public.cron_chamada enable row level security;
revoke all on public.cron_chamada from anon, authenticated;
revoke all on sequence public.cron_chamada_id_seq from anon, authenticated;

insert into config (chave, valor) select 'cron_vigia_ativo', '1'
 where not exists (select 1 from config where chave = 'cron_vigia_ativo');
insert into config (chave, valor) select 'cron_vigia_tentativas', '3'
 where not exists (select 1 from config where chave = 'cron_vigia_tentativas');
insert into config (chave, valor) select 'cron_vigia_janela_min', '45'
 where not exists (select 1 from config where chave = 'cron_vigia_janela_min');

create or replace function public.cron_registrar(p_job text, p_req bigint)
returns bigint
language plpgsql
set search_path = public
as $$
declare
  v_tent   int    := coalesce(nullif(current_setting('cron_vigia.tentativa', true), '')::int, 1);
  v_origem bigint := nullif(current_setting('cron_vigia.origem', true), '')::bigint;
begin
  if p_req is null then
    return null;  -- o "case when" do comando achou a automação desligada: nada foi chamado
  end if;
  insert into cron_chamada (job, request_id, tentativa, origem_id)
  values (p_job, p_req, v_tent, v_origem);
  return p_req;
exception when others then
  return p_req;   -- a chamada já está na fila do pg_net; anotar não pode derrubá-la
end $$;

create or replace function public.cron_vigiar(p_simular boolean default false)
returns json
language plpgsql
set search_path = public
as $$
declare
  r          record;
  v_cmd      text;
  v_max      int := coalesce((select nullif(valor, '')::int from config where chave = 'cron_vigia_tentativas'), 3);
  v_janela   int := coalesce((select nullif(valor, '')::int from config where chave = 'cron_vigia_janela_min'), 45);
  v_primeira timestamptz;
  v_ok int := 0; v_demorou int := 0; v_sem int := 0; v_desistiu int := 0;
  v_refeitas json[] := '{}';
  v_nao_saiu boolean;
begin
  if coalesce((select valor from config where chave = 'cron_vigia_ativo'), '1') <> '1' then
    return json_build_object('ativo', false);
  end if;

  for r in
    select c.id, c.job, c.request_id, c.tentativa, c.criado_em, c.origem_id,
           h.id as hid, h.status_code, h.error_msg
      from cron_chamada c
      left join net._http_response h on h.id = c.request_id
     where c.conferida_em is null
     order by c.id
     for update of c skip locked
  loop
    if r.hid is null then
      -- ainda sem resposta: espera. Depois de 30 minutos, o pg_net perdeu o registro
      -- (reinício); não dá para saber se saiu, então não refaz.
      if r.criado_em < now() - interval '30 minutes' then
        if not p_simular then
          update cron_chamada set conferida_em = now(), resultado = 'sem_registro' where id = r.id;
        end if;
        v_sem := v_sem + 1;
      end if;
      continue;
    end if;

    if r.status_code is not null then
      if not p_simular then
        update cron_chamada set conferida_em = now(), resultado = 'http_' || r.status_code where id = r.id;
      end if;
      v_ok := v_ok + 1;
      continue;
    end if;

    v_nao_saiu := coalesce(r.error_msg, '') ~ 'HTTP Request/Response time: 0\.0+ ms'
               or coalesce(r.error_msg, '') ~* '(could ?n.?t resolve|could not resolve|could ?n.?t connect|could not connect|failed to connect)';

    if not v_nao_saiu then
      if not p_simular then
        update cron_chamada set conferida_em = now(), resultado = 'chegou_sem_resposta',
               detalhe = left(r.error_msg, 300) where id = r.id;
      end if;
      v_demorou := v_demorou + 1;
      continue;
    end if;

    -- não saiu do banco: refaz, se ainda dá
    with recursive cadeia as (
      select id, origem_id, criado_em from cron_chamada where id = r.id
      union all
      select c.id, c.origem_id, c.criado_em from cron_chamada c join cadeia on c.id = cadeia.origem_id
    )
    select min(criado_em) into v_primeira from cadeia;

    select j.command into v_cmd from cron.job j where j.jobname = r.job and j.active;

    if r.tentativa >= v_max or v_primeira < now() - make_interval(mins => v_janela) or v_cmd is null then
      if not p_simular then
        update cron_chamada set conferida_em = now(),
               resultado = case when v_cmd is null then 'job_inativo' else 'desistiu' end,
               detalhe = left(r.error_msg, 300) where id = r.id;
      end if;
      v_desistiu := v_desistiu + 1;
      continue;
    end if;

    if not p_simular then
      perform set_config('cron_vigia.tentativa', (r.tentativa + 1)::text, true);
      perform set_config('cron_vigia.origem', r.id::text, true);
      execute rtrim(v_cmd, E'; \n\t');
      perform set_config('cron_vigia.tentativa', '', true);
      perform set_config('cron_vigia.origem', '', true);
      update cron_chamada set conferida_em = now(), resultado = 'refeita',
             detalhe = left(r.error_msg, 300) where id = r.id;
    end if;
    v_refeitas := v_refeitas || json_build_object('job', r.job, 'tentativa', r.tentativa + 1);
  end loop;

  return json_build_object('simulado', p_simular, 'ok', v_ok, 'refeitas', to_json(v_refeitas),
                           'chegou_sem_resposta', v_demorou, 'desistiu', v_desistiu,
                           'sem_registro', v_sem);
end $$;

revoke execute on function public.cron_registrar(text, bigint) from public;
revoke execute on function public.cron_registrar(text, bigint) from anon;
revoke execute on function public.cron_registrar(text, bigint) from authenticated;
revoke execute on function public.cron_vigiar(boolean) from public;
revoke execute on function public.cron_vigiar(boolean) from anon;
revoke execute on function public.cron_vigiar(boolean) from authenticated;

-- 4 e 5: os crons de horário fixo passam pelo cron_registrar, e quem usava os 5 s padrão
-- ganha 30 s. Só mexe em comando no formato "select <expressão>;" com uma chamada só.
do $x$
declare
  r      record;
  v_expr text;
  v_vigia text[] := array[
    'alerta-pendencias','alerta-prazos-diario','aniversario-cliente','autoleitura-dia',
    'autoleitura-vespera','clima-diario','cobranca-fotos-diaria','conferencia-diaria',
    'geracao-diaria','geracao-mensal','geracao-parcial','lembrete-instalacao-d1',
    'limpar-orfaos','marcos-retorno','mensagens-usina-auto','nps-envio-v2-diario',
    'nps-lembretes','pilula-mensal','plano-vencimento-diario','radiacao-diaria',
    'regua-disparo','regua-resumo','resumo-mensal','solarview-vincular','tarifa-lembrete',
    'usina-status','usina-status-volta'];
  v_so_tempo text[] := array['escalada-indicacao','resolver-grupos-link'];
begin
  for r in select jobid, jobname, command from cron.job
            where jobname = any (v_vigia || v_so_tempo) and command ~ 'net\.http_post'
  loop
    v_expr := regexp_replace(regexp_replace(r.command, '^\s*select\s+', '', 'i'), ';\s*$', '');
    if v_expr ~ ';' or v_expr !~* '^\s*(net\.http_post|case\s+when)' then
      raise notice 'pulei %: formato inesperado', r.jobname;
      continue;
    end if;
    if v_expr !~ 'timeout_milliseconds' then
      v_expr := regexp_replace(v_expr, '\)\s*$', E',\n    timeout_milliseconds := 30000)');
    end if;
    v_expr := btrim(v_expr, E' \n\t');
    if r.jobname = any (v_vigia) and r.command !~ 'cron_registrar' then
      perform cron.alter_job(r.jobid, command := format(E'select public.cron_registrar(%L, (\n  %s\n));', r.jobname, v_expr));
    elsif r.command !~ 'timeout_milliseconds' then
      perform cron.alter_job(r.jobid, command := format(E'select %s;', v_expr));
    end if;
  end loop;
end $x$;

select cron.schedule('cron-vigia', '*/5 * * * *', $c$ select public.cron_vigiar(); $c$);
