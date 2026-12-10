-- 2026-12-10 — Respostas do Vitor às informações que só ele tinha (Antônio, Aline)
--
-- Vitor, 10/12 (no chat):
--   · Edilson (3344): "você pode considerar o total de 7 kW-pico, com a expansão." NÃO entra aqui:
--     em 09/12, o primeiro dia inteiro depois da volta, a usina gerou 47,34 kWh, com as usinas de
--     Araçatuba a 4,55 kWh por kWp. Isso é um sistema de uns 10,4 kWp, e bate com 7 de antes mais os
--     3,72 da expansão (antes da expansão ele gerava até 39,7 kWh num dia). Com 7 no total, a saúde
--     mostraria 149%. Perguntado ao Vitor se os 7 kWp são de antes da expansão; a usina segue com 7,44.
--   · Antônio Carlos Bregalante (4956): "ele tem bateria e não tem energia lá, então realmente o
--     relatório vai ser baixa geração ... pode deixar lançado isso no sistema, porque o sistema é com
--     bateria desse da GoodWe." Vai para usinas.nota_geracao: a saúde mostra a nota no lugar de
--     "confira o cadastro", e a regra do resumo do mês não sugere visita para usina com nota. O resumo
--     continua indo para a equipe enquanto ficar abaixo de 70% do esperado (resumo_mensal_regra).
--   · Aline Vasque (4975): "essa expansão, a gente não realizou ela, o projeto anterior. Então você
--     pode desconsiderar monitoramento." Coluna nova obras.sem_monitoramento: o porquê de a obra não
--     ter usina no monitoramento (nula = normal). A obra sai do aviso das 10h40 ("obras sem usina no
--     monitoramento", solarview-vincular v10) e da conferência das 7h30 ("obra finalizada sem usina").
--   · Edvaldo (4657) e as parcelas de ~30%: "pode desconsiderar". Nada muda no banco.
--
-- Simulado antes de gravar (o mesmo bloco terminando em raise). Aplicado em 10/12 às 09h18
-- (respostas_do_vitor_1012). Conferido depois: a conferência das 7h30 deixou de contar a 4975 ("obra
-- finalizada sem usina" foi de 1 para 0), e o solarview-vincular v10, simulado, só procura o 4875.

alter table public.obras add column if not exists sem_monitoramento text;
comment on column public.obras.sem_monitoramento is
  'Por que esta obra não tem usina no monitoramento (nula = normal). Com texto, a obra sai do aviso '
  'das obras sem usina (solarview-vincular) e da conferência "obra finalizada sem usina". Ex.: 4975, '
  'expansão de um sistema que a Polaris não instalou (Vitor, 10/12/2026).';

do $grava$
declare
  v_def text;
  v_novo text;
begin
  -- Antônio (4956): geração baixa é o normal dele
  update usinas
     set nota_geracao = 'Sistema com bateria (GoodWe híbrido) num lugar sem energia da rede: gera só o '
                     || 'que é consumido e o que cabe na bateria, então a geração baixa é o normal dele '
                     || '(Vitor, 10/12/2026).'
   where id = '0f6e7eec-a9a4-4ad0-905d-c8a8c6b5732d' and nota_geracao is null;
  if not found then raise exception 'Antônio: a usina já tinha nota de geração.'; end if;

  -- Aline (4975): sem monitoramento
  update obras
     set sem_monitoramento = 'Expansão de um sistema que a Polaris não instalou: sem monitoramento '
                          || '(Vitor, 10/12/2026).'
   where contrato = '4975' and cancelada_em is null
     and not exists (select 1 from obra_usina x where x.obra_id = obras.id);
  if not found then raise exception 'Aline: a obra 4975 não foi achada sem usina.'; end if;

  -- a conferência das 7h30 não conta obra que não deve ter monitoramento
  select pg_get_functiondef('public.conferir_saude_base()'::regprocedure) into v_def;
  v_novo := replace(v_def,
    $x$select 'obra finalizada sem usina', count(*) from obras o where o.status='Finalizado' and coalesce(o.trilha,'padrao') = 'padrao'$x$,
    $x$select 'obra finalizada sem usina', count(*) from obras o where o.status='Finalizado' and coalesce(o.trilha,'padrao') = 'padrao' and o.sem_monitoramento is null$x$);
  if v_novo = v_def then raise exception 'conferir_saude_base: trecho não encontrado.'; end if;
  execute v_novo;
end $grava$;

notify pgrst, 'reload schema';
