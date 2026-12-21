# Obras: o card, as etapas, a agenda e a vistoria

O card e as etapas, as mensagens de etapa, o cadastro rápido de manutenção, a data de instalação, o quadro e a
agenda, a vistoria, o Fast Track, o relatório da instalação, a origem do tráfego e a obra cancelada.

Veio do CLAUDE.md em 19/12, sem mudar o texto. Origem: parte do §4, Modelo de dados.

As citações do tipo "§4" e "armadilha N" são do CLAUDE.md antigo. A seção 4 do CLAUDE.md da raiz diz onde cada
parte está hoje.

## 4. Modelo de dados

### Obras
`obras` (contrato, cliente TEXTO, cliente_id, etapa_numero, trilha, valor_projeto,
distancia_km, vendedor_id, origem_lead, tipo_telhado, endereco, whatsapp_grupo_id,
optout_em, autoconsumo_remoto, projeto_enviado_em, projeto_aprovado_em, e as calculadas
inversor_kw e fast_track) · `etapas` + `etapas_historico` · `travas_historico` ·
`obra_relatorios` · `obra_nota`

⚠️ A tela grava **`cliente` (texto)**, e **desde 02/12 o `cliente_id` vem sozinho**
(Vitor: *"pode criar automático"*; `migrations/2026-12-02_clientes_das_obras.sql`). Até
então ele não vinha: os 68 clientes foram uma carga única em 06/09, e nenhuma obra criada
depois de 10/09 tinha cliente — 39 em 02/12, 25 delas no pós-venda —, o que deixou quatro
usinas ligadas e sem leitura desde outubro (armadilha 53). Hoje:
- o gatilho **`trg_obra_cliente_auto`** (BEFORE INSERT OR UPDATE, só quando
  `cliente_id` é nulo) dá o cliente na hora: o de um cadastro que já existe, se o
  **telefone é o mesmo (`fone_nucleo`) e há pelo menos uma palavra do nome em comum**
  (`cliente_da_obra_achar`); senão, um cliente novo com nome, telefone, cidade e
  aniversário da obra. **Nunca junta só pelo nome**, e o telefone sozinho também não
  basta: a manutenção da Fatima Rino (3067) usa o telefone da ELOANA (4147), e são
  pessoas diferentes. Uma falha nunca derruba a gravação da obra;
- as 39 foram feitas em 02/12 por `clientes_criar_das_obras(simular)`: 38 cadastros
  novos e a manutenção "CONFIGURAÇÃO HUAWEI - Luciana" junto com a Luciana Babetto (4973).
  As 4 usinas sem cliente ganharam o da obra.

Mesmo assim, **nunca exija `cliente_id` numa trava** nem faça `JOIN clientes`
obrigatório numa lista de trabalho: obra sem nome fica sem cliente, e o gatilho pode
falhar (vai só um aviso no log). O cadastro nasce da obra e não acompanha correção
depois: trocar o nome ou o telefone no card não muda o cliente.

⚠️ **A etapa 8 TEM mensagem — ela não mora na tabela `etapas`.**
`etapas.mensagem_wa` da 8 é **vazia** (e a `msg_curta` também), e quem lê só a tabela conclui que o dia
em que a usina liga passa em silêncio. Não passa: o `buildWA()` do
`painel.html` tem o texto próprio da 8, com o tempo de entrega — `data_fechamento` → `data_conclusao`
contra o `PRAZO_CONTRATUAL` (60 dias, **chumbado no código**). Desde 16/12 (as mensagens curtas, abaixo
em "A mensagem de etapa é curta"): *"☀️ Maria, seu sistema solar foi ativado! 🚀 / Entregamos em 50 dias,
10 dias antes do prazo do contrato. Ele já está gerando energia e reduzindo sua conta. 🌱"*. No prazo,
*"dentro do prazo do contrato"*; atrasada ou sem a data de fechamento, sem a linha da entrega. Até 16/12
começava por *"☀️ NOME COMPLETO, temos uma ótima notícia!"*, com o prazo e a entrega em linhas à parte e o
link do relatório depois da assinatura. O eletroposto tem o texto dele, que não mudou. Sai pelos **dois** caminhos da tela
(`mudarEtapa()` e `salvarForm()`), e a CELIA (4133) provou em 22/09:
`notificar-grupo` 200 às 16:40:42 (armadilha 23). Corrigido no doc em 28/09,
depois que o Vitor apontou a afirmação errada. **Antes de dizer que uma etapa
não avisa o cliente, leia o `buildWA()`, não só `etapas.mensagem_wa`.**

