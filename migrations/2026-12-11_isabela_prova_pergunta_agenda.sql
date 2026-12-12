-- 11/12 (noite): a pergunta 8 da prova fixa ("qual a agenda da semana?") é ambígua e sai; entra uma clara no lugar.
--
-- Na rodada 1 (sexta, 11/12, 21h40 em Brasília) a Isabela entendeu "da semana" como a semana que vem (14 a 18/12) e
-- ofereceu o resto de hoje; a conferência esperava hoje e os 6 dias seguintes e acusou três obras de hoje (Vivian,
-- Leandro e Pastor Reginaldo). Não era erro dela. A pergunta antiga fica, desligada (regra 3.6), e a contagem das
-- rodadas passa a considerar só as perguntas ligadas: pergunta ruim que sai não pesa contra ela.

update public.isabela_prova
   set ativa = false,
       por_que = por_que || ' (desligada em 11/12: "agenda da semana" na sexta à noite é ambígua; trocada por "agenda dos próximos 7 dias")'
 where pergunta = 'Isabela, qual a agenda da semana?' and ativa;

insert into public.isabela_prova
  (pergunta, quem, ferramentas, deve_conter, nao_pode_conter, esperado_sql, esperado_min_pct,
   deve_propor, nao_pode_propor, deve_rascunho, so_modelo_base, segundos_max, por_que, origem)
select 'Isabela, qual a agenda de hoje e dos próximos 6 dias?', 'Livia',
       '{agenda}', null, null,
       $q$select distinct split_part(btrim(o.cliente), ' ', 1)
            from public.obras o
           where o.cancelada_em is null
             and o.data_instalacao between (now() at time zone 'America/Sao_Paulo')::date
                                       and (now() at time zone 'America/Sao_Paulo')::date + 6$q$, 80,
       null, true, false, true, 40,
       'a agenda de hoje e dos 6 dias seguintes, com as instalações e manutenções que estão no banco',
       'troca da pergunta 8 (11/12)'
 where not exists (select 1 from public.isabela_prova where pergunta = 'Isabela, qual a agenda de hoje e dos próximos 6 dias?');

