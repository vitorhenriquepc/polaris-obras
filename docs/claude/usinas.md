# Usinas e geração

A geração por usina, a ligação obra ↔ usina, a chuva e a geração baixa, a usina sem internet (as 48 horas e os
três avisos automáticos), a causa da queda e o "voltou?".

Veio do CLAUDE.md em 19/12, sem mudar o texto. Origem: parte do §4, Modelo de dados.

As citações do tipo "§4" e "armadilha N" são do CLAUDE.md antigo. A seção 4 do CLAUDE.md da raiz diz onde cada
parte está hoje.

### Pós-venda
⚠️ **Geração mora em `usina_geracao` (por usina), não em `geracao` (por obra).**
A `geracao` existe para entrada manual e está **vazia**. Até 15/09 a tela lia
dela, e por isso "Geração e desempenho" aparecia vazia para todos os clientes.
Uma obra pode ter **várias usinas** (o Gilberto tem 4), então **nunca some
sozinho**: use `obra_geracao_total(obra)`, que é a definição única — soma as
usinas, ignora os meses de zero que o SolarView devolve antes da instalação,
deixa o mês corrente de fora e compara contra a mediana da vizinhança.
A tela, a régua e os painéis leem todos dali, então o que o cliente recebe
bate com o que a equipe vê. Só `get_geracao_bruta` ainda lê a tabela vazia —
é código morto, sem nenhum chamador.

⚠️ **`obra_usina` é a ligação obra ↔ usina, não `usinas.cliente_id`.**
**Vinte e quatro funções** leem essa tabela — `obra_geracao_total`,
`get_geracao`, `get_ficha_cliente`, `get_posvenda_lista`, `usina_estado`,
`pendencias_posvenda`, `linha_do_tempo` entre elas. Usina criada sem essa
linha nasce meio conectada e some de tudo. Aconteceu em 15/09 com as duas da
Tays, e o achado **"usina sem obra"** da `conferir_saude_base()` é a rede que
pega isso.

| coluna | o que guarda |
|---|---|
| `papel` | `propria` · `expansao` · `herdada` (instalou outra empresa) · `anterior` (a Polaris instalou numa venda que não está no sistema; desde 10/12) |
| `medicao` | `inversor_proprio` · `compartilhado` (aí `kwp_parte` é obrigatório) |
| `principal` | uma só por obra, garantido por índice único parcial |
| `entrou_em` / `saiu_em` | vigência |

Obra entregue que não deve ter usina no monitoramento leva o porquê em **`obras.sem_monitoramento`**
(10/12, a ALINE 4975: expansão de um sistema que a Polaris não instalou). Ela sai do aviso das 10h40
(`solarview-vincular` v10, que ainda a conta nas palavras comuns do nome) e da conferência das 7h30
("obra finalizada sem usina"). Nula é o normal.

### Chuva, geração baixa e o card de aprovação
⚠️ **A chuva já entra na conta — o que faltava era mostrar.** `queda_geracao`
lê `usina_dias(usina, 21)`, que cruza `clima_dia` e o índice da vizinhança, e
**descarta o dia inteiro quando o índice fica ≤ 1,5** — dia em que os vizinhos
também geraram mal não conta. Depois compara pela `razao`, que já é a usina
**contra os vizinhos daquele dia**. Por isso "gerando 72% do padrão dela em 10
dias de sol" **não é chuva**: os dias de chuva já saíram. O card "Escritas pela
IA — esperando você" não dizia nada disso, e quem aprovava confiava às cegas.
Desde 21/09 ele mostra `geracao_contexto(usina)`.

⚠️ **O clima vem de UM ponto só, e a vizinhança de quase todo mundo é um balde
único.** `clima_lat`/`clima_lon` têm default **-21,2089 / -50,4328 = Araçatuba**
— `clima_dia` não tem coluna de cidade. E `v_indice_regiao` só separa cidade com
**5+ usinas no dia**: hoje **só Araçatuba**; as outras 18 cidades caem juntas num
balde chamado `regiao`. Para uma usina de Guarulhos ou Araçariguama isso
significa que o clima é de ~500 km de distância **e** que o descarte de dia
fechado é decidido pelo interior — chove lá, faz sol aqui, o dia não é
descartado e a razão dela cai sem culpa. `geracao_contexto` **expõe** isso em
vez de esconder: `clima_vale`, `usina_cidade`, `clima_medido_em` e um `aviso`
em português. A lista de cidades cobertas é `config.clima_cidades` (default
`clima_cidade_base`), para o dia em que houver mais de um ponto.

