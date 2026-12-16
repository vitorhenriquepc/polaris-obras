-- 16/12: a conferência das 7h30 avisa antes de o espaço do Supabase acabar (item 7 da lista de 16/12;
-- armadilha 50). De 24/11 a 02/12 o Supabase recusou todo pedido (402) porque os arquivos (as fotos e os
-- vídeos das obras) passaram do 1 GB do plano Free. Parou o login, as páginas sem login, os crons e o webhook,
-- e as mensagens dos clientes daqueles dias não voltam. Nada avisou antes.
--
-- No plano Pro (desde 02/12) cabem 100 GB de arquivos e 8 GB de disco do banco. Com o limite de gasto ligado,
-- que é o padrão do Pro, passar disso leva a um prazo de tolerância e depois às mesmas restrições (docs do
-- Supabase, "Manage Storage size usage" e "Billing FAQ", lidos em 16/12). Em 16/12: 2,05 GB de arquivos (fotos
-- 1,93 e relatórios 0,12) e 0,2 GB de banco.
--
-- conferir_saude_base() ganha dois pontos, que só aparecem com espaco_alerta_pct (80) por cento do limite:
--   "arquivos (fotos e relatorios) acima de 80% dos 100 GB do plano (GB em uso): 81"
--   "banco acima de 80% dos 8 GB de disco do plano (GB em uso): 7"
-- O número é quantos GB estão em uso: a conferência só repete um ponto que piorou, então avisa de novo quando
-- ele cresce. Os limites ficam na config (espaco_arquivos_gb, espaco_banco_gb): mudou o plano, mude lá.
-- O banco é medido pelo pg_database_size, que não conta o WAL: é um pouco menos que o disco que o Supabase cobra.
-- Testado com o limite baixo (2 GB e 0,2 GB): os dois pontos aparecem, com 3 e 1. Com os limites de verdade, a
-- conferência de 16/12 saiu igual à de antes.
-- O arquivo esquema/funcoes/conferir_saude_base.sql é o mesmo texto da função (e o MANIFESTO.md5, o md5 dele).

insert into public.config (chave, valor) values
  ('espaco_alerta_pct', '80'), ('espaco_arquivos_gb', '100'), ('espaco_banco_gb', '8')
on conflict (chave) do nothing;