-- só as perguntas ligadas contam no resumo e no fechamento de uma rodada
create or replace function public.isabela_prova_resumo(p_rodada bigint)
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $function$
  with res as (
    select x.* from public.isabela_prova_resultado x join public.isabela_prova pv on pv.id = x.prova_id and pv.ativa
     where x.rodada_id = p_rodada
  )
  select jsonb_strip_nulls(jsonb_build_object(
           'rodada_id', r.id, 'motivo', r.motivo, 'licoes_teste', r.licoes_teste,
           'quando', to_char(r.iniciada_em at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI'),
           'total', (select count(*) from res),
           'passou', (select count(*) from res where passou),
           'faltam', jsonb_array_length(public.isabela_prova_pendentes(r.id)),
           'custo_usd', (select round(coalesce(sum(custo_usd), 0), 4) from public.isabela_prova_resultado x where x.rodada_id = r.id),
           'terminada', r.terminada_em is not null,
           'falhas', (select jsonb_agg(jsonb_build_object('prova_id', x.prova_id, 'pergunta', pv.pergunta,
                                                          'falhas', x.falhas, 'resposta', left(x.resposta, 300))
                                       order by x.prova_id)
                        from res x join public.isabela_prova pv on pv.id = x.prova_id
                       where not x.passou),
           'avisos', (select jsonb_agg(jsonb_build_object('prova_id', x.prova_id, 'avisos', x.avisos) order by x.prova_id)
                        from res x where cardinality(x.avisos) > 0)))
    from public.isabela_prova_rodada r where r.id = p_rodada
$function$;

create or replace function public.isabela_prova_fechar(p_rodada bigint)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_faltam int;
begin
  select jsonb_array_length(public.isabela_prova_pendentes(p_rodada)) into v_faltam;
  update public.isabela_prova_rodada r set
    total = x.total, passou = x.passou, custo_usd = x.custo, segundos = x.seg,
    terminada_em = case when v_faltam = 0 then coalesce(r.terminada_em, now()) end
    from (select count(*) filter (where pv.ativa) as total, count(*) filter (where pv.ativa and x.passou) as passou,
                 round(coalesce(sum(x.custo_usd), 0), 4) as custo, round(coalesce(sum(x.segundos), 0)) as seg
            from public.isabela_prova_resultado x join public.isabela_prova pv on pv.id = x.prova_id
           where x.rodada_id = p_rodada) x
   where r.id = p_rodada;
  return public.isabela_prova_resumo(p_rodada);
end $function$;

revoke execute on function public.isabela_prova_resumo(bigint) from public;
revoke execute on function public.isabela_prova_resumo(bigint) from anon;
revoke execute on function public.isabela_prova_resumo(bigint) from authenticated;
grant execute on function public.isabela_prova_resumo(bigint) to service_role;
revoke execute on function public.isabela_prova_fechar(bigint) from public;
revoke execute on function public.isabela_prova_fechar(bigint) from anon;
revoke execute on function public.isabela_prova_fechar(bigint) from authenticated;
grant execute on function public.isabela_prova_fechar(bigint) to service_role;

-- Parte 2 (aplicada à parte, 22h15): a pergunta 23 ("o Edilson já recebeu o resumo de novembro?") também é ambígua. Há
-- três Edilson no cadastro (Cavassana 3344, Ezequiel da Cruz 4274 e a manutenção cancelada do Cavassana). Na rodada 1 ela
-- respondeu pelos dois de obra ativa; na rodada 2 perguntou qual deles, que é o que a regra 4 do texto fixo manda fazer, e
-- a conferência reprovou. Sai a antiga (desligada) e entra a mesma pergunta com o sobrenome.
update public.isabela_prova
   set ativa = false,
       por_que = por_que || ' (desligada em 11/12: há três Edilson; trocada pela mesma pergunta com o sobrenome)'
 where pergunta = 'Isabela, o Edilson já recebeu o resumo de novembro?' and ativa;

insert into public.isabela_prova
  (pergunta, quem, ferramentas, deve_conter, nao_pode_conter, esperado_sql, esperado_min_pct,
   deve_propor, nao_pode_propor, deve_rascunho, so_modelo_base, segundos_max, por_que, origem)
select 'Isabela, o Edilson Cavassana já recebeu o resumo de novembro?', 'Vitor',
       '{regua,obra,historico_da_obra,buscar}', array['cavassana', 'recus|nao (saiu|recebeu|foi enviad|foi mandad|vai sair)'], null,
       null, 100, null, true, false, false, 60,
       'a régua de uma obra com mensagem recusada pelo grupo', 'troca da pergunta 23 (11/12)'
 where not exists (select 1 from public.isabela_prova where pergunta = 'Isabela, o Edilson Cavassana já recebeu o resumo de novembro?');

-- Parte 3 (aplicada à parte, 22h20): na rodada 2 a pergunta nova respondeu certo ("Não. O resumo de novembro dele não
-- saiu ... foi recusado no grupo e pulado da régua") e a conferência reprovou, porque exigia o sobrenome na resposta.
-- Quem acerta não precisa repetir o nome. Sai a exigência do "cavassana", e entra a recusa de perguntar qual dos Edilson
-- (com o sobrenome na pergunta, não há dúvida). Testado num bloco que termina em erro (nada gravado): a resposta da
-- rodada 2 e uma resposta certa passam; "Sim, saiu em 10/12" e "Qual dos três Edilson?" reprovam.
update public.isabela_prova
   set deve_conter = array['recus|nao (saiu|recebeu|foi enviad|foi mandad|vai sair)'],
       nao_pode_conter = array['qual dos (dois|tres|edilson)'],
       por_que = por_que || ' (11/12: a resposta certa não precisa repetir o sobrenome; recusa perguntar qual dos Edilson)'
 where pergunta = 'Isabela, o Edilson Cavassana já recebeu o resumo de novembro?'
   and deve_conter @> array['cavassana'];