**Manutenção nova tem cadastro rápido** (Vitor, 05/10: o formulário de obra
"estava travando o processo"). `openFormManutencao()` pede só **nome,
endereço, telefone e quantidade de placas** e grava na trilha `manutencao`,
etapa 0 (*Solicitada*). Abre pelo "+ Nova obra" com o kanban em Manutenção e
O&M, pelo atalho "🔧 É manutenção?" no formulário de obra nova, e por
qualquer `openForm(null)` em trilha `manutencao`. "Já é cliente? Puxar
cadastro" herda grupo, potência, cidade e o **`cliente_id`** — é ele que faz o
`obras_para_nps()` não perguntar de novo a quem já respondeu — e só herda se o
nome continuar o do cadastro puxado. Tipo, agenda e instalador ficam no card
completo, que continua igual para editar. `cliente_externo` nasce `false`
como no formulário antigo: `true` jogaria a obra em *"Cliente de plano sem
contrato"* (`get_painel_planos`).

Desde 05/10 (no ar só em 16/10: ficou no branch — armadilha 36) o cadastro
rápido tem também **equipe de campo** e **data da
execução**, opcionais (Vitor: "para ter no cronograma e avisar o cliente").
Com data a obra nasce na etapa 1 (*Agendada*), entra na agenda (`get_agenda`
lê `data_instalacao`, `data_fim` e `instalador_id`; obra de mais de um dia
aparece em cada dia desde 29/10 — armadilha 45) e avisa equipe e cliente como marcar
a data no card. **Grupo não é obrigatório:** sem grupo, o aviso de
agendamento abre o WhatsApp pessoal do cliente com o texto pronto
(`abrirWhatsPessoal`, o mesmo do botão de WhatsApp do card — quem manda é a
pessoa), e o lembrete da véspera (`lembrete-instalacao`) já caía no telefone
da obra quando não há grupo.

⚠️ **Telefone de cliente é gravado sem o 55, e a Z-API precisa do DDI.** Os
da equipe, que recebem todo dia, estão **todos** com 55; os de cliente,
**nenhum** (86 de 86 obras com telefone, medido em 05/10). O `lembrete-instalacao` (v9) e o canal
pessoal da `autoleitura-aviso` (v4) mandavam o número cru — o canal pessoal
nunca teve prova de que chegava. Os dois põem o 55 desde 05/10. O painel já
fazia isso no `waPhone()`.

**Entrega do Material: 1 a 20 dias úteis** (era 1 a 15; Vitor, 14/10). O
prazo de cada etapa mora **só** em `etapas.prazo_texto` — a mensagem do grupo
(`buildWA()`) e a página do cliente (`get_acompanhamento`) leem dali; nenhum
número de dias da etapa está no código. O painel carrega as etapas **ao
abrir**: depois de mudar, F5 em todo computador — a trava de aba velha
(armadilha 31) olha código, não dado. O eletroposto tem o prazo próprio de
equipamentos (etapa 3, 5 a 15 dias úteis) e não mudou.

**A mensagem de etapa é curta desde 16/12** (a proposta das mensagens curtas, aprovada pelo Vitor em 15/12:
*"pode fazer todas as recomendações"*; `migrations/2026-12-16_mensagem_de_etapa_curta.sql`). A notícia vai na
primeira linha, com o primeiro nome (`cabecaMsg`), e o prazo e o que o cliente faz, na segunda:
*"🛒 Marta, estamos comprando os equipamentos da sua usina. / Prazo: 1 a 2 dias úteis. Por enquanto, nada para
você fazer. / Acompanhe: (link)"*. Antes começava por *"Olá NOME COMPLETO! 👋"* (em maiúsculas em 37 de 57 obras
recentes), e a notícia vinha na terceira linha, com a etapa e o prazo em duas linhas à parte. Fora o link, cada
uma passou de 237 a 262 caracteres para 145 a 203.
- os textos moram na tabela: `etapas.msg_curta` (a notícia, escrita para vir depois do nome) e `etapas.msg_acao`
  (o que fazer, ou o próximo passo). `{concessionaria}` vira o nome da concessionária da obra, ou *"concessionária
  de energia"* em branco (`nomeConc`). O prazo continua vindo de `prazo_texto`;
