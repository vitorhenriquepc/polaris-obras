-- 18/12: a revisão da semana da Isabela vê onde o texto foi cortado.
--
-- A primeira revisão de verdade (16h05 de 18/12, isabela_revisao 2) disse no grupo do pós-venda que a resposta
-- de 14/12 às 12h04 sobre o José Olioni (isabela_conversa 122) "saiu cortada no fim", e pôs no "o que construir"
-- investigar por que ela parou em "Quer que eu ano". Não saiu cortada: a resposta tem 842 caracteres, e a cópia
-- que voltou do grupo (grupo_posvenda_mensagens 58, 12h04m50) tem os 842, terminando em "Quer que eu anote a causa
-- "wifi" de novo para esta queda?". Quem cortou foi a isabela_revisao_dados, que manda à revisão só os primeiros
-- 800 caracteres de cada resposta (left(s.resposta, 800)), sem dizer que cortou. A IA da revisão leu o fim do
-- recorte como o fim da resposta.
--
-- Agora o texto cortado leva a marca " […] (cortado aqui só para esta revisão...)", na resposta (com o tamanho
-- inteiro), na pergunta (300) e nas mensagens da equipe depois da resposta (250). O limite não mudou, para a
-- revisão continuar barata. Nada mais mudou na função: conferido depois de aplicar que, tirando as três marcas,
-- o texto da função tem o md5 de antes (1c3dda458d61fca1631e49862d505306).
--
-- Simulado antes de gravar: das 8 perguntas de verdade de 11 a 18/12, 3 respostas passam de 800 caracteres
-- (65, 66 e 122); só a 122 entra nos sinais da revisão. As outras 5 saem iguais.
-- No ar às 16h28 de 18/12. Conferido em seguida, num comando separado: o acesso continua só do service_role, e os
-- dados da semana de 11 a 18/12 saem iguais aos que a revisão das 16h05 leu, fora a marca na 122.

create or replace function public.isabela_revisao_dados(p_de timestamptz, p_ate timestamptz)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  v_forte text := (select valor from public.config where chave = 'isabela_grupo_modelo_forte');
  v       jsonb;
