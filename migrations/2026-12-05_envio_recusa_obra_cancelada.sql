-- 2026-12-05 — O servidor recusa mensagem para o grupo de obra cancelada
--
-- Por quê: correção 4 da revisão "Responsáveis e avisos" (02/12), com o ok do Vitor em 05/12.
-- A recusa para obra cancelada existia só no painel (no invoke das funções, armadilha 43). O
-- pós-venda e a página do relatório mandam pelo mesmo notificar-grupo e passavam por cima.
-- A recusa passa a morar na reserva do envio, que todo pedido ao notificar-grupo já faz antes
-- de mandar (armadilha 46). Ela vale para toda tela.
--
-- A regra: o grupo é recusado só quando TODAS as obras dele estão canceladas. Um grupo pode
-- estar em mais de uma obra (a visita do plano e a manutenção que puxa o cadastro herdam o
-- grupo do cliente), e a obra que segue ativa continua mandando. Grupo que não é de obra (o
-- da equipe de campo, o do pós-venda) não é afetado.
--
-- Em 05/12, uma obra cancelada tinha grupo: a BARBARA (4756), sem outra obra ativa no grupo.
--
-- O notificar-grupo (v18) devolve a recusa como 200 com `error` e `bloqueada: true`. Com o
-- notificar-grupo de antes, a resposta `bloqueio` cai no "não consegui conferir" (503) e
-- também não manda nada.

create or replace function public.grupo_cancelado_bloqueio(p_grupo text)
returns text
language sql
stable
security definer
set search_path to 'public'
as $$
  select 'Esta obra foi cancelada em '
         || to_char(max(o.cancelada_em) at time zone 'America/Sao_Paulo', 'DD/MM')
         || '. A mensagem não foi para o grupo.'
    from obras o
   where o.whatsapp_grupo_id = p_grupo
  having count(*) > 0 and bool_and(o.cancelada_em is not null)
$$;

revoke execute on function public.grupo_cancelado_bloqueio(text) from public;
revoke execute on function public.grupo_cancelado_bloqueio(text) from anon;
revoke execute on function public.grupo_cancelado_bloqueio(text) from authenticated;
grant  execute on function public.grupo_cancelado_bloqueio(text) to service_role;

create or replace function public.envio_grupo_reservar(p_grupo text, p_texto text)
returns json
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_md5 text := md5(coalesce(p_texto, ''));
  v_ant record;
  v_id bigint;
  v_bloqueio text;
begin
  if coalesce(trim(p_grupo), '') = '' or coalesce(p_texto, '') = '' then
    return json_build_object('erro', 'grupo e texto são obrigatórios');
  end if;
  -- obra cancelada (05/12): o grupo cujas obras estão todas canceladas não recebe nada
  v_bloqueio := grupo_cancelado_bloqueio(p_grupo);
  if v_bloqueio is not null then
    return json_build_object('bloqueio', v_bloqueio);
  end if;
  -- um pedido por vez para este grupo + texto: o segundo espera o primeiro
  -- terminar e então já enxerga a reserva dele
  perform pg_advisory_xact_lock(hashtext(p_grupo), hashtext(v_md5));
  select id, reservado_em, ok into v_ant
    from envios_grupo
   where grupo_id = p_grupo and texto_md5 = v_md5
     and ((ok and reservado_em > now() - interval '24 hours')
          or (ok is null and reservado_em > now() - interval '10 minutes'))
   order by reservado_em desc
   limit 1;
  if found then
    return json_build_object(
      'ja_enviado', v_ant.reservado_em,
      'enviando', v_ant.ok is null,
      'quando', to_char(v_ant.reservado_em at time zone 'America/Sao_Paulo', 'DD/MM "às" HH24:MI'));
  end if;
  insert into envios_grupo (grupo_id, texto_md5, previa)
  values (p_grupo, v_md5, left(p_texto, 60))
  returning id into v_id;
  return json_build_object('id', v_id);
end $function$;