- empresa e igreja sem "chamar de" leem a notícia com a primeira letra maiúscula, sem nome (*"Estamos fazendo o
  projeto técnico..."*);
- a etapa sem `msg_curta` segue o texto de antes, com a `mensagem_wa`: hoje a manutenção e o eletroposto (e a 8,
  que tem texto próprio). Para encurtar uma delas, basta preencher as duas colunas;
- a página do cliente (`get_acompanhamento`) e a Isabela (`atendimento_fatos`) seguem lendo a `mensagem_wa`, que
  não mudou;
- não mudaram: a Execução com a instalação marcada (a mensagem única do agendamento), a vistoria (`cpfl_texto`,
  que sai no lugar da mensagem da etapa 7 na trilha padrão) e o eletroposto;
- aba do painel aberta antes da publicação fica com o texto de antes, e a trava de aba velha segura as mensagens
  dela até o F5 (armadilha 31).

O banco foi às 15h55 de 16/12, e o painel às 18h06 (#112). O site serviu o painel, o login e a página do cliente
iguais à `main`, byte a byte, às 18h06, com a sintaxe validada no arquivo publicado. Os testes do Chromium, repetidos
contra ele, passaram: a mensagem curta 47 de 47, a data de instalação 66 de 66, o Wi-Fi 77 de 77, a hora do aviso da
vistoria (armadilha 71) 5 de 5 e o login 34 de 34.

⚠️ **A data de instalação é gatilho, não enfeite** (TANAKA 4745, 16/10 —
armadilha 37). É ela que manda à equipe o **link do checklist** (marcar a data
no card → `avisarInstalador`), que a **cobrança das fotos** das 8h usa e que o
**DRE** usa como competência da venda (`trg_dre_from_obra`). Obra que passa da
execução sem ela fica sem link, sem cobrança e com a venda fora de todo mês —
sem erro nenhum. Desde 16/10 o card mostra **"📅 Sem data de instalação"** da
etapa 6 em diante, levar para a 7 ou além sem data pergunta antes, e data que
**já passou** é registro: ninguém recebe "agendada", e a tela oferece mandar à
equipe só o link do checklist (se o relatório ainda não foi enviado). Data fora
de 2020 a 3 anos à frente é recusada na tela e no banco (`trava_datas_obra`,
armadilha 38).

**O card não tem mais a concessionária** (Vitor, 04/12: *"esse dado não utiliza muito, pode
tirar"* e *"não precisa deixar padrão CPFL, não estou utilizando essa informação"*). O painel
parou de mandar o campo: a obra que já existe guarda o que tinha, e a obra nova nasce em
branco. ⚠️ O nome vai no texto ao cliente (*"já pedimos a vistoria da CPFL"*). Em branco, as
mensagens dizem *"concessionária de energia"* (`cpfl_texto`, `nome_concessionaria`,
`regua_texto`, o `nomeConc` do painel e o `foto-obra`), e o quadro, a agenda e a
`atendimento_fatos` mostram CPFL. Em 04/12, 108 obras tinham CPFL e uma tinha Enel (a 5109,
de São Paulo); 19 estavam em branco. Um padrão `'CPFL'` na coluna valeu das 10h49 às 12h28
de 04/12 e foi desfeito a pedido do Vitor (`migrations/2026-12-04_concessionaria_padrao_cpfl.sql`
e `..._sem_padrao.sql`); nenhuma obra nasceu dele.

### O quadro na ordem da data e a vistoria na agenda do escritório
Decisão do Vitor em 29/10 (propostas 1, 2 e 3 da página "Agenda e prioridade
das obras"); no ar em 30/10 às 18h20 (#60). Até então toda coluna do kanban seguia os dias desde o fechamento,
e na Execução a obra que começava amanhã ficava em 1º e a de hoje em 6º. Hoje,
**na trilha padrão**, cada coluna segue a data da sua etapa, e o cartão ganha um
selo com a distância em palavras (*hoje*, *amanhã*, *em 6 dias*, *venceu há 2
dias*):

| colunas | ordem | selo |
|---|---|---|
| Boas-vindas a Entrega do Material (0–5) | prazo do contrato (`PRAZO_CONTRATUAL` do fechamento), o mais apertado em cima | *contrato em 31 dias* · *vence 29/11 · 16 dias aqui* |
| Execução da Obra (6) | data de instalação; **sem data** e **instalada e parada** em cima | *sem data* · *instalada há 23 dias* · *hoje* (*dia 2 de 5*) · *amanhã* |
| Vistoria e Conexão (7) | prazo da concessionária; vencido em cima | *CPFL até 04/11* · *pedida 27/10 · faltam 6 dias*; sem a data do pedido, *vistoria sem data* |

**Vermelho é cartão parado, e vai para cima** (proposta 3): na Execução, sem
data ou com a instalação acabada há mais de `quadro_execucao_folga_dias` (1) —
o dia seguinte é do relatório, e *instalada ontem* fica amarelo; na Vistoria, o
prazo vencido; nas outras, quem está na coluna há mais tempo do que 85% das
obras levaram para sair dela. Esse limite sai de **`quadro_tempos()`**, que lê o
`etapas_historico` (últimos 180 dias, só passagem que avançou, sem a de menos de
1 hora e **sem as entradas cadastradas depois** — meia-noite UTC, do `sistema`,
de 17/03 a 03/06 — que puxavam o Contrato Fechado para 50 dias; sem elas, 5).
Coluna com menos de 8 medidas não ganha limite. Medido em 29/10: Contrato
Fechado 4,8 dias · Documentação 7,4 · Aprovação 11,8 · Compra 6,4 · Entrega
23,7 · Execução 11,0 · Vistoria 8,1. O título do selo explica o vermelho. O
"desde quando está na etapa" é a última entrada no `etapas_historico`, relida
com as obras a cada recarga; se a função falha, o quadro segue pelas datas, sem
o *N dias aqui* e sem o parado por tempo. **Sistema Ativo, manutenção e
eletroposto ficaram como eram.**

**A agenda geral** (o link do escritório, `config.agenda_token`) mostra, além
das obras (verde) e das manutenções (azul), **a vistoria da concessionária no dia
do prazo**, em laranja tracejado e sem link — é nesse dia que, se ela não veio,
alguém cobra. Só vistoria **aberta**: obra da trilha padrão na etapa 7, com prazo
(`get_agenda` → `vistorias`). Prazo que passou com a obra ainda na 7 aparece no
dia dele dizendo que venceu. **A agenda de cada equipe não mostra vistoria**
(Vitor, 29/10); a lista sai vazia. Obra de vários dias continua aparecendo no
fim de semana e no feriado.

### Vistoria pedida antes da instalação
Decisão do Vitor em 05/11 (`migrations/2026-11-05_vistoria_antes_da_instalacao.sql`
e `..._etapa.sql`); no ar em 05/11: o texto, a agenda e as quatro obras de volta à
Execução às 11h27, o `foto-obra` v17 às 11h30, o painel e a agenda às 18h07 (#63) e o
gatilho às 18h08. O Vitor passou a pedir a vistoria da CPFL **antes** de a obra
começar, para os 5 dias úteis da concessionária correrem junto com a instalação.
Preencher a data da vistoria no card levava a obra para a Vistoria (`trg_cpfl`) e o
cliente lia *"Sua instalação foi concluída"*: em 05/11, das 10:44 às 10:48, **quatro**
clientes leram isso com a instalação marcada para dali a 4 a 6 dias — DOLORES (4914),
Gledson (4903), Renan (4889) e Marcelo (4966). As quatro voltaram para a Execução no
mesmo dia, sem mensagem (na linha do tempo: *"claude, a pedido do Vitor (05/11)"*). Hoje:

- **"instalação por fazer"** é `instalacao_pendente(relatório, instalação, término)`:
  o relatório do instalador não saiu e o último dia marcado é hoje ou depois
  (Brasília). **Sem data de instalação não dá para saber** (`false`): o painel
  pergunta *"A instalação já foi feita?"* antes de salvar a data da vistoria, porque
  aí o texto diz que a instalação foi concluída;
- a **`cpfl_texto`** escolhe o texto curto que o Vitor aprovou (21/12): *"📋 Maria, já
  pedimos a vistoria da CPFL! 🔧 Instalação: 23/12 (segunda) · 🔌 Vistoria e troca do
  medidor: até 30/12 (segunda) · Pedimos antes da instalação para ganhar tempo... Com o
  medidor trocado, você liga seu sistema e ele começa a gerar energia. 💚"*.
  Devolve `instalacao_pendente` e `prazo_antes_da_instalacao` (o prazo vence antes de
  a instalação acabar: o painel pergunta antes de mandar). As outras 20 obras com
  vistoria leram o texto de antes, byte a byte;
- o **`trg_cpfl`** não leva mais a obra para a 7 com a instalação por fazer: ela fica
  na Execução até o **relatório do instalador**, que a leva para a Vistoria (o
  `foto-obra` lembra o prazo: *"A vistoria da CPFL já foi pedida: a troca do
  medidor deve acontecer até 12/11 (quinta)"*; com ⏱️ até a v19). Arrastar para a Vistoria antes do
  relatório pergunta antes; quem confirma leva, e o cliente lê o texto de antes da
  instalação;
- o **painel** manda o aviso com a obra ainda na Execução (o mesmo `avisarCpfl`), e o
  📣 oferece *"📋 Vistoria pedida antes da instalação"* enquanto o cliente não leu;
- a **agenda do escritório** mostra a vistoria no dia do prazo também com a obra na
  Execução (*"antes da instalação (09/11)"*);
- **o campo da data no card** aparece da Execução em diante e, desde 14/12, também antes
  dela quando a instalação já está marcada ou a vistoria já tem data (Vitor: *"não encontrei
  a parte para colocar a data da solicitação"*). O pedido do Wilson Neves (5034) foi feito em
  11/12 com a obra na Entrega do Material, e a data só entrou em 14/12, depois de a obra ir
  para a Execução. Na Compra e na Entrega sem instalação marcada, no lugar do campo fica uma
  linha dizendo para marcar a instalação, e marcar a data da instalação (ou escolher a
  Execução) no card faz o campo aparecer na hora. Nas etapas do começo, nada (o card limpo de
  22/09). A data salva com a instalação marcada deixa a obra na etapa em que está e manda o
  texto da vistoria pedida antes da instalação; o banco, a agenda e o 📣 já aceitavam isso em
  qualquer etapa antes da Vistoria. **No ar às 18h09 de 14/12** (#98): o site serviu o painel
  igual à `main`, byte a byte, com a sintaxe validada no arquivo publicado. Os testes do
  Chromium (a vistoria, 28 de 28; o geral, 16; a trava, 9; o card, 22; o Fast Track, 34)
  passaram no arquivo do commit, que é o mesmo publicado, e não foram repetidos contra o site:
  a sessão trocou de máquina antes da publicação, e os testes ficaram na anterior.

⚠️ O gatilho e o painel sobem **juntos** (painel primeiro): com o gatilho novo e o
painel velho, a obra que fica na 6 não recebe aviso nenhum e a tela diz "Obra salva ✓"
(provado no Chromium contra o painel de antes). ⚠️ A CPFL pode vir em qualquer dos 5
dias úteis, inclusive antes da instalação — é o risco que o Vitor escolheu; o texto
diz as duas datas.

### Fast Track: comprar junto com o pedido ou depois da aprovação
Decisão do Vitor em 02/12 (*"tem carta branca"*; `migrations/2026-12-02_fast_track.sql`).
No ar em 02/12: o banco às 18h09, a tela depois das 18h. A regra, nas palavras dele: com
**inversor de até 7,5 kW e a energia ficando no próprio imóvel** (autoconsumo local),
*"a gente já compra o material e já entra com o projeto"*; fora disso, **a compra só
depois da aprovação** da concessionária. "Fast Track" é o art. 73-A, III da REN 1.000
(REN 1.098/2024), não a Lei 14.300.

- **A potência sai da descrição do inversor** que já se escreve no card.
  `inversor_kw_da_descricao()` lê "1x HUAWEI 5kW" = 5, "2x HUAWEI 10kW" = 20 e
  "3x MICRO HOYMILES 2kW" = 6. A bateria não conta ("1x GOODWE 6kW + 5kW de Bateria" =
  6). Descrição sem potência legível ("3x micro Hoymiles", "Inversor 5000W",
  "SUN2000-5KTL") deixa o Fast Track **em aberto**, nunca "sim". O painel faz a mesma
  conta (`inversorKw`), conferida contra o banco em 74 descrições, sem diferença.
- **A equipe só marca o autoconsumo remoto** (`obras.autoconsumo_remoto`), no bloco
  **"📄 Projeto na concessionária"** do card. `obras.fast_track` (true, false ou nulo) e
  `obras.inversor_kw` são **colunas calculadas**: não se gravam, e a tela não as manda.
- **O envio do projeto se anota sozinho** (`projeto_enviado_em`) quando a obra entra em
  "Aprovação na Concessionária", ou na compra no Fast Track. **A aprovação, a equipe
  preenche** (`projeto_aprovado_em`), porque é ela que conta ao cliente (Vitor). **Nenhuma
  mensagem nova**: o "projeto enviado, em análise" continua sendo a da etapa 3.
- **A trava:** sem Fast Track (ou sem saber) e sem a data da aprovação, a obra **não
  entra na Compra do Material nem depois**, por nenhum caminho (quadro, card,
  "Avançar ▶"). Quem recusa é o gatilho **`trg_trava_compra`**. A tela diz antes, com o
  motivo, e oferece abrir o card na data da aprovação. Vale só na trilha padrão e só na
  passagem de antes da 4 para a 4 ou depois. Não afeta a obra que já passou da compra, a
  obra nova cadastrada já adiante, nem a volta de etapa. As duas datas passam pela
  trava de data impossível.
- **No quadro**, até a compra, o cartão diz *"⏩ Fast Track: pode comprar"*, *"🔒 Compra
  após aprovação"* (na Aprovação, com *"· em análise há 5d"*), *"✅ Projeto aprovado
  01/12"* ou *"❔ Fast Track? falta a potência"*. A lista (Cartões) mostra o mesmo.

Medido em 02/12, na trilha padrão: 78 obras são Fast Track, 12 não e 5 ficam em aberto.
Nenhuma estava antes da compra, então a trava começa a valer nas obras novas. O bloco
**"O que está travando esta obra?"** do card (a trava "aguardando concessionária" e as
outras) **saiu em 04/12** (Vitor: *"não estamos utilizando"*). As 3 travas da história são
da 4686, de 27/07 a 09/09, e nenhuma obra estava travada. O card não grava mais `trava` nem
`trava_obs`. As colunas e o `travas_historico` ficam, e a tarja e o chip "Travadas" só
aparecem se alguma obra tiver trava. Nada a ligava ao Fast Track.

⚠️ Coluna calculada ainda não existe no `NEW` de um gatilho `BEFORE`: o `trg_trava_compra`
refaz a conta da descrição. E, se a leitura da descrição mudar, as colunas calculadas das
obras antigas só se refazem quando a linha for alterada.

### A data de instalação leva a obra para a Execução, com uma mensagem só
Pedido do Vitor em 15/12 (*"quando a gente já marca a data de instalação da equipe, eu queria que já
automaticamente já avançasse para a parte de execução de obra ... e já mandasse uma mensagem só"*). Até então
eram dois movimentos no card e duas mensagens longas ao cliente: a da etapa 6 (*"A instalação dos painéis e
inversor está em andamento no seu imóvel!"*, *"Prazo: 1 a 7 dias úteis"*) e a do agendamento. Desde 15/10, 26
de 36 obras receberam as duas; em 14, com menos de 10 minutos entre uma e outra (sete na manhã de 14/12, das
8h52 às 9h11). Muda só o `painel.html` e o `cliente.html`; o banco não mudou. **No ar às 12h58 de 15/12** (#99),
antes das 18h, a pedido do Vitor (*"Pode publicar AGORA"*). O site serviu os dois arquivos iguais à `main`, byte a
byte, às 12h59, com a sintaxe validada no arquivo publicado e o teste do Chromium repetido contra ele (66 de 66). A
aba do painel aberta antes disso mostra a faixa vermelha e segura as mensagens até o F5 (armadilha 31), mas grava:
a data salva nela não leva a obra para a Execução.

- **Marcar a data de instalação (hoje ou depois) no card de uma obra da trilha padrão que ainda não chegou à
  Execução** grava a obra na Execução (6) no mesmo salvar (`agendaLevaExecucao`). O cliente recebe **uma**
  mensagem (`msgAgendaExecucao`): *"📅 Maria, sua instalação está agendada! / Data: 28/12/2026 / 📍 Local: ...
  / 🔨 Com a data marcada, sua obra entrou na etapa Execução da Obra. Um dia antes enviamos um lembrete com tudo
  que precisa ficar liberado no local. 😉 / Se essa data não for boa para você, é só nos avisar por aqui. /
  Acompanhe sua obra em tempo real neste link: ..."*. A tela pergunta antes, como o agendamento perguntava, e
  sem grupo abre o WhatsApp pessoal com o texto. A equipe recebe o aviso de sempre. Embaixo do campo da data, o
  card diz o que vai acontecer ao salvar (`agendaPrevia`). Desde a noite de 15/12 o texto é o curto, com a pergunta
  do Wi-Fi (*"📅 Maria, sua instalação: segunda, 28/12"*; próxima seção).
- **A trava da compra continua valendo:** sem Fast Track e sem a data da aprovação, a data é salva, a obra fica
  onde está, o cliente recebe o aviso da data de antes e a tela diz por que a obra não foi. É o caso da 4950 em
  15/12: na Aprovação, sem Fast Track (18 kW), com a instalação marcada para 17/12.
- **A remarcação** que leva a obra para a Execução manda só a mensagem da nova data. **A data que já passou**
  continua sendo registro: não leva a obra e não avisa o cliente. **A etapa escolhida para trás** no mesmo salvar
  não é empurrada para a Execução. **A obra nova** e **a manutenção** ficam como eram.
- **Na Execução com a instalação marcada e por fazer, a mensagem da etapa é a mensagem única**
  (`agendaNaExecucao`), por qualquer caminho: arrastar no quadro (ou o "Avançar ▶") uma obra que já tem a data,
  escolher a Execução no card, o 📣 (um botão, *"📅 Instalação agendada para 28/12/2026 · Execução da Obra"*, no
  lugar dos dois de antes) e o WhatsApp pessoal. Sem data, ou com ela passada, segue o texto da etapa de sempre.
- **Levar para a Execução sem data**, no quadro ou no card, pergunta antes: *"... ainda não tem data de
  instalação. Marque a data no card: a obra vai sozinha para a Execução e o cliente recebe uma mensagem só, com a
  data. Levar para a Execução mesmo assim, sem data?"*. Desistir abre o card na data.
- A data e a vistoria no mesmo salvar mandam duas mensagens, nesta ordem: a única e a da vistoria pedida antes da
  instalação. Antes, a da vistoria saía primeiro.
- **O 📦 da entrega do material** continua no cartão da Execução enquanto a entrega e a instalação estão por vir;
  a entrega que já passou não aparece na Execução, como antes.
- **A página do cliente**, na Execução com a instalação por vir, mostra *"📅 Instalação agendada para 28/12/2026
  (segunda-feira)"* no lugar do *"Prazo: 1 a 7 dias úteis"*. Com a data passada, o prazo de sempre.

**Testado no Chromium** com o supabase-js de verdade (o arquivo do jsDelivr) e um Supabase de mentira, sem tocar
em produção: 66 de 66 conferências em 21 cenários (os de cima, a aba velha guardando a mensagem única para o 📣, a
trava da compra no quadro, o campo da vistoria aparecendo com a data e a página do cliente). Contra o painel de
antes, 37 de 66: falham só os comportamentos que mudaram, e o cenário da data com a Execução no mesmo salvar
reproduz as duas mensagens.

### O relatório da instalação em 5 mensagens
Item da proposta das mensagens curtas, aprovada pelo Vitor em 15/12 (*"pode fazer todas as recomendações"*). Em 16/12 ele
lembrou: *"está enviando bastante fotos"*. No ar às 08h13 de 16/12 (`foto-obra` v20).

Até a v19, o relatório que o instalador manda chegava ao grupo do cliente em até 11 mensagens, no mesmo minuto:
- a abertura, com o nome completo e o contrato (*"☀️ Instalação concluída — NOME COMPLETO #5049"*);
- até 8 fotos, cortadas pela ordem do item. Com 16 fotos dos módulos, o 5034 (14/12) recebeu 8 fotos dos módulos e
  nenhuma do inversor;
- o *"📄 Relatório oficial da instalação"*, com a etapa, o prazo e o link de acompanhamento;
- o pedido do OK do termo, à parte.

O 5049 recebeu 10 mensagens em 16/12, às 07h40. Hoje são 5:
1. a abertura com o nome, que vem da `obra_chamar`, como nas outras mensagens: *"☀️ Celia, sua instalação está pronta!
   Veja algumas fotos 👇"*. Empresa sem "chamar de" lê *"Sua instalação está pronta!"*. Na manutenção: *"🔧 ..., a
   manutenção do seu sistema está concluída!"*;
2. a 4. três fotos: 2 dos módulos e 1 do inversor (no eletroposto, 2 do carport e 1 do eletroposto). Faltando um dos
   dois itens, completa com o outro. Sem nenhum dos dois, ou na manutenção, vão as 3 primeiras fotos;
5. *"📄 O relatório tem as 23 fotos, o vídeo e o termo de conclusão:"*, com o link. Embaixo vão duas linhas:
   - o pedido do OK, só com o termo por assinar: *"Está tudo certo? Responda OK e registramos a sua aprovação."*;
   - o próximo passo, só quando a obra avançou agora: *"Próximo passo: pedir a vistoria da CPFL. Avisamos aqui com a
     data."* Com a vistoria pedida antes da instalação, vai o lembrete do prazo de sempre (*"A vistoria da CPFL já foi
     pedida: a troca do medidor deve acontecer até 18/12 (sexta)."*). Na manutenção não há próximo passo.

O que não mudou: a trava do envio único, a etapa de destino pela trilha, o aviso ao grupo da equipe (a ficha e 4 fotos) e
a página do instalador. A janela do OK (`aceite_pedido_em`) agora abre se a Z-API aceitou a mensagem do link; antes,
abria com o pedido do OK, que era outra mensagem. A resposta da função ganhou `mensagens` e `relatorio_ok`.
⚠️ O link de acompanhamento (`cliente.html`) saiu do relatório, como na proposta: ele vai em toda mensagem de etapa. A
versão curta da mensagem da vistoria, que sai nas 48 h depois do relatório (`cpfl_texto`), também não traz o link.

**Testado** no Node, com o banco e a Z-API de mentira: 16 situações e 55 conferências. Entraram termo assinado ou não,
vistoria pedida (com prazo e vencida), obra já na Vistoria, manutenção, eletroposto, sem nome, só vídeo e uma foto só.
Entraram também a Z-API recusando a abertura ou a mensagem do link, e o relatório já enviado. A v19 falha em 29
conferências, exatamente no que mudou, e reproduz as 11 mensagens. No ar, o que foi enviado é igual ao repositório, e o
link errado leva 403.

**Não testado:** um relatório de verdade. O próximo deve ser o da 4067, que tinha 34 fotos subidas na manhã de 16/12 e
o relatório por mandar.

### O anúncio do tráfego pago: Meta ou Google
Recomendação aprovada pelo Vitor na noite de 18/12 (*"Já tem as aprovações das suas recomendações"*), da conversa de 04/12
sobre o tráfego pago (§10). Pela planilha dos leads da IA, o Google converte cerca de 3 vezes mais que o Meta, e o card não
dizia qual dos dois trouxe o cliente. No ar às 19h42 de 18/12 (#121).
- Com a origem "Tráfego pago", o card pergunta *"Qual anúncio trouxe o cliente?"* (Meta, com Instagram e Facebook, ou
  Google), gravado em `obras.origem_detalhe` (`meta` ou `google`). Com outra origem, o campo some e o anúncio sai.
- É obrigatório no card novo e no card que passa a ser tráfego agora. O card antigo de tráfego sem a informação salva como
  antes: nem sempre se sabe qual foi. Um valor fora da lista continua aparecendo e não se perde no salvar. O "Puxar cadastro"
  copia o anúncio junto com a origem.
- As 25 vendas do tráfego que a planilha achou pelo telefone ganharam o anúncio do primeiro contato
  (`migrations/2026-12-18_origem_trafego_meta_google.sql`): 16 do Meta (R$ 221.600) e 9 do Google (R$ 146.490). Ficaram sem
  as 7 que a planilha não achou (4205, 4274, 4459, 4571, 4875, 4985 e 5172, R$ 117.240): quem sabe é o vendedor de cada uma.
  **Em 21/12 o Vitor respondeu as 7:** 4205 do Google; 4875, 4274 e 5172 do Meta; e 4985, 4459 e 4571 eram indicação, e a
  origem passou de tráfego para indicação (gravado pelo banco, com a trava de só mexer em tráfego sem anúncio). Conferido
  depois: as 29 obras de tráfego têm o anúncio, 19 do Meta (R$ 263.490) e 10 do Google (R$ 180.490).
- Só a tela grava: o banco não exige o campo. A `get_metricas_origem` ainda junta Meta e Google numa linha só, "Tráfego pago".
- Testado no Chromium com o supabase-js de verdade: 23 de 23 (o card novo e o antigo, a troca de origem, o valor fora da
  lista). O painel da `main` não tem o campo. Os testes atuais do painel passaram (47, 66, 77, 5 e 34), e o site serviu o
  painel igual à `main`, com a sintaxe validada e os testes repetidos contra o arquivo publicado.

### Obra cancelada: sai de tudo, não se apaga
Cliente que desistiu **se cancela, não se exclui** (23/10, BARBARA EDEN BINE 4756 —
o Vitor pediu "excluir do sistema"). Excluir não dava e não devia: a obra tinha
dois movimentos do extrato ligados (**R$ 2.615,05** que entraram da BMP em 14/09 e
**R$ 108,39** da ART), e `extrato_rateio.obra_id` não deixa apagar a obra; forçando,
iriam as 82 mensagens do grupo — com a negociação do cancelamento ainda aberta — e
o vínculo do dinheiro que pode ter de voltar para a financeira (armadilha 40).

`obras.cancelada_em` / `cancelada_motivo` / `cancelada_por` guardam o estado de
hoje; **`obra_cancelamentos`** guarda cada cancelamento e cada "desfazer" e não se
apaga (é ele que a `linha_do_tempo` mostra). Quem grava é **`obra_cancelar(obra,
motivo, simular)`** e **`obra_cancelar_desfazer(obra, motivo, simular)`** — só admin
(o mesmo de excluir), simular por padrão, motivo obrigatório. Obra **entregue**
(última etapa da trilha) é recusada. A tela é o botão **"Cliente desistiu — cancelar
esta obra"** no card (linha de admin); ela simula, mostra o que sai e o que fica, e
só então grava.

O que a obra cancelada **deixa**: o quadro e a TV (no painel ela vai para o chip
**"✖ Canceladas"**, e o card abre **só para ler**, com a faixa de quando e por quê),
as métricas de venda e o DRE da venda (`sincroniza_dre_obra` apaga o lançamento de
origem `obra`; desfazer devolve), o alerta de prazo, a fila e as conferências do
financeiro, o Início, os relatórios pendentes, a agenda, o lembrete da véspera, a
cobrança das fotos, as travas e o **link do instalador** (passa a dizer "link
inválido"). O painel também **recusa mensagem para o grupo de obra cancelada**
(última porta, no `invoke` das funções — que só passou a valer em 27/10, armadilha 43).
**Desde 05/12 a recusa mora também no servidor**, e vale para toda tela: a reserva do envio
(`envio_grupo_reservar`, armadilha 46) pergunta à `grupo_cancelado_bloqueio(grupo)` e recusa o
grupo cujas obras estão **todas** canceladas (a obra que segue ativa no mesmo grupo continua
mandando). O `notificar-grupo` (v18) devolve *"Esta obra foi cancelada em 23/10. A mensagem não
foi para o grupo."* O pós-venda e a página do relatório mandavam por cima
(`migrations/2026-12-05_envio_recusa_obra_cancelada.sql`).

O que **fica de propósito**: o grupo e a escada da Isabela (se a cliente escrever no
meio da negociação, alguém é avisado), o dinheiro do extrato e a conciliação (a
**devolução tem de ser classificada na mesma obra** — o financeiro continua listando
a obra cancelada), o histórico de etapas e a ficha. `obras.status` continua o da
etapa (o `fn_status_auto` o reescreve); quem quer saber se está cancelada lê
`cancelada_em` — a lista de clientes (`get_clientes_acervo`) já devolve "Cancelada".

⚠️ **Função nova que lista obra para trabalho, contagem ou mensagem tem de pular
`cancelada_em`.** São 19 hoje (ver a migração `2026-10-23_obra_cancelada.sql`); o
`status <> 'Cancelado'` que três delas tinham **nunca funcionou** — o check de
`obras.status` não aceita esse valor.
