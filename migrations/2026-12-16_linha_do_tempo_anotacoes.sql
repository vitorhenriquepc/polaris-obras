-- 2026-12-16_linha_do_tempo_anotacoes.sql
-- A linha do tempo mostra a anotação do card, e o que é só data aparece no dia certo.
--
-- Vitor, 15/12 à noite: "se tiver alguma recomendação sua já pode realizar sem eu precisar aprovação".
-- Era a pendência do §10 "A anotação do card não aparece em lugar nenhum": o "Anotar" da linha do tempo do
-- painel grava em obra_nota, e a linha_do_tempo() não lia essa tabela. Quem anotava não via a anotação
-- depois (só a Isabela via, pela isabela_t_historico, que juntava a obra_nota por conta própria desde 10/12).
--
-- No mesmo lugar, a armadilha 30: a trava (travas_historico.inicio), a parcela recebida
-- (obra_parcelas.recebida_em) e o marco de retorno (usina_marco.atingido_em) são datas puras. Na linha do
-- tempo elas viravam meia-noite UTC, que é 21h do dia anterior em Brasília: o painel mostrava as 32
-- parcelas, os 31 marcos e as 3 travas um dia antes, e a Isabela dizia "03/08/2026 21:00 Parcela 1
-- recebida" para a parcela de 04/08 (4324).
--
-- Como fica:
--   · linha_do_tempo: a data pura vale o meio-dia de Brasília (o dia certo na tela e na Isabela), e entra a
--     anotação do card, no dia em que aconteceu (aconteceu_em), com o tipo, o texto, quem anotou e, se foi
--     corrigida, quando (regra 3.6: o texto anterior fica em obra_nota.texto_anterior). O painel não muda:
--     ele desenha qualquer evento pela data, pelo ícone, pelo título e pelo detalhe;
--   · isabela_t_historico: tira a anotação que agora vem da linha do tempo (ela já a busca na obra_nota, com
--     quem anotou; sem isso, cada anotação sairia duas vezes) e mostra só a data no que é só data (antes,
--     "21:00" do dia anterior).
--
-- Antes de gravar (16/12, 23h): 1.129 eventos em todas as obras, 66 deles só data, todos às 21h do dia
-- anterior; 2 anotações (4956, 14/11).

