# Financeiro

A ficha, as parcelas, o extrato e a conciliação, o DRE, os indicadores e a busca do Obra a obra.

Veio do CLAUDE.md em 19/12, sem mudar o texto. Origem: parte do §4, Modelo de dados.

As citações do tipo "§4" e "armadilha N" são do CLAUDE.md antigo. A seção 4 do CLAUDE.md da raiz diz onde cada
parte está hoje.

### Financeiro
`obra_financeiro` (preco_negociado, custos, dispensado) · `obra_parcelas`
(previsão de recebimento) · `extrato_movimentos` (OFX) · `extrato_rateio`
(movimento → obra → conta → parcela) · `dre_lancamentos` + `dre_plano_contas`

**A fonte da verdade do realizado é o extrato.** Os campos de custo da ficha
são orçamento. Não some os dois.

⚠️ **A conciliação automática não adivinha no empate.** `casar_na_hora` é um
trigger em `extrato_rateio`: entrada de dinheiro apontada para uma obra procura
a parcela aberta de valor parecido (`conciliacao_tolerancia`, R$ 1,00) com o
vencimento mais próximo (`conciliacao_dias_max`, 90 dias), marca como recebida
e cria o lançamento no DRE.

**Medido em 15/09:** os 18 casamentos feitos até então estavam **todos** com
diferença de R$ 0,00 e 0 dias. Zero falso positivo — e também o sinal de que a
folga de R$ 1,00 e 90 dias nunca foi usada.

O risco era o empate: com `limit 1`, duas parcelas igualmente plausíveis viravam
cara ou coroa. O EDVALDO (4657) tem **4 parcelas abertas de R$ 1.500,00, duas
vencendo no mesmo dia**. Desde 15/09 o trigger busca as **duas** melhores
candidatas e, se empatarem na distância, **não casa** — o movimento vai para a
fila humana. Não recusa todo empate de valor de propósito: o João Vitor (4425)
tem duas parcelas de R$ 1.000,00 com vencimentos diferentes e o critério
acertou as duas.

O lançamento no DRE guarda a **evidência** do casamento (`diferença R$ X · Y
dia(s) do vencimento`), para dar para revisar depois se foi certeiro ou chute.

`valor_projeto` e `preco_negociado` são espelhados pelo trigger
`trg_sincroniza_valor`. **Já existia — não crie outro.**

### Indicadores (`get_kpis_financeiro`)
**R$ por Watt-pico** é a métrica que compara com o mercado — margem em reais
não compara com ninguém. A mediana da casa é **R$ 2,54/Wp** (R$ 2.540 por kWp)
em 50 das 52 obras de venda. Levantamentos de 2026 põem o residencial
brasileiro entre **R$ 3,50 e 5,50/Wp**; é referência, não meta, porque escopo e
região mudam o número. O que vale seguir é a tendência dos próprios meses.

**Execução × faturamento** (WIP, método custo-a-custo) mede o avanço pelo custo
incorrido sobre o estimado e compara com o quanto já foi cobrado.

⚠️ **A primeira versão do WIP mentia e foi jogada fora.** Ela devolvia
*1847% executado* para a Zuleica (4618): R$ 661,83 de custo estimado na ficha
contra R$ 12.229,80 de gasto real. Não é obra 18 vezes pronta — é a estimativa
que não existe. Hoje o WIP exige os **dois** lados confiáveis: estimativa de
pelo menos **30% do preço** e obra fechada **dentro da janela do extrato**.
Sobram **3 de 52**, e a função devolve `o_que_falta` justamente para a tela
poder dizer isso em vez de fingir retrato da carteira.

**DSO não existe de propósito.** Só 16 obras têm parcelas e o extrato cobre 5
semanas — o número sairia com cara de autoridade e sem lastro. Nasce sozinho
quando o extrato anterior a agosto entrar.

⚠️ **Todo custo de obra tem até TRÊS números, e eles moram em lugares
diferentes:** o **previsto** (`obra_financeiro.previsto_*`, calculado por
telhado/km/módulos), o **no banco** (`extrato_rateio` → `dre_lancamentos`, via
`obra_custos_realizados`) e o **na ficha** (digitado). Até 16/09 a ficha
mostrava os três em blocos separados que nunca se encontravam, e a margem lia
**só a ficha** — por isso o GILSON (4678), com a ficha zerada, aparecia com
*"margem 100,0%"* enquanto o banco já tinha pago R$ 1.151,09 e o orçamento era
R$ 8.195,83. Pior: a tabela "Orçado × Realizado" lia a ficha na coluna
*Realizado* e pintava **−R$ 7.836 de verde**, como economia.