CREATE OR REPLACE FUNCTION public.conferir_saude_base()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v json;
begin
  select coalesce(json_agg(json_build_object('achado', achado, 'qtd', qtd)),'[]'::json) into v
  from (
    -- 23/09: as páginas que o cliente e o instalador abrem sem login dependem
    -- destas funções. Sem EXECUTE para o anon o link devolve 401 — e quem testa
    -- logado no escritório vê funcionando. Ficou assim de ~26/08 a 23/09.
    select 'pagina publica sem acesso (link do cliente ou instalador quebrado)' as achado, count(*) as qtd
      from unnest(array['get_acompanhamento(text)','get_relatorio_publico(text)',
        'get_nps(text,text)','salvar_nps(text,text,smallint,text)','salvar_brinde(text,text,text)',
        'declarar_avaliacao_google(text,text)','get_obra_instalador(text,text)','get_agenda(text)','instalador_wifi(text,text,boolean,text,text)']) f
      where not coalesce(has_function_privilege('anon', to_regprocedure('public.'||f), 'execute'), false)
    union all
    select 'usina sem monitoramento', count(*) from usinas u where u.ativa
      and not exists (select 1 from usina_monitoramento m where m.usina_id=u.id and m.ativo)
    union all
    select 'usina sem obra', count(*) from usinas u where u.ativa
      and not exists (select 1 from obra_usina x where x.usina_id=u.id)
    union all
    select 'obra finalizada sem usina', count(*) from obras o where o.status='Finalizado' and coalesce(o.trilha,'padrao') = 'padrao' and o.sem_monitoramento is null
      and not exists (select 1 from obra_usina x where x.obra_id=o.id)
    union all
    select 'monitoramento duplicado', count(*) from (
      select id_externo from usina_monitoramento where ativo group by 1 having count(*)>1) z
    union all
    select 'previsao incompleta', count(*) from (
      select usina_id from usina_previsao group by 1 having count(*) <> 12) y
    union all
    select 'clima atrasado (mais de 3 dias)',
      case when (select max(dia) from clima_dia) < current_date - 3 then 1 else 0 end
    union all
    select 'geracao diaria atrasada (mais de 2 dias)',
      case when (select max(dia) from usina_dia) < current_date - 2 then 1 else 0 end
    -- NOVAS, do pente fino
    union all
    select 'mensagem aprovada e nao enviada ha mais de 3 dias', count(*) from regua_contatos
      where status='pendente' and status_aprovacao='aprovada' and data_programada < current_date - 3
    union all
    select 'esperando aprovacao ha mais de 7 dias', count(*) from regua_contatos
      where status='pendente' and status_aprovacao='aguardando' and data_programada < current_date - 7
    union all
    select 'aprovada com limite vencido (nunca vai sair)', count(*) from regua_contatos
      where status='pendente' and status_aprovacao='aprovada' and data_limite < current_date
    union all
    select 'modelo escrito por IA sem exigir aprovacao', count(*) from regua_modelos
      where gerado_por_ia and not coalesce(precisa_aprovacao,false)
    union all
    select 'item de modelo IA sem texto proprio', count(*) from regua_contatos c
      join regua_modelos m on m.codigo=c.modelo
      where m.texto='{texto_custom}' and coalesce(c.texto_custom,'')='' and c.status='pendente'
    union all
    select 'item na fila para quem pediu para sair', count(*) from regua_fila(200) f
      join obras o on o.id=f.obra_id where o.optout_em is not null
    union all
    select 'valor do projeto divergente do financeiro', count(*) from obras o
      join obra_financeiro f on f.obra_id=o.id
      where coalesce(o.valor_projeto,0)>0 and coalesce(f.preco_negociado,0)>0
        and abs(o.valor_projeto - f.preco_negociado) > 1
    union all
    select 'arquivo de relatorio sem registro', count(*) from storage.objects s
      where s.bucket_id='relatorios-obras'
        and not exists (select 1 from obra_relatorios r where r.arquivo_path = s.name)
        and s.created_at < now() - interval '24 hours'
    -- 16/12 (armadilha 50): de 24/11 a 02/12 o Supabase recusou tudo (402) porque os arquivos passaram do
    -- 1 GB do plano Free, e nada avisou antes. No Pro cabem 100 GB de arquivos e 8 GB de disco do banco; com
    -- o limite de gasto ligado (o padrão), passar disso leva às mesmas restrições. Acende com
    -- espaco_alerta_pct (80) por cento; o número é quantos GB estão em uso, e a conferência avisa de novo
    -- quando ele cresce. Os limites são da config: mudou o plano, mude lá.
    union all
    select 'arquivos (fotos e relatorios) acima de ' || p.pct || '% dos ' || p.arq || ' GB do plano (GB em uso)',
      case when a.gb >= p.arq * p.pct / 100.0 then ceil(a.gb)::bigint else 0 end
      from (select coalesce(sum((o.metadata->>'size')::bigint), 0) / 1073741824.0 as gb from storage.objects o) a,
           (select coalesce((select nullif(valor,'')::numeric from config where chave = 'espaco_alerta_pct'), 80) as pct,
                   coalesce((select nullif(valor,'')::numeric from config where chave = 'espaco_arquivos_gb'), 100) as arq) p
    union all
    select 'banco acima de ' || p.pct || '% dos ' || p.db || ' GB de disco do plano (GB em uso)',
      case when pg_database_size(current_database()) / 1073741824.0 >= p.db * p.pct / 100.0
           then ceil(pg_database_size(current_database()) / 1073741824.0)::bigint else 0 end
      from (select coalesce((select nullif(valor,'')::numeric from config where chave = 'espaco_alerta_pct'), 80) as pct,
                   coalesce((select nullif(valor,'')::numeric from config where chave = 'espaco_banco_gb'), 8) as db) p
  ) t where qtd > 0;
  return v;
end $function$;
