-- 07/12: economia_por_kwh calibrado com conta real, considerando o Fio B. O Vitor mandou as
-- contas de novembro em 06/12 e pediu para considerar o Fio B; o 0,80 foi a recomendação
-- (§10 do CLAUDE.md), sem objeção dele. Faz o mesmo que calibrar_tarifa(), que pede
-- is_admin e por isso não roda pelo MCP.
--
-- A conta usada (de quem não é cliente nosso; a conta não entra no repositório): B1
-- residencial, CPFL Paulista, novembro/2026, ICMS 18%, 805 kWh consumidos e 539 injetados.
-- Cada kWh consumido custa R$ 0,9653 com tributos; cada kWh compensado devolve R$ 0,7309
-- (em 2026 a energia compensada ainda paga 60% do Fio B, Lei 14.300). Com 30% da geração
-- consumida na hora: 0,30 × 0,9653 + 0,70 × 0,7309 = 0,8012. O 0,7968 de antes equivalia a
-- 28% de consumo na hora. Com o Fio B subindo: 2027 (75%) dá ~0,779 e 2028 (90%) ~0,756, com
-- a tarifa de hoje; o tarifa-lembrete de fevereiro cobra a troca.
--
-- Aplicado depois dos 66 resumos de novembro (07/12, das 9h01 às 9h50), que foram feitos
-- com 0,7968.

insert into public.tarifa_historico (valor, vigente_desde, origem, observacao)
select 0.80, date '2026-12-07', 'calibrado com conta real',
       'Conta B1 residencial CPFL Paulista, nov/2026: 805 kWh consumidos e 539 injetados; '
       || 'kWh cheio R$ 0,9653 e compensado R$ 0,7309 (60% do Fio B, Lei 14.300); '
       || '30% de consumo na hora. Era 0,7968 (provisório, 0,73 × 1,0915).'
 where not exists (select 1 from public.tarifa_historico
                    where valor = 0.80 and vigente_desde = date '2026-12-07');

update public.config set valor = '0.80' where chave = 'economia_por_kwh';
