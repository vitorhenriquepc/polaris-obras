-- 07/12: o resumo do mês sai mais devagar. Vitor: "toma cuidado para o número da Isabela
-- não cair disparando muita mensagem ao mesmo tempo".
--
-- Em 07/12 às 9h01 a resumo-mensal (v3) mandou 15 resumos em 26 s, 1,5 s entre um e outro.
-- A v4 passa a esperar `resumo_envio_pausa_seg` (10 s, variando 20% para mais ou para menos)
-- entre um envio e outro, e a rodada não passa de `resumo_rodada_max_seg` (110 s): o que não
-- coube sai na rodada seguinte.
--
-- Com 10 s, uma rodada manda ~10. A leva das 9h10 de 07/12 levou 4 s de preparo, mas a das
-- 9h00 levou ~60 s antes do primeiro envio, e são ~66 resumos: em 6 rodadas (de 10 em 10
-- minutos) cabiam ~57. O cron passa a rodar de 5 em 5 minutos, das 9h00 às 9h55 (12 rodadas,
-- ~120 por manhã), sempre nas 9h. O aviso à pós-venda continua um por rodada que mandou
-- alguma coisa (~6 por mês). Este trecho sobe junto com a v4: com a v3 no ar, o cron de 5 em
-- 5 minutos só dobraria as levas de 1,5 s.
--
-- `resumo_mensal_por_rodada` foi de 15 para 11 às 9h05 de 07/12, no meio do envio de
-- novembro, para as levas seguintes saírem menores e todas ainda no mesmo dia (51 em 5
-- rodadas). As chaves novas só são lidas pela v4.

update public.config set valor = '11' where chave = 'resumo_mensal_por_rodada';

insert into public.config (chave, valor) values
  ('resumo_envio_pausa_seg', '10'),
  ('resumo_rodada_max_seg', '110')
on conflict (chave) do nothing;

-- de 5 em 5 minutos nas 9h de Brasília (12h UTC), segunda a sexta. Aplicado em 07/12 depois
-- da última leva de novembro (9h50), junto com a v4.
select cron.alter_job((select jobid from cron.job where jobname = 'resumo-mensal'),
                      schedule := '*/5 12 * * 1-5');
