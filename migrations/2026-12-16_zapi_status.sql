-- 16/12: o aviso de status das mensagens da Z-API (enviada, recebida, lida, ouvida), guardado por 2 semanas
-- só para medir (item 6 da proposta das mensagens curtas, aprovada pelo Vitor em 15/12: "ligar o aviso de
-- status da Z-API só para guardar, por 2 semanas, sem mudar nada para o cliente").
--
-- Quem recebe é a edge function zapi-status, separada do webhook de mensagens. Ela guarda enquanto
-- config.zapi_status_guardar = 1 e agora < config.zapi_status_ate. Ligar e desligar é pela própria função
-- ({token, acao: 'ligar' | 'desligar'}), que aponta (ou tira) o webhook de status da Z-API.
--
-- O que se quer saber em 2 semanas: em grupo, a Z-API manda «lido» (READ)? Uma vez por mensagem ou uma por
-- pessoa? Quanto tempo depois do envio? Os ids dos avisos são os mesmos das cópias que voltam pelo webhook
-- (mensagens_recebidas.zapi_message_id), então dá para saber, mensagem por mensagem, se alguém leu.
-- O aviso não diz quem leu (não tem participante).

create table if not exists public.zapi_status (
  id bigserial primary key,
  recebido_em timestamptz not null default now(),
  status text not null,          -- SENT, RECEIVED, READ, READ_BY_ME, PLAYED
  ids text[] not null,           -- os ids das mensagens (os mesmos de mensagens_recebidas.zapi_message_id)
  chat text,                     -- o grupo ou o telefone da conversa (phone do aviso)
  is_group boolean,
  momento timestamptz,           -- a hora do status, segundo a Z-API (momment)
  corpo jsonb                    -- o aviso inteiro, sem o instanceId
);
comment on table public.zapi_status is
  'Aviso de status das mensagens da Z-API (enviada, recebida, lida, ouvida), guardado pela edge function zapi-status enquanto config.zapi_status_guardar = 1 e agora < zapi_status_ate. Só para medir (16/12).';
create index if not exists zapi_status_ids on public.zapi_status using gin (ids);
create index if not exists zapi_status_recebido on public.zapi_status (recebido_em);
-- só o service_role lê e grava: RLS ligado e nenhuma regra
alter table public.zapi_status enable row level security;

insert into public.config (chave, valor) values ('zapi_status_guardar', '0'), ('zapi_status_ate', '')
on conflict (chave) do nothing;

-- o resumo do que foi guardado (a ação 'estado' da zapi-status): por status e por tipo de conversa, e quantas
-- das nossas mensagens (as cópias que voltaram pelo webhook, da Isabela) têm algum «lido»
create or replace function public.zapi_status_resumo()
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  with s as (select * from zapi_status),
  nossas as (
    select m.zapi_message_id, m.grupo_id, m.recebida_em
      from mensagens_recebidas m
     where m.zapi_message_id is not null and m.da_equipe and m.recebida_em >= coalesce((select min(recebido_em) from s), now())
  )
  select jsonb_build_object(
    'avisos', (select count(*) from s),
    'primeiro', (select min(recebido_em) from s),
    'ultimo', (select max(recebido_em) from s),
    'por_status', (select coalesce(jsonb_object_agg(k, n), '{}'::jsonb) from (
        select status || case when is_group then ' (grupo)' when is_group = false then ' (privado)' else '' end as k, count(*) as n
          from s group by 1) x),
    'nossas_mensagens', (select count(*) from nossas),
    'nossas_com_lido', (select count(*) from nossas n where exists (
        select 1 from s where s.status in ('READ', 'PLAYED') and s.ids @> array[n.zapi_message_id]))
  );
$function$;
revoke execute on function public.zapi_status_resumo() from public;
revoke execute on function public.zapi_status_resumo() from anon;
revoke execute on function public.zapi_status_resumo() from authenticated;
grant execute on function public.zapi_status_resumo() to service_role;