Hoje é **uma linha por item com as três colunas**, e a margem segue a **ordem
de confiança `ficha → banco → previsto`**: dinheiro confirmado nunca perde para
palpite, e o veredito diz em voz alta quanto do custo ainda é estimativa. Obra
de ficha zerada não aparece mais com 100% de lucro.

⚠️ **A ficha não repete o extrato: ela lê.** Até 15/09 a Ana classificava o
movimento no extrato (o que **já vincula a obra** — 55 dos 60 custos estão
ligados) e depois digitava o mesmo valor na ficha, porque nada trazia o número
de volta. Medido: **6 campos digitados duas vezes**, **39 só no extrato** com a
ficha zerada, e **5 divergentes**. Hoje `obra_custos_realizados(obra)` soma por
obra e por campo, e a ficha mostra o valor com um botão "usar".

O mapa conta → campo vive em **`dre_plano_contas.campo_ficha`**, não no código:
`03.1.01 → valor_kit`, `03.2.01 → instalacao`, `04.1.01 → comissao_valor`… Conta
nova ganha o campo dela sem mexer em tela.

⚠️ **Não sobrescreva a ficha pelo extrato em lote.** O extrato cobre
**03/08 a 08/09/2026**, e de 27 obras com custo lançado **14 fecharam antes de
03/08** — o custo delas foi pago fora da janela. O caso que prova: o carport do
Jose Antonio (4674), ficha R$ 9.386,01 contra R$ 268,65 no extrato, obra
fechada em 28/07. Puxar por cima apagaria R$ 9.117,36 de custo real e inflaria
a margem. Por isso o "Puxar do extrato" só mexe sozinho no que está **vazio**,
divergente pergunta antes, e obra fora da janela ganha aviso próprio. Some
quando o extrato anterior a agosto for importado (pendência no §10).

