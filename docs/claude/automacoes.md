# Automações e parâmetros

O horário de cada automação e os parâmetros da tabela `config`, inclusive as chaves que só as edge functions leem.

Veio do CLAUDE.md em 19/12, sem mudar o texto. Origem: o §6 e o §7.

As citações do tipo "§4" e "armadilha N" são do CLAUDE.md antigo. A seção 4 do CLAUDE.md da raiz diz onde cada
parte está hoje.

## 6. Automações (horário de Brasília)

**08h aviso de pendências do pós-venda** (seg–sex, `alerta-pendencias` →
`resp_posvenda`) · 07h30 conferência · 08h45 clima · 09h geração e manutenção ·
09h15/13h15/16h15 status das usinas · 10h20 gera mensagens (seg–sex) ·
10h40 vincula usina nova · 11h resumo da régua (seg–sex) ·
14h30 geração parcial (seg/qua/sex) · 17h dispara a régua (seg–sex) ·
**07h10 sol e chuva de cada usina + bandeira da ANEEL** (`radiacao-diaria`, todo dia) ·
**09h resumo do mês, de todos os clientes desde 02/12** (`resumo-mensal`, seg–sex, de 5 em 5 minutos até 9h55 desde 07/12: enfileira a partir do dia 2, envia o aprovado no dia 5 ou no próximo dia útil, em levas de até 11, 10 s entre um e outro) ·
**9h aviso de autoleitura no dia · 18h aviso da véspera** (seg–sex) ·
9h aviso de vencimento de plano, D-30 e D-7, **na régua para aprovar** (seg–sex; desde 02/12 sai às 17h, depois de aprovado) ·
**10h pesquisa de satisfação (NPS), seg–sex** (`nps-envio-v2-diario`; era todo dia até 02/12) ·
**a cada 10 min, das 8h às 20h50: a mensagem chegou ao grupo?** (`entrega-conferir` → `resp_posvenda`, todo dia; armadilha 47) ·
**09h20/13h20/16h20 tira da régua o aviso de usina que voltou** (`regua-usina-voltou`, todo dia; §4, "Usina sem internet") ·
**de hora em hora, das 8h45 às 18h45: o "voltou?" do SolarView** (`usina-status-volta`, todo dia; só registra a volta, sem alerta; §4, "A causa é da queda") ·
**a cada 5 min: o vigia dos crons** (`cron-vigia`, SQL puro; refaz a chamada que nem saiu do banco, armadilha 55) ·
**10h25 avisos automáticos de usina sem internet** (`usina-reconexao`, dia útil; sai às 17h com a régua; §4, "Usina sem internet: três avisos") ·
**às :35, das 9h35 às 16h35: a lista de aprovação no grupo do pós-venda** (`aprovacao-grupo`, dia útil; só o que ainda não foi mostrado no grupo; §4, "Aprovar pelo grupo do pós-venda") ·
dia 2 fechamento · dia 5 resumo mensal da IA (desligado desde 02/12) · dia 6 marcos · dia 10 lembrete de
tarifa · domingo 11h30 limpa órfãos ·
**a qualquer hora, quando alguém a chama: a Isabela responde no grupo do pós-venda** (`isabela-grupo`, pelo webhook; §4, "Isabela no grupo do pós-venda") ·
**a qualquer hora, quando o cliente vota na enquete do brinde e do Google: o webhook aplica o voto e, 20 s depois, a Isabela confirma no grupo e a pós-venda é avisada** (§4, "O brinde e o Google por enquete") ·
**a qualquer hora, quando o cliente responde com a pergunta do Wi-Fi aberta: a `wifi-resposta` lê a rede, registra se a senha (escondida) veio e avisa a pós-venda, um aviso só, 30 s depois de o cliente parar de escrever** (gatilho `trg_wifi_mensagem`; §4, "A rede Wi-Fi da obra", "O Wi-Fi com a rede e a senha" e "Um aviso só por resposta do Wi-Fi") ·
**a qualquer hora, de 16/12 a 30/12: a Z-API avisa o status de cada mensagem que sai (enviada, recebida, lida), e a `zapi-status` guarda, só para medir** (§4, "O aviso de «lido» da Z-API") ·
**sexta, das 15h às 15h55: a prova fixa da Isabela; sexta às 16h05: a revisão da semana no grupo do pós-venda** (`isabela-prova` e `isabela-revisao`, dia útil; §4, "A Isabela treinável") ·
**04/01 e 06/01/2027, das 9h30 às 10h25: o aviso da conta de 2027** (`aviso-conta-2027`; o agendamento ainda não existe: entra só com o "pode disparar" do Vitor, §10)

