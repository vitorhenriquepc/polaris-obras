-- 02/12: a lista de clientes do pós-venda segue a obra_ativa e o "esperando resposta"
-- (Vitor, itens 14 e 15).
--
-- 14) A lista cortava em etapa_numero >= 8, e a trilha de manutenção vai só até a 4:
--     Tays, UNI AUTO POSTO, Fatima Rino (3067) e Bruno (3655) não apareciam em
--     "Clientes ativos" nem em "Sem NPS". Quem é cliente do pós-venda agora é
--     obra_no_posvenda(obra): chegou na última etapa da própria trilha (obra_ativa,
--     §6), não foi cancelada, não é a obra de uma visita do plano (a do laudo; o
--     cliente já aparece pela obra dele) e, se for manutenção, o cliente não tem outra
--     obra ativa fora da manutenção (o Bassetto aparece pelo eletroposto, não pela
--     corretiva). Cada cliente ganha `pede_nps` (cliente de plano não recebe NPS, e o
--     NPS é um por cliente, como em obras_para_nps) e `pede_aniversario` (a automação
--     de aniversário não fala com obra de manutenção); os números do topo seguem os
--     dois. Simulado antes de gravar: ativos 90 → 94 (entram os quatro acima, não sai
--     ninguém); sem NPS 14 → 14 (entra o Bruno, sai o eletroposto do Bassetto, que já
--     respondeu na corretiva); sem aniversário 25 → 25; com autorização 78 → 79.
--
-- 15) "Pendentes" eram as mensagens de cliente com lida_em vazio (54 em 02/12), a
--     mesma marcação da lista "Respostas" que saiu do painel (#74). Agora é o número
--     de esperas abertas da escada da Isabela (atendimento_espera sem fechado_em, a
--     mesma conta do selo): 2 em 02/12. A lista também mostra obra ainda em andamento
--     quando ela tem espera aberta, como antes mostrava quem tinha mensagem sem ler.
--     O resto da função não muda.

create or replace function public.obra_no_posvenda(p_obra uuid)
returns boolean
language sql
stable security definer
set search_path to 'public'
as $function$
  select public.obra_ativa(o.id)
     and o.cancelada_em is null
     and not exists (select 1 from plano_visita pv where pv.obra_id = o.id)
     and not (o.trilha = 'manutencao' and o.cliente_id is not null and exists (
           select 1 from obras o2
            where o2.cliente_id = o.cliente_id and o2.id <> o.id
              and o2.trilha <> 'manutencao' and o2.cancelada_em is null
              and public.obra_ativa(o2.id)))
  from obras o where o.id = p_obra
$function$;

revoke execute on function public.obra_no_posvenda(uuid) from public;
revoke execute on function public.obra_no_posvenda(uuid) from anon;
grant  execute on function public.obra_no_posvenda(uuid) to authenticated, service_role;

create or replace function public.get_posvenda_lista()
 returns json
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_nivel text; v_eq uuid;
begin
  v_nivel := public.meu_nivel();
  if v_nivel = 'nenhum' then return null; end if;
  v_eq := public.minha_equipe_id();
  return json_build_object(
    'nivel', v_nivel,
    'pode_agir', public.pode_agir_posvenda(),
    'clientes', (select coalesce(json_agg(t order by t.data_conclusao desc nulls last), '[]'::json) from (
      select o.id, o.cliente, o.contrato, o.slug, o.cidade, o.categoria,
             o.potencia_kwp, o.data_conclusao, o.ultima_resposta_em,
             o.optin_em, o.optout_em, o.nascimento_dia, o.nascimento_mes,
             (current_date - o.data_conclusao) as dias_ativo,
             (select e.nome from equipe e where e.id = o.vendedor_id) as vendedor,
             (select n.nota from nps n where n.obra_id = o.id) as nps,
             -- esperas abertas da escada da Isabela (02/12; antes, mensagens sem lida_em)
             (select count(*) from atendimento_espera ae
               where ae.obra_id = o.id and ae.fechado_em is null) as pendentes,
             public.obra_no_posvenda(o.id) as ativo,
             (not coalesce(o.cliente_externo, false)
              and not exists (select 1 from nps n2 join obras o2 on o2.id = n2.obra_id
                               where o.cliente_id is not null and o2.cliente_id = o.cliente_id
                                 and o2.id <> o.id)) as pede_nps,
             (o.trilha <> 'manutencao') as pede_aniversario,
             (select n.brinde from nps n where n.obra_id=o.id) as brinde,
             (select n.voucher from nps n where n.obra_id=o.id) as voucher,
             (select n.entregue_em is not null from nps n where n.obra_id=o.id) as brinde_retirado,
             (select n.avaliou_google_em is not null from nps n where n.obra_id=o.id) as avaliou_google,
             u.estado as usina_estado,
             rotulo_usina(u.estado, u.causa) as usina_rotulo,
             u.causa as usina_causa,
             u.avisado as cliente_avisado,
             u.motivo as usina_motivo,
             u.gravidade as usina_gravidade,
             (select count(*) from obra_usina ou where ou.obra_id=o.id and ou.saiu_em is null) as usinas,
             (select x.pct from obra_usina ou, lateral usina_meses(ou.usina_id) x
               where ou.obra_id=o.id and ou.saiu_em is null and x.kwh>0 and x.completo
                 and x.referencia < date_trunc('month', current_date)
               order by ou.principal desc, x.referencia desc limit 1) as usina_pct,
             (select round(sum(d.kwh)) from obra_usina ou join usina_dia d on d.usina_id=ou.usina_id
               where ou.obra_id=o.id and d.dia >= current_date - 30) as kwh_30d
      from obras o
      left join lateral (
        select e.estado, e.motivo, e.gravidade, (case when cv.vigente then cv.causa end) as causa,
               coalesce(cv.avisado_vigente, false) as avisado
        from obra_usina ou
        join usinas us on us.id=ou.usina_id, lateral usina_estado(ou.usina_id) e,
             lateral usina_causa_vigente(ou.usina_id) cv
        where ou.obra_id=o.id and ou.saiu_em is null
        order by e.gravidade, ou.principal desc limit 1
      ) u on true
      where (public.obra_no_posvenda(o.id)
             or exists (select 1 from atendimento_espera ae2
                        where ae2.obra_id = o.id and ae2.fechado_em is null))
        and (v_nivel <> 'vendedor' or o.vendedor_id = v_eq)
    ) t),
    'resumo', (select json_build_object(
      'respostas_pendentes', (select count(*) from atendimento_espera ae
        join obras o on o.id = ae.obra_id
        where ae.fechado_em is null and (v_nivel <> 'vendedor' or o.vendedor_id = v_eq)),
      'indicacoes_pendentes', (select count(*) from mensagens_recebidas m
        join obras o on o.id = m.obra_id
        where m.lida_em is null and m.da_equipe = false and m.contexto = 'indicacao'
          and (v_nivel <> 'vendedor' or o.vendedor_id = v_eq)),
      'clientes_ativos', (select count(*) from obras o
        where public.obra_no_posvenda(o.id) and (v_nivel <> 'vendedor' or o.vendedor_id = v_eq)),
      'com_optin', (select count(*) from obras o
        where public.obra_no_posvenda(o.id) and o.optin_em is not null and o.optout_em is null
          and (v_nivel <> 'vendedor' or o.vendedor_id = v_eq)),
      'sem_aniversario', (select count(*) from obras o
        where public.obra_no_posvenda(o.id) and o.trilha <> 'manutencao' and o.nascimento_dia is null
          and (v_nivel <> 'vendedor' or o.vendedor_id = v_eq)),
      'sem_nps', (select count(*) from obras o
        where public.obra_no_posvenda(o.id) and not coalesce(o.cliente_externo, false)
          and not exists(select 1 from nps n where n.obra_id = o.id)
          and not exists (select 1 from nps n2 join obras o2 on o2.id = n2.obra_id
                           where o.cliente_id is not null and o2.cliente_id = o.cliente_id and o2.id <> o.id)
          and (v_nivel <> 'vendedor' or o.vendedor_id = v_eq)),
      'brinde_a_retirar', (select count(*) from nps n join obras o on o.id=n.obra_id
        where n.brinde is not null and n.entregue_em is null
          and (v_nivel <> 'vendedor' or o.vendedor_id = v_eq)),
      'usinas_com_problema', (select count(distinct o.id) from obras o
        join obra_usina ou on ou.obra_id=o.id and ou.saiu_em is null,
        lateral usina_estado(ou.usina_id) e
        where e.estado <> 'normal' and (v_nivel <> 'vendedor' or o.vendedor_id = v_eq))
    ))
  );
end $function$;