create or replace function public.linha_do_tempo(p_obra uuid)
 returns table(quando timestamp with time zone, tipo text, titulo text, detalhe text, icone text)
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  with o as (select id, coalesce(trilha,'padrao') as trilha from obras where id = p_obra)
  select h.entrou_em, 'etapa',
         'Entrou em ' || coalesce(e.nome, 'etapa '||h.etapa_numero),
         nullif(h.por_usuario,''), coalesce(e.icone,'📍')
  from etapas_historico h cross join o
  left join etapas e on e.numero = h.etapa_numero and e.trilha = o.trilha
  where h.obra_id = p_obra
  union all
  -- 16/12: o que é só data (a trava, a parcela, o marco) vale o meio-dia de Brasília. Como meia-noite UTC,
  -- a tela mostrava o dia anterior (armadilha 30)
  select (t.inicio + time '12:00') at time zone 'America/Sao_Paulo', 'trava', 'Travou: ' || t.trava,
         case when t.fim is not null
              then 'resolvido em ' || to_char(t.fim,'DD/MM') || ' (' || (t.fim::date - t.inicio::date) || ' dias parado)'
              else 'ainda aberto' end, '🚧'
  from travas_historico t where t.obra_id = p_obra
  union all
  select r.criado_em, 'relatorio', 'Relatório anexado',
         coalesce(r.titulo,'') , '📎'
  from obra_relatorios r where r.obra_id = p_obra
  union all
  select (p.recebida_em + time '12:00') at time zone 'America/Sao_Paulo', 'pagamento', 'Parcela ' || p.numero || ' recebida',
         'R$ ' || to_char(p.valor,'FM999G999D00'), '💰'
  from obra_parcelas p where p.obra_id = p_obra and p.recebida and p.recebida_em is not null
  union all
  select n.criado_em, 'nps', 'Avaliou com nota ' || n.nota,
         nullif(left(coalesce(n.comentario,''),120),''), '⭐'
  from nps n where n.obra_id = p_obra and n.nota is not null
  union all
  select c.enviado_em, 'contato', coalesce(m.nome, c.modelo),
         left(coalesce(c.texto_custom,''),120), '💬'
  from regua_contatos c left join regua_modelos m on m.codigo=c.modelo
  where c.obra_id = p_obra and c.status='enviado' and c.enviado_em is not null
  union all
  select (k.atingido_em + time '12:00') at time zone 'America/Sao_Paulo', 'marco', 'Atingiu ' || k.marco || '% do retorno',
         'R$ ' || to_char(k.economizado,'FM999G999D00') || ' economizados', '🎯'
  from usina_marco k join obra_usina ou on ou.usina_id = k.usina_id
  where ou.obra_id = p_obra
  union all
  select c.em, 'cancelamento',
         case c.acao when 'cancelada' then 'Obra cancelada' else 'Cancelamento desfeito' end,
         nullif(concat_ws(' · ', nullif(c.motivo, ''), nullif(c.por, '')), ''),
         case c.acao when 'cancelada' then '✖️' else '↩️' end
  from obra_cancelamentos c where c.obra_id = p_obra
  union all
  -- 16/12: a anotação do card (o "Anotar" da linha do tempo, obra_nota), no dia em que aconteceu. Os tipos
  -- são os do NOTA_TIPOS do painel; tipo desconhecido sai como "Anotação"
  select coalesce((n.aconteceu_em + time '12:00') at time zone 'America/Sao_Paulo', n.criado_em), 'nota',
         case n.tipo when 'visita' then 'Visita técnica (anotação)' when 'ligacao' then 'Ligação (anotação)'
                     when 'combinado' then 'Combinado com o cliente (anotação)'
                     when 'troca' then 'Troca de equipamento (anotação)'
                     when 'observacao' then 'Observação (anotação)' else 'Anotação' end,
         nullif(concat_ws(' · ', nullif(btrim(coalesce(n.texto, '')), ''),
                          nullif(split_part(coalesce(n.criado_por, ''), '@', 1), ''),
                          case when n.corrigida_em is not null
                               then 'corrigida em ' || to_char(n.corrigida_em at time zone 'America/Sao_Paulo', 'DD/MM') end), ''),
         case n.tipo when 'visita' then '🧰' when 'ligacao' then '📞' when 'combinado' then '🤝'
                     when 'troca' then '🔧' else '📝' end
  from obra_nota n where n.obra_id = p_obra
  order by 1;
$function$;

create or replace function public.isabela_t_historico(a jsonb)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_id  uuid;
  v_lim int := least(greatest(coalesce(nullif(a->>'limite', '')::int, 15), 1), 40);
  v_res jsonb;
begin
  begin v_id := (a->>'obra_id')::uuid; exception when others then v_id := null; end;
  if v_id is null then return jsonb_build_object('erro', 'obra_id inválido'); end if;
  select coalesce(jsonb_agg(x.j order by x.quando desc), '[]'::jsonb) into v_res
    from (select q.quando, q.j from (
            -- 16/12: a anotação vem do bloco de baixo (com quem anotou), e não da linha do tempo, que agora
            -- também a traz; o que é só data (a trava, a parcela, o marco) sai sem hora
            select l.quando,
                   jsonb_strip_nulls(jsonb_build_object(
                     'quando', case when l.tipo in ('trava', 'pagamento', 'marco')
                                    then public.isabela_dia((l.quando at time zone 'America/Sao_Paulo')::date)
                                    else public.isabela_quando(l.quando) end,
                     'o_que', concat_ws(' ', l.icone, l.titulo),
                     'detalhe', left(l.detalhe, 300))) as j
              from public.linha_do_tempo(v_id) l
             where l.tipo is distinct from 'nota'
            union all
            select (n.aconteceu_em::timestamp + interval '12 hours') at time zone 'America/Sao_Paulo',
                   jsonb_strip_nulls(jsonb_build_object('quando', public.isabela_dia(n.aconteceu_em),
                                                        'o_que', '📝 anotação da equipe (' || n.tipo || ')',
                                                        'detalhe', left(n.texto, 300), 'por', n.criado_por))
              from public.obra_nota n where n.obra_id = v_id) q
          order by q.quando desc
          limit v_lim) x;
  return jsonb_build_object('eventos', v_res, 'observacao', 'do mais novo para o mais antigo');
end $function$;