Desde 03/12 a conferência das 7h30, as pendências das 8h, o aviso das 10h40 e a régua das 11h
vão ao **grupo do pós-venda**, com menção à Lívia (`config.avisos_destino`, §4 "Quem recebe o
quê"). Os 27 crons de horário fixo chamam pelo `cron_registrar` (armadilha 55); os que usavam
o tempo limite padrão de 5 s passaram a 30 s.

Desde 16/12 (§4, "Os avisos do grupo do pós-venda, mais curtos"):
- as 8h trazem só o que é para hoje, e no primeiro dia útil da semana vem logo abaixo a lista da semana, inteira;
- o aviso das 10h20 não sai com a aprovação pelo grupo ligada;
- o das 10h40 sai só quando a lista muda, quando liga uma usina ou na segunda;
- o das 17h, só quando um envio falha;
- a menção à Lívia ficou só nos que pedem ação.

**Fim de semana: vigilância roda, mensagem para cliente não.** Decisão do Vitor.

**Feriado vale como fim de semana** (Vitor, 07/12: *"segure o feriado como final de semana,
confira as datas para não acontecer esse erro novamente"*;
`migrations/2026-12-07_feriado_como_fim_de_semana.sql`). Os 10 agendamentos de dia útil
terminam em `where public.hoje_e_dia_util()`: as pendências das 8h, a régua das 11h e das 17h,
a pesquisa de satisfação, o lembrete do brinde, a autoleitura do dia e da véspera, o
vencimento de plano, as mensagens de usina da IA e os avisos automáticos de internet. No
feriado o comando nem chama a função, e o vigia dos crons (armadilha 55) não vê chamada
nenhuma, então não refaz nem acusa. O resumo do mês já pulava feriado (`proximo_dia_util`). A
vigilância (geração, status, clima, escada da Isabela) e o que depende de um evento (o
aniversário, o lembrete da véspera da instalação, o convite do Google logo depois da nota)
seguem todo dia, como antes. Para uma data errada não passar calada (o 08/12 estava como
feriado e não é), a conferência das 7h30 lista o feriado de dia útil dos próximos 3 dias, com
quantos dias faltam. ⚠️ A trava só conhece a tabela `feriados`: o 02/12, aniversário de
Araçatuba, não está lá (§10).

⚠️ **NPS e convite do Google só saem depois da ATIVAÇÃO**, nunca depois da
vistoria. Na trilha padrão a etapa 7 é "Vistoria e Conexão" e a 8 é "Sistema
Ativo!" — é a 8 que libera. A trava é "chegou na última etapa da **própria
trilha**", porque `manutencao` vai só até a 4 ("Concluída") e um corte em
">= 8" a deixaria sem NPS para sempre. Até 14/09 existia um atalho pelo termo
assinado (`aceite_em`) que furava isso: três obras receberam o NPS na etapa 7,
e uma já estava na fila do Google com a usina desligada. Desde então existe
`obra_ativa()`: **toda automação que fala com o cliente deve passar por ela**,
em vez de escrever `etapa_numero >= 8` à mão. As outras automações foram
conferidas uma a uma e nenhuma dispara cedo.

⚠️ **Cliente de plano não recebe NPS nem convite do Google.** Uma obra de
trilha `manutencao` na etapa 4 é a última da própria trilha, então
`obra_ativa()` devolve **true** — e sem trava a Tays receberia uma pesquisa
perguntando como foi a instalação que a **Eco Solar** fez. Desde 15/09
`obras_para_nps()` corta por `not coalesce(cliente_externo, false)` — e a
`nps_cobranca_google()`, a `pendencias_posvenda()` e a fila do `nps-resposta`
seguem o mesmo critério.

---

## 7. Parâmetros (tabela `config`)

Prefira criar parâmetro a chumbar número no código.

| Chave | Valor | O que faz |
|---|---|---|
| `economia_por_kwh` | **0,80** (desde 07/12) | única fonte de economia. Calibrado com conta real **considerando o Fio B**: o kWh consumido na hora economiza R$ 0,9653 e o compensado R$ 0,7309 (em 2026 a compensação paga 60% do Fio B, Lei 14.300), com 30% de consumo na hora (§10). `tarifa_status()` devolve `provisorio: false`. O Fio B sobe: com a tarifa de hoje, ~0,779 em 2027 e ~0,756 em 2028, e o `tarifa-lembrete` cobra em fevereiro. Recalibrar: `select calibrar_tarifa(<valor>, '<de onde>')`. Era 0,7968, provisório (0,73 × 1,0915), de 12/09 a 07/12 |
| `conciliacao_automatica` | 1 | liga o casamento extrato ↔ parcela |
| `conciliacao_tolerancia` | 1,00 | diferença aceita em reais |
| `conciliacao_dias_max` | **30** | distância entre vencimento e data do banco. Era 90 até 16/09 — e os 18 casamentos feitos nunca usaram um dia sequer de folga, então 90 só permitia um pagamento de setembro alcançar a parcela de dezembro |
| `conciliacao_conta_receita` | 01.1.06 | conta usada no DRE |
| `usina_carencia_dias` | 15 | usina recém-ligada não vira problema |
| `vizinhanca_min_usinas` | 5 | cidade com esse tanto ganha grupo próprio |
| `ger_desvio_alerta` | 25% | queda que dispara investigação |
| `ger_faixa_boa` | 85% | abaixo disso não vira boa notícia |
| `msg_ia_intervalo_dias` | 20 | descanso entre mensagens de cortesia |
| `msg_ia_intervalo_urgente` | 7 | descanso entre urgentes |
| `recorde_min_dias` | 90 | histórico mínimo para avisar recorde |
| `recorde_margem` | 8% | quanto precisa superar o pico anterior |
| `recorde_intervalo_meses` | 6 | descanso entre avisos de recorde |
| `plano_endereco_adicional` | 200 | R$/ano por endereço além do primeiro no Completo — a visita técnica é em cada um |
| `autoleitura_ativo` | 1 | envio automático do lembrete de autoleitura (9h no dia, 18h na véspera) |
| `cobranca_fotos_dias_pos_ativacao` | 30 | por quantos dias depois da ativação a cobrança das fotos continua (16/10, TANAKA). Antes parava na última etapa |
| `clima_cidade_base` | Araçatuba | onde o `clima_dia` é medido de verdade — é só **um** ponto |
| `clima_cidades` | Araçatuba | para quais cidades o clima vale. Usina fora da lista ganha aviso no card de aprovação em vez de um número que não é dela |
| `causa_caduca_dias` | 2 | **não é mais lida desde 14/11**: a anotação de causa vale para a queda em que foi feita (`usina_causa_vigente`), não por uma janela de dias |
| `parada_avisa_dias` | 7 | dias sem gerar para a usina entrar no aviso das 8h. Existe para o ruído de datalogger do dia não entrar — em 22/09 havia cinco usinas em "sem comunicação" que tinham gerado ontem |
| `saude_janela_dias` · `saude_min_dias` | 30 · 10 | a saúde olha os últimos 30 dias e só dá veredito com 10 dias de sol |
| `saude_rad_min` | 2,5 | kWh/m²/dia no lugar da usina; abaixo disso o dia é nublado e sai da conta |
| `saude_atencao_pct` · `saude_muito_abaixo_pct` | 85 · 70 | "geração abaixo do esperado" · "geração muito abaixo do esperado" |
| `saude_critico_dias` | 2 | dias de sol comunicando e sem gerar para virar crítico |
| `resumo_mensal_ativo` | 1 | liga o `resumo-mensal` (9h) |
| `resumo_mensal_obras` | obras do Gilberto, do UNI AUTO POSTO (Júnior Bassetto) e da academia ATA (Renato, 4563, desde 04/11) | **quem é cliente modelo** — ids de obra separados por vírgula. Quem está aqui sai do resumo da IA |
| `resumo_mensal_todos` | **1** (desde 02/12) | o resumo do mês vale para todo cliente do pós-venda com usina, além dos clientes modelo |
| `resumo_mensal_por_rodada` | **11** (desde 07/12; era 15) | quantos resumos o `resumo-mensal` manda por rodada (roda de 5 em 5 minutos nas 9h) |
| `resumo_envio_pausa_seg` · `resumo_rodada_max_seg` | 10 · 110 | a pausa entre um resumo e outro (varia 20% para mais ou para menos) e o tempo máximo de uma rodada; o que não cabe sai na seguinte. Era 1,5 s fixo até 07/12 (§4, "O resumo sai devagar") |
| `resumo_auto_ativo` | **1** (desde 06/12) | a aprovação automática do resumo do mês (`resumo_mensal_regra`). Em 0, tudo volta a esperar a equipe, e a avaliação continua |
| `resumo_auto_min_pct` · `resumo_auto_max_pct` · `resumo_auto_atencao_pct` · `resumo_auto_dias_sem_dado` | 70 · 130 · 85 · 15 | os limites da regra: sai sozinho de 70% a 130% do esperado e até 15 dias sem dado; abaixo de 85% vai na lista "vale olhar" e conta para a visita. Ajustar depois de 2 ou 3 meses |
| `pilula_mensal_ativa` | **0** (desde 02/12) | o resumo do mês escrito pela IA (`mensagens-usina-auto`, dia 5). Desligado: o resumo para todos tomou o lugar |
| `resumo_sem_acumulado_obras` | obra do UNI AUTO POSTO | obras cujo resumo **não** traz o "Desde a instalação" nem o retorno do investimento — o Júnior viu o acumulado só no primeiro (setembro) |
| `resumo_mensal_dia` · `resumo_mensal_preparo_dia` | 5 · 2 | dia do envio (ou o próximo dia útil) · a partir de quando o resumo entra na régua para aprovar |
| `resumo_sol_pct` | 75 | no resumo mensal, "dia de sol" é radiação ≥ 75% do melhor dia do mês no lugar; abaixo de `saude_rad_min` é nublado; o resto, parcialmente nublado |
| `atendimento_ativo` · `atendimento_fds_ativo` | **1** · **1** (desde 15/10 17:17) | a escada da Isabela (avisos à equipe) · o aviso de horário no grupo no fim de semana e feriado |
| `atendimento_vendedor_min` · `atendimento_posvenda_min` | **60 · 120** (desde 15/10; eram 120 · 240) | minutos úteis sem resposta até avisar o vendedor · o pós-venda |
| `atendimento_hora_ini` · `atendimento_hora_fim` | 8 · 18 | o horário que conta como "hora útil" |
| `atendimento_fds_min` · `atendimento_fds_hora_ini` · `atendimento_fds_hora_fim` | **60** (desde 14/12; era 120) · 8 · **22** (desde 15/12; era 20) | espera e janela do aviso de fim de semana |
| `atendimento_fds_texto` | texto fixo | o que a Isabela diz no grupo; `{quando}` vira "na segunda-feira (DD/MM)" |
| `atendimento_noite_ativo` · `atendimento_noite_min` · `atendimento_noite_hora_fim` | **1** (desde 20h30 de 10/12) · **60** (desde 14/12; era 120) · **22** (desde 14/12; era 21) | o aviso da noite no meio da semana (§4): liga/desliga, os minutos sem resposta e até que hora ele sai |
| `atendimento_aviso_tolerancia_min` | 20 (desde 14/12) | até quantos minutos depois do vencimento o aviso de horário ainda sai, quando venceu dentro da janela e a rodada seguinte já caiu fora dela (as rodadas são de 15 em 15 minutos; §4, a escada) |
| `atendimento_noite_texto` | texto fixo | o aviso da noite; `{quando}` vira "amanhã (sexta-feira, 11/12)" ou, na sexta e na véspera de feriado, "na segunda-feira (15/12)" |
| `atendimento_desde` | 2026-10-15T20:17:01Z | ao ligar, só olha mensagem depois disto |
| `atendimento_falha_ia_aviso` · `atendimento_falha_ia_min` | **1** (desde 12/12) · 45 | o aviso à pós-venda quando a IA não consegue ler a conversa de um grupo (§4, a escada): liga/desliga (em 0, a falha continua gravada) e os minutos de falha até avisar |
| `alerta_espera_ativo` | **0** (desde 15/10 17:17) | o "cliente esperando" antigo, substituído pela escada da Isabela |
| `optout_ia_segura_dias` | 3 | quantos dias a régua espera depois de um recado que a IA leu como `sair`, enquanto a equipe não confirma (23/10) |
| `entrega_conferir_ativo` | 1 | o aviso de mensagem que não voltou do grupo do cliente (`entrega-conferir`, armadilha 47) |
| `entrega_espera_min` · `entrega_intervalo_h` | 10 · 6 | minutos até contar como "não voltou" (a cópia volta em 4 a 75 s) · horas entre dois avisos do mesmo grupo |
| `entrega_desde` | 2026-10-30T21:06:19Z, na migração | o que saiu antes disto não é conferido |
| `quadro_parado_pct` · `quadro_parado_janela_dias` · `quadro_parado_min_obras` | 85 · 180 · 8 | o cartão parado do quadro: passou do tempo em que esse tanto das obras saiu da coluna, medido nesses dias, em coluna com pelo menos essas medidas (`quadro_tempos`) |
| `quadro_execucao_folga_dias` | 1 | dias depois do fim da instalação até o cartão da Execução ficar vermelho (o dia seguinte é do relatório) |
| `usina_aviso_horas_sem_comunicar` | 48 | horas seguidas sem o SolarView falar com o inversor até sair o 1º aviso de internet ao cliente (desde 07/12, o automático da `usina_reconexao_fila`; antes, o da IA pela `usina_aviso_cliente`, 05/11) |
| `usina_reconexao_ativa` · `usina_reconexao_intervalo_dias` · `usina_reconexao_max` | **1** (desde 07/12) · 7 · 3 | os avisos automáticos de usina sem internet (§4): liga/desliga (em 0, o aviso de internet volta a ser da IA, com aprovação), os dias entre um aviso e o seguinte, e quantos avisos por queda antes de a equipe ligar |
| `usina_instavel_quedas_14d` | 3 | quedas em 14 dias para a usina entrar em "📶 conexão instável" no aviso das 8h de segunda e na aba Hoje (a que começa num dia de `desliga_dias_semana` não conta) |
| `usina_volta_hora_ini` · `usina_volta_hora_fim` | 8 · 19 | a janela do "voltou?" do `usina-status` (cron `usina-status-volta`, às :45). Fora dela ele não faz nada |
| `usina_status_conferido_em` | carimbo | a última vez que o status do SolarView foi conferido (leitura completa ou "voltou?"); a aba Usinas mostra e fica laranja depois de 3 h no meio do dia |
| `usina_conferir_pedido_em` | carimbo | o último "Conferir agora" pedido pela tela; segura o segundo pedido por 2 minutos (02/12) |
| `privado_ativo` · `privado_desconhecido_aviso` · `privado_aviso_max_dia` | 1 · 1 · 10 | o webhook lê o privado da Isabela · avisa a pós-venda de número desconhecido · no máximo esse tanto de avisos por dia (02/12) |
| `atendimento_sugestao_ativa` · `atendimento_sugestao_modelo` | **0** (desde as 11h05 de 16/12; era 1) · o maior modelo | a sugestão de resposta da escada; o modelo é separado do `ia_modelo` da triagem (02/12). Em 0 ela nem é escrita, e a escada só avisa (Vitor, 16/12: *"Não precisa sugerir nada não ... Acaba gastando até muito token"*) |
| `atendimento_sugestao_enviar` | sem a chave (desde 16/12) | em 1, a sugestão de resposta volta a ir como mensagem solta, logo depois do aviso da escada. Sem a chave, ela é escrita e fica só na aba Hoje (das 33 mandadas ao grupo de 20/11 a 15/12, a equipe usou 1) |
| `regua_disparo_aviso` | sem a chave (desde 16/12) | o aviso das 17h no grupo: sem a chave, só quando um envio falha (com menção); em `sempre`, o resumo de antes todo dia, sem menção |
| `vinculo_aviso_ultimo` | carimbo (desde 16/12) | a última lista avisada pelo `solarview-vincular` (os contratos e a hora): o aviso das 10h40 só sai de novo quando a lista muda, quando liga uma usina ou na segunda. Apagar a chave manda a lista no dia seguinte |
| `ia_modelo` · `ia_esforco` | **`claude-haiku-5-5`** (desde 11/12; era `claude-haiku-4-5-20251001`, escrito no código) · `low` | o modelo das quatro funções de IA do dia a dia (classificação, triagem da escada, nota da pesquisa e textos de usina; §4, "O modelo das funções de IA do dia a dia") · quanto ele pensa nos modelos da geração 5 (`low`, `medium`...; `sem_pensar` só para teste: sem pensar, o Haiku 5.5 responde ao cliente em vez de classificar). Para voltar: `ia_modelo` = `claude-haiku-4-5-20251001` (o esforço não pesa nele) |
| `posvenda_grupo_id` | o grupo "Polaris - Pós venda" | o grupo interno da pós-venda (02/12). A Isabela está nele. É para onde vão os avisos que `avisos_destino` manda ao grupo |
| `avisos_destino` | `conferencia`, `pendencias`, `vinculo` e `regua_resumo` desde 03/12; `resumo` (resumo do mês) desde a manhã de 07/12; `indicacao`, `aniversario`, `autoleitura`, `entrega`, `marcos`, `ia_aprovar`, `regua_disparo`, `tarifa`, `transcricao`, `usinas`, `escada` e `nps` desde a noite de 07/12; `optout` e `privado_desconhecido` desde 08/12; `wifi` desde 15/12; `brinde` desde 16/12 — todos `grupo` (21 tipos) | para onde vai cada aviso fixo da equipe: `grupo` (com menção), `privado` ou `ambos`. Tipo fora da lista vai no privado; grupo que falha cai no privado (`avisar_equipe.ts`) |
| `aprovacao_grupo_ativa` · `aprovacao_grupo_pode` · `aprovacao_grupo_pausa_seg` | **1** (desde 07/12) · `resp_posvenda` e o id do Vitor · 6 | a aprovação pelo grupo do pós-venda: liga/desliga (em 0, o grupo volta a ser "grupo interno" no webhook) · quem aprova, pelo papel ou pelo id na equipe · a pausa entre as mensagens postadas (§4) |
| `aprovacao_grupo_auto` · `aprovacao_grupo_postando_em` | **1** (desde 09/12) · carimbo | a lista automática das :35 (cron `aprovacao-grupo`; em 0, só o pedido de lista e o "ok todos" postam) · a trava de uma postagem por vez (vazia quando livre) |
| `cron_vigia_ativo` · `cron_vigia_tentativas` · `cron_vigia_janela_min` | 1 · 3 · 45 | o vigia dos crons (armadilha 55): liga/desliga, tentativas no total, e até quantos minutos depois da primeira ele ainda refaz. Desligar o vigia não desliga os crons |
| `isabela_grupo_ativo` · `isabela_grupo_gravar` | **1** (desde 20h02 de 10/12) · 1 | a Isabela responde no grupo do pós-venda a quem a chama · o grupo é gravado inteiro (`grupo_posvenda_mensagens`). Desligar a primeira não desliga a gravação nem a aprovação pelo grupo (§4) |
| `isabela_grupo_modelo` · `isabela_grupo_modelo_forte` · `isabela_grupo_esforco` · `isabela_grupo_max_dia` | **`claude-haiku-5-5`** (desde 20h50 de 10/12; era `claude-opus-5-5`) · `claude-opus-5-5` · `medium` · 80 | a escada de modelos da Isabela no grupo (§4): o de base responde a consulta; o forte, a análise e a escrita, e refaz o que o de base errar. Sem o forte, é um modelo só · o esforço · perguntas por dia |
| `isabela_grupo_cache_ttl` · `isabela_licoes_max` | **`5m`** (desde 19/12; era `1h`) · 40 | quanto tempo o texto fixo (e as lições) fica no cache: `1h` ou `5m` · quantas lições ativas a Isabela guarda; passou disso, ela pede para esquecer uma |
| `isabela_fone` · `isabela_lid` | o número da Isabela · o LID dela, gravado pela própria `isabela-grupo` (`{descobrir_lid: true}`) | para reconhecer a menção com @ no grupo (armadilha 54) |
| `isabela_prova_semanal_ativa` · `isabela_revisao_ativa` | **1** · **1** (desde 11/12) | a prova fixa de sexta às 15h e a revisão da semana às 16h05 (§4, "A Isabela treinável"). Em 0, o agendamento roda e não faz nada |
| `wifi_pergunta_marca` | `o nome da rede e a senha\|Responda só o nome` (desde a noite de 15/12; era `Responda só o nome`) | as frases que abrem a pergunta do Wi-Fi quando a cópia da nossa mensagem volta do grupo (`trg_wifi_mensagem`), separadas por "\|". A nova está no agendamento, na remarcação, na pergunta sozinha e na véspera; a de antes vale para as 8 obras perguntadas às 17h35 e para aba velha. Mudou o texto, mude a marca (15/12) |
| `wifi_resposta_ativa` · `wifi_aviso_auto_ativo` | **1** (desde 17h35 de 15/12) · **0** (ligada às 17h35 e desligada às 18h47 de 15/12) | a leitura da resposta pela `wifi-resposta` · a explicação do nome que não serve e o aviso da senha, sozinhos no grupo do cliente (exceção à regra 3.5). A `wifi-resposta` v6 (noite de 15/12) não lê mais esta chave: o cliente ganha só um ✅, e quem conversa com ele é a pós-venda |
| `wifi_aviso_dias_antes` | 3 | a instalação dos próximos N dias com a rede não conferida entra na lista das 8h e na aba Hoje, para a pós-venda ligar |
| `wifi_rodada_seg` · `wifi_rodada_max_seg` | 30 · 75 (desde 16/12) | o aviso do Wi-Fi à pós-venda espera o cliente parar de escrever: tantos segundos sem mensagem nova dele, no máximo o segundo número desde a leitura. Em 0, avisa logo depois de ler (§4, "Um aviso só por resposta do Wi-Fi") |
| `isabela_grupo_continua_min` | 10 (desde 11/12) | por quantos minutos depois de falar com a Isabela a pergunta solta da mesma pessoa ainda é para ela (`isabela_grupo_continua`). Em 0, só o nome, o @ e a resposta em cima de uma mensagem dela a chamam |
| `enquete_brinde_ativa` · `enquete_confirma_seg` | **1** (desde 21h08 de 16/12) · 20 | a enquete do brinde e do Google embaixo do pedido de avaliação e do lembrete do brinde (§4, "O brinde e o Google por enquete"); em 0, o texto de antes, e os votos das enquetes que já saíram continuam valendo · os segundos depois do voto até a confirmação ao cliente e o aviso à pós-venda (de 0 a 60), para a troca de voto valer uma confirmação só |
| `zapi_status_guardar` · `zapi_status_ate` | **1** · 30/12 às 16h27 (desde 16/12) | o aviso de «lido» da Z-API é guardado em `zapi_status` enquanto a primeira for 1 e agora for antes da segunda. Quem grava as duas é a `zapi-status` (`ligar` e `desligar`); em 0, ela responde ok à Z-API e não guarda (§4, "O aviso de «lido» da Z-API") |
| `aviso2027_liberado` | **0** (desde 18/12) | a trava do aviso da conta de 2027: em 0, `aviso2027_preparar(false)` recusa e a `aviso-conta-2027` responde "travado". Só o "pode disparar" do Vitor põe em 1 |
| `espaco_alerta_pct` · `espaco_arquivos_gb` · `espaco_banco_gb` | 80 · 100 · 8 (desde 16/12) | a conferência das 7h30 avisa quando os arquivos (fotos e relatórios) ou o banco passam desse tanto por cento do que o plano do Supabase inclui (o Pro: 100 GB de arquivos e 8 GB de disco). Mudou o plano, mude os limites (armadilha 50) |

⚠️ A `config` tem RLS: a tela só enxerga `agenda_token`, `grupo_fixos`,
`iptu_envio_ativo` e `provisao_posvenda_desde`. Chave nova que a tela
precise ler tem de entrar na policy, senão o `select` volta vazio **sem
erro**. E a tela não escreve na `config` — escrita é por `ligar_automacao()`.

### Chaves que só as edge functions leem

Estas **não aparecem** se você procurar nos cron jobs ou nas funções do banco:
as edge functions leem a `config` pelo service role. Foi assim que a
`regua_ativa` passou por "morta" numa varredura — e ela é a trava mais
importante do sistema. Para saber se uma chave é viva, tem de abrir a edge
function.

| Chave | Valor | Onde é lida |
|---|---|---|
| `regua_ativa` | 1 | `regua-disparo` — **a trava dos 17h**; default `'0'`, some a chave e não envia |
| `regua_por_dia` | **15** (voltou em 09/12; foi **6** de 02/12 a 09/12, para a fila represada pelo bloqueio sair aos poucos — armadilha 50) | `regua-disparo` — teto de envios por dia |
| `usina_hora_ini` / `usina_hora_fim` | 9 / 17 | `usina-status` — janela de leitura |
| `usina_hora_min_alerta` | 12 | `usina-status` — não avisa antes disso (inversor acordando) |
| `usina_limite_geral` | 0,5 | `usina-status` — se mais que isso está ruim, cala: é pane geral, não usina |
| `usina_alerta_comunicacao_dias` | 2 | `usina-status` — dias mudo **e sem gerar** antes de avisar |
| `solarview_vincular_ativo` | 1 | `solarview-vincular` |
| `solarview_etapa_minima` | 7 | `solarview-vincular` — só as obras de onde sai a frequência das palavras do nome. Procurar usina e avisar no das 10h40 vale só para a obra ativa (a etapa 8), desde 15/12 (armadilha 66) |
| `vinculo_palavra_comum` | 3 | `solarview-vincular` — palavra que aparece demais não vale como prova |
| `vinculo_min_palavras_iguais` | 2 | `solarview-vincular` |
| `solarview_avisa_pendente` | 1 | `solarview-vincular` |
| `ger_dias_janela` | 35 | `solarview-diario` |
| `hsp` | 4,9 | `conferencia-geracao` — horas de sol pleno |
| `perf_ratio` | 0,78 | `conferencia-geracao` |

⚠️ `hsp` e `perf_ratio` entram no **mesmo cálculo de economia que o cliente
lê**, junto com `economia_por_kwh`. Calibrar uma sem as outras desloca o
número. Os dois estão calibrados: o `perf_ratio` (0,78) e o `economia_por_kwh` (0,80, desde 07/12).

`campos_obrigatorios` define o que trava o salvamento — é `update`, não código.

---