### A ficha: o zero digitado vale zero, e o Salvar não quebra
Pedido do Vitor em 18/12, com a foto da ficha da 4067 (*"esse cliente a gente já lançou os custo certos porém mostra
prejuízo na obra ... revise essa questão do financeiro"*; `migrations/2026-12-18_ficha_zero_e_parcelas.sql` e
`..._ficha_4067_custos.sql`). O banco foi ao ar às 11h45 de 18/12, e a tela às 11h54 (#117), antes das 18h, a pedido do
Vitor (*"Pode publicar agora"*). O site serviu o `financeiro.html` igual à `main`, byte a byte, às 11h55, com a sintaxe
validada no arquivo publicado e o teste do Chromium repetido contra ele (40 de 40). ⚠️ O financeiro não tem a trava de aba
velha do painel (armadilha 31): a aba aberta antes das 11h54 segue com a tela de antes até o F5, com a 4067 no prejuízo e o
Salvar da obra com parcela conciliada dando erro.

**O caso.** A 4067 é retirar e reinstalar: R$ 3.500, com R$ 2.500 de mão de obra, R$ 110 de ART e R$ 160 de custo
operacional (Vitor). A ficha dizia *"Prejuízo de R$ 14.279,80 · 408%"*. A equipe tinha digitado R$ 0 no kit, no cabo, no
material CA, no deslocamento e em mais sete itens, às 11h13 e às 11h14 (os registros de acesso mostram os dois
salvamentos). A tela mostrava o 0 gravado como campo em branco, e a margem o lia como "ninguém preencheu": no lugar
entrava o orçamento de uma venda inteira, R$ 15.009,80, que o "🧮 Calcular orçado de todas as obras do mês" tinha
gravado às 10h55. Os R$ 160 eram a sugestão da tela (16 placas × R$ 10), contada na margem sem estar gravada.

**Por que não bastava ler o 0.** As colunas de custo nascem com 0 (default), então o 0 do banco não diz se alguém
digitou. Das 97 fichas ativas em 18/12, 33 nunca foram salvas pela tela, todas com 0 em tudo (o caso do Gilson, armadilha
16). Outras 35 foram salvas antes de 16/09, quando a tela gravava de volta o 0 que mostrava. Nas 29 salvas desde 16/09,
os 11 zeros eram todos da 4067.

O que mudou:
- **O "não teve" é gravado.** `obra_financeiro.sem_custo` guarda os itens em que alguém digitou 0. Na ficha eles
  aparecem como 0, com *"✓ não teve esse custo nesta obra"*, e contam zero na margem. O 0 sem a marca continua em branco
  e no orçamento, como antes. Item com valor sai da marca, por qualquer caminho (`tg_ficha_sem_custo`); item marcado que
  uma aba aberta antes grava como nulo volta a 0.
- **O aviso diz quais itens são orçamento**, com o valor de cada um, e tem o botão *"Nenhum desses N itens teve custo
  nesta obra"*. Cada linha estimada tem *"não teve"* ao lado de *"usar o previsto"*.
- **O cabo vem com o kit.** O orçado da estrutura e do cabo (`previsto_estrutura`) só entra pela estimativa quando o kit
  também está sem valor: o kit comprado já traz a estrutura (a dica do campo diz "módulos, inversor e estrutura"), e o
  cabo nunca é lançado à parte. Até 18/12, 28 fichas somavam R$ 29.987 de "estimativa" que já estava no kit.
- **A sugestão do custo operacional** diz que ainda não está gravada, e não aparece por cima do 0 digitado.
- **"Trazer o que o banco pagou"** pergunta antes de trocar um 0 digitado, e diz *"Nada mudou na ficha"* quando a pessoa
  desiste (dizia *"0 campo(s) preenchido(s)"*).
- **O Salvar é uma transação só** (`obra_financeiro_salvar`). A tela gravava a ficha, apagava todas as parcelas e gravava
  de novo:
  - a parcela casada com o extrato (`extrato_rateio.parcela_id`) não pode ser apagada, então o Salvar das 26 obras com
    parcela conciliada (32 parcelas) dava erro em inglês depois de já ter gravado a ficha. A 4914 tentou 4 vezes às 10h54
    de 18/12;
  - nas outras, apagar e regravar perdia a data do recebimento e a observação de cada parcela.

  Agora a parcela que já existe é atualizada, a nova é criada e a que saiu é apagada. A casada não sai nem muda de valor
  ou de baixa (o banco recusa, com o motivo em português), e na tela fica travada: *"🔗 recebida pelo extrato em
  30/09/2026"*. "Dividir em N vezes" mantém a casada e divide o que falta. Valor negativo, parcela sem valor e parcela sem
  vencimento são recusados com o motivo.
- **O orçado × real do Resumo** (`get_desvios`) só compara o item com valor lançado na ficha (o orçado da estrutura
  entra junto com o kit) e devolve `orcado_fora` e `obras_sem_lancamento`, que a tela mostra embaixo. Antes, item em
  branco contava como gasto zero contra o orçado inteiro, e a homologação e o pós-venda do orçado não tinham item na
  ficha:
  - dezembro dizia *"custaram 19,4% abaixo do orçado"*; com o que foi lançado, 2,9% acima;
  - agosto ia de −18,6% para −3,4%;
  - setembro, com a ficha do Gilson zerada, dizia −100% e agora não compara.

  A obra cancelada saiu da conta.
- **A 4067** ganhou o custo operacional de R$ 160 (Vitor) e a marca nos 10 itens com 0. O DRE dela tem a receita de
  R$ 3.500, a mão de obra de R$ 2.500, a ART de R$ 110 e o custo operacional de R$ 160: lucro de R$ 730 (20,9%) antes do
  rateio do mês. Está sem imposto e sem comissão, como a equipe deixou.

**Testado:**
- o banco num Postgres 16 local, com as tabelas e as travas de produção: 34 de 34;
- no ar, as três funções têm o md5 das testadas;
- o Salvar da 4067 e o da 4914 simulados em produção num bloco desfeito no fim: a ficha, o DRE e a parcela casada saíram
  como deviam, e apagar a casada e salvar sem login são recusados;
- a ficha no Chromium com o supabase-js de verdade: 40 de 40. A tela de antes passa 5 dos 40, e o primeiro teste nela
  reproduz a foto do Vitor, com o prejuízo de R$ 14.279,80 mesmo com o banco já corrigido.

**Ficaram como estavam:**
- a 4367 e a 4659, salvas antes de 16/09 com 0 num item orçado: o 0 pode ser o default de antes, então continua no
  orçamento até alguém marcar;
- as fichas nunca salvas: a 4678, a 5034 e a 5044 têm orçado e nada lançado;
- a lista de obras do financeiro (`get_dre_obras`), o DRE e os indicadores continuam lendo só a ficha, com o em branco
  como zero.

### O extrato e a ficha: os defeitos da análise de 18/12
A análise do financeiro de 18/12 (https://claude.ai/artifact/6h1za2hDgzXbyg2sgyLP3B) achou defeitos que não dependiam de
decisão. O Vitor aprovou os nove que listei: *"Pode sim"*. Vieram junto os erros de leitura que a tela mostrava como "nada
lançado", o mês trocado com dois cliques, o km em branco e os centavos. A regra do resultado não mudou (abaixo, "Ficou
para o Vitor"). O banco está em `migrations/2026-12-18_financeiro_desfazer_recebimento_fila.sql`. O `desfazer_lancamento` e a
assinatura nova do `receber_do_extrato` foram ao ar às 13h42 de 18/12.
Depois, o Vitor pediu também a data da parcela recebida à mão (*"Pode corrigir a data da parcela recebida à mão também"*):
o banco foi ao ar às 14h43 de 18/12 (`migrations/2026-12-18_parcela_recebida_a_mao_data.sql`).
A tela foi ao ar às 15h01 de 18/12 (#118), e a fila às 15h02, antes das 18h, a pedido do Vitor (*"Pode publicar agora"*). O
site serviu o `financeiro.html` igual à `main`, byte a byte, às 15h01, com a sintaxe validada no arquivo publicado e os testes
do Chromium repetidos contra ele (49, 40 e 44, sem falha). No ar, a `get_fila_financeiro` tem o md5 da testada.
⚠️ O financeiro não tem a trava de aba velha do painel (armadilha 31): a aba aberta antes segue com a tela de antes até o F5.
Nela, o recebimento e o "Desfazer" funcionam, porque a correção desses dois mora no banco. A fila mostra a palavra "banco" no
lugar de *"O banco já pagou o kit"* nas 11 obras dessa situação.

**A ficha:**
- **O custo fixo é o do mês da obra.** O resultado descontava a parte do custo fixo do mês aberto na tela, e não a do mês
  da obra. A 4067, de dezembro, aberta com setembro na tela, dava prejuízo de R$ 6.152,57: o custo fixo de setembro,
  R$ 61.943,17 dividido pelas 9 obras do mês (R$ 6.882,57 cada), tirado do lucro de R$ 730,00. Hoje a ficha lê o
  `get_dre_mensal` do mês da obra (a conclusão, a instalação ou o fechamento, a mesma regra do Obra a obra) e diz a conta:
  - *"Custo fixo de setembro/2026: R$ 61.943,17 dividido pelas 9 obras do mês."*;
  - sem custo fixo lançado no mês: *"O custo fixo de dezembro/2026 ainda não foi lançado (o extrato importado vai até
    06/10/2026): este resultado não desconta a parte da obra."*;
  - no mês em que o extrato para no meio (outubro, com R$ 4.000,00 lançados para 17 obras), diz que o custo fixo do resto
    do mês ainda não entrou.
- **As parcelas que não carregaram não viram "nenhuma parcela".** O Salvar mandava a lista vazia, e o banco apagava as
  parcelas não casadas com o extrato. Hoje a ficha diz *"As parcelas não carregaram"* e esconde "+ Adicionar parcela" e
  "Dividir em N vezes". O Salvar grava os valores da ficha e não mexe nas parcelas (`p_parcelas` nulo).
- **O imposto e a comissão em branco contam zero, e a ficha diz quanto seriam.** O aviso usa os parâmetros da vigência da
  obra (em 2026, 9,31% e 5%): *"O imposto e a comissão estão em branco e contam zero neste resultado. Pelos parâmetros,
  seriam R$ 1.107,89 de imposto e R$ 595,00 de comissão: R$ 1.702,89 a menos."* Ele tem o botão "Usar os parâmetros", e cada
  linha oferece "usar R$ X" e "não teve". Na análise eram 43 fichas sem imposto e 43 sem comissão.
- **A parcela recebida à mão leva a data do recebimento.** A casada com o extrato ganhava a data do movimento, mas a marcada
  no botão "✓ recebida" da ficha não ganhava data nenhuma: das 36 parcelas recebidas em 18/12, as 4 marcadas à mão (4631,
  4657, 4985 e 5042) estavam sem data, e sem a data o recebimento não aparece na linha do tempo da obra. Hoje:
  - marcar "✓ recebida" abre o campo *"Recebida em"* com a data de hoje, que a pessoa troca pelo dia em que o dinheiro entrou.
    Desmarcar tira a data, e marcar de novo volta a que estava;
  - a tela e o banco (`obra_financeiro_salvar`) recusam a data que ainda não chegou, a de antes de 2020 e a parcela recebida
    sem data, com o motivo. A exceção são as 4 de antes, que podem continuar sem data: ninguém inventa a data delas, e a
    ficha diz *"Recebida sem a data: se souber, escreva o dia em que o dinheiro entrou."*;
  - na casada, a data continua a do extrato, só para ler;
  - a aba aberta antes da publicação não manda a data, e o banco faz como antes: a data que estava fica, e a marcada nela
    fica sem data;
  - a parcela ocupa uma linha no computador, com o cabeçalho *Valor · Vencimento · Recebida em*, e duas no celular: 139 px de
    altura, eram 203.
- **O Salvar grava o km da obra que não tem km.** A trava do financeiro exige a distância (0 se é em Araçatuba), e o campo
  fica na própria ficha, no Orçamento da obra. Só o "Calcular previsto" gravava o km, então o Salvar das 13 fichas sem km
  dava *"Para salvar, preencha: distância em km"* mesmo com o km escrito. Hoje o Salvar grava o km escrito na obra sem km.
  Trocar o km de quem já tem continua no "Calcular previsto", porque muda o orçado. Sem km, a tela diz onde preencher e põe
  o cursor no campo. A 4657, uma das 4 recebidas sem data, é uma das 13.
- **Menores:**
  - "Dividir em N vezes" mantém também a parcela recebida à mão (sumia no Salvar, com a data), e o dia 31 vira o último dia
    do mês;
  - "Sugerir" usa a vigência da obra (a venda de 2025 recebia os 9,31% de 2026) e não quebra no eletroposto, que não tem
    custo operacional;
  - o vendedor que saiu e a origem desativada aparecem com "(inativo)" e não são apagados no Salvar;
  - o erro ao gravar o vendedor ou a origem não é mais coberto pelo "salvo";
  - "Calcular previsto" com a distância em branco pede o km (0 se é em Araçatuba), em vez de gravar 0 km na obra
    (armadilha 24). Depois do cálculo, a coluna "previsto" de cada linha e o resultado se atualizam.

**O extrato:**
- **O recebimento leva a parcela escolhida.** A tela mandava a parcela como `Number(uuid)`, que vira nulo, e valia a
  parcela de mesmo valor que vence primeiro, mesmo com outra escolhida na tela. Depois o `casar_na_hora` podia marcar uma
  segunda. Hoje:
  - a assinatura nova é `receber_do_extrato(p_movimento, p_obra, p_parcela_id uuid, p_criar_nova)`, e o vínculo já vai
    com a parcela;
  - o lançamento no resultado é o mesmo do `casar_na_hora`: a conta `conciliacao_conta_receita`, "conciliacao automatica"
    e a evidência (*"diferenca R$ X · Y dia(s) do vencimento · parcela escolhida"*);
  - com duas parcelas abertas de mesmo valor, a tela pede a escolha (*"— escolha a parcela —"*), como o `casar_na_hora`,
    que não adivinha no empate;
  - há a opção *"Criar uma parcela nova, já recebida"*, e a parcela de valor diferente do que entrou é avisada antes
    (*"Ela vai ficar como recebida inteira"*), também na confirmação.

  A assinatura de antes (`p_parcela bigint`) ficou para a aba aberta antes da publicação: ela chama a nova sem parcela. O
  PostgREST escolhe entre as duas pelo nome do parâmetro (armadilha 74).
- **O "Desfazer" do recebimento funciona.** Falhava em todo recebimento cuja parcela o extrato criou (31 em 18/12): a
  função apagava a parcela antes do vínculo (`extrato_rateio.parcela_id`), e o banco recusava em inglês. Hoje o vínculo sai
  primeiro, e só a parcela deste movimento é apagada. Antes, a regra por obra e valor pegava também a do outro recebimento
  de mesmo valor (a 4425 tem duas de R$ 1.000,00 criadas pelo extrato). A parcela recebida à mão não é reaberta. A tela diz
  o que aconteceu: *"Desfeito: 1 lançamento saiu do resultado, a parcela que o extrato criou foi apagada."*
- **A conta escondida sai.** Trocar a linha de obra para custo fixo (ou o contrário) deixava a conta escolhida escondida:
  a lista mostrava "— escolha —", e ela era gravada.
- **A obra só vale quando o texto acha uma.** *"maria"* ficava com a primeira Maria da lista, sem a tela dizer qual. Hoje
  vale o rótulo da lista, o contrato (*"#4767"* ou *"4767"*), o nome inteiro ou o começo do nome, sem acento. Com mais de uma,
  a linha diz *"2 obras combinam com "maria": escolha na lista qual é"* e não deixa lançar. Cada linha diz a obra
  (*"✓ MARIA APARECIDA · #4767"*) ou que aquela parte entra como custo fixo.
- **Menores:**
  - o valor *"108.39"* que a própria tela escrevia virava R$ 10.839 ao ser mexido;
  - os valores têm centavos (*"-R$ 108"* escondia os 39 centavos, e *"faltam R$ 0"* escondia R$ 0,39), e passar do valor diz
    "passou";
  - a lista não some depois de "Lançar" e de "Desfazer";
  - abrir uma conta não mostra o banco do arquivo enviado antes;
  - *"Nada foi gravado"* só aparece quando nada foi gravado;
  - o item pronto diz *"✔ 💰 Recebimento"*, e não *"✔ ❓ Definir"*.

**A fila e o resto da tela:**
- **A busca da fila sem resultado derrubava a aba** (`blocoFila` escrevia num `box` que não existe). A busca agora acha
  sem acento e pelo *"#contrato"*.
- **"Falta o custo do kit" era falso em 12 das 42 obras** (`get_fila_financeiro`). O "não teve" e a trilha sem o campo do
  kit contam como completos. O kit pago no banco com a ficha em branco aparece como *"O banco já pagou R$ X de kit: falta
  trazer para a ficha"* (situação `banco`): a lista Obra a obra lê só a ficha. No ar às 15h02 de 18/12, das 38 obras com o
  kit faltando, 11 passaram para `banco` e 27 seguem com o kit faltando. A 4067 tinha saído da fila às 14h16, com R$ 1,00
  escrito no kit, que voltou a "não teve" às 15h24 (§10).
- **A leitura que falha diz o erro.** O timeout do resumo dizia *"Sem permissão financeira"*. O das obras, do fluxo e do
  resumo dizia *"Nenhuma obra lançada"*, *"Sem movimento previsto"* e *"Nada lançado"*. Hoje cada aba diz *"Não consegui
  ler ... (o erro)"*, com "Tentar de novo".
- **Dois cliques rápidos no mês não misturam os meses.** A resposta que chegava por último ganhava: o nome do segundo mês
  ficava sobre os números do primeiro. Hoje só a leitura mais nova vale.

**Testado:**
- o banco num Postgres 16 local com as tabelas de produção: 48 de 48. As funções de antes passam 18 dos 48 e falham
  exatamente no vínculo, na assinatura, na parcela marcada em dobro e na parcela recebida à mão reaberta;
- em produção, num bloco desfeito no fim:
  - o "Desfazer" de um recebimento de verdade da 4425: 1 lançamento apagado, a parcela dele apagada e a outra de R$ 1.000,00
    ainda recebida;
  - o recebimento com a parcela escolhida, na 9ª parcela da 4950, e o "Desfazer" dele.

  Nada ficou gravado, e no ar as funções têm o md5 das testadas;
- a tela no Chromium com o supabase-js de verdade: 49 de 49 (a de antes passa 2) e a ficha 40 de 40. Da revisão da análise,
  só ficaram os defeitos abaixo;
- a data do recebimento:
  - no Postgres 16 local, 25 de 25, e os 34 testes da ficha de 18/12 de manhã seguem passando. O Salvar de antes passa 11 dos
    25 e falha exatamente na data;
  - em produção, num bloco desfeito no fim: a 4631 salva pela aba de antes fica sem data, e com a data ganha a data e o
    recebimento na linha do tempo. A data de amanhã é recusada com o motivo, e a 4914, casada, fica com a data do extrato;
  - no ar, a função tem o md5 da testada, e só a equipe logada a chama;
  - na tela, 44 de 44 no Chromium (as telas de antes passam 10), e os testes da ficha (40) e das correções (49) seguem passando.

**Ficou para o Vitor:** a regra do resultado:
- o recebimento conciliado vira receita 01.1.06 por cima da venda;
- o custo do extrato entra no mês do pagamento, e a venda, no da instalação;
- importar o extrato de 07/10 em diante;
- a alíquota, com o contador;
- a lista Obra a obra e o Desempenho, que leem só a ficha.

**No celular, desde as 19h23 de 18/12 (#120):** as tabelas largas (o Fluxo, o Desempenho, a Calculadora e os Parâmetros, até
577 px numa tela de 390) rolam de lado dentro de uma caixa (`rolarTabelas`), com a dica *"↔ arraste a tabela para o lado para
ver todas as colunas"* embaixo das que passam da tela. Antes, a página escondia o que passava da largura
(`html{overflow-x:hidden}`), e as colunas da direita não tinham como ser vistas: no Fluxo eram 14 células escondidas. Testado no
Chromium a 390 px (nenhuma célula escondida) e a 1.300 px (nada muda, nenhuma dica). Os testes do financeiro (40, 49, 44 e 30)
passaram, repetidos contra o arquivo publicado, igual à `main`.

### A busca do Obra a obra acha também a obra já lançada
Pedido do Vitor às 15h04 de 18/12 (*"Quando eu coloco o RINALDO DE CASTRO para lançar novamente no sistema não consigo filtra
ele novamente e editar os valores preenchidos"*). A busca da aba Obra a obra só procurava na lista "Ainda não lançadas". O
RINALDO (4519) foi salvo com o kit em 17/12, às 17h01, e saiu dessa lista. Depois disso ele só aparecia no Obra a obra de
novembro/2026, e a tela abre no mês de hoje. O mês da obra é o da `get_dre_obras`: a conclusão, a instalação ou o fechamento
(a conclusão dele é 06/11). A busca dizia *"Nada encontrado com esse filtro."* Nada se perdeu: a ficha estava completa no banco.
Hoje:
- a busca procura também em todas as obras. As que não estão na lista aparecem embaixo, em *"Já lançadas e fora desta
  lista"*, com o contrato e onde ficam: *"no Obra a obra de novembro/2026"*, *"deste mês, logo abaixo"*, *"obra cancelada:
  fora do Obra a obra"*, *"ainda sem ficha no financeiro"* ou *"sem data"*, e *"dispensada"* quando é o caso;
- cada uma tem "Abrir ficha" ("Lançar", na obra sem ficha). A de outro mês tem também "Ver o mês", que leva o Obra a obra ao
  mês dela e marca o cartão;
- a lista das obras é lida na primeira busca (`obras` e `obra_financeiro`, só leitura), e de novo depois de cada gravação;
- com a lista "Ainda não lançadas" vazia, a busca continua na tela (*"🔍 Buscar obra"*). Antes, o bloco inteiro sumia;
- a leitura que falha diz o erro, com "Tentar de novo".

Testado no Chromium com o supabase-js de verdade: 30 de 30. A tela de antes passa 6 e repete o *"Nada encontrado"* do RINALDO.
Os testes do financeiro seguem passando (49, 40 e 44). No ar às 15h24 de 18/12 (#119), antes das 18h, a pedido do Vitor
(*"Pode publicar agora"*). O site serviu o `financeiro.html` igual à `main`, byte a byte, às 15h24, com a sintaxe validada no
arquivo publicado e os quatro testes repetidos contra ele (30, 49, 40 e 44, sem falha).
