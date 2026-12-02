-- 02/12 (item 19, Vitor: "resolva da melhor forma"): quem pode apagar, e o que fica
-- quando alguém apaga.
--
-- Como era (armadilha 8): 49 tabelas tinham uma policy FOR ALL, e quem podia gravar
-- podia apagar — várias com dinheiro (extrato, rateio, faturas, ficha financeira) e
-- com histórico (etapas_historico, travas_historico, leituras de usina). Em 02/12 só
-- 3 pessoas têm login (2 administradores e 1 do financeiro), e as telas apagam direto
-- em 4 lugares: parcelas e lançamentos do DRE (financeiro.html), equipe (painel.html)
-- e usuários (usuarios.html). Todo o resto apaga por edge function (service_role) ou
-- por função security definer do dono postgres, que não passam pela RLS.
--
-- O que muda:
--  1) policy RESTRITIVA "apagar_so_admin" (FOR DELETE, is_admin()) nas tabelas com
--     FOR ALL. Restritiva soma com AND às permissivas: o FOR ALL continua valendo
--     para ler, inserir e alterar; apagar passa a exigir administrador. Não precisa
--     de drop policy (que o MCP segura, armadilha 32). Ficam de fora obra_parcelas e
--     dre_lancamentos (o financeiro apaga e regrava parcelas e lançamentos como parte
--     do trabalho) e as tabelas que já eram só de administrador.
--  2) auditoria_exclusao: toda linha apagada nas tabelas de dinheiro e de histórico
--     vira uma cópia (tabela, registro inteiro em jsonb, quem apagou, quando), por
--     qualquer caminho — tela, edge function, função do banco, cascata. Só
--     administrador lê; ninguém altera nem apaga pela API (RLS sem policy de escrita).
--
-- Testado antes num Postgres 16 descartável com as mesmas funções de permissão: o
-- financeiro lê e altera, não apaga (0 linhas); o administrador apaga; o anon não
-- apaga; a cópia fica com "por adm@...". Em produção: as duas funções do banco que
-- apagam nessas tabelas (desfazer_lancamento, salvar_secoes_relatorio) são security
-- definer do postgres, que tem bypassrls; cascata não passa por RLS.

create table if not exists public.auditoria_exclusao (
  id bigserial primary key,
  tabela text not null,
  registro jsonb not null,
  apagado_por text,
  apagado_em timestamptz not null default now()
);
alter table public.auditoria_exclusao enable row level security;
do $do$ begin
  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'auditoria_exclusao'
                   and policyname = 'auditoria_ler_admin') then
    create policy auditoria_ler_admin on public.auditoria_exclusao for select to authenticated using (public.is_admin());
  end if;
end $do$;
revoke all on public.auditoria_exclusao from anon;
create index if not exists auditoria_exclusao_tabela_em on public.auditoria_exclusao (tabela, apagado_em desc);

create or replace function public.fn_auditar_exclusao()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  insert into auditoria_exclusao (tabela, registro, apagado_por)
  values (tg_table_name, to_jsonb(old),
          coalesce(auth.jwt() ->> 'email', auth.jwt() ->> 'role', 'sistema'));
  return old;
end $function$;
revoke execute on function public.fn_auditar_exclusao() from public;
revoke execute on function public.fn_auditar_exclusao() from anon;

do $do$
declare t text;
begin
  -- cópia de tudo o que for apagado
  foreach t in array array['obras', 'obra_parcelas', 'dre_lancamentos', 'obra_financeiro',
                           'extrato_movimentos', 'extrato_rateio', 'cartao_compras', 'cartao_faturas',
                           'equipe', 'etapas_historico', 'travas_historico', 'plano_contratos',
                           'indicacoes', 'fotos', 'usuarios_autorizados'] loop
    execute format('create or replace trigger trg_auditar_exclusao after delete on public.%I '
                   'for each row execute function public.fn_auditar_exclusao()', t);
  end loop;

  -- apagar só administrador
  foreach t in array array['assinaturas', 'automacoes', 'avaliacoes_item', 'cartao_compras', 'cartao_faturas',
                           'cartoes', 'cidades_iptu', 'classificacoes_exemplo', 'clima_dia', 'conferencia_log',
                           'contas_bancarias', 'contatos_programados', 'custos_fixos_mensais', 'dre_plano_contas',
                           'equipe', 'etapas', 'etapas_historico', 'extrato_movimentos', 'extrato_rateio',
                           'extrato_regras', 'fotos', 'geracao', 'indicacoes', 'mensagem_aprovacao',
                           'obra_financeiro', 'obra_itens_relatorio', 'origens_lead', 'parametros_financeiros',
                           'partes_proprias', 'regua_contatos', 'servicos_avulsos', 'sinais_contexto',
                           'tabela_kits', 'tarifa_historico', 'tipos_avulso', 'travas_historico', 'usina_dia',
                           'usina_geracao', 'usina_leitura', 'usina_marco', 'usina_previsao'] loop
    if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = t
                     and policyname = 'apagar_so_admin') then
      execute format('create policy apagar_so_admin on public.%I as restrictive for delete to public '
                     'using (public.is_admin())', t);
    end if;
  end loop;
end $do$;