⚠️ **Mensagem parada na fila envelhece.** As duas de `geracao_baixa` escritas
em 18/09 estavam **falsas** em 21/09: Jaqueline 73% → **78%** e Marcia 72% →
**75%**, `queda_geracao.caiu = false` nas duas. Aprovar mandaria alerta de
geração baixa para cliente cujo problema acabou. Por isso o contexto traz
`ainda_caida` — o `caiu` **de agora**, recalculado ao abrir a tela, não o de
quando a IA escreveu — e o card pinta em vermelho quando é `false`. Não
bloqueia o envio (regra 3.5, quem decide é a pessoa); garante que ela decida
vendo.

⚠️ **O dia sem internet não entra na conta da queda, nem depois de a usina voltar** (15/12,
armadilha 65; `migrations/2026-12-15_queda_sem_os_dias_sem_internet.sql`). Às 10h20 de 15/12 a IA
escreveu aviso de geração baixa para quatro clientes que tinham acabado de voltar da falta de
internet:
- Ismael (4336), com 72%;
- LUZIA (4418), com 48%;
- ENI (4659), com 48%;
- Zuleica (4618), com 46%.

A saúde da usina dizia 102%, 96%, 100% e 97%. A `usina_dias` só chamava de "sem medição" o zero de
depois da última geração, e só enquanto a usina estava sem comunicar: quando ela voltava, os dias sem
internet viravam dias de sol com 0%. Hoje:
- o zero de um dia em que o SolarView disse "datalogger" em alguma leitura (`usina_leitura`) é "sem
  medição" sempre;
- sem leitura nenhuma no dia, vale a de logo antes ou a de logo depois, como no resumo do mês;
- o fator da usina contra as vizinhas não conta dia zerado;
- o zero com o SolarView dizendo "operando" continua contando, porque é usina desligada.

Com a conta certa, os quatro dão 96%, 92%, 96% e 104%. Os avisos saíram da fila como recusados, com o
número de antes no motivo (*"aviso falso: os dias sem internet contavam como geração zero (dava 72%;
com a conta certa, 96%)"*), e nada foi ao cliente.

⚠️ **Zeros do SolarView antes da data de instalação contavam como geração 0%** (21/12,
`migrations/2026-12-21_usina_dias_zeros_antes_instalacao.sql`). O SolarView importa histórico zerado
com status "operando" para usinas recém-cadastradas — até 71 dias de zeros antes da instalação. A
`usina_dias` tratava esses como "usina ligada, gerando 0%", e a `queda_geracao` disparava alerta
falso. Trinta usinas tinham zeros antes da instalação; três geraram alerta falso na régua:
- Celia (5049, Penápolis), 23 zeros → 80% sem eles;
- Humberto (4970, Guarapes), 23 zeros;
- Wilson (5034, Araçatuba), 24 zeros.

A correção adiciona `or m.d_dia < (select data_instalacao from u)` à condição `sem_med` da CTE
`linha` em `usina_dias`. Os três alertas foram recusados na `regua_contatos` (ids 1149, 1150, 1151)
com motivo *"aviso falso: os zeros importados pelo SolarView antes da instalação contavam como
geração 0%"*. A `usinas_saude_calc` já estava protegida: usa `kwh > 0` para o cálculo e tem
carência de 15 dias (`config.usina_carencia_dias`).

### Usina sem internet: aviso ao cliente só com 48 h seguidas
Pedido do Vitor (04/11: "não compensa mandar um alerta" para a usina que cai e
volta); no ar em 05/11 (`migrations/2026-11-05_usina_aviso_so_com_48h.sql`,
`mensagens-usina-auto` v8, `alerta-pendencias` v10). Medido de 06/09 a 04/11 no
`usina_leitura`: **180 quedas em 53 usinas, 92% voltaram sozinhas em até 48 h**
(105 já na leitura seguinte, ~4 h; 46% começam na leitura das 9h15, e a rodada
de problemas escreve às 10h20). Dos **49 avisos de internet** escritos pela IA,
**31 eram de usina que voltou sozinha em até 2 dias**; 29 foram recusados na mão
e 3 saíram com a usina já de volta. Quando a queda passa de um dia, em 82% o
inversor guardou a geração e mandou depois. Hoje:

- quem decide o aviso de usina é **`usina_aviso_cliente(usina, obra)`**: obra que
  **não está ligada** (`obra_ativa`) não recebe aviso de usina; "internet" só com
  o SolarView **sem falar com o inversor** (`datalogger offline`) há
  `usina_aviso_horas_sem_comunicar` (48) horas seguidas — *"operando" e sem gerar
  não é internet* (é parada ou desligada); **um aviso por queda** e por parada (a
  LUCINEI tinha 7 escritos na mesma queda);
- **`regua_usina_resolvidos()`** tira da régua (`pulado`, com o motivo, regra 3.6)
  o aviso de internet ou de parada que já não vale — a usina voltou, a obra não
  está ligada, ou a mesma queda já teve aviso (enviado **ou recusado**) —,
  aguardando ou já aprovado. Roda às 09h20, 13h20 e 16h20 (cron
  `regua-usina-voltou`, depois de cada leitura do `usina-status`) e no começo do
  disparo das 17h (`regua_expirar`);
- usina com `usina_instavel_quedas_14d` (3) quedas ou mais em 14 dias vira a
  seção **"📶 conexão instável"** do aviso das 8h, **só às segundas**
  (`pendencias_posvenda` → `conexao_instavel`): para a equipe olhar a internet de
  lá, sem mensagem ao cliente. Desde 14/11 a **aba Hoje** mostra a lista todo dia, e
  a queda que começa num dia em que o cliente desliga a usina de propósito
  (`desliga_dias_semana`) não conta: a Rua São Bernardo do Gilberto aparecia com 4
  quedas, todas de sábado ou domingo
  (`migrations/2026-11-14_instavel_sem_dia_desligado.sql`; só ela mudou). Com o
  "voltou?" de hora em hora (abaixo), a usina que volta e cai de novo no mesmo dia
  conta duas quedas, e antes isso passava como uma só.

⚠️ **Queda cujo aviso foi recusado não ganha outro.** Recusar é a decisão daquela
queda: o JOAO JOSE (4321, desde 20/10) e o Vitor Gianelli (4077, desde 27/10)
tiveram o aviso recusado em 23/10 e 28/10, e a regra não escreve outro enquanto a
queda durar. Eles seguem no aviso das 8h, em *"usinas sem gerar"*; avisar o
cliente agora é à mão, no grupo. **Desde 07/12 isso vale só para a usina parada:**
o aviso de internet é automático e conta só o que foi enviado (abaixo).