begin
  with conv as (
    select c.* from public.isabela_conversa c
     where not c.simulada and c.criada_em >= p_de and c.criada_em < p_ate
       and c.pergunta not like 'revisão semanal:%'
  ),
  dep as (
    select c.id as conversa_id, g.recebida_em, g.quem, g.texto, g.referencia,
           (g.referencia is not null and g.referencia = c.resposta_msg_id) as em_cima
      from conv c
      join public.grupo_posvenda_mensagens g
        on not g.de_isabela
       and g.recebida_em > coalesce(c.respondida_em, c.criada_em)
       and g.recebida_em <= coalesce(c.respondida_em, c.criada_em) + interval '30 minutes'
       and coalesce(g.tipo, 'texto') <> 'reacao'
  ),
  sinais as (
    select c.*,
      array_remove(array[
        case when c.erro is not null then 'erro' end,
        case when cardinality(coalesce(c.numeros_barrados, '{}')) > 0 then 'numero_barrado' end,
        case when c.modelo like '%>%' then 'subiu_para_o_forte' end,
        case when exists (select 1 from public.isabela_lacuna l where l.conversa_id = c.id) then 'faltou_dado' end,
        case when exists (select 1 from conv c2
                           where c2.id <> c.id and public.fone_nucleo(c2.fone) = public.fone_nucleo(c.fone)
                             and c2.criada_em > c.criada_em and c2.criada_em <= c.criada_em + interval '10 minutes')
             then 'perguntou_de_novo' end,
        case when exists (select 1 from dep d where d.conversa_id = c.id
                            and (d.em_cima or public.isabela_sem_acento(d.texto) ~
                                 '(na verdade|errad|errou|nao e isso|nao foi isso|nao e assim|corrig|ja foi avisad|ja avisamos|ja avisei|nao esta certo|negativo|incorret|nao bate)'))
             then 'corrigida_ou_comentada' end
      ], null) as lista
    from conv c
  )
  select jsonb_strip_nulls(jsonb_build_object(
    'periodo', to_char(p_de at time zone 'America/Sao_Paulo', 'DD/MM') || ' a '
               || to_char(p_ate at time zone 'America/Sao_Paulo', 'DD/MM'),
    'perguntas', (select count(*) from conv),
    'respondidas_sem_erro', (select count(*) from conv where resposta is not null and erro is null),
    'com_erro', (select count(*) from conv where erro is not null),
    'subiram_para_o_forte', (select count(*) from conv where modelo like '%>%' or modelo = v_forte),
    'segundos_mediana', (select round((percentile_cont(0.5) within group
                                       (order by extract(epoch from respondida_em - criada_em)))::numeric)
                           from conv where respondida_em is not null),
    'por_pessoa', (select jsonb_object_agg(coalesce(quem, '?'), n) from (select quem, count(*) as n from conv group by quem) x),
    'sinais', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                  'conversa_id', s.id,
                  'quando', to_char(s.criada_em at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI'),
                  'quem', s.quem, 'pergunta', case when length(s.pergunta) > 300 then left(s.pergunta, 300) || ' […] (cortado aqui só para esta revisão)' else s.pergunta end, 'resposta', case when length(s.resposta) > 800 then left(s.resposta, 800) || ' […] (cortado aqui só para esta revisão; a resposta inteira tem ' || length(s.resposta) || ' caracteres)' else s.resposta end,
                  'modelo', s.modelo, 'sinais', to_jsonb(s.lista),
                  'numeros_barrados', case when cardinality(coalesce(s.numeros_barrados, '{}')) > 0 then to_jsonb(s.numeros_barrados) end,
                  'erro', s.erro,
                  'depois_no_grupo', (select jsonb_agg(jsonb_build_object('quem', d.quem, 'texto', case when length(d.texto) > 250 then left(d.texto, 250) || ' […] (cortado aqui só para esta revisão)' else d.texto end,
                                                                         'respondendo_a_ela', d.em_cima) order by d.recebida_em)
                                        from (select * from dep d2 where d2.conversa_id = s.id order by d2.recebida_em limit 4) d)))
                  order by s.criada_em), '[]'::jsonb)
                from sinais s where cardinality(s.lista) > 0),
    'lacunas', (select jsonb_agg(jsonb_build_object('o_que_faltou', l.o_que_faltou, 'vezes', l.n) order by l.n desc)
                  from (select o_que_faltou, count(*) as n from public.isabela_lacuna
                         where criada_em >= p_de and criada_em < p_ate and resolvida_em is null
                         group by o_que_faltou) l),
    'acoes', (select jsonb_object_agg(k, n) from (select tipo || ': ' || status as k, count(*) as n
                                                    from public.isabela_acao
                                                   where criada_em >= p_de and criada_em < p_ate group by 1) x),
    'licoes_ativas', (select jsonb_agg(jsonb_build_object('licao_id', id, 'texto', texto) order by id)
                        from public.isabela_licao where ativa),
    'glossario', (select jsonb_agg(termo order by id) from public.isabela_glossario where ativo),
    'prova', (select public.isabela_prova_resumo(r.id) from public.isabela_prova_rodada r
               where r.iniciada_em >= p_ate - interval '8 days' and r.licoes_teste is null
               order by r.id desc limit 1)
  )) into v;
  return v;
end $function$;

revoke execute on function public.isabela_revisao_dados(timestamptz, timestamptz) from public;
revoke execute on function public.isabela_revisao_dados(timestamptz, timestamptz) from anon;
revoke execute on function public.isabela_revisao_dados(timestamptz, timestamptz) from authenticated;
grant execute on function public.isabela_revisao_dados(timestamptz, timestamptz) to service_role;
