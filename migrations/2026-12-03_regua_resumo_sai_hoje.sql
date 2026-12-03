-- 2026-12-03 — A régua das 11h diz o que sai de verdade às 17h
--
-- Por quê: em 03/12 o aviso das 11h (regua-resumo) passou a ir para o grupo do
-- pós-venda, e o modo simular mostrou que a lista "sai hoje às 17h" estava errada desde
-- sempre: ela listava a regua_fila inteira (até 50), inclusive quem tem bloqueio. Em 03/12
-- dizia "15 saem hoje", com o João (4425) em primeiro, que está bloqueado ("cliente já
-- indicou"). Mas o disparo das 17h (regua-disparo) pula toda linha com bloqueio ou sem
-- grupo e manda no máximo config.regua_por_dia, hoje 6 (armadilha 50).
--
-- O que faz:
--   1. regua_resumo_dia(): "sai_hoje" segue a mesma regra do disparo: lê
--      regua_fila(regua_por_dia × 3), pula bloqueio e quem não tem grupo ou texto, e para
--      em regua_por_dia. "esperando" e "vence_amanha" não mudam.
--   2. O modelo resumo_mensal deixa de se chamar "Resumo do mês (cliente modelo)": desde
--      02/12 ele vai para todo cliente do pós-venda com usina. O nome só aparece na tela e
--      nos avisos; nenhum código procura o modelo pelo nome.

create or replace function public.regua_resumo_dia()
returns json
language sql
stable security definer
set search_path to 'public'
as $function$
  with lim as (
    select greatest(coalesce((select nullif(valor, '')::int from config where chave = 'regua_por_dia'), 12), 1) n
  )
  select json_build_object(
    'esperando', (
      select coalesce(json_agg(json_build_object(
               'cliente', split_part(o.cliente,' ',1),
               'contrato', o.contrato,
               'assunto', coalesce(m.nome, rc.modelo),
               'dias_parada', (current_date - rc.data_programada)
             ) order by rc.data_programada), '[]'::json)
      from regua_contatos rc
      join obras o on o.id=rc.obra_id
      left join regua_modelos m on m.codigo=rc.modelo
      where rc.status='pendente' and rc.status_aprovacao='aguardando'
        and o.optout_em is null and rc.data_limite >= current_date
    ),
    'sai_hoje', (
      select coalesce(json_agg(json_build_object('cliente', x.cliente, 'assunto', x.assunto) order by x.ordem), '[]'::json)
      from (
        select split_part(f.cliente,' ',1) cliente, f.nome_modelo assunto, f.ordem
          from (select f0.*, row_number() over () ordem
                  from regua_fila((select n from lim) * 3) f0) f
         where f.bloqueio is null and f.grupo is not null and f.texto is not null
         order by f.ordem
         limit (select n from lim)
      ) x
    ),
    'vence_amanha', (
      select count(*) from regua_contatos rc join obras o on o.id=rc.obra_id
      where rc.status='pendente' and rc.status_aprovacao='aguardando'
        and rc.data_limite = current_date + 1 and o.optout_em is null
    )
  );
$function$;

update regua_modelos set nome = 'Resumo do mês'
 where codigo = 'resumo_mensal' and nome = 'Resumo do mês (cliente modelo)';