### Usina sem internet: três avisos automáticos, um por semana
Decisão do Vitor em 07/12 (*"vamos criar uma regra de 3 avisos uma por semana bem amigável
para o cliente colocar no wifi ou solicitar ajuda para nós; na 3ª avisamos caso o sistema
dele acontecer algum alerta ou erro não vamos saber... de forma automatizada sem precisar
ficar aprovando toda hora"*; `migrations/2026-12-07_usina_reconexao_3_avisos.sql`). É
**exceção à regra 3.5**, como o aviso de fim de semana da Isabela: texto fixo e chave própria
(`usina_reconexao_ativa`). Até então a IA escrevia um aviso de internet por queda, e ele
esperava aprovação: das 49 escritas até 04/11, 29 foram recusadas à mão.

- **`usina_reconexao_fila(simular)`** roda nos dias úteis às 10h25 (cron `usina-reconexao`,
  com a trava de feriado). Pega a usina que o SolarView diz `datalogger offline` há 48 h ou
  mais (`usina_aviso_horas_sem_comunicar`), em obra ligada e não cancelada, e põe na régua o
  próximo aviso **desta queda**: o 1º com 48 h, o 2º e o 3º
  `usina_reconexao_intervalo_dias` (7) depois do anterior enviado. Depois do 3º
  (`usina_reconexao_max`) para: quem liga é a equipe. O `usina_wifi` da IA já enviado nesta
  queda conta como o 1º. Aviso desta queda ainda na fila (inclusive o da IA já aprovado) faz
  esperar. Uma mensagem por obra por dia, e o bloqueio da régua vale (sem grupo, opt-out,
  "pediu para sair?").
- Os textos são fixos (`regua_modelos` `usina_wifi_1`, `_2` e `_3`), sem número além da data.
  O 1º e o 2º pedem para conferir o roteador ou responder pedindo ajuda. O 3º diz que, sem a
  conexão, um alerta ou erro do sistema não chega até nós, e a usina pode ficar parada sem
  ninguém saber. Saem às 17h com o resto da régua, com a assinatura.
- *"desde"* é o começo da queda. Se a primeira leitura sem comunicar veio depois de mais de
  24 h sem leitura nenhuma (o bloqueio de 24/11 a 02/12, armadilha 50), vale o dia seguinte
  ao último dia com geração: sem isso, as usinas de 25/11 leriam *"desde 02/12"*.
- Com a chave ligada, a IA **não escreve mais aviso de internet** (`usina_aviso_cliente`
  devolve `pula`). O aviso de usina **parada** (SolarView "operando" e sem gerar) continua com
  a IA e com aprovação.
- O `regua_usina_resolvidos` tira da fila o aviso automático quando a usina volta a comunicar
  ou a obra deixa de estar ligada (09h20, 13h20, 16h20 e antes do disparo das 17h).
- ⚠️ **Aviso recusado não segura o automático**: conta só o que foi enviado. O JACIR (4143),
  que teve o aviso da IA recusado, recebe o 1º.
- **Quem segura o aviso de uma usina é a causa anotada na queda** (08/12, Edilson 3344: *"segura o
  aviso automático do Edilson, a equipe vai ligar"*; `migrations/2026-12-08_reconexao_respeita_causa.sql`).
  Com uma causa que vale nesta queda (`usina_causa_vigente`) e não é `wifi`, o aviso de internet
  não sai: vai para os pulados, *"a equipe anotou outra causa nesta queda"*. Pela tela, é anotar a
  causa na aba Usinas (outro, defeito no inversor, desligado pelo cliente...). A anotação caduca
  quando a usina volta a gerar, e a regra volta ao normal. Anotar `wifi` não segura nada: em 08/12
  as 10 usinas fora do ar com causa anotada eram todas `wifi`, e a fila saiu igual antes e depois
  da mudança. ⚠️ Aviso que já está na fila não sai dela por isso: a anotação só segura o próximo.

**Simulado em 07/12 às 18h56** (a primeira rodada de verdade é a de 08/12, 10h25): quatro
avisos. JACIR (1º, desde 12/11), SOLANGE (2º, desde 02/10; o 1º foi o da IA), JOSE OLIONI e
SANDRA (1º, desde 25/11). A LUCINEI já recebeu três nesta queda: é ligar para ela. Cinco
esperam o aviso da IA que já está na fila, aprovado pelo grupo em 07/12 (PONCIANO, Ismael,
LUZIA, EDVALDO e ENI). Zuleica e Patrick estavam com menos de 48 h.

**Primeira rodada de verdade, 08/12 às 10h25:** cinco avisos na régua, os quatro da simulação e
a Zuleica (1º, desde 06/12), que passou das 48 h. ⚠️ A régua manda na ordem da fila, e o teto de
`regua_por_dia` (6 até 09/12, armadilha 50) os deixou no fim: das 31 da fila de 08/12, os cinco
avisos automáticos são os últimos, atrás dos cinco da IA. Com o teto de volta a 15 em 09/12, o
JACIR e a SOLANGE saem em 09/12, e o OLIONI, a Zuleica e a SANDRA em 10/12 (todos valem até
14/12). Na rodada de 09/12 entrou o do Patrick (4872; 1º, desde 07/12, vale até 15/12). Ele é o
último da fila e sai em 10/12.

### A causa é da queda, e a volta aparece em até uma hora
Pedido do Vitor em 14/11 (*"ainda mostra que está offline depois de estar online"*);
`migrations/2026-11-14_usina_causa_por_queda.sql` e `..._usina_status_volta_cron.sql`,
`usina-status` v5. Medido às 14h30: **quatro usinas gerando**, com o SolarView dizendo
"operando", liam na aba Usinas um selo de problema: João Vitor (4425) e JOAO JOSE (4321)
*"sem wi-fi"* desde 10/09, MARASCA (4641) desde 15/09, VALDECIR (4452) *"motivo
registrado"* desde 28/09. A causa anotada à mão (`usinas.causa`) valia para sempre: o
`rotulo_usina()` a põe na frente do estado, e a lista põe quem tem causa no fim, como
"já tratado". A armadilha 19 tinha sido consertada só dentro da `usina_estado`
(armadilha 49). Eram dois defeitos:

- **A causa agora é da queda, não da usina.** `usina_causa_vigente(usina)` é a regra
  única: a anotação deixa de valer quando a usina volta a gerar num dia depois do da
  anotação ou, no Wi-Fi, na primeira leitura "operando" depois dela — só se, na hora da
  anotação, o SolarView não dizia "operando" (o João Vitor leu "operando" com zero de
  09/09 a 20/09, o id antigo da Huawei da armadilha 27). O "cliente avisado" vale
  enquanto a usina não gerou depois do aviso. Seguem a regra a `usina_estado` (a
  `causa_caduca_dias` saiu), a `usina_dias`, a `usinas_saude_calc`, a
  `get_posvenda_usinas`, a `get_posvenda_lista`, a `pendencias_posvenda` (o "avisado
  há N dias" das usinas paradas), a `get_usina_causa` e a `salvar_causa`. Nada se apaga
  (regra 3.6): a anotação da queda que acabou continua em `usinas.causa` e a ficha a
  mostra como *"Anotado na queda anterior ... Não vale mais: voltou a comunicar em
  24/09"*; quem troca ou apaga a causa manda a anterior para **`usina_causa_hist`**, e a
  ficha lista as 5 últimas. Simulado antes de gravar: só os quatro selos mudaram (e o
  "há 1 dias" virou "há 1 dia"); estado, saúde, dias e aviso das 8h das outras 69 usinas
  saíram iguais. A sugestão de causa tirada do grupo (`pista_de_causa`) só aparece com a
  usina com problema — o MARASCA, normal, ganharia "aguardando a concessionária" por um
  link da CPFL.
- **A volta aparece em até uma hora.** O status do SolarView era lido só às 9h15,
  13h15 e 16h15: a usina que voltava às 16h30 ficava "sem comunicação" até as 9h15 do
  dia seguinte. O `usina-status` ganhou o modo **"voltou?"** (`{"so_voltou": true}`,
  cron `usina-status-volta`, às :45 das 8h45 às 18h45): lê o mesmo portfólio (7 páginas,
  611 unidades), mas **só registra a volta** — status ruim que virou "operando": grava a
  leitura, atualiza `status_atual`/`status_desde` e chama `regua_usina_resolvidos()`.
  Não grava queda nova nem manda alerta: detectar queda continua com as três leituras e
  as duas leituras ruins seguidas (é a histerese que o mercado usa: cair devagar, voltar
  rápido). Os dois modos carimbam `config.usina_status_conferido_em`. **Provado na
  primeira semana:** de 14 a 21/11 o cron rodou 75 vezes sem falha e gravou **16 voltas
  em 11 usinas**. Em mediana, a volta apareceu 2 h antes da leitura completa seguinte;
  nas quatro que voltaram depois das 16h15, até 16,5 h antes (antes elas passariam a
  noite como "sem comunicação"). Três avisos de usina escritos pela IA saíram da régua
  sozinhos porque a usina voltou, e nenhum chegou ao cliente.
- **A tela diz quando conferiu** (no ar depois das 18h de 14/11): *"Status do SolarView
  conferido hoje às 15:01"*, em laranja se passou de 3 h durante o dia; no cartão,
  *"SolarView: sem comunicar desde hoje às 09:15"* ou *"✓ comunicando de novo desde hoje
  às 10:45"*.

⚠️ **A API do SolarView não diz quando a usina falou pela última vez.** O portfólio só
traz o código do status (`powerPlantStatus`), e a série de geração não aceita hora nem
minuto (devolve o total do dia). Conferido em 14/11 com uma leitura crua. A prova
disponível de que voltou é o status "operando" depois de uma queda e a geração do dia.

**O que o mercado faz** (pesquisa de 14/11): a Enphase só declara o gateway "não
reportando" depois de **24 h** sem comunicação e os microinversores depois de **72 h**,
*"para garantir que não é temporário"*; a SolarEdge atualiza a cada ~15 min e mostra o
**"Last Updated"** de cada usina; o meteocontrol (VCOM) tem atraso de alarme (só dispara
se persistir) e **fecha o alarme sozinho** quando o erro não volta; a LightLevel abre
"perda de comunicação" depois de 3 tentativas falhas e a converte em "sem produção" após
24 h; o NREL separa queda de dado de parada de verdade pela geração acumulada (o
datalogger devolve os dias guardados). A regra das 48 h do aviso ao cliente (§4, "Usina
sem internet") já está nessa faixa. O que faltava aqui era o resto: fechar sozinho
(causa por queda), mostrar a hora da última conferência e voltar rápido.
