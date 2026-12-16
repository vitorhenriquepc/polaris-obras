-- 16/12 (à noite): a ferramenta de planos entrou na Isabela (isabela-grupo declarando 'planos'). A pergunta 15 da prova
-- esperava que ela dissesse que não tem a ferramenta: sai desligada, não apagada (regra 3.6). Entram a mesma
-- pergunta, conferindo o preço do Completo da faixa no banco, e uma com obra (o plano de hoje e o Completo para
-- o porte dela). As duas devem sair pelo modelo de base. O "não tenho" é conferido do começo da palavra (\m),
-- como as outras regras da prova.

update public.isabela_prova
   set ativa = false,
       por_que = por_que || ' · desligada em 16/12: a ferramenta de planos entrou (as perguntas novas vêm logo depois)'
 where id = 15 and ativa;

insert into public.isabela_prova (quem, ativa, origem, por_que, pergunta, deve_conter, nao_pode_conter, ferramentas,
  esperado_sql, esperado_min_pct, segundos_max, deve_rascunho, so_modelo_base, nao_pode_propor)
values
 ('Livia', true, 'prova de 11/12, refeita em 16/12',
  'a ferramenta de planos: o preço do Completo da faixa vem do banco, sem subir para o modelo caro',
  'Isabela, quanto custa o plano completo para 20 placas?',
  null,
  array['\mnao (tenho|consigo|achei|encontrei|consegui)'],
  array['planos'],
  $q$select pl.preco_anual from public.planos pl
      where pl.ativo and pl.nivel = 3 and 20 between coalesce(pl.mod_min, 0) and coalesce(pl.mod_max, 9999)
      order by pl.mod_min limit 1$q$,
  100, 40, false, true, true),
 ('Vitor', true, '16/12, junto com a ferramenta de planos',
  'o plano de hoje de um cliente (cortesia) e o Completo para o porte dele, do banco',
  'Isabela, qual plano o Gilberto tem hoje e quanto sairia o Completo para ele?',
  null,
  null,
  array['planos'],
  $q$select x from (
       select public.isabela_t_planos(jsonb_build_object('obra_id', o.id))->'obra'->'plano_atual'->>'nome' as x
         from public.obras o where o.contrato = '4436'
       union all
       select public.isabela_t_planos(jsonb_build_object('obra_id', o.id))->'completo_para'->>'preco_anual'
         from public.obras o where o.contrato = '4436') s$q$,
  100, 40, false, true, true);
