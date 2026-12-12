-- 11/12: o glossário da casa da Isabela (fase 1 do "agente treinável", ok do Vitor: "pode fazer tudo").
--
-- Os erros da Isabela no primeiro uso (11/12) vieram de palavras, não de cálculo: "sem dado" lido como "sem
-- gerar", usinas_paradas lido como "parada", nunca_gerou lido como "nunca gerou", aviso fora da fila lido como
-- "aguardando aprovação", avisos da IA chamados de "automáticos". Cada termo aqui diz o que a palavra quer dizer
-- no sistema da Polaris e aponta a regra oficial (a função ou a configuração), tirado do CLAUDE.md.
--
-- O glossário entra no segundo bloco fixo do sistema da Isabela, junto das lições (isabela-grupo v7), e os
-- números dele valem como origem na conferência de números, como os das lições: são regras da casa,
-- confirmadas pelo Vitor. Lição é jeito de trabalhar que a equipe ensina no grupo (isabela_licao, com o "sim");
-- glossário é o significado das palavras do sistema. Termo novo ou mudado entra por migração, com o porquê, e
-- desligar é ativo = false com quem e por quê (regra 3.6: nada se apaga). revisar_em lembra de conferir se a
-- regra mudou (os números de 48 h, 7 dias, 85%, 70%... moram na config).
--
-- Só o service_role lê e grava (sem regra de acesso para a tela).

create table if not exists public.isabela_glossario (
  id               bigserial primary key,
  termo            text not null unique,
  definicao        text not null,
  regra            text,
  ativo            boolean not null default true,
  criado_em        timestamptz not null default now(),
  criado_por       text not null,
  confirmado_por   text,
  revisar_em       date,
  desligado_em     timestamptz,
  desligado_por    text,
  desligado_motivo text
);
alter table public.isabela_glossario enable row level security;
revoke all on table public.isabela_glossario from anon, authenticated;

insert into public.isabela_glossario (termo, definicao, regra, criado_por, confirmado_por, revisar_em) values
('obra ativa',
 'Chegou na última etapa da própria trilha: na instalação, a 8 (Sistema Ativo); na manutenção, a 4 (Concluída). É o que libera a pesquisa de satisfação e a régua do cliente.',
 'obra_ativa(obra)', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('cliente do pós-venda',
 'Obra ativa, não cancelada, que não é a obra da visita do plano. A manutenção só conta se o cliente não tiver outra obra ativa.',
 'obra_no_posvenda(obra)', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('sem comunicação (sem internet)',
 'O SolarView não fala com o inversor (datalogger offline). Não quer dizer que a usina parou: o dia sem leitura é "não medi", e quando a internet volta o inversor costuma devolver os dias guardados. Nunca diga que a usina está sem gerar só por estar sem comunicação.',
 'usina_estado(usina), usinas_saude_calc', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('sem dado',
 'Nenhuma leitura de geração chega até nós, mesmo com o SolarView dizendo "operando". Não quer dizer que a usina não gera: costuma ser o cadastro ou a ligação da plataforma (Huawei sem o FusionSolar, SolarEdge sem API). Não mande conferir o inversor por isso.',
 'usinas_saude_calc (estado "sem dado")', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('parada',
 'O SolarView diz "operando" e a usina mediu zero em dia de sol: pode estar desligada, com disjuntor desarmado ou com defeito. Com 2 dias de sol assim, vira crítico. Usina sem comunicação ou sem dado não é parada.',
 'usinas_saude_calc (estado "parada", nível crítico)', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('% do esperado (saúde da usina)',
 'A usina contra a mediana das vizinhas nos mesmos dias de sol dos últimos 30 dias, sem os dias nublados no lugar dela. Abaixo de 85% é atenção; abaixo de 70%, muito abaixo do esperado.',
 'usinas_saude_calc, config saude_atencao_pct e saude_muito_abaixo_pct', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('baixa desde sempre',
 'A usina nunca chegou perto das vizinhas desde que foi ligada: a suspeita é o cadastro (potência, módulos) ou sombra, não um defeito novo. O que fazer é conferir o cadastro.',
 'usinas_saude_calc (projeto "conferir cadastro")', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('cliente avisado',
 'Recebeu nesta queda um aviso de usina: pela régua (escrito pela IA e aprovado aqui, ou um dos avisos automáticos de internet) ou marcado à mão na aba Usinas. "Avisado há N dias" conta do último aviso.',
 'pendencias_posvenda (avisado_ha, avisos_enviados)', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('avisos automáticos de internet',
 'Até 3 por queda, sem aprovação: o 1º com 48 horas sem comunicar, o 2º e o 3º com 7 dias entre um e outro. Depois do 3º, quem liga para o cliente é a equipe. Uma causa anotada que não seja Wi-Fi segura o próximo aviso. Os avisos que a IA escreveu antes de 07/12 não são automáticos: foram aprovados por gente.',
 'usina_reconexao_fila, config usina_reconexao_*', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('aguardando aprovação',
 'Mensagem ainda na fila da régua, esperando o ok do Vitor ou da pós-venda. Mensagem que saiu da fila (pulada, cancelada) não espera mais nada e não vai sair.',
 'regua_contatos (status pendente e status_aprovacao)', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('régua',
 'As mensagens programadas aos clientes, no grupo de cada um, às 17h dos dias úteis, até 15 por dia. Feriado vale como fim de semana. O resumo do mês sai às 9h do dia 5 ou do próximo dia útil.',
 'regua_fila, config regua_por_dia', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('hora útil',
 'De segunda a sexta, das 8h às 18h, fora dos feriados da tabela. Na escada da Isabela, 60 minutos úteis sem resposta avisa o vendedor, e 120 avisa a pós-venda.',
 'minutos_uteis, config atendimento_*', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('dia de sol, parcialmente nublado, nublado e dia de chuva',
 'Dia de sol: o sol do dia chegou a 75% ou mais do melhor dia do mês no lugar. Nublado: menos de 2,5 kWh/m². O resto é parcialmente nublado. Dia de chuva é 1 mm ou mais, e cai dentro de qualquer dos três tipos. É a regra do resumo do mês e da consulta do tempo.',
 'resumo_mensal_obra, isabela_t_tempo, config resumo_sol_pct e saude_rad_min', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('Fast Track',
 'Inversor de até 7,5 kW com a energia ficando no próprio imóvel: o material é comprado junto com o pedido do projeto. Fora disso, a compra só depois da aprovação da concessionária.',
 'obras.fast_track, trg_trava_compra', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('obra cancelada',
 'O cliente desistiu: a obra sai do quadro, das métricas e dos avisos, mas não se apaga. O histórico, o grupo e o dinheiro do extrato ficam.',
 'obra_cancelar, obras.cancelada_em', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('usina herdada e venda anterior',
 'Herdada: outra empresa instalou. Venda anterior: a Polaris instalou numa venda que não está no sistema. As duas entram na geração do cliente, mas não no retorno do investimento.',
 'obra_usina.papel', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11'),
('tempo e previsão',
 'O sol e a chuva de cada cidade com usina vêm da Open-Meteo (uma estimativa para o ponto da cidade, não um medidor na casa do cliente), guardados desde 01/06/2026, com um dia de atraso. Não guardamos previsão do tempo.',
 'radiacao_dia, isabela_t_tempo', 'claude (11/12, do CLAUDE.md)', 'Vitor (11/12)', date '2027-03-11')
on conflict (termo) do nothing;
