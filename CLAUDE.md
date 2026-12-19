# CLAUDE.md — SaaS Polaris Energia Solar

Leia este arquivo inteiro antes de qualquer tarefa.

---

## 1. O que é

Sistema interno da **Polaris Energia Solar** (Araçatuba/SP), empresa de
instalação de energia solar com ~20 pessoas. Cobre o ciclo todo:

1. **Obras** — kanban de 8 etapas, da venda à usina ligada
2. **Financeiro** — orçado x realizado por obra, conciliação bancária, DRE
3. **Pós-venda** — monitoramento de 56 usinas e régua de mensagens no WhatsApp
4. **Indicações** — programa de indicação de clientes

Responsável pelo pós-venda: **Lívia de Paula**. Quem decide: **Vitor**.

---

## 2. Onde as coisas vivem

| O quê | Onde |
|---|---|
| Banco | Supabase, projeto `dakubhcgohiwzyqiegqf` |
| Código | GitHub `vitorhenriquepc/polaris-obras`, branch `main` |
| Sites | `obras.polarisenergiasolar.com` |
| WhatsApp | Z-API, instância POS-VENDA |
| Monitoramento | SolarView (API) |

Páginas (HTML puro, sem framework, um arquivo cada):

- `painel.html` — kanban, card da obra, relatórios, linha do tempo
- `financeiro.html` — ficha, parcelas, extrato, DRE
- `posvenda.html` — **Hoje** (o que precisa de alguém), clientes, usinas, planos, automações (régua, Isabela)
- `relatorio.html` — relatório público da obra

---

## 3. Regras que não se quebram

### 3.1 A IA escreve o tom, nunca os números
Números vêm do banco. Existe conferência que acusa número inventado. Se
precisar de um valor, busque — nunca estime.

### 3.2 Simular antes de gravar
Toda rotina em lote tem modo `simular`. Use primeiro, mostre, só então grave.
Já evitou: vínculo de usina no cliente errado, mensagem com mês trocado,
marco de retorno inconsistente.

### 3.3 Validar sintaxe antes de publicar
Depois de editar HTML, baixe o arquivo publicado e valide o JavaScript antes
de dizer que está pronto. Já quebramos a página por escape de aspas.

### 3.4 Nunca pedir credencial pelo chat
Tokens ficam em variáveis de ambiente do Supabase ou na tabela `config`.

### 3.5 Nada sai para o cliente sem aprovação humana
Mensagem de IA entra na régua como `aguardando`. A Lívia aprova. Sai às 17h.
**Exceção de horário, não de aprovação:** o resumo do mês do cliente modelo
sai às **9h** (decisão do Vitor, 29/09) — também só depois de aprovado.

### 3.6 Não apagar histórico
Anotação e linha do tempo se corrigem, não se apagam.

---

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
- a **`cpfl_texto`** escolhe o texto que o Vitor aprovou: *"📋 Dolores, já pedimos a
  vistoria da CPFL! Para ganhar tempo, fizemos o pedido antes da instalação... 🔧
  Instalação: 09/11 (segunda) · 🔌 Vistoria e troca do medidor: até 12/11 (quinta)"*.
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

### A rede Wi-Fi da obra, perguntada no agendamento
Pedido do Vitor em 15/12 (*"tem alguns Wi-Fi que tem caractere especial no nome, que a gente não consegue conectar o
inversor ... quando a gente marcasse a instalação ... já perguntasse a respeito do Wi-Fi"*), junto com o pedido de
mensagens mais curtas (§10). A proposta (https://claude.ai/artifact/Q26oE7UM8HuF6iUgd6hRjC) foi aprovada no mesmo
dia: *"pode fazer todas as recomendações"* e, depois dos textos com obras de verdade, *"pode seguir isso"*. Banco em
`migrations/2026-12-15_wifi_da_obra*.sql` (partes 1 a 7 e `_liga`), a edge function nova `wifi-resposta` (v5), a
véspera (`lembrete-instalacao` v12), a lista das 8h (`alerta-pendencias` v14), o painel, a aba Hoje e a página do
instalador. O banco e as três funções foram ao ar na tarde de 15/12. As telas foram às 18h01 (#100): o site serviu
o painel, a aba Hoje e a página do instalador iguais à `main`, byte a byte, com a sintaxe validada no arquivo
publicado e os testes do Chromium repetidos contra ele (56 de 56 e 66 de 66). A parte 7 e a `wifi-resposta` v4 e
v5 vieram às 18h05 e 18h11, depois das primeiras respostas de verdade (abaixo), e o painel de novo às 18h17 (#101),
só com a linha do aviso do Wi-Fi na lista de quem recebe o quê (conferido igual, com os mesmos testes).

⚠️ **Desde a noite de 15/12 a pergunta pede a rede e a senha, e quem conduz é a pós-venda** (próxima seção). A
explicação automática ao cliente e o aviso da senha, descritos abaixo, pararam às 18h47 de 15/12.

- **A pergunta vai no agendamento.** A mensagem da instalação marcada (`msgAgendaExecucao`) e a da remarcação
  ficaram curtas, com a notícia na primeira linha e o primeiro nome (*"📅 Maria, sua instalação: segunda,
  28/12"*). Enquanto a rede não foi conferida, levavam *"📶 Qual é o nome da rede Wi-Fi da casa? Responda só o
  nome, do jeito que aparece no celular. É por ela que a usina manda a geração."*; desde a noite de 15/12, o pedido
  da rede e da senha (próxima seção). A manutenção não pergunta. O 📣 oferecia *"📶 Perguntar o nome do Wi-Fi"*
  (*"(de novo)"*, se já perguntou) enquanto a instalação está por vir e o relatório por mandar. O nome vem do
  "chamar de" do cadastro ou do primeiro nome, só em residencial e rural (`obra_chamar` no banco, `primeiroNome` no
  painel: "MARTA" vira "Marta").
- **A pergunta abre quando a cópia volta do grupo**, não no envio (armadilha 47). O gatilho `trg_wifi_mensagem`
  (em `mensagens_recebidas`) vê a nossa mensagem com a marca `config.wifi_pergunta_marca` (*"Responda só o
  nome"*; desde a noite de 15/12, também *"o nome da rede e a senha"*) e grava `obra_wifi.pedido_em`. **Mudou o
  texto da pergunta, mude a marca.** Com a pergunta aberta, cada texto do cliente no grupo chama a `wifi-resposta`
  (chave `wifi_resposta_ativa`), até a rede ser conferida, a instalação passar ou o relatório sair. A gravação da
  mensagem nunca depende disso.
- **A `wifi-resposta` lê a resposta com a IA do dia a dia** (`ia_modelo`, formato fechado). Ela tira só o nome
  da rede, que tem de estar escrito nas mensagens, letra por letra: a IA não inventa nem corrige. A senha já chega
  escondida (`mascara_credencial`) e nunca é gravada. A IA também diz se o cliente falou que não há internet no
  local, se pediu para a gente ligar e se a mensagem traz outro assunto. Desde a v4 (parte 7) ela lê a conversa
  desde a pergunta, uma mensagem por linha, com quem escreveu (a nossa mensagem, a equipe, o cliente) e o texto
  entre « e » (`wifi_contexto` → `conversa`), mas o nome só vale se estiver numa mensagem de texto do cliente: o
  que só nós escrevemos (o exemplo de nome que a explicação sugere) não conta. Até a v3 iam só as linhas do cliente, e
  a resposta do 5172, um nome de pessoa, foi lida como o cabeçalho da mensagem.
- **A conferência é pela marca do inversor**, lida da descrição do card (`inversor_marcas`), numa regra só
  (`wifi_conferir`; o card pergunta a ela enquanto se digita). Em toda marca, o nome não serve com acento, ç,
  emoji ou símbolo, com mais de 32 bytes, ou se parece a rede de 5 GHz (as seis marcas que instalamos só conectam
  em 2,4 GHz). Na Growatt, na Hoymiles e sem a marca lida, também não serve com espaço, hífen ou sublinhado (a
  regra mais rígida); nas outras, o espaço é "atenção". Sem a marca, o texto ao cliente diz *"pode não
  conectar"*, sem afirmar (parte 4).
- **A senha também, em quatro casos** (Vitor, 15/12: *"o Growatt, eu descobri que a senha, se tiver caractere
  especial, não funciona também ... num teste no campo"*). Growatt, Solis, GoodWe e a marca não lida têm
  `regra_senha`: a senha também tem de ser só letras e números. Até a noite de 15/12 ninguém pedia a senha: o
  texto só avisava.
- **O que saía depois da resposta, até a v5** (desde a v6, o cliente ganha só um ✅: próxima seção):
  - **serve:** um ✅ na mensagem do cliente, e mais nada no grupo. Com `regra_senha`, no lugar do ✅ vai, uma vez
    (`senha_avisada_em`), *"✅ Juliano, a rede «X» serve para o inversor. Só um cuidado: a senha também precisa
    ser só letras e números. Se a sua tiver símbolo (@, #, !, -), troque antes da instalação ou avise aqui que a
    gente ajuda. Não precisa mandar a senha."* (`wifi_texto_senha`);
  - **não serve:** a explicação vai sozinha no grupo, em cima da mensagem do cliente (`wifi_texto_cliente`: o
    que o nome tem, um nome que serve e *"responda só o nome da rede nova, ou 1 que a gente liga"*), e o vendedor
    (no privado) e a pós-venda (no grupo do pós-venda, tipo `wifi`) são avisados;
  - **"não tem internet" e "me liga" (o *1*):** só a equipe;
  - **em dúvida** (desde a v4, parte 7): um nome escrito pelo cliente, com confiança de 4 a 6, vai só para a
    equipe, uma vez por nome (`obra_wifi_evento` `conferir`): *"📶 Wi-Fi para conferir: ... O cliente respondeu
    «…», e não tenho certeza de que é o nome da rede. Se for, escreva no card (📶 Rede Wi-Fi do local): o
    card diz na hora se serve para o inversor. Se não for, pergunte de novo pelo 📣."* Nada vai ao cliente. Fica em
    dúvida: só o nome da operadora ("Vivo"); dois textos seguidos sem dizer qual é a rede, porque o outro pode ser
    a senha mandada sem a palavra "senha"; um nome que pode responder a outra pergunta da equipe. Até a v3, abaixo
    de 7 nada acontecia.

  O ✅, o aviso da senha e a explicação vão em cima da mensagem do cliente que tem o nome, e não da última (v4): o
  cliente pode mandar o nome e, depois, *"este é o nome do Wi-Fi"*.

  **A explicação e o aviso da senha eram exceção à regra 3.5** (Vitor, 15/12): texto fixo montado no banco e chave
  própria, `wifi_aviso_auto_ativo`, ligada às 17h35 e desligada às 18h47 de 15/12. Desligada, só a equipe era
  avisada, e o aviso dizia que a explicação não saiu. O *1* não vira nota da pesquisa de satisfação: a pergunta vai
  antes da instalação, a pesquisa só depois da ativação, e o grupo dividido com uma obra ativa fica com a obra em
  andamento (`obra_do_grupo`).
- **A resposta tratada sai da escada da Isabela.** A mensagem com o nome (ou com "não tem internet" ou "me
  liga") que não traz outro assunto ganha `metodo = 'wifi'` (`wifi_resposta_tratada`), e o
  `atendimento_candidatos` não a conta. Sem isso, quem só mandou o nome da rede viraria "cliente esperando" e, à
  noite, leria o aviso de horário. A que traz outro assunto segue com a escada.
- **No card** (trilha padrão), o campo *"📶 Rede Wi-Fi do local"* mostra o que o cliente mandou, quando e a
  conferência. Salvar grava pela `obra_wifi_definir`: a equipe pode escrever o nome que soube por telefone. O
  aviso de agendamento à equipe leva a linha da rede (`wifiLinhaEquipe`, a mesma da `wifi_linha_equipe`). Desde a
  noite de 15/12 o card tem também a senha (próxima seção).
- **Na véspera** (`lembrete-instalacao` v12, pela `lembrete_dados` e a `wifi_vespera`): até a noite de 15/12, com a
  rede conferida, o lembrete pedia para ter a senha à mão (com `regra_senha`, a linha 🔑 da senha) e, sem o nome,
  pedia de novo; a marca reabre a pergunta. Desde então, quem decide é a conferência da pós-venda (próxima seção). A
  "Agenda de amanhã" da equipe diz a rede.
- **A lista das 8h e a aba Hoje** (`pendencias_posvenda` → `wifi`): a instalação dos próximos
  `wifi_aviso_dias_antes` (3) dias com a rede não conferida (desde a noite de 15/12, sem a conferência da rede e da
  senha pela pós-venda), para a pós-venda ligar. Não vai lembrete automático ao cliente.
- **O instalador responde** na página dele *"Conectou o inversor no Wi-Fi? Sim / Não"*, o porquê (nome com
  símbolo, 5 GHz, sinal fraco, senha errada, cliente ausente, sem internet, outro) e o sinal ao lado do inversor
  (`instalador_wifi`, sem login; a conferência das 7h30 cobra o acesso do anon, armadilha 26). Não segura o
  relatório. É daí que vai sair, em 2 meses, quantas voltas o Wi-Fi custa.
- Tudo fica em **`obra_wifi`** (uma linha por obra) e **`obra_wifi_hist`** (cada passo; regra 3.6). É tabela à
  parte, e não colunas em `obras`, porque a trava de campos obrigatórios (`trava_campos_obra`) recusaria a
  gravação nas obras com o card incompleto (4420, 4483, 4563).
- **As 8 obras agendadas antes de 15/12** receberam a pergunta sozinha às 17h35 de 15/12 (Vitor: *"pode seguir
  isso"*): 4950 (instalação em 17/12), 5044, 4944, 5147, 5146, 5160, 3605 e 5172 (até 07/01). A CELIA (5049),
  instalada no mesmo dia, ficou de fora. Saíram pela `wifi-resposta` com `{perguntar: {obras, enviar: true}}`: o
  texto é o do 📣, montado na `wifi_texto_pergunta`, com a reserva contra repetição e a conferência de entrega,
  uma mensagem a cada 4 s. As 8 cópias voltaram dos grupos em até 11 s, e as 8 perguntas abriram.
- **As primeiras respostas** (17h40 a 17h50 de 15/12; todas Growatt):
  - 4944: o nome de uma rede de 5 GHz e, depois da explicação, o da rede de 2,4 GHz, com um ponto no nome. As duas
    foram lidas, conferidas e explicadas em 10 s, e o cliente respondeu *"vou resolver e te mando"*;
  - 5172: um nome de pessoa, *"Ok."* e *"Este é o nome do Wi-Fi"*. A v3 leu o nome como o cabeçalho da mensagem e
    não fez nada. Reprocessada pela v5 às 18h13, gravou a rede e mandou o aviso da senha em cima da primeira
    mensagem; a cópia voltou do grupo em 11 s;
  - 5160: *"Vivo"* (a operadora) e, 33 s depois, um nome com espaço e número. A v3 leu com confiança 5 e ninguém foi
    avisado. Reprocessada pela v5 às 18h13, foi para a equipe conferir (o grupo do pós-venda e o vendedor), sem
    mensagem à cliente. Com a v4, o segundo texto saía com confiança 7 e a explicação do espaço iria para a cliente;
    a v5 deixa em dúvida dois textos seguidos, porque um pode ser a senha.

**Testado:** a `wifi-resposta` no Node, com o banco, a IA e a Z-API de mentira (33 conferências da leitura e 25
do envio da pergunta; a v1 passa em 18 das 33), e o modo de teste dela em produção, com a IA de verdade (8 leituras
certas); o painel no Chromium com o supabase-js de verdade (56 de 56 no Wi-Fi e 66 de 66 no teste da data de
instalação); o lembrete da véspera no Node; o banco num Postgres 16 local, com as obras de verdade. A parte 7 no
Postgres local (20 conferências) e, no ar, o md5 das três funções igual ao do arquivo; a v5 no Node (35 conferências
novas, a v3 passa em 10; e as 33 e 25 de antes), e o modo de teste em produção com 20 conversas, entre elas as três
de verdade: as 20 lidas como devia.

### O Wi-Fi com a rede e a senha: quem conduz é a pós-venda
Pedido do Vitor na noite de 15/12 (*"a gente tem que ter a senha e a rede ... quando o cliente passar o nome da rede e
a senha, o pós-venda, ele mesmo já assuma a liderança para poder conversar e passar para o instalador para ver se vai
precisar mudar a senha ou não, para não ficar muito robotizado e automático pela Isabela"*). À proposta: *"Pode sim,
pode colocar isso já junto com o agendamento de obra"*. Tudo foi ao ar na mesma noite:
- a explicação automática ao cliente parou às 18h47 (`wifi_aviso_auto_ativo` = 0);
- a máscara, às 20h06 (`migrations/2026-12-15_senha_linha_inteira.sql`);
- o banco, às 20h24 (`..._wifi_da_obra_parte8.sql`) e às 22h27 (`..._parte9.sql`);
- a `wifi-resposta` v6 às 20h46, o `webhook-whatsapp-v2` v20 às 20h56 e a `isabela-atendimento` v19 às 22h09;
- o painel, às 22h42 (#103). O site serviu o painel igual à `main`, byte a byte, com a sintaxe validada no arquivo
  publicado e os testes do Chromium repetidos contra ele.

O que mudou:
- **O pedido.** O agendamento, a remarcação e o 📣 (*"📶 Pedir a rede e a senha do Wi-Fi"*) pedem as duas num modelo
  para o cliente preencher: *"📶 Para a usina mandar a geração, o inversor usa o Wi-Fi da casa. Mande aqui o nome da
  rede e a senha: / Rede: / Senha:"*. Fora de residencial e rural, *"do local"* (`wifi_local` no banco, `wifiLocal`
  no painel). A pergunta sozinha (`wifi_texto_pergunta`, a mesma do 📣) leva o nome e a assinatura. O pedido vai
  enquanto a pós-venda não marcou a conferência, o cliente não disse que lá não tem internet e não mandou as duas
  (`wifiPerguntar`). A marca da pergunta aceita mais de uma frase, separadas por "|"
  (`o nome da rede e a senha|Responda só o nome`); a de antes vale para as 8 obras perguntadas às 17h35 e para aba
  velha.
- **A senha não é gravada.** O cliente escreve "Senha: ..." e a máscara esconde a linha inteira (abaixo). O banco
  guarda só quando a senha chegou (`obra_wifi.senha_recebida_em` e `senha_mensagem_id`, a mensagem já escondida).
  Quem lê a senha é a pós-venda, no WhatsApp.
- **A Isabela não escreve mais ao cliente sobre o Wi-Fi.** A `wifi-resposta` v6 lê a resposta como antes (o nome,
  letra por letra; "não tem internet"; "me liga"; a leitura em dúvida). O cliente ganha só um ✅ em cada mensagem com
  a rede ou a senha. A explicação do nome que não serve e o aviso da senha não saem mais, e a v6 não lê a chave
  `wifi_aviso_auto_ativo`. O *1* sozinho só vale como pedido de ligação se a explicação que o oferecia saiu antes.
- **Cada rede nova ou senha nova vai para a pós-venda**, no grupo do pós-venda (tipo `wifi`, com menção). O aviso
  traz a rede conferida pela marca do inversor (serve, atenção ou não serve, com o porquê e um nome que serve), se a
  senha veio, a regra da senha da marca e o que fazer (`wifi_texto_equipe`, tipo `recebido`). Sai uma vez por rede,
  situação e mensagem da senha (`obra_wifi_evento` `equipe_recebido`, pela `equipe_aviso_chave`); o aviso que falha
  solta a reserva (`equipe_falhou`). O vendedor também recebe, no privado, quando a rede não serve. "Não tem
  internet", "me liga" e a leitura em dúvida continuam indo só para a equipe.
- **A pós-venda conduz:** conversa com o cliente, confere a senha e passa as duas à equipe de campo. No card
  (📶 Rede Wi-Fi do local):
  - a linha da senha diz se ela veio e quando (*"🔑 A senha veio no grupo em ...: leia no WhatsApp (o sistema não
    guarda a senha) e confira abaixo."* ou *"🔑 A senha ainda não veio."*);
  - a caixa *"🔑 conferir a senha"* diz na hora se a senha serve na marca do inversor: só letras e números na
    Growatt, na Solis, na GoodWe e sem a marca lida. Ela também avisa de menos de 8 ou mais de 63 caracteres e de
    espaço no começo ou no fim. O que se digita ali não vai ao banco nem ao grupo e não fica guardado no navegador;
  - a marca *"✅ Rede e senha conferidas com o cliente"* grava quem conferiu e quando (`obra_wifi_confirmar`,
    `confirmado_em` e `confirmado_por`). Trocar o nome da rede no card desmarca, e a rede nova que o cliente mandar
    desfaz a conferência (`obra_wifi_registrar`).
- **A pergunta fica aberta** até a pós-venda marcar a conferência ou até a senha chegar com uma rede que serve
  (`wifi_pergunta_aberta`). A rede que serve, sozinha, não fecha mais a pergunta: falta a senha.
- **Na véspera** (`wifi_vespera`): com a conferência da pós-venda, *"tenha à mão a senha"*; sem ela, *"confirme aqui
  o nome da rede e a senha"*, e a marca reabre a pergunta. A linha da equipe (`wifi_linha_equipe`, e o
  `wifiLinhaEquipe` do painel) vai na agenda de amanhã, no aviso de agendamento e na página do instalador. Ela diz
  *"✅ rede e senha conferidas pela pós-venda"*, *"a senha está com a pós-venda"*, *"falta a senha"*, *"a pós-venda
  está vendo"* (a rede que não serve) ou que o cliente ainda não mandou.
- **A lista das 8h e a aba Hoje** (`pendencias_posvenda` → `wifi`): a instalação dos próximos 3 dias sem a
  conferência da pós-venda, com a frase do que falta.
- **A máscara** (`mascarar_credenciais`, e a mesma `mascara()` do webhook v20 e da escada v19):
  - depois de "Senha:" (ou "="), a linha inteira, até outro rótulo na mesma linha ("Rede:");
  - o valor que termina em ":" é outro rótulo, e a nossa assinatura não é senha;
  - numa conversa de Wi-Fi, *"senha X"*, sem "é", esconde o X de 8 letras ou mais (o mínimo de uma senha de Wi-Fi).
    É conversa de Wi-Fi quando a mensagem fala de rede, wi-fi, internet, roteador, modem ou net, ou quando a pergunta
    do Wi-Fi está aberta na obra (`mascarar_credenciais(texto, true)`, pela `obra_wifi_em_conversa`);
  - o gatilho não mexe na nossa mensagem automática (o modelo vazio "Rede:/Senha:" fica como saiu), e o webhook manda
    à IA o texto mascarado com a obra (`mascarar_credenciais_obra`);
  - o grupo do pós-venda guarda também o corpo da Z-API com a senha escondida (`zapi_corpo_mascarado`).

  ⚠️ **A senha mandada sem a palavra "senha"** (*"CasaSilva"* e, embaixo, *"abc12345"*) **fica gravada como veio.**
  Desde 16/12, não quando a mensagem anterior pediu a senha ou era só "Senha" (próxima seção, "A senha mandada
  sozinha").
- ⚠️ **A senha no grupo do pós-venda.** O aviso da Isabela diz só *se* a senha veio, nunca qual é. Se alguém escrever a
  senha no grupo do pós-venda, a cópia gravada sai escondida, mas a mensagem fica no WhatsApp de todos do grupo. Para
  passar a senha ao instalador, o melhor é o privado ou o telefone.
- **A parte 9** (22h27): a máscara escondia duas frases nossas na cópia do grupo do pós-venda. O aviso dizia
  *"marque no card: ✅ Rede e senha conferidas com o cliente"* e ficou gravado *"Rede e senha \*\*\* com o cliente"*;
  a frase da lista das 8h *"e a senha: falta a pós-venda conferir"* também saía escondida. As duas foram reescritas
  (*"marque no card (📶 Rede Wi-Fi do local) que conferiu as duas com o cliente"* e *"e a senha, falta a pós-venda
  conferir"*). A máscara não mudou, porque afrouxá-la deixaria passar senha de cliente (armadilha 67).
- **A primeira resposta de verdade** (3605, às 22h00 de 15/12, ainda com o painel de antes): só o nome da rede, com
  hífen. Na Growatt não serve, e o aviso trouxe o mesmo nome sem o hífen como sugestão. O cliente ganhou o ✅, e a
  pós-venda recebeu o aviso no grupo às 22h00, com *"🔑 A senha ainda não veio"*. Falta a pós-venda conversar com o
  cliente.

**Testado:**
- a máscara, em 387.173 frases no Postgres 16 e no JavaScript, iguais com e sem a pergunta aberta. Simulada em
  produção, das 200 mensagens gravadas com "senha", só uma mudou (a de 13/08 no grupo do 4582, que ainda tinha um
  resto de 14 letras depois do "\*\*\*");
- o banco, num Postgres 16 local com as obras de verdade: 77 conferências, e a versão de antes da parte 9 falha só nos
  4 casos que mudaram. No ar, as duas frases novas e as permissões conferidas;
- a `wifi-resposta` v6 no Node, com o banco, a IA e a Z-API de mentira: 56 de 56, e o envio da pergunta, 25 de 25.
  Os testes de antes falham só no que saiu de propósito (a explicação e o aviso da senha no grupo do cliente);
- o webhook v20 e a escada v19: o código publicado é igual ao do repositório, lido de volta, e o token errado leva
  403. O webhook, no modo simular, achou a obra sem gravar nada. A escada fez as rodadas das 22h15 e das 22h30 sem erro
  (23 grupos);
- o painel no Chromium com o supabase-js de verdade: 77 de 77 no Wi-Fi (o painel de antes passa 31 de 57) e 66 de 66
  na data de instalação, os dois repetidos contra o arquivo publicado. Nenhuma senha digitada no card aparece nas 40
  requisições do teste nem fica no navegador.

**Não testado:** uma resposta de verdade com a senha (nenhuma até as 22h45), a véspera de verdade com o texto novo
(a primeira é a da 4950, às 9h de 16/12) e a marca do card usada por alguém. Os outros testes do painel (o geral, a
trava, o card, o Fast Track e a vistoria) não foram repetidos: ficaram na máquina anterior.

### Um aviso só por resposta do Wi-Fi
Pedido do Vitor às 7h30 de 16/12 (*"a Isabela manda mensagem no grupo e no pessoal e no grupo sai 2 mensagens,
consegue deixar somente 1 mensagem no grupo"*; `migrations/2026-12-16_wifi_um_aviso_por_rodada.sql` e `wifi-resposta`
v7 e v8). No ar às 7h57 de 16/12: o banco às 7h50, a v7 às 7h52 e a v8 (só o registro da rodada) às 7h57.

**O caso.** Às 07h00m12 o Juliano (5147) mandou o nome da rede e, em seguida, mais dois textos (07h00m17 e 07h00m39).
Cada mensagem do cliente chama a `wifi-resposta`, e cada chamada avisava na hora:
- a primeira leu o nome, gravou e mandou o aviso de que a rede não serve (07h00m24);
- a segunda releu a conversa, achou o mesmo nome com confiança 5 (dois textos seguidos: um pode ser a senha) e mandou
  *"Wi-Fi para conferir ... não tenho certeza de que é o nome da rede"* (07h00m27).

Foram duas mensagens no grupo do pós-venda em 3 segundos, uma desmentindo a outra, e as duas também no privado do
vendedor, o Vitor, que está no grupo.

O que mudou:
- cada chamada continua lendo e gravando na hora (a rede, a senha, o ✅ e a escada), mas só reserva o aviso. Ela marca
  a sua mensagem como a leitura mais nova da obra (`obra_wifi.leitura_msg`, pela `obra_wifi_leitura`);
- o aviso espera o cliente parar de escrever: 30 s sem mensagem nova dele (`wifi_rodada_seg`), no máximo 75 s
  (`wifi_rodada_max_seg`). A espera é em segundo plano (`EdgeRuntime.waitUntil`), e a chamada do gatilho volta logo.
  Quem avisa é a leitura da última mensagem, com **um** aviso que leva tudo o que ficou reservado desde o último
  (`obra_wifi_rodada` → `pendentes`). O aviso grava a lista das reservas que levou (`obra_wifi_hist`, `aviso_equipe`
  → `eventos`). A rede numa mensagem e a senha na seguinte viram um aviso só;
- com a rede já gravada, a leitura em dúvida não vira aviso. Se é a mesma rede, é o cliente seguindo a conversa, e a
  mensagem sai da escada (motivo `seguimento`). Se é outro nome, pode ser a senha mandada sem a palavra "senha", que o
  aviso citaria no grupo: não vai, e a mensagem fica na escada para alguém olhar;
- sem rede gravada, o nome em dúvida vai no mesmo aviso que a senha (`wifi_texto_equipe(obra, 'recebido',
  candidato)`: *"O cliente escreveu «Vivo», e não tenho certeza de que é o nome da rede: se for, escreva no card..."*).
  O pedido de ligação e o "não tem internet" da mesma rodada entram numa linha embaixo;
- o vendedor que já está no grupo do pós-venda não recebe mais a cópia no privado. Quem está no grupo vem da Z-API
  (`light-group-metadata`); sem conseguir ver o grupo, manda, como antes. O vendedor que não está no grupo continua
  recebendo no privado quando a rede não serve, a leitura está em dúvida ou o cliente pediu ligação;
- cada rodada fica no registro da função: `wifi-resposta rodada {"mensagem":...}`, com `adiado` (outra mensagem do
  cliente chegou depois), `nada` (nada para avisar) ou os `tipos` e os `eventos` do aviso que saiu.

**Testado:**
- a `wifi-resposta` no Node, com o banco, a IA e a Z-API de mentira: 75 de 75, e o envio da pergunta, 25 de 25. A v6
  passa 46 dos 75: falha nos 29 que mudaram, entre eles o caso de hoje, que ela repete (o "conferir" do mesmo nome no
  grupo e no privado do vendedor);
- no banco, antes e depois, os textos do aviso à equipe das 9 obras com Wi-Fi saíram iguais, menos o `recebido` com o
  nome em dúvida das 5 obras sem rede gravada. A máscara não mexe no texto novo (armadilha 67);
- no ar, o que foi publicado é igual ao repositório (v7 e v8), e o token errado leva 403. O caso de hoje, refeito com a
  IA de verdade, simulado e de verdade, leu o mesmo nome em dúvida e decidiu *"é a rede que já está gravada"*: nenhum
  aviso. A rodada em segundo plano rodou no ar e registrou `nada` 5 s depois.

**Não testado:** uma rodada de verdade que manda aviso (a próxima resposta de cliente) e a consulta de quem está no
grupo do pós-venda na Z-API, que só rodou no teste, com a Z-API de mentira.

### A senha mandada sozinha também é escondida
Pedido do Vitor na manhã de 16/12 (*"a mensagem do Wi-Fi pedir junto também a senha da internet"*). A pergunta já pedia a
rede e a senha desde a noite de 15/12, mas as 8 obras perguntadas às 17h35 de 15/12 receberam a versão de antes, que
pedia só o nome, e a Lívia passou a pedir a senha à mão nos grupos, das 8h24 às 8h52 de 16/12 (*"E qual sua senha?"*, e
em áudio para o 5044). A véspera da 4950, às 9h01, já saiu com o pedido da rede e da senha.

**O caso (3605, 08h33).** O cliente respondeu à Lívia em três mensagens: *"Bom dia"*, *"Senha"* e, 25 s depois, a senha,
sozinha. A máscara só escondia o que vem depois da palavra senha na **mesma** mensagem, então a senha ficou gravada como
veio. Ela foi escondida à mão às 08h37 (`mensagem_mascarada`), o card ganhou *"a senha veio"* (`obra_wifi_evento`
`senha_recebida`), e o md5 dela na trava do webhook (`webhook_vistos`) foi trocado. Ela não foi para nenhum outro lugar:
nem para o grupo do pós-venda, nem para a escada, nem para o histórico do Wi-Fi.

**O que mudou** (`migrations/2026-12-16_senha_solta_*.sql`, quatro partes aplicadas das 08h51 às 09h21, e o
`webhook-whatsapp-v2` v21 às 09h28):
- a mensagem do cliente que é uma palavra só, do tamanho de uma senha de Wi-Fi (8 a 63 caracteres), vira
  *"Senha: \*\*\*"* (`senha_solta_parece` e `senha_solta_pedida`, no gatilho `mascara_credencial`) quando:
  - a mensagem anterior do cliente, até 10 minutos antes, é só o rótulo (*"Senha"*, *"Senha:"*, *"A senha é"*,
    *"senha do wifi:"*); ou
  - a última mensagem da equipe (ou nossa) no grupo, escrita ou áudio transcrito, até 48 horas antes, **pede** a senha
    (*"qual a senha"*, *"me passa a senha"*, *"manda a senha do Wi-Fi"*, *"preciso da senha"*, *"E a senha?"*), sem
    pedir a rede, e a senha vem entre as 5 primeiras mensagens do cliente depois dela;
- não vale: pergunta de sim ou não sobre a senha (*"Vc tentou trocar a senha?"*, *"A senha funcionou?"*), aviso que
  fala de senha sem pedir, pedido da rede e da senha juntas (a palavra solta pode ser o nome da rede, como no nosso
  modelo *"Rede: / Senha:"*), link, e-mail, risada e as palavras de sempre (*"obrigado"*, *"perfeito"*, *"combinado"*,
  também com emoji no fim);
- *"Senha: \*\*\*"* é o formato da máscara de sempre: a `wifi-resposta` reconhece a mensagem como a da senha, o card
  mostra *"a senha veio"* e a pós-venda recebe o aviso, como na senha com rótulo;
- o webhook v21 manda a palavra solta também pela regra do banco antes da IA da classificação
  (`mascarar_credenciais_obra`); antes, a IA recebia a senha crua quando ela tinha 12 caracteres ou mais (abaixo disso,
  a mensagem nem vai à IA: `ia_min_caracteres`).

**Provado de verdade às 09h22 de 16/12:** o Juvenal (5044) respondeu ao áudio da Lívia com a senha sozinha. Ficou
gravada escondida, o card registrou a senha às 09h22m35, e às 09h23m09 a pós-venda recebeu **um** aviso no grupo, sem a
senha no texto (*"🔑 A senha veio na mensagem do cliente: veja no grupo dele"*). Com 13 caracteres, ela ainda foi crua à
IA da classificação: o webhook v21 subiu 6 minutos depois.

**O histórico.** A regra, simulada em todas as mensagens gravadas, esconderia só duas, as duas senhas de verdade,
mandadas sozinhas depois de um pedido explícito: 4767 (22/09, *"Qual a senha nova do aplicativo"*) e 4641 (29/09,
*"Consegue me passar o login e senha da CPFL?"*). As duas foram escondidas em 16/12. A primeira versão da regra pegava
também uma palavra comum mandada depois de *"Vc tentou trocar a senha?"* (3840) e um agradecimento com emoji (4618), e
foi apertada antes de as duas serem escondidas.

**Testado:** 52 casos no Postgres 16 local com as funções de produção (a versão de antes falha nos 7 casos da senha
solta e acerta os outros); a `textoParaIA` do webhook no Node, 9 de 9 (a v20 falha nos 4 que mudaram), e os testes de
antes do webhook, 14 de 14. No ar, as funções do banco são iguais às testadas (md5), o webhook publicado é igual ao
repositório, o token errado leva 403, o modo simular respondeu e as mensagens de verdade seguem entrando (200 na v21).

**Não testado:** a resposta tardia de verdade (o Juliano, 5147, e o Mario, 5172, a quem a Lívia pediu às 8h27) e a IA da
classificação com uma senha solta de 12 caracteres ou mais.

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

### O aviso de «lido» da Z-API, guardado por 2 semanas
Item 6 da proposta das mensagens curtas, aprovada pelo Vitor em 15/12 (*"ligar o aviso de status da Z-API só para
guardar, por 2 semanas, sem mudar nada para o cliente"*). O sistema não sabe quando o cliente lê, e as contas da
proposta mediram o que ele faz depois (se escreveu no grupo em 24 h, se mandou a foto da conta). Ligado às 16h27 de
16/12 (`migrations/2026-12-16_zapi_status.sql`, edge function `zapi-status` v1); a gravação para sozinha às 16h27 de
30/12.
- **A Z-API manda um aviso por mudança de status** de mensagem que sai pelo número da Isabela: `SENT`, `RECEIVED`,
  `READ`, `READ_BY_ME` ou `PLAYED`, com os ids das mensagens, o número da conversa e se é grupo. Os ids são os
  mesmos das cópias que voltam pelo webhook (`mensagens_recebidas.zapi_message_id`), então dá para dizer, mensagem
  por mensagem, se alguém leu;
- **o «lido» diz quem leu, pelo LID.** A documentação da Z-API não mostra participante no aviso, mas o «lido» de
  grupo vem com `participant` (e `participantDevice`): o LID de quem leu, o identificador interno do WhatsApp, e não o
  telefone (armadilha 54). Vem um «lido» por pessoa. O «recebido» vem sem participante, um por mensagem. O telefone
  de cada LID sai da lista de membros do grupo (`resolver-grupos-lote` com `{membros: true}`), e é assim que dá para
  separar o cliente da equipe. ⚠️ O `nossas_com_lido` do `zapi_status_resumo()` conta qualquer «lido», o da equipe
  também;
- **quem recebe é a `zapi-status`, separada do webhook de mensagens** de propósito: por ele passa toda mensagem de
  cliente, e um aviso de status lido como mensagem iria para a escada da Isabela. Ela confere o mesmo token do
  webhook (`?t=`), guarda em **`zapi_status`** (só o service_role lê: RLS ligado e nenhuma regra) enquanto
  `config.zapi_status_guardar = 1` e agora < `zapi_status_ate`, e responde ok sem guardar fora disso;
- **ligar e desligar é pela própria função**, com o `cron_token`: `{token, acao: 'ligar', dias: 14}` aponta o
  webhook de status da Z-API para ela (`update-webhook-message-status`, só esse; os outros webhooks não mudam) e
  grava a config; `'desligar'` manda o endereço vazio e para de guardar; `'estado'` devolve o
  **`zapi_status_resumo()`** (quantos avisos, por status e tipo de conversa, e quantas das nossas mensagens tiveram
  algum «lido»). A resposta nunca traz o endereço, que tem o token;
- testada no Node com o banco e a Z-API de mentira (24 de 24: o aviso guardado com os campos certos, token errado,
  desligado, fora do prazo, mensagem que não é aviso, a gravação que falha, ligar, a Z-API recusando, desligar, a
  resposta sem a URL nem o token). No ar, o que foi enviado é igual ao repositório, o token errado leva 403 nos dois
  jeitos de chamar, e a Z-API aceitou a ligação (`value: true`).

**Os primeiros avisos de verdade** (16h30 a 17h01 de 16/12): 10 avisos, todos de grupo, 7 «recebido» e 3 «lido».
- o «recebido» chegou uns 5 s depois do envio, antes da cópia que volta pelo webhook;
- os 3 «lido» são de 3 pessoas diferentes (um no grupo do pós-venda e dois em grupos de cliente), e um veio 9 s
  depois do envio da régua das 17h;
- nenhum «enviado» (`SENT`);
- 8 dos 10 casaram com uma cópia em `mensagens_recebidas`. Os outros 2 são do grupo do pós-venda, cujas mensagens
  ficam em `grupo_posvenda_mensagens`.

A análise e o desligamento estão marcados para 30/12 (§10).

### A enquete da Z-API, testada no grupo do pós-venda
Item 6 da proposta das mensagens curtas, aprovada em 15/12. Em 16/12 o Vitor escolheu testar no grupo do pós-venda
(*"Grupo do pós-venda"*), para não criar um grupo só para isso. A enquete saiu às 17h14m25 de 16/12 pela
`grupo-posvenda-postar` v3, que ganhou a opção `enquete` (`send-poll` da Z-API). A pergunta foi *"🧪 Teste do
sistema (pode votar à vontade): a enquete apareceu direitinho aí?"*, com as opções *Sim* e *Apareceu estranha*.
- **A cópia volta pelo webhook** com o campo `poll`: `{question, options: [{name}], pollMaxOptions}`;
- **cada voto chega pelo webhook de mensagens**, como uma mensagem do grupo, com `pollVote: {pollMessageId,
  options: [{name}]}`. O `pollMessageId` é o id da enquete, e o voto vem com o telefone de quem votou
  (`participantPhone`), não só o LID. O Vitor votou 15 s depois do envio; a Lívia, 20 s depois de ele pedir no
  grupo. Os dois votaram *Sim*;
- **no grupo do pós-venda o voto fica gravado** em `grupo_posvenda_mensagens` e não chama a Isabela nem a aprovação.
  Até as 21h28 de 16/12 a enquete e o voto entravam como tipo `outro`, sem texto, e a Isabela via *"[outro]"* na
  conversa do grupo. Desde então entram com o tipo `enquete` e o mesmo texto que o webhook grava nos grupos de cliente,
  e as 9 linhas de antes ganharam o texto (`migrations/2026-12-16_posvenda_grava_enquete.sql`). O voto nunca conta
  como chamar a Isabela, mesmo com a opção começando por "Isabela". A primeira gravada assim foi a enquete do lembrete
  do brinde de exemplo, às 21h34 (*"📊 Enquete: Qual brinde você prefere? 🎁"*, com as duas opções).

⚠️ **Até a v21 do webhook, o voto num grupo de cliente se perdia.** Ele era gravado como mensagem sem texto: o
texto virava o nome do primeiro campo desconhecido (no teste com a v21, *"[pollVote]"*), sem a opção marcada. Desde a v22 (20h48 de
16/12) o voto e a cópia da enquete são lidos, e a primeira enquete a cliente é a do brinde e do Google (próxima seção).

**Tirar o voto:** a Z-API manda o voto com as opções vazias (`options: []`), visto às 17h43 de 16/12 no grupo do
pós-venda. Trocar o voto manda um voto novo, com a opção nova.

### O brinde e o Google por enquete
Pedido do Vitor às 20h15 de 16/12 (*"a parte do brinde poderíamos fazer por enquete fone ou copo. E sempre perguntar pro
cliente se ele já avaliou no Google para liberar o brinde ... Todas as ações estão aprovadas"*;
`migrations/2026-12-16_enquete_brinde_google.sql`, `webhook-whatsapp-v2` v22, `nps-google-fila` v5 e `nps-lembretes` v4).
Às quatro perguntas, ele escolheu:
- uma enquete de 3 opções logo depois do pedido de avaliação, que continua com o link;
- o *"já avaliei"* libera o brinde, e a pós-venda confere no Google antes de entregar;
- a confirmação automática no grupo;
- só daqui para a frente: o convite automático e o botão da ficha, sem campanha para os 21 que faltam avaliar.

**Ligada às 21h08 de 16/12** (`enquete_brinde_ativa = 1`). Antes foram ao ar o banco (20h28), o webhook (20h48), a fila
(20h55) e o lembrete (20h57); as telas foram às 21h12 (#113).

- **O pedido e a enquete.** O convite automático (logo depois da nota 9 ou 10) e o botão "⭐ Cobrar no grupo" da ficha
  mandam o pedido de sempre, com o link, e a última linha diz *"Depois de avaliar, escolha seu brinde na enquete aqui
  embaixo. 🎁"*. Uns 1,5 s depois vai a enquete da situação do cliente (`enquete_brinde_spec`):
  - sem avaliação e sem brinde: *"Já avaliou no Google? Escolha seu brinde 🎁"*, com *"⭐ Já avaliei · quero o fone
    Bluetooth"*, *"⭐ Já avaliei · quero o copo térmico"* e *"Ainda não avaliei"*;
  - com o brinde já escolhido: *"Já avaliou a Polaris no Google? ⭐"*, com *"⭐ Sim, já avaliei"* e *"Ainda não"*; o texto
    diz *"é só votar na enquete aqui embaixo que a gente separa seu fone Bluetooth"*;
  - avaliou e não escolheu o brinde (o lembrete do brinde, às 18h30): *"🎁 Celia, falta escolher seu brinde! É só votar
    aqui embaixo."* e a enquete *"Qual brinde você prefere? 🎁"* (*"🎧 Fone Bluetooth"* e *"🥤 Copo térmico"*).

  O texto e a enquete vêm do banco (`nps_convite_google_texto`). Cada enquete que sai fica em **`enquete`**, com o id que
  a Z-API devolveu: é o `pollMessageId` de cada voto (visto no teste de 16/12). Se a Z-API recusa a enquete duas vezes,
  vai uma linha dizendo como responder no grupo (`enquete.ts`, o mesmo arquivo na fila e no lembrete). Simulado em 16/12,
  num bloco desfeito no fim: dos 21 promotores sem avaliação, 12 receberiam a enquete de 3 opções e 9 a de "já avaliou?",
  com textos de 198 a 234 caracteres.
- **O botão da ficha vai pela fila.** O "⭐ Cobrar no grupo" mostra o texto e a enquete antes, e o clique põe o pedido na
  fila (`nps_google_cobrar`: `google_agendado_para` = agora, e quem clicou em `google_agendado_por`). A `nps-google-fila`
  manda em até 2 minutos, como o automático. Recusa se já está na fila ou se saiu há menos de 10 minutos. A aba aberta
  antes da publicação manda o texto de antes, sem enquete, pelo `notificar-grupo`.
- **O voto** chega pelo webhook (v22) e fica gravado como texto legível (*"🗳️ Votou na enquete: ⭐ Já avaliei · quero o
  fone Bluetooth"*), com tipo e metodo `enquete`. Não vai à IA, não fecha a espera de ninguém e não conta como cliente
  esperando (`atendimento_candidatos`). O banco aplica o voto (`enquete_votar`) e o guarda em **`enquete_voto`**, com o que
  mudou:
  - *"já avaliei"* marca a avaliação como dita pelo cliente (`nps.avaliou_origem = 'enquete'`) e, com o brinde, grava o
    brinde e o voucher;
  - *"ainda não"* desfaz só a avaliação que veio da enquete, enquanto o brinde não foi entregue. Não há lembrete
    automático: o cliente fica na lista da semana;
  - vale o último voto da pessoa, até o brinde ser entregue;
  - tirar o voto fica gravado e não muda nada, e o voto de alguém da equipe e o de uma enquete que não é nossa também.
- **A confirmação** sai 20 s depois do voto (`enquete_confirma_seg`), se não veio voto mais novo da mesma pessoa. A Isabela
  responde no grupo, em cima da enquete, com texto fixo e a assinatura: *"🎁 Anotado, Celia: copo térmico! A equipe combina
  a entrega com você por aqui."*; no *"ainda não"*, *"Sem pressa, Celia! Depois de avaliar, é só mudar o voto aqui na
  enquete. 🙏"*. É exceção à regra 3.5, como o aviso de horário. A mesma escolha não é confirmada duas vezes
  (`enquete_voto_confirmar`).
- **A pós-venda é avisada no grupo do pós-venda** (tipo `brinde`, com menção): *"🎁 Celia Regina #4133 votou na enquete:
  já avaliou no Google e quer o copo térmico. Confira a avaliação no Google e combine a entrega."* O Google não avisa o
  sistema de quem avaliou: **a conferência é da equipe, antes de entregar o brinde.** A lista "Brinde e Google" e a ficha
  mostram *"⭐ disse que avaliou · confira no Google"* até o brinde ser entregue (`get_ficha_cliente` passou a devolver
  `avaliou_origem`, `migrations/2026-12-16_ficha_avaliou_origem.sql`).
- **A cópia da enquete** volta pelo webhook (*"📊 Enquete: ..."*, automática) e marca em `enquete.copia_em` que chegou ao
  grupo.
- Desligada (`enquete_brinde_ativa = 0`), o pedido e o lembrete voltam ao texto de antes, e os votos das enquetes que já
  saíram continuam valendo.
- O lembrete do brinde (`nps-lembretes` v4) perdeu a parte do pedido do Google, que chamava uma função apagada em 17/09 e
  não mandava nada.

**Testado:**
- o banco, num bloco desfeito no fim, com a obra 4133: as três enquetes, o voto, a troca de voto, o *"ainda não"*, o voto
  repetido, o da equipe, o tirado e o de enquete desconhecida, as duas confirmações, o aviso e a escada sem contar o voto;
- o webhook no Node, com o banco e a Z-API de mentira: 23 de 23 (a v21 falha em 16 e grava *"[pollVote]"*), e os testes
  de antes do webhook;
- a fila no Node: 22 de 22 (a v4 passa 8), e o teste da v4, 14 de 14. O lembrete: 16 de 16 (a v3 passa 10);
- o pós-venda no Chromium, com o supabase-js de verdade: 18 de 18 (a página de antes passa 8). O painel nos testes atuais
  (66, 77, 47, 5 e 34), repetidos contra o arquivo publicado;
- no ar: as três funções iguais ao repositório, token errado leva 403, o webhook no modo simular leu o voto como
  `enquete`, e as mensagens de verdade seguiram entrando (200).

**Provado no grupo do pós-venda às 21h23 de 16/12:** a pedido do Vitor, a confirmação de exemplo (*"🎁 Anotado, Vitor:
copo térmico! A equipe combina a entrega com você por aqui."*, com a assinatura) saiu em cima da enquete de teste, pela
`grupo-posvenda-postar`. A cópia voltou do grupo uns 10 s depois, com a referência da enquete: o WhatsApp aceita responder
em cima de uma enquete. É o mesmo envio (`send-text` com `messageId`) que o webhook faz no grupo do cliente. Também foram
de exemplo, às 21h32 e 21h34, o aviso à pós-venda (sem a menção, para não chamar a Lívia à noite) e o lembrete do brinde
com a enquete dele.

**Provado de verdade em 17/12**, com o Humberto Keller (4970): a pesquisa saiu às 10h00, a nota 10 veio às 10h24, e o
pedido com a enquete de 3 opções saiu às 10h28, pela fila (a cópia voltou do grupo no mesmo minuto). Às 10h45 veio o voto
*"⭐ Já avaliei · quero o copo térmico"*: o banco gravou o brinde, o voucher e a avaliação dita pelo cliente
(`avaliou_origem = 'enquete'`), a confirmação saiu no grupo 22 s depois, e a pós-venda foi avisada às 10h46. A enquete
apareceu no celular do cliente e aceitou o voto. Falta a equipe conferir a avaliação no Google antes de entregar.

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

### Opt-out: a IA só marca, a equipe confirma
⚠️ **Até 23/10 a IA do webhook tirava o cliente das mensagens sozinha** — leu
`sair`, rodou `registrar_optout`, sem ninguém ver. Os **3** opt-outs automáticos da
história eram falsos: RENATO WATANABE (4582) com *"Vou sair daqui a pouco"* e
*"Hoje vou sair"* (avisava que não estaria em casa) e JOAO RILLO (4220) com
*"Por favor, mantenha-me informado"*. Os dois ficaram fora da régua **e** da escada
da Isabela (armadilha 39). Decisão do Vitor em 23/10: quem confirma é a equipe.

Desde então (webhook **v6** + `migrations/2026-10-23_optout_so_com_a_equipe.sql`):
- a IA continua marcando o recado como `sair`, com o prompt dizendo o que **não** é
  sair; o webhook **não** chama mais `registrar_optout`;
- a pós-venda (`resp_posvenda`) recebe no privado, na hora, *"🚪 Pediu para sair das
  mensagens?"* com o recado (senha e e-mail mascarados) e o que fazer — **um aviso
  por cliente a cada 24 h**, carimbado em `mensagens_recebidas.alerta_enviado_em`;
- a régua **espera** `optout_ia_segura_dias` (3) depois de um recado `sair`
  (`regua_bloqueio`: *"pediu para sair? a equipe ainda não confirmou"*): se o
  cliente pediu mesmo, nada sai por cima enquanto a Lívia decide; se não pediu, a
  régua volta sozinha. Qualquer registro em `consentimentos` depois do recado
  encerra a espera. A espera vale **só para a régua** — resumo do cliente modelo,
  fim de cortesia e autoleitura olham só o `optout_em`;
- na ficha do cliente: **registrar saída** aparece para todo cliente que não saiu
  (antes só para quem tinha autorizado — quem nunca autorizou não tinha como sair
  pela tela) e **desfazer saída** para quem saiu. O desfazer é o
  `registrar_optin_manual`, que agora **mantém a autorização original** (data e
  origem do termo) em vez de trocá-la por "agora, manual", **devolve a régua
  cancelada pelo opt-out que ainda está no prazo** e escreve em `consentimentos` de
  quando era o opt-out que caiu.

O caminho do pedido de autorização (`processar_resposta_optin`: resposta exata
"não", "sair"… até 7 dias depois do pedido) **continua automático** — é resposta
direta a uma pergunta direta, e está parado: nenhum pedido aberto desde 02/09.

### Régua: calendário × evento
⚠️ **São duas famílias de modelo, e até 22/09 o índice único tratava as duas
igual.** `regua_contatos` tinha `UNIQUE (obra_id, modelo)` — uma mensagem de
cada tipo por obra, **para sempre**:

| Família | Modelos | Uma por obra? |
|---|---|---|
| **Calendário** | `d2_boasvindas` … `d365_aniversario`, `reconexao_setembro`, `relatorio_aceite` — 10 modelos, 471 linhas | **Sim.** É o que impede a régua de repetir boas-vindas |
| **Evento** | `usina_wifi`, `usina_parada`, `geracao_baixa`, `geracao_recorde`, `geracao_resumo`, `retorno_marco` — 6 modelos, 14 linhas | **Não.** A usina pode parar de novo no ano que vem |

Medido em 22/09: **9 obras** já tinham `usina_wifi` e nunca mais poderiam
receber outro aviso de usina sem comunicar. O GILBERTO teve uma
`geracao_baixa` recusada em 15/09 e estava mudo desde então. Provado com um
insert que devolveu `duplicate key value violates unique constraint`.

⚠️ **E a falha era silenciosa.** O `mensagens-usina-auto` só deduplica olhando
os **últimos 7 dias**, então depois disso ele tenta inserir, leva o
`unique_violation`, joga em `erros[]` e devolve 200. O cron usa
`net.http_post`, que não lê a resposta — mesma cegueira da armadilha 18.

⚠️ **Havia uma mina marcada para outubro.** `geracao_resumo` (o resumo mensal,
cron do dia 5) tem zero linha porque nunca rodou. A primeira rodada inseriria
uma por obra e **todo mês seguinte falharia calado**: uma mensagem "mensal"
que acontece uma vez por obra na vida.

Hoje a propriedade mora em **`regua_modelos.repetivel`**, um trigger espelha
para `regua_contatos.repetivel`, e o índice é parcial —
`regua_contatos_uma_por_obra ... where not repetivel`. Conta nova ganha a
marca dela sem mexer em índice. Quem segura a repetição dos eventos é a janela
do `mensagens-usina-auto` (`msg_ia_intervalo_urgente` 7 dias,
`msg_ia_intervalo_dias` 20) — o índice fazia esse trabalho por acidente.
Os 6 modelos de evento são todos `precisa_aprovacao = true`, então destravar
não põe nada na frente de cliente sem a Lívia.

⚠️ **Texto fixo de modelo não pode afirmar marca nem preço** (d180, 14–15/10).
O primeiro `d180_manutencao` da história saiu para a ELOANA (4147) em 14/10,
sem aprovação, dizendo que *"a Sungrow exclui da cobertura..."* (o inversor
dela é Huawei) e oferecendo um *"Plano de Monitoramento Polaris a partir de
R$ 289/ano"* que não existe (R$ 289 é o Ativo, sem visita) — para quem já
tinha o Essencial de cortesia. O modelo passou a exigir aprovação na mesma
noite e foi reescrito em 15/10: sem marca, e o parágrafo do plano vem do
placeholder **`{plano_frase}`** do `regua_texto` — o plano atual (e até
quando vai a cortesia), o Completo pela faixa de módulos com o desconto da
tabela e o adicional por endereço; acima de 125 módulos, "sob consulta".
Conferido: as outras 174 mensagens pendentes da régua saíram idênticas antes
e depois da troca do `regua_texto`. Com o texto novo, o d180 **voltou a sair sozinho**
em 15/10 (Vitor: *"pode liberar a de 6 meses para sair sozinha"*;
`migrations/2026-10-15_regua_d180_libera.sql`). Hoje nenhum modelo de calendário pede
aprovação.

**Desde 16/12 os pedidos da conta e a revisão de 6 meses são curtos, com o pedido na primeira linha** (a proposta
das mensagens curtas, aprovada em 15/12; `migrations/2026-12-16_regua_conta_e_revisao_curtas.sql`):
- **30 dias:** *"📄 Maria, manda uma foto da sua primeira conta de luz depois da instalação? / Conferimos, sem
  custo, se a CPFL lançou certo os créditos da usina e comparamos a geração com o projeto..."* Tinha 584
  caracteres e 4 tópicos; tem uns 260;
- **150 dias:** *"📄 Maria, manda uma foto da conta de luz deste mês? / Com ela montamos o comparativo dos seus 5 meses de
  economia..."* (uns 195; eram 328, com o pedido no 2º parágrafo). O de 75 dias já era assim e não mudou;
- **6 meses:** *"🔧 Maria, seu sistema fez 6 meses: é hora da primeira revisão. / Conferimos placas, conexões e
  estrutura, e você recebe um laudo com fotos... / Responda AGENDAR para marcar a visita ou VALOR para saber o
  preço."* (uns 305; eram 989). Quem tem plano com visita (o Completo) lê *"Seu plano Completo já inclui essa
  revisão: responda AGENDAR e marcamos a visita."* A última linha é o `{revisao_pedido}` do `regua_texto`.
  O preço saiu da mensagem: vai a quem responder VALOR. `{plano_frase}` continua no `regua_texto`, sem uso na régua;
  desde 16/12 a frase mora na `plano_frase_obra(obra)`, que a ferramenta de planos da Isabela também usa (§5);
- **2 dias (boas-vindas), desde as 07h54 de 17/12:** *"☀️ Maria, sua usina já está gerando há alguns dias! Veja como
  aproveitar ao máximo:"*, e embaixo as três dicas separadas, como na de antes (uns 590; eram 640;
  `migrations/2026-12-17_boasvindas_nova.sql`). O que mudou:
  - a abertura diz logo que a usina está gerando (era *"alguns dias de sistema gerando — e agora vale falar de como
    aproveitar ao máximo"*);
  - na dica do dia, ligar os aparelhos com o sol forte *"dá mais economia"*: o kWh usado na hora vale mais que o
    compensado (§7, `economia_por_kwh`). Era *"rendem mais quando o sol está forte"*;
  - a da conta diz o mesmo em menos palavras, e a linha do aplicativo e a do grupo viraram uma só.

  A primeira a sair com ele é a de 18/12. Antes, das 21h51 de 16/12 às 07h47 de 17/12, ficou no ar uma versão curta (uns
  285, sem a dica das placas, o aplicativo e a explicação da compensação; `migrations/2026-12-16_boasvindas_curta.sql`),
  e nenhuma boas-vindas saiu com ela. O Vitor não gostou (*"Não gostei dessa mensagem consegue enviar uma parecida com a
  anterior porém melhor"*): o texto de antes voltou às 07h47 (`..._volta_a_anterior.sql`), e a versão nova foi ao grupo
  do pós-venda de exemplo no mesmo minuto. Ele aprovou: *"pode colocar essa no lugar"*. **Nas boas-vindas, o Vitor
  prefere o texto completo, com as dicas separadas, ao curto.** Fora a campanha de reconexão de setembro, os mais longos
  da régua são os dois pedidos de indicação (45 e 90 dias, uns 670 e 600), que esperam a conversa sobre o R$ 300, e as
  boas-vindas. Depois vêm os avisos automáticos de internet e o aniversário de 1 ano (de 350 a 435 no modelo). O
  aniversário de 1 ano (`d365_aniversario`) o Vitor viu de exemplo em 17/12, com os números do cliente mais antigo, e
  manteve como está, com as árvores (*"Ficou essa que foi enviado"*). O primeiro sai em 17/04/2027.

⚠️ **Palavra, e não número.** A proposta pedia *"Responda 1 ou 2"*, mas `msg_trivial('1')` é true: a escada da
Isabela trata o número sozinho como cortesia, como um "ok", e ninguém seria avisado. E, nos 10 dias depois da
pesquisa de satisfação, o `nps-resposta` lê o número sozinho como nota. *"AGENDAR"* e *"VALOR"* não são cortesia:
viram espera da escada, e a IA da triagem lê o pedido na cópia da régua que volta do grupo (ela vê os primeiros 300
caracteres de cada mensagem, e o pedido termina antes disso). **Texto de régua que pede resposta pede palavra.**
Simulado antes de gravar nas 136 mensagens da fila (nenhuma tinha `texto_custom`): nenhuma `{chave}` sobrou, a
máscara de senha não mudou nenhuma, e as outras 198 da fila saíram iguais às de antes, byte a byte.

### NPS e avaliação no Google
⚠️ **Nota abaixo de 9 avisa a pós-venda pelos dois caminhos** (02/12). Até então, pelo
WhatsApp, o `nps-resposta` chamava o `notificar-grupo` com os campos errados e sem login
— o aviso nunca chegou a ninguém —, e pelo formulário (`nps.html` → `salvar_nps`) não
havia aviso nenhum. A DOLORES (4914) deu **8** pelo formulário em 24/11, com uma
reclamação de venda (energia no apagão sem bateria, a demora da instalação, a carência do
pagamento), e a equipe não soube. Hoje a `resp_posvenda` recebe no privado: pelo
WhatsApp, direto do `nps-resposta` (v4), com o que o cliente escreveu e o que a resposta
automática disse a ele; pelo formulário, pelo gatilho **`trg_nps_nota_baixa`** (nota < 9,
`origem = 'cliente'`, e de novo só se a nota ou o comentário mudarem), que chama o
`nps-resposta` com `{avisar_nps: obra}` (`migrations/2026-12-02_nps_nota_baixa_avisa.sql`).
Nada vai ao cliente. Ensaiado pelo caminho do formulário, sem gravar: nota 7 avisa, a
mesma resposta de novo não, nota que cai para 6 avisa outra vez, nota 10 não, nota
digitada pela equipe não. A nota da DOLORES é de antes e não foi avisada (§10).

⚠️ **Resposta que a IA não entende com segurança também avisa** (05/12, `nps-resposta` v6).
Com a confiança da leitura abaixo de 7, a resposta não era registrada e a função devolvia
`avisar_equipe` sem avisar ninguém. Hoje a pós-venda recebe no privado *"🤔 Resposta da
pesquisa para conferir"*, com o que o cliente escreveu, para registrar à mão na ficha
(*"➕ Registrar resposta que veio por fora"*). Vale quando a IA achou uma nota sem segurança e
quando, sem nota, o texto cita um número ("9 ou 10 sei lá"); obra que já tem nota não avisa.
Nada vai ao cliente. Ensaiado em modo simular, sem enviar: *"9 ou 10 sei la kkk"* avisa,
*"Nota 10!..."* registra, *"ok, obrigado pela instalação"* não faz nada.

⚠️ **O convite AUTOMÁTICO do Google sai UMA vez e nunca mais.** Quem agenda é o
`nps-resposta`, no instante em que a nota entra (`nps.google_agendado_para`); a
`nps-google-fila` manda uns minutos depois e apaga o agendamento. Não existe
segunda cobrança automática, e não vai existir: a segunda é **na mão**, pelo
botão *"⭐ Cobrar no grupo"* da ficha, onde o clique da pessoa é a aprovação da
regra 3.5 — ela lê o texto inteiro antes de mandar. O texto vem de
`nps_cobranca_google(obra)`, com o link saindo da `config.google_review_url`; nada
chumbado na tela. Ela recusa nota abaixo de 9, quem já avaliou e obra sem grupo.

**Desde 16/12 o pedido é curto, e o brinde se combina no grupo** (Vitor: *"otimizar melhor essa
mensagem ... depois que avaliar, me fale aqui no grupo se já deu tudo certo com a avaliação, pra gente
separar o nosso brinde para você ... sem um texto muito longo"*; `migrations/2026-12-16_google_pedido_curto.sql`
e `nps-google-fila` v4). O botão da ficha e o convite automático mandam o mesmo texto: *"⭐ Celia, pode
avaliar a Polaris no Google? Leva 30 segundos: (link) / Depois de avaliar, avise aqui no grupo e diga qual
brinde prefere, fone Bluetooth ou copo térmico, que a gente separa para você. 🎁"*, com a assinatura.
- Com o brinde já escolhido, *"avise aqui no grupo que a gente separa seu fone Bluetooth"*; com o brinde
  já entregue, *"avise aqui no grupo. 🙏"*.
- Saiu o link da página do brinde: perguntado, o Vitor escolheu *"Escolhe no grupo"*. O cliente diz no
  grupo qual quer, e a equipe registra na ficha.
- O nome vem da `obra_chamar`; empresa lê *"⭐ Pode avaliar a Polaris no Google?"*.
- Os 14 pedidos mandados às 10h45 de 16/12 tinham de 327 a 452 caracteres; o texto novo, de 183 a 269
  nos 22 promotores sem avaliação.
- O *"pronto, avaliei"* ou *"quero o fone"* do cliente conta como mensagem que pede resposta na escada da
  Isabela (`isabela-atendimento` v21). Antes, a triagem o lia como confirmação de algo que a Polaris
  pediu, que não precisa de resposta. Sem resposta da equipe, o vendedor é avisado com 1 hora útil e o
  grupo do pós-venda com 2.

Desde as 21h08 de 16/12, com a enquete ligada, a última linha manda votar na enquete logo abaixo, e o brinde e o
*"já avaliei"* vêm pelo voto (§4, "O brinde e o Google por enquete").

Testado: o texto do banco nos 22 promotores (a máscara de senha não muda nada); o convite automático no
Node, com o banco e a Z-API de mentira, 14 de 14 (o texto igual ao do banco nos quatro casos de brinde,
empresa sem nome, a leitura do nome que falha, sem grupo, token errado), e a v3 passa 8; a escada nos
três testes de sempre (21, 24 e 15, sem falha). No ar, o código das duas funções é igual ao repositório, e
o token errado leva 403. ⚠️ A triagem com a regra nova não foi testada com a IA de verdade numa conversa de
avaliação: nos 150 dias até 16/12 só um cliente escreveu que avaliou (em áudio, respondido na hora).

⚠️ **`nps_para_lembrete_google()` foi APAGADA em 17/09**, junto com a chave
`lembrete_google_max`. Não tinha chamador **no banco** desde que a fila virou
`google_agendado_para` — ficava na documentação parecendo viva. ⚠️ Mas a edge
function **`nps-lembretes`** (cron 18h30, seg–sex, `nps_lembretes_ativo = 1`)
chamava até a v3: a primeira parte dela (o pedido de Google) levava erro e passava calada
todo dia — não há segunda cobrança automática. Visto em 16/10. A v4 (16/12) tirou essa
parte; o lembrete do brinde não escolhido segue, com a enquete desde 16/12. A
`lembrete_google_dias` (3) **ficou**: é o corte de dias do aviso das 8h.
`registrar_lembrete_google()` também era morta e voltou, agora chamada pela
tela (com trava de `is_autorizado()`), para carimbar cada cobrança manual.

⚠️ **`nps.lembretes_google` conta mal até 17/09.** O `registrar_nps_manual`
grava `1` já no insert, e 44 dos 51 são o backfill que a equipe digitou entre
08/08 e 02/09 — não era lembrete nenhum. O KPI *"Lembretes enviados"* do
`metricas.html` lia esse campo e **foi removido** (§3.1). No lugar entrou a
divisão que importa: `automaticos` × `manuais` em `get_horarios_resposta`,
ou seja quanto veio da esteira e quanto veio da mão da equipe. Daqui em diante
o campo só cresce por cobrança de verdade.

⚠️ **Ser promotor já libera o convite — a ressalva não cala mais.** Decisão do
Vitor em 17/09. Até então o `nps-resposta` exigia `nota >= 9` **e** `tipo =
elogio` puro, e nota 10 com qualquer ressalva junto ficava sem convite **para
sempre**, porque o automático sai uma vez só. Hoje `pedeGoogle` é só
`nota >= 9`, e `avisaEquipe` virou condição **independente** (`ressalva ou nota
< 9`) — quem apontou algo continua acionando a equipe e agora também recebe o
convite. O **agradecimento** segue a ressalva, não o convite: quem reclamou
recebe *"obrigado pela sinceridade"*, nunca a comemoração.

Conferido em modo simular, sem gravar nem enviar: nota 10 com ressalva devolve
`pede_google: true, avisa_equipe: true`; nota 6 devolve `false/true`; elogio
limpo devolve `true/false`.

⚠️ **O convite e o aviso de ressalva saem quase juntos.** O agradecimento sai
na hora e o convite ~3 minutos depois, enquanto o aviso à equipe também acabou
de sair — ou seja, o cliente é convidado a avaliar publicamente **antes** de
alguém ter resolvido o que ele apontou. Foi decidido assim; se um dia
incomodar, o lugar de segurar é o `google_agendado_para` do `nps-resposta`.

⚠️ **O NPS é por CLIENTE desde 17/09** (decisão do Vitor). A tabela `nps`
continua **única por `obra_id`** — o que mudou é quem é *perguntado*:
`obras_para_nps()` exclui obra cujo `cliente_id` já respondeu em outra. A trava
**só vale quando `cliente_id` existe** (desde 02/12 toda obra ganha um, §4 "Obras";
até então as obras novas ficavam sem); sem ele cai no comportamento antigo,
por obra — o lado seguro, que nunca cala um NPS legítimo. Medido: **1 obra**
muda de comportamento, o eletroposto do Bassetto (4674, etapa 1), cujo cliente
já deu 10 na manutenção. Consequência a saber: quem comprar um **segundo
sistema** daqui a dois anos também não será perguntado.

**Medido em 17/09:** 55 obras ativas, 55 pediram a nota, **54 responderam
(98%)**, 54 promotores (nota ≥ 9 em todas), **52 avaliaram no Google**, 51
escolheram brinde, 50 entregues. 44 das 54 respostas são backfill manual — o
caminho automático tem 10 registros e é de setembro. O resultado é ótimo, mas
quem o fez foi a equipe; a esteira ainda está provando.

⚠️ **Quem avaliou e quem recebeu o brinde mora na tela "🎁⭐ Brinde e Google"**
(chip da Lista do `posvenda.html`), que lê `get_brinde_google()` direto da
tabela `nps`. Até 23/09 eram três chips soltos na Lista, e a Lista corta em
`etapa_numero >= 8` — obra de **manutenção** (vai só até a 4) não aparecia. O
"Google pendente" contava **0** com **2** pendentes de verdade: Fatima Rino
(3067) e Jose Antonio Bassetto, os dois nota 10 em manutenção.

⚠️ **O banco não sabe quando 41 dos 52 brindes foram retirados.** Nesses 41,
`entregue_em = brinde_em` **ao milissegundo**: o cadastro retroativo de 08/08,
14/08 e 02/09 carimbou escolha, avaliação e entrega de uma vez. Isso é marcação,
não retirada — só **11** têm data de retirada própria. O dado **não foi
corrigido** (regra 3.6; só quem entregou sabe). A tela diz *"marcado entregue no
cadastro de DD/MM · sem data de retirada"* em vez de afirmar o que ninguém
registrou. Se for preciso a verdade, é conferir com quem entregou.

### Resumo mensal por cliente e bandeira tarifária
**`resumo_mensal_obra(obra, mes)`** monta o resumo do mês de **um cliente**,
somando as usinas dele — nasceu em 29/09 com o **GILBERTO (4436)** de modelo,
a pedido do Vitor: geração e economia do mês e contra o anterior, cada usina,
o tempo (dias de sol, parcialmente nublados, nublados, dias de chuva e mm, no
lugar da usina principal), **dias sem geração com o previsto pelo sol**, o
acumulado desde a instalação, **quanto do investimento já voltou**
(`valor_projeto`) e a **bandeira tarifária** do mês (e a do mês seguinte, se a
ANEEL já definiu e mudou). Texto pronto para o grupo, **sem IA**: todo número
sai do banco. Não grava nada.

**Desde 16/12 a primeira linha traz o número do mês** (a proposta das mensagens curtas, aprovada em 15/12;
`migrations/2026-12-16_resumo_numero_na_primeira_linha.sql`): *"☀️ Maria, em novembro sua usina gerou 605 kWh:
R$ 484 de economia"* e, embaixo, *"⚡ 4% a mais que em outubro."* (ou *"Praticamente o mesmo que em outubro."*). Era
*"☀️ Resumo de novembro — sua usina"*, depois *"Olá, Maria! Aqui vai o resumo do mês:"*, a geração e a economia em
duas linhas. Os números são os mesmos (com várias usinas, a economia é a soma das linhas; com número do app, "≈"),
e o resto do resumo não mudou. Empresa sem "chamar de" lê *"Em novembro sua usina gerou..."*. Simulado nos 72
clientes de novembro antes de gravar: nos 71 com resumo, tudo depois da abertura saiu igual, byte a byte; os 71
textos somam 42.671 caracteres, contra 46.952. O primeiro com a linha nova é o de dezembro (05/01).

⚠️ **"Dias sem geração" não afirma causa.** Antes de 06/09 não existe
`usina_leitura`, então não dá para saber se a usina parou ou só não comunicou
— o texto diz *"sem registro de geração"* e o previsto. Só diz *"sem
comunicação (internet)"* quando o SolarView registrou datalogger offline no
período. E só conta a partir da **primeira geração** da usina (zero antes
disso é "não medi", armadilha 5) — sem essa regra, 10 das 15 "interrupções"
de agosto eram usina recém-ligada.

**Clientes modelo: o GILBERTO (desde 29/09), o JÚNIOR BASSETTO (desde 02/10) e o
RENATO, da academia ATA (4563, desde 04/11)** (decisões do Vitor). A lista é
`config.resumo_mensal_obras`. **Desde 02/12 o resumo vale para todo cliente do
pós-venda com usina** (Vitor: *"pode estender para os outros clientes"*;
`config.resumo_mensal_todos = 1`, `migrations/2026-12-02_resumo_do_mes_para_todos.sql`):
quem é cliente é a `obra_no_posvenda`, e os clientes modelo continuam na frente. O caminho:

1. **dia 2 em diante, 9h** (depois do fechamento do SolarView, 8h30 do dia 2) — a edge function `resumo-mensal` chama
   `resumo_mensal_enfileirar()`, que põe o resumo na régua (modelo `resumo_mensal`). **Desde
   06/12 a regra da aprovação automática decide na entrada** (abaixo): o que passa já entra
   aprovado; o resto entra `aguardando`, com o motivo. O aviso vai ao grupo do pós-venda
   (a partir da v4, 07/12);
2. a equipe aprova, **um a um**, na aba Hoje do Pós-venda (a mesma lista da régua), só o que a
   regra mandou para ela;
3. **dia 5 às 9h** — ou o **próximo dia útil** (`proximo_dia_util`: pula
   sábado, domingo e feriado cadastrado) — sai no grupo. **Nunca em fim de
   semana, nunca fora das 9h.** Não aprovado a tempo, a Lívia é avisada e sai
   às 9h do próximo dia útil depois da aprovação. O cron roda de 5 em 5 minutos, das 9h00
   às 9h55 (de 10 em 10 até 9h50 de 02/12 a 07/12), e cada rodada manda até
   `resumo_mensal_por_rodada` (11 desde 07/12; eram 15). O "falta aprovar" e o "falta o
   número" do cliente modelo vão só na rodada das 9h00.

⚠️ **O resumo sai devagar, para não derrubar o número da Isabela** (Vitor, 07/12: *"toma
cuidado para o número da Isabela não cair disparando muita mensagem ao mesmo tempo"*;
`migrations/2026-12-07_resumo_pausa_entre_envios.sql`). Na primeira leva de verdade, às 9h01
de 07/12, a v3 mandou 15 resumos em 26 s, 1,5 s entre um e outro. O número seguiu conectado
e os 15 voltaram dos grupos. Desde a v4, a pausa entre um envio e outro é
`resumo_envio_pausa_seg` (10 s, variando 20% para mais ou para menos), e a rodada não passa
de `resumo_rodada_max_seg` (110 s); o que não coube sai na rodada seguinte. Com isso uma rodada
manda ~10, e por isso o cron passou de 10 em 10 para 5 em 5 minutos (12 rodadas nas 9h, ~120
por manhã; eram ~66 resumos em novembro). A leva das 9h10 de 07/12 levou 4 s de preparo antes
do primeiro envio, e a das 9h00, ~60 s. O cron espera 60 s pela resposta, mas a função segue
depois disso: a régua das 17h já rodou 70 s assim (12 mensagens em 26/10). A régua usa 6 s
entre um envio e outro; as outras automações mandam poucas mensagens por vez.
**A v4 está no ar desde 10h07 de 07/12**, com o cron de 5 em 5 minutos e o aviso no grupo
(`resumo:grupo` no `avisos_destino`). Os 66 de novembro saíram ainda pela v3, em 6 levas de 10
em 10 minutos (15 às 9h01, quatro de 11 e 7 às 9h50); as 66 cópias voltaram dos grupos e o
número da Isabela seguiu conectado. A primeira manhã da v4 é a de 05/01 (dezembro).

### A aprovação automática do resumo do mês
Decisão do Vitor em 06/12 (*"vamos seguir sua recomendação referente aos relatórios. Pode
aplicar essa regra"*; `migrations/2026-12-06_resumo_aprovacao_automatica.sql`). Os 64 de
novembro foram aprovados em 2 minutos sem a tela dizer se a geração estava boa: a aprovação
não segurava nada. A pesquisa e os números que sustentam os limites estão em §10, "Aprovação
automática do resumo do mês". A regra mora em **`resumo_mensal_regra(obra, mes, resumo)`**,
que só avalia:

| decisão | quando |
|---|---|
| **sai sozinho** | de 70% a 130% do esperado (a usina contra as vizinhas nos mesmos dias de sol, `usinas_saude_calc` do fim do mês, ponderado pelo kWp) e até 15 dias sem dado |
| **para a equipe decidir** | abaixo de 70% ou acima de 130% (no total ou numa usina), sem como comparar, 16 a 29 dias sem dado, **primeiro resumo do cliente**, número do app do fabricante (usina sem API) |
| **não vai** | 30 dias ou mais sem dado em todas as usinas (o mês inteiro, em fevereiro): vira tarefa de ligar |

De 70% a 85% sai, mas o aviso lista (*"vale olhar"*); dois meses seguidos abaixo de 85% numa
usina sem causa anotada (`nota_geracao` ou causa vigente) vira **sugestão de visita**. Os
dias sem dado são os das interrupções que o próprio resumo mostra ao cliente; os dias em que
o cliente desliga não contam. Os limites são `config.resumo_auto_*`, e
`resumo_auto_ativo = 0` desliga (tudo volta a esperar a equipe; a avaliação continua).

- **Na entrada** (`resumo_mensal_enfileirar`): o automático entra `aprovada`, com
  `aprovada_por = 'regra automática'`; o motivo de quem fica para a equipe vai no
  `bloqueio_motivo`, que é a frase que a aba Hoje mostra junto do texto
  (`resumo_mensal_motivo`). Cada avaliação fica em **`resumo_avaliacao`** (regra 3.6).
- **Na hora do envio** (`resumo_mensal_conferir_envio`, chamada pela v4): o que **a regra**
  aprovou é refeito e reavaliado. Continua automático: sai com o texto refeito. Mudou de
  lado (a usina caiu, o dado chegou diferente): volta para `aguardando`, não sai, e o aviso
  diz *"voltaram para vocês"*. Sem conseguir conferir, não manda. **O que uma pessoa aprovou
  sai como ela aprovou.**
- **O aviso** (v4): no grupo do pós-venda com menção (`avisos_destino`, tipo `resumo`):
  quantos saíram pela regra, o que é para decidir e por quê, o que vale olhar, a visita
  sugerida e o que não vai.

**Simulado em novembro (06/12):** dos 66, 3 sairiam sozinhos (os únicos que já tinham
recebido resumo: Gilberto 80%, ATA 85% e MARASCA 89%); dos outros 63, 59 só por ser o
primeiro. Fora isso: IGREJA (41%), JACIR (18 dias sem dado), Tays (o açougue com 137%, ver
§10) e Júnior (número do app). Visita sugerida: Gilberto (Avenida Brasília 72% e 72%, Rua Luiz
P. Barreto 72% e 70%) e a casa do Renato (83% e 81%). A partir de dezembro, o primeiro resumo
já foi, e o esperado é que 3 a 5 por mês vão para a equipe.

⚠️ **O lote de 07/12 passou pela regra** (`migrations/2026-12-06_resumo_lote_0712_pela_regra.sql`):
Igreja, JACIR e Tays voltaram de "aprovado pelo Vitor" para `aguardando`, com o motivo e quem
tinha aprovado guardados. O "primeiro resumo" não contou: a aprovação dele já foi de gente.

⚠️ **08/12 não é feriado em Araçatuba** (Vitor, 07/12). A tabela `feriados` tinha *"Padroeira de
Araçatuba"* em 08/12 de 2026 e de 2027, e os dois foram desativados em 07/12
(`migrations/2026-12-07_0812_nao_e_feriado.sql`). Com o dia contado como feriado, a escada da Isabela
pararia em 08/12, e o cliente que escrevesse no grupo leria o aviso de feriado. Nenhum prazo de
vistoria nem mensagem da régua dependia dele. O feriado municipal de Araçatuba é o aniversário da
cidade, 02/12, que não está na tabela (§10).

**Medido em 02/12, novembro:** dos 69 clientes do pós-venda com usina, 60 entram na
régua. Ficam de fora 7 sem o número do mês de uma usina (a pós-venda é avisada uma vez) e
o Renato e o João Rillo, que saíram das mensagens.

⚠️ **Usina sem comunicação no mês** (pedido do Vitor: *"informando que dia tal ficou
desconectado do Wi-Fi, então esse mês não conseguimos acompanhar o dado"*). Os dias
zerados com o SolarView dizendo `datalogger offline` saem em **"📶 Dias sem internet"**:
*"De 25/11 a 30/11, a usina ficou desconectada do Wi-Fi, então não conseguimos acompanhar
a geração desses dias. Pelo sol, a geração esperada era de cerca de 113 kWh (≈ R$ 90),
que não estão no total acima."* Logo abaixo da economia vai *"Esses números não incluem
os dias sem internet (veja abaixo)"*. Sem leitura nenhuma no período (o nosso sistema
parado de 24/11 a 02/12, armadilha 50), vale a leitura de logo antes ou de logo depois. Os
outros dias zerados continuam em "⚠️ Dias sem geração". **A comparação com o mês anterior
só sai se nenhum dos dois meses teve dia zerado.** E quando o primeiro mês com dado é mais
de um mês depois da instalação (João Vitor, Arnaldo), o acumulado diz *"Desde setembro/2026
(desde quando temos o registro da usina)"* e o retorno do investimento não sai. Empresa e
igreja sem `chamar_de` leem *"Olá!"*, não *"Olá, Igreja!"*. No ensaio de novembro, 47 dos
69 textos saíram iguais aos de antes, byte a byte, e os outros 22 mudaram só por isso.

⚠️ **O disparo das 17h não manda este modelo**: `regua_modelos.envio_proprio`
tira o `resumo_mensal` da `regua_fila`. Sem isso, um resumo aprovado depois
das 9h sairia às 17h, contra o combinado.

⚠️ **O resumo antigo (dia 5, `mensagens-usina-auto`, escrito pela IA) está desligado
desde 02/12** (`pilula_mensal_ativa = 0`): com o resumo para todos, o cliente receberia
dois. Era por **usina**, teto de 25 por rodada, e pulava as obras do cliente modelo.

A linha **"🔌 desligada"** entra no texto a pedido do Vitor: dias em que o
cliente desligou (domingos, sábados, feriados), o que deixou de gerar pelo
sol desses dias e quanto de economia a menos no mês.

A bandeira vive em **`bandeira_tarifaria`** (mês, nome, R$/MWh), lida da ANEEL
(dados abertos) pela `radiacao-diaria` todo dia; a chuva de cada lugar, em
**`radiacao_dia.chuva_mm`**, na mesma rodada.

`usinas.desliga_dias_semana` guarda os dias em que **o cliente desliga a usina
de propósito** (0 = domingo). Zero nesses dias fica fora da saúde, do
`usina_estado`, do alerta do `usina-status` e dos "dias sem geração" do
resumo — que mostra esses dias em linha própria, com o custo. Hoje só a
**Rua São Bernardo do Gilberto** (`{0,6}`): ele desliga no domingo por receio
da parte elétrica (Vitor, 29/09), e os dados mostram metade dos sábados e os
feriados também. Sem a marca, toda segunda-feira a saúde dava **crítico**.

⚠️ **Usina sem API entra no resumo pelo número do app do fabricante — com "≈".**
Nasceu em 02/10 com o Júnior Bassetto: a Fundadores (Auxsol) está no SolarView,
mas as duas SolarEdge da fazenda solar só existem no app. Duas peças:

- `usina_geracao.origem = 'manual'`, lançado por **`usina_geracao_manual()`**
  (simular primeiro), com `parcial_ate` quando o app parou no meio do mês e
  `nota` dizendo de onde veio. **Não sobrescreve mês que veio da plataforma**;
  quando a API entrar, o upsert do `solarview-geracao` troca a origem e o
  `trg_usina_geracao_origem` limpa a marca — o dado da plataforma manda.
- `usinas.historico_kwh` / `historico_ate` / `historico_fonte`, gravados por
  **`usina_historico_definir()`**: o que a usina gerou **antes** do
  monitoramento daqui, lido no app. O resumo soma o histórico + os meses de
  `usina_geracao` **depois** de `historico_ate`. A Fundadores tem 17,88 MWh no
  app e o SolarView só tem desde maio (13,89 MWh): histórico de 3.990 kWh até
  30/04 (armadilha 27 de novo — a plataforma não devolve o passado).

No texto: número do app sai com **"≈"** e arredondado, mês parcial vira
*"(1 a 29/09)"*, e uma linha diz que o "≈" é do app do inversor. **A
comparação com o mês anterior só sai se TODAS as usinas têm os dois meses
inteiros** — antes, usina sem o mês anterior entrava como zero e a soma
comparava 3 usinas contra 1. *"Desde a instalação (mês/ano)"* só afirma o mês
quando a data de instalação é anterior ao histórico; a Fundadores diz 05/05/2026
no SolarView e gerou em 2025, então o mês sai em branco.

⚠️ A ficha (`obra_geracao_total`) **não** soma o histórico — mostra só o que é
medido aqui. O resumo do cliente mostra também o passado do app. Os dois
números diferem de propósito, e isso tem de ser dito se alguém comparar.

Desde 02/10 (pedido do Vitor) cada linha de *"Por usina"* traz também a
**economia em R$**, e uma linha *"Total"* fecha a lista. O total do mês — no
topo e no Total — é a **soma das linhas como aparecem** (número do app
arredondado a dezenas), para o cliente somar e bater: Júnior 8.450 + 7.650 +
3.025 = 19.125. Cada usina vai em duas linhas (nome; kWh · **R$**), com uma
linha em branco entre elas, e todo valor de economia sai em negrito — topo,
usinas, Total e acumulado (Vitor, 02/10: "junto ficava apertado"). O contato
621 foi regenerado com isso, mantendo o acumulado.
O **tempo** saiu do parágrafo corrido para uma linha por tipo de dia —
☀️ sol · ⛅ parcialmente nublado · ☁️ nublado, que somam o mês.
Aprovado pelo Vitor para **todos** os clientes modelo em 02/10; o 620
(Gilberto) e o 621 (Júnior) foram regenerados e seguem aprovados para 05/10.

⚠️ **A chuva vai junto do tipo de dia, não numa linha à parte** (15/10). A
versão de 02/10 dizia *"☀️ 17 dias de sol"* e, embaixo, *"🌧️ Choveu em 16
desses dias"* — o Vitor leu o resumo da Tays e achou confuso: parecia que
choveu nos dias de sol. Os números estavam certos; a chuva é que não é um
quarto grupo, ela cai **dentro** dos outros três. Hoje cada dia entra uma vez
só e a chuva vai entre parênteses, com o total em mm por último:
*"☀️ 17 dias de sol (3 com chuva rápida) · ⛅ 11 dias parcialmente nublados
(choveu em todos) · ☁️ 2 dias nublados (choveu nos dois)"* e *"🌧️ 155 mm de
chuva no mês — 62 mm só no dia 14/09"*. O dia mais chuvoso só aparece quando
explica o total (≥ 20 mm e ≥ 30% do mês). Dia de chuva continua sendo ≥ 1 mm.

`clientes.chamar_de` é o nome do *"Olá, ...!"* — sem ele, o primeiro nome do
cadastro, que para o Jose Antonio Bassetto Junior dava "Jose" e para a academia
dava "Ata" (é "Renato").

⚠️ **Usina que outra empresa instalou não entra no retorno do investimento**
(04/11, `migrations/2026-11-04_renato_no_resumo_do_mes.sql`). A academia tem três
usinas: a nossa (julho/2026, `obra_usina.papel = 'propria'`) e duas de 2021 de outra
empresa (`'herdada'`). Gerado como estava, o resumo dizia *"Desde a instalação
(julho/2025) ... 74,1% do investimento de R$ 59.872"* — somava as herdadas. Com
usina herdada, o acumulado vira *"Desde julho/2025 (desde quando temos o registro
das 3 usinas)"* e uma linha à parte diz o que **o sistema que instalamos** gerou e
quanto do investimento já voltou (9,6% em outubro) — o formato do piloto de
setembro que o Vitor aprovou. Sem usina herdada, o texto é o de antes, byte a byte.
E `usinas.apelido_cliente` é o nome que **o cliente** lê quando o da equipe é
interno: a *"Casa do dono (Renato Tozin)"* sai como *"Sua casa"*.

⚠️ **Usina que a Polaris instalou numa venda que não está no sistema também fica fora do retorno**
(10/12, `migrations/2026-12-10_usina_venda_anterior.sql`). O Alessandro (4865) tem o sistema de 2024
(7,7 kWp no SolarView, de uma venda anterior ao sistema) e o de 2026 (2,5 kWp, R$ 8.500). A de 2024
tem `obra_usina.papel = 'anterior'`: entra na geração do mês, no "Por usina" e no acumulado, e a
`fracao_polaris` devolve 0, como na herdada (fica fora da `usina_retorno` e dos marcos). O resumo de
novembro, refeito só para conferir, diz *"Desde julho/2024 (desde quando temos o registro das
usinas)"* e, embaixo, *"💡 O sistema novo (outubro/2026) já gerou 388 kWh · R$ 310 de economia. Isso
já é 3,7% do investimento de R$ 8.500."* Com usina herdada junto, vale o texto da herdada, com "O
sistema novo" no lugar de "O sistema que instalamos". Os 73 resumos de novembro dos outros clientes
saíram iguais, byte a byte, antes e depois da troca.

`usinas`, `usina_dia`, `usina_geracao` · `clima_dia` · `v_indice_dia` ·
`v_indice_regiao` (cidade com 5+ usinas ganha grupo próprio) ·
`regua_contatos` + `regua_modelos` · `usina_marco` · `nps` ·
`radiacao_dia` · `bandeira_tarifaria`

### Planos
`planos` (tabela de preço por faixa de módulos) · `plano_contratos` (o que
cada cliente assinou). Os **53 contratos até 15/09 eram todos cortesia de
R$ 0,00** — o módulo nunca tinha registrado dinheiro, e os painéis de receita
mostravam zero desde abril.

⚠️ **`plano_contratos.obra_id` e `regua_contatos.obra_id` são NOT NULL.** A
obra é a espinha: sem ela não existe contrato nem régua. É por isso que um
**cliente de plano** — quem paga o acompanhamento sem ter comprado a usina —
entra como obra de trilha `manutencao` com `cliente_externo = true` e
`valor_projeto` nulo. Não é venda: fica fora de conversão, margem e funil,
mas ganha régua, monitoramento e contrato.

Para quem a nota é emitida vive no **contrato**, não em `clientes`:
`nota_documento` aceita CPF (11 dígitos) ou CNPJ (14) e o tipo se deduz do
tamanho — não existe campo separado, para não divergir do número.

⚠️ **O plano mora no `posvenda.html`, não no card da obra.** Até 22/09 o
bloco "Plano de manutenção e acompanhamento" — seletor de plano, campos de
nota fiscal, "começa no 1º pagamento", "Registrar 1º pagamento" e "Encerrar
plano" — vivia no card do `painel.html`, e o Vitor pediu para tirar: o card
estava com informação demais, e plano é assunto de pós-venda. Não foi apagado,
mudou de casa — a ficha do cliente já **mostrava** o plano e não oferecia
nenhuma ação sobre ele (armadilha 14), e agora mostra e age.

Quem grava é **`plano_contrato_criar`**, e não mais o `insert` direto que a tela
antiga fazia: ela recusa um segundo contrato aberto, recusa cortesia esperando
pagamento e tem modo simular. O formulário da aba Planos e o da ficha são o
**mesmo** `formContrato()` — o que vinha de `sem_contrato` sempre foi só
preenchimento prévio.

⚠️ **Cliente de plano sem contrato some do painel.** `plano_cadastrar_cliente`
só cria o contrato quando o plano foi escolhido — deixar em branco é legítimo, e
`get_painel_planos` lê `from plano_contratos`, então o cliente ficava invisível.
Aconteceu em 16/09 com o **UNI AUTO POSTO DE ARACATUBA LTDA**: gravou cliente,
obra, **duas usinas** (235 kWp, 420 módulos), os dois vínculos em `obra_usina` e a
ficha — e **zero contrato** —, devolveu `ok: true` e não apareceu no
Acompanhamento. Desde então o painel devolve `sem_contrato`, a tela mostra a
seção **"Cliente de plano sem contrato"** com o botão de fechar, e
`plano_contrato_criar()` fecha o contrato numa obra que já existe (um contrato
aberto por vez — clicar duas vezes contaria receita em dobro).

⚠️ **Cortesia não tem pagamento para aguardar.** Cortesia com "começa no 1º
pagamento" ficaria em `aguardando_pagamento` para sempre: sem início, sem fim,
fora de todo número e sem ninguém para dar baixa. As **duas** funções recusam
(`plano_contrato_criar` e `plano_cadastrar_cliente`), e a tela já desmarca a
opção quando a cobrança vira cortesia. Conferido: a recusa vale mesmo quando a
trava da tela é contornada na mão.

⚠️ **A ficha financeira de cliente de plano nasce `dispensado = true`.**
`abre_financeiro_obra()` cria ficha para toda obra com etapa >= 1, e
`trava_campos_financeiro()` exige `preco_negociado` e `distancia_km`. Um
cliente de plano não tem nenhum dos dois e o cadastro ficava **impossível** —
descoberto na simulação, antes de gravar. A ficha continua existindo (o plano
gera receita e ela vai precisar de lugar), mas não cobra campo de venda.

A tabela do Completo vai até **125 módulos**. As faixas acima de 45 foram
criadas em 15/09 a partir da regra que a própria tabela já seguia — as duas
últimas faixas antigas sobem **exatamente R$ 20,00 por módulo/ano**, e o
preço é sempre o do **topo da faixa**:

`anual = 1.290 + 20 × (topo − 45)` · `mensal = anual ÷ 10,716`

Conferido contra o contrato real da Tays (120 módulos, R$ 2.990/ano e
R$ 279/mês): a razão da tabela devolve R$ 279,02, e a regra dos módulos dá
R$ 2.790 — os R$ 200 que faltam são o segundo endereço.

Acima de 125 fica a `completo_especial`, **sem preço de tabela de propósito**:
o valor é negociado e vive no contrato. Quem lê `planos` tem de tratar
`preco_mensal`/`preco_anual` nulos como "sob consulta"; `moedaBR(null)`
imprime `R$ 0,00`, que é número inventado indo para o cliente.

⚠️ **Endereço, não usina.** O Completo vende uma visita anual em cada
endereço, então a proposta soma `plano_endereco_adicional` por endereço além
do primeiro. A conta é
`count(distinct coalesce(endereco, cidade))` entre as usinas ativas do
cliente — o Gilberto tem **4 usinas e 1 endereço** e não paga extra. Quando
`endereco` está vazio a conta cai para a cidade, então ela **subestima**, que
é o lado seguro: nunca cobra a mais, e se corrige quando alguém preencher.

### Laudo de manutenção
⚠️ **Já existe, e já rodou ponta a ponta.** Não crie relatório de manutenção do
zero. O caminho inteiro está de pé: `checklist_itens` tem **11 itens próprios da
trilha `manutencao`** (9 obrigatórios, incluindo *"Apontamentos e laudo"*), o
instalador alimenta pelo `instalador.html` com o `instalador_token`,
`get_relatorio_publico` **filtra a checklist pela trilha** e devolve
`apontamentos`, e o `relatorio.html` muda sozinho o título para *Relatório de
Manutenção Preventiva/Corretiva* ou *Laudo de Avaliação Técnica*.

A prova: **Jose Antonio Bassetto** (corretiva, `manutencao-bassetto-2026-08`) —
35 fotos e vídeos em 19/08, 1 apontamento, termo assinado em **07/09**.

`obra_itens_relatorio` (via `salvar_secoes_relatorio`) **renomeia e oculta item
por obra** — foi assim que aquele laudo virou "Estrutura: folgas corrigidas e
reforço galvanizado" em vez do título genérico.

⚠️ **Obrigatoriedade é por tipo de manutenção.** `checklist_itens.obrig_tipos`
(`text[]`, nulo = todos os tipos) e a regra única `checklist_exige(obrigatorio,
obrig_tipos, tipo_manutencao)`. Hoje só *"Limpeza executada"* está marcada, com
`{preventiva}` — antes ela era cobrada numa **corretiva** em que a limpeza não
tinha sido aprovada, e virava cobrança falsa no grupo do instalador. **Três**
funções usam a regra: `get_status_relatorio`, `obras_cobranca_fotos` e
`get_obra_instalador` — essa última para a estrela que o instalador vê no
celular seguir o mesmo critério.

⚠️ **Cada visita tem a SUA obra de manutenção, e é dela que sai o laudo.**
`plano_visita.obra_id` aponta para uma obra criada por `plano_visita_abrir_obra()`
— trilha `manutencao`, etapa 1, herdando cliente, grupo, endereço e a data
prevista. Não foi preciso inventar relatório de visita: obra de manutenção já
traz link do instalador, checklist de 11 itens, fotos, apontamentos e relatório
público. **Uma obra por visita** é o que impede visitas de anos diferentes de
apontarem todas para o mesmo link.

É seguro do lado financeiro porque `abre_financeiro_obra()` nasce com
`dispensado = true` para **qualquer** obra de trilha `manutencao` — o mesmo
motivo pelo qual o cliente de plano consegue ser cadastrado.

`plano_visita_registrar` cai em `plano_visita_laudo_da_obra()` quando ninguém
colou link, e devolve `laudo_automatico`. Ela usa a obra da visita e, **se a
visita ainda não tiver obra**, cai na obra do contrato — as visitas antigas não
ficam sem nada. **Relatório sem foto não vira laudo**, de propósito: o cliente
abriria uma página vazia. A URL sai de `config.relatorio_base_url`.

⚠️ `obra_relatorios` guarda **PDF anexado à mão** (`origem = 'arquivo'`, 37
registros). O laudo que o sistema gera **não** é arquivado ali — ele vive como
link para o `relatorio.html`.

### Visitas do plano
**A primeira visita do sistema nasceu em 16/09**: UNI AUTO POSTO, prevista para
**16/12/2026**, no meio da cortesia de 6 meses. Ela ficou **uma só** porque as
duas usinas dele estão no mesmo lugar — o `endereco` estava escrito de dois
jeitos (`AREA RURAL CLEMENTINA` e `CLEMENTINA`) e foi padronizado, decisão do
Vitor. A visita ancora na usina de **maior potência** do endereço (129,60 kWp),
que é o critério da própria `plano_visitas_gerar`.

⚠️ **Endereço escrito de dois jeitos vira endereço a mais.** A conta de visitas
e a de `plano_endereco_adicional` são as duas `count(distinct endereco)`: texto
divergente cobra R$ 200/ano a mais e manda a equipe à mesma cidade duas vezes.
Antes de gerar visita para cliente com várias usinas, **olhe os endereços**.

`plano_visita` (contrato → endereço → prevista/realizada, com laudo). Nascem
**uma por endereço**, no meio do período, por dois caminhos: quando
`plano_registrar_pagamento()` dá baixa no contrato que esperava pagamento, e
quando `plano_contrato_criar()` fecha um contrato que já nasce **ativo**
(cortesia, ou pago com data de início informada).

⚠️ **O segundo caminho não existia até 16/09.** `plano_visitas_gerar()` só era
chamada pelo registro de pagamento, então contrato nascido ativo prometia visita
e não marcava nenhuma. Não aparecia porque as 54 cortesias antigas são todas
`essencial`, que tem `inclui_visita = false` — o buraco só podia surgir no dia
em que existisse um **Completo ativo**, e foi o UNI AUTO POSTO. `plano_visitas_gerar`
é idempotente e checa `inclui_visita` e `inicio` sozinha, então chamar nos dois
lugares é seguro. A tela conta separadamente as **realizadas sem laudo**:
laudo com foto é o que o fabricante pede no acionamento de garantia.

### Fim da cortesia
Os 54 contratos ativos são **todos cortesia de um ano**, e o cliente não tem
como adivinhar que ela acaba. `plano-vencimento` avisa em **D-30 e D-7** pela
`contratos_para_avisar()`, e desde 15/09 o texto distingue cortesia de
renovação paga: diz que foi cortesia, lista **o que para de acontecer**
(monitoramento, aviso de parada, relatório) e só então traz o preço da faixa
do porte dele. Ainda não disparou para ninguém — o **primeiro vencimento é
17/04/2027**.

**Desde 02/12 esse aviso passa pela aprovação** (Vitor: *"não pode enviar direto"*;
`migrations/2026-12-02_fim_de_plano_pela_regua.sql`). A `plano-vencimento` (v7) põe o
texto na régua como `aguardando`, no modelo `plano_vencimento` (de evento: o D-30 e o
D-7 de cada contrato, e de novo a cada renovação). Ele aparece em Pós-venda › Régua,
conta no selo e, aprovado, sai no disparo das 17h no grupo. Sem grupo, a régua não
manda e a equipe recebe "avisar à mão". A assinatura é "Equipe Polaris Energia Solar",
para o webhook não ler o aviso como resposta de gente. Até 02/12 ele saía direto ao
cliente, com preço e oferta.

`plano_contratos.desfecho` guarda **como** o contrato terminou —
`renovou` · `nao_renovou` · nulo enquanto aberto. Antes disso, cortesia que
virou plano pago e cortesia que se perdeu ficavam as duas em `encerrado`, e
não dava para responder "de 54 cortesias, quantas viraram cliente?".
`plano_desfecho()` fecha a antiga e, quando renovou, **cria a nova na mesma
chamada** (herdando obra, CPF/CNPJ e nome da nota), já em
`aguardando_pagamento` — plano só começa quando o dinheiro entra. Não apaga
nada: a antiga fica com o desfecho carimbado e a nova aponta para ela na
observação. Fechar duas vezes é recusado com a data do primeiro fechamento.

O botão "fidelizou?" no painel só aparece a **90 dias ou menos** do
vencimento e **nunca** em contrato aguardando pagamento — ali `dias` é nulo, e
`n(null)` devolve `0`, que passaria por "vence hoje".

### Autoleitura
`unidade_consumidora` (o relógio; um cliente rural pode ter vários) +
`uc_leitura_prevista` (o calendário que a conta de luz mostra, com
`responsavel` = cliente ou distribuidora). Só as de responsabilidade do
**cliente** geram aviso.

⚠️ **Não entrou na régua de propósito.** O índice único da `regua_contatos`
dá **uma mensagem por modelo por obra** nos modelos de calendário (ver
"Régua: calendário × evento" acima). Autoleitura é mensal, então ou criaria um
modelo por mês ou pediria a marca `repetivel`. Ganhou casa própria.

**Ligada desde 15/09**, com os horários que o Vitor definiu: **9h o aviso do
dia** (quem lê o relógio faz de manhã) e **18h a véspera** (depois da régua das
17h, para não disputar). Quem envia é a edge function `autoleitura-aviso`, no
mesmo desenho do `regua-disparo`: `verify_jwt` false, autorizada pelo
`cron_token`, e só marca como avisado **depois** que a Z-API aceita.

Aceita `{"simular":true}`, que lista quem receberia sem enviar nada.

Para desligar não se mexe em cron nem em código:
`update config set valor='0' where chave='autoleitura_ativo'` — a função lê a
chave em toda rodada.

⚠️ **Pode ser mais de um WhatsApp pessoal** (02/10).
`unidade_consumidora.telefones_extra` guarda quem **também** recebe o lembrete
daquele relógio, além do telefone da obra. Caso que pediu: na fazenda do
UNI AUTO POSTO quem lê o relógio é o **caseiro** (o telefone da obra,
18 99704-1415) e o dono, **Júnior Bassetto** (18 99791-0910), quer receber
junto. A `autoleitura_fila_svc` devolve os números separados por vírgula e a
`autoleitura-aviso` (v3) manda um envio por número; o aviso conta como
enviado se pelo menos um canal aceitou. A régua **não** mudou.

⚠️ **A autoleitura é o único lugar com canal pessoal.** Desde 16/09 ela manda
no grupo **e** no WhatsApp pessoal do cliente, e só marca como avisado se pelo
menos um dos dois aceitou. Isso **não encosta na régua**: a autoleitura tem
edge function própria, então o canal pessoal aqui não passa pela
`regua-disparo`. **A régua continua só no grupo** — ali sim mexer no canal
significa mexer na trava dos 17h.

Cobertura: **72 das 73** obras ativas têm celular cadastrado, 73 têm grupo. A
fila aceita quem tem grupo **ou** celular.

⚠️ **Na ficha do cliente a seção só aparece para rural ou para quem já tem
relógio cadastrado** (decisão do Vitor, 23/09 — antes aparecia em **toda**
ficha, vazia, para 2 clientes que usam). A regra **não** é só
`categoria = 'rural'`: os dois que têm relógio (Tays e UNI AUTO POSTO) estão
como `comercial` — a obra é o açougue e o posto, o relógio é o do rancho.
Para cadastrar o primeiro relógio de quem não é rural: aba Planos → Autoleitura.

### Lançar e corrigir as datas
A conta de luz mostra as "Próximas Leituras" em bloco. `uc_leituras_salvar_lote`
grava todas de uma vez; linha em branco é ignorada sem virar erro, e data
inválida vira aviso sem derrubar as outras.

`uc_leitura_atualizar` corrige uma data. `uc_leitura_apagar` **recusa apagar o
que já virou mensagem para o cliente** — regra 3.6: data futura digitada errada
não é histórico, aviso que já saiu é.

`autoleitura_resumo_texto(uc)` monta o calendário inteiro para mandar no grupo,
e **só promete o canal pessoal quando a obra tem celular** — sem número, diz
apenas "aqui no grupo".

⚠️ O botão "Enviar o calendário no grupo" **não marca as leituras como
avisadas**, de propósito. O calendário é informativo; marcar ali calaria os
lembretes da véspera e do dia, que é o oposto do que ele serve.

### Quem recebe o quê
`equipe` tem dois papéis, e é por eles que as automações escolhem o destino —
não pelo nome nem pelo número:

| coluna | quem é hoje | o que chega |
|---|---|---|
| `resp_posvenda` | Lívia de Paula | 21 tipos de aviso: conferência das 7h30, pendências das 8h, obras sem usina, régua das 11h, mensagens da IA para aprovar, resumo do mês, autoleitura, aniversário, usinas para olhar, mensagem que não chegou, cliente esperando há 2 h, conversa que a IA não consegue ler (12/12), cada resposta do Wi-Fi da instalação, com a rede conferida pela marca e se a senha veio (15/12), indicação, "pediu para sair?", número desconhecido no privado, nota baixa, resposta da pesquisa para conferir (05/12), o voto na enquete do brinde e do Google (16/12), transcrição parada e tarifa |
| `resp_alertas` | Vitor | obras há 30 dias ou mais (8h, todo dia), vencimento de plano, transcrição parada |

`definir_responsavel(equipe, funcao)` troca a pessoa (`is_admin()`), e
`get_responsavel_posvenda()` diz quem são os dois. A tela é **👥 Equipe ›
Responsáveis**, no painel (02/12, item 11). Desde 05/12 ela mostra a lista inteira de cada papel
(18 e 3; 19 e 3 desde as 20h15 de 12/12, #96, com o aviso de leitura que falha da escada; 20 e 3 desde 15/12, com o
Wi-Fi da instalação; 21 e 3 desde as 21h12 de 16/12, #113, com o voto na enquete do brinde e do Google); aviso novo entra lá
(`AVISOS_POSVENDA` e `AVISOS_ALERTAS` no `painel.html`) e aqui. A frase de cima dizia que só os quatro avisos
fixos iam ao grupo e *"o resto, no privado"*; desde 12/12 diz que os da pós-venda vão ao grupo, o de 1 hora
vai ao vendedor e os de alertas vão no privado. O site serviu o painel novo às 20h15, igual à `main`, com a sintaxe validada e o teste
do Chromium (16 de 16) repetido contra o arquivo publicado.

**Desde 02/12 os avisos seguem o papel** (item 11): a `alerta-prazos` lê
`resp_alertas`, e a `transcrever-fila` (crédito da OpenAI) e a `criar-grupo` (quem
entra no grupo novo) leem `resp_posvenda` e `resp_alertas`. As chaves de número
(`alerta_destinos`, `alerta_credito_destinos` e `grupo_fixos`) ficaram só de reserva,
para quando ninguém estiver no papel. Quem recebia não mudou. A confirmação do "Criar grupo"
no painel diz os nomes desde 05/12 (*"o cliente, Jefferson Yamada (vendedor), Livia de Paula
(pós-venda) e Vitor Carvalho (alertas)"*, `quemEntraNoGrupo`); antes dizia "engenharia +
pós-venda", e a engenharia nunca entrou.

⚠️ **O papel da pessoa (`equipe.papel`) não escolhe aviso nenhum** (levantado em 02/12, nas
~50 funções). Quem recebe sai das marcas `resp_posvenda` e `resp_alertas`, do vendedor da obra
(o aviso de 1 h da escada e a indicação nova) ou da equipe de campo da obra (no grupo dela).
Financeiro e engenharia não recebem nada. Desde 05/12 o cadastro bate com quem faz o quê: a
Lívia passou de "Engenharia" a "Pós-venda", e a Ana Claudia de "Vendedor" a **"Financeiro"**
(papel novo), com "também vende" marcado. Ela é a vendedora de 12 obras, e a lista de
vendedores do card e do financeiro aceita o papel "Vendedor" **ou** a marca `vende`
(`migrations/2026-12-05_papeis_da_equipe.sql`). E o "Falar no WhatsApp" do `cliente.html` e do
`nps.html` segue quem está na pós-venda: o `get_acompanhamento` e o `get_nps` devolvem
`whatsapp_posvenda` (`contato_posvenda_whatsapp()`), e o número do código ficou de reserva
(`migrations/2026-12-05_whatsapp_da_posvenda.sql`). A revisão, com as 7 decisões do Vitor e as 5
correções, está em https://claude.ai/artifact/14aH4BeZm52NSuRxk62zf8 (§10).

**O grupo do pós-venda** ("Polaris - Pós venda", criado pelo Vitor em 02/12) está em
`config.posvenda_grupo_id`. Quem está no grupo se confere sem gravar nada, pelo
`resolver-grupos-lote` (v12) com `{convite, membros: true}`. Ele procura a Isabela pelo
telefone **e pelo LID** (armadilha 54). Desde 06/12 ele tem também `{membros_lote: [grupos]}`,
só leitura e até 40 grupos por chamada: devolve o núcleo do telefone de quem está em cada grupo,
sem a equipe e sem a Isabela. Ele usa a consulta leve da Z-API (`light-group-metadata`), porque a
completa (`group-metadata`) respondeu *"The smartphone is not responding"* em cada grupo do lote.
Nos 114 grupos de cliente, a Isabela veio pelo LID em todos, e os clientes, pelo telefone.

**Desde 03/12 os quatro avisos fixos do dia vão ao grupo, com menção à Lívia** (Vitor: *"liga
tudo"*; no ar às 10h52). São a conferência das 7h30 (`conferencia-diaria`), as pendências
das 8h (`alerta-pendencias`), as obras sem usina no monitoramento das 10h40
(`solarview-vincular`) e a régua das 11h (`regua-resumo`). Quem decide o destino é
`config.avisos_destino`, em pares `tipo:destino` (`conferencia`, `pendencias`, `vinculo`,
`regua_resumo`; destino `grupo`, `privado` ou `ambos`; tipo fora da lista vai no privado). Se o
envio ao grupo falha, o aviso vai no privado, como antes. O código é o `avisar_equipe.ts`, o
**mesmo arquivo** nas quatro funções: mudou um, copie para os outros. A menção segue a Z-API
("Mencionar membro"): `@<número>` no texto e `mentioned: [<número>]` no corpo. O aviso de 1 h
ao vendedor e os outros 13 avisos da pós-venda continuam no privado. O número de final 0335,
que está no grupo sem cadastro e lê esses avisos, é da empresa (Vitor, 04/12). Quem usa é a Lívia: desde a noite de
18/12 ele está no cadastro dela, como segundo número (`equipe.telefones_extra`; Vitor: *"pode aprovar esse número
sim"*; `migrations/2026-12-18_livia_segundo_numero.sql`). Por ele ela aprova e confirma ação no grupo, e a resposta dela
no grupo do cliente fecha a espera. As 5 mensagens dela na 5171 e as 8 do grupo do pós-venda passaram a ser da equipe.

**Desde a noite de 07/12, a segunda fase** (Vitor: *"pode continuar com a segunda etapa já"*).
As outras 13 funções que avisam a equipe passaram a usar o mesmo `avisar_equipe.ts`, cópia
idêntica (md5 5caad3ca…4974; são 17 pastas com ele). Publicadas sem mudar o comportamento, com
o código publicado igual ao do repositório e 403 com token errado antes e depois. Os tipos e as
funções:
- `indicacao` (`alerta-indicacao` v5; o aviso ao vendedor segue no privado);
- `aniversario` (v5), `autoleitura` (v5), `entrega` (`entrega-conferir` v2), `marcos` (v4);
- `ia_aprovar` (`mensagens-usina-auto` v9), `regua_disparo` (v6), `tarifa` (v2);
- `transcricao` (`transcrever-fila` v4), `usinas` (`usina-status` v8);
- `escada` (`isabela-atendimento` v8: o aviso de 2 h, a sugestão sem menção e o de 1 h quando a
  obra não tem vendedor; o de 1 h ao vendedor segue no privado);
- `nps` (`nps-resposta` v7);
- `optout` e `privado_desconhecido` (`webhook-whatsapp-v2` v9).

Às 20h08 de 07/12, 12 tipos foram para o grupo em `config.avisos_destino`. O `optout` e o
`privado_desconhecido` ficaram no privado até a v9 do webhook provar com mensagem de verdade. A
v9 subiu às 20h03. No teste local contra a v8, 25 de 25 conferências passaram. **Provada em
08/12:** das 20h14 de 07/12 às 11h00 de 08/12, 134 chamadas da Z-API, todas com a versão 9 e
status 200, e 76 mensagens gravadas. Os dois avisos foram ao grupo em seguida
(`migrations/2026-12-08_avisos_optout_privado_no_grupo.sql`): hoje são 19 tipos, e nenhum aviso
fixo da pós-venda fica no privado. Nenhum dos dois aconteceu ainda, então o primeiro de cada um é
a prova de que chega ao grupo. ⚠️ Duas diferenças pequenas: o envio só conta
quando a Z-API devolve o id da mensagem (antes bastava o HTTP 2xx), e uma exceção no envio vira
`ok: false`, não erro 500.

**Desde 12/12 a resposta não leva mais o token da Z-API** (Vitor: *"Sim"*). Numa falha de rede, o
erro do `fetch` traz a URL inteira da Z-API, com o id da instância e o token, e ia parar no
`net._http_response`, onde a resposta de cada cron fica 6 horas. A `semSegredo()` do
`avisar_equipe.ts` troca a URL da Z-API por `[Z-API]` e o valor das quatro chaves da Z-API por
`***`. Ela limpa o erro do helper e a resposta inteira de cada uma das 18 funções que usam o helper
(a `json()` de cada uma passa por ela), porque o erro de um envio direto, sem o helper, também volta
na resposta. São 18 pastas com a mesma cópia (md5 6445ec01…; a 18ª é a `resumo-mensal`; desde 15/12, 19, com a
`wifi-resposta`; desde 18/12, 20, com a `aviso-conta-2027`): mudou uma,
copie para as outras. No teste, a versão de antes deixava 8 letras do token passarem, e a nova, nenhuma;
o JSON da resposta continua válido e o aviso sai igual. Publicadas em 12/12, a primeira às 12h33 (a
`alerta-pendencias` v13) e a última depois das 20h (o `webhook-whatsapp-v2` v18). Nas 18, o que foi enviado
é igual ao repositório (a `isabela-atendimento` também lida de volta), a chamada com token errado leva 403,
e os registros das chamadas seguintes já mostram a versão nova. O webhook passou no modo simular (achou a
obra, não gravou nada).

**Na mesma noite, as outras 19 funções que falam com a Z-API** (sem o helper) ganharam o
`sem_segredo.ts` (Vitor: *"Sim"*), com a mesma `semSegredo()`, em cópia idêntica nas 19 pastas (md5
961f3d6a…). A `json()` de cada uma passa por ela. São elas:
- `notificar-grupo`, `criar-grupo` e `resolver-grupo`, as três que o painel chama, com login;
- `foto-obra`, `lembrete-instalacao`, `cobranca-fotos`, `alerta-prazos`, `alerta-espera` e `plano-vencimento`;
- `aprovacao-grupo`, `isabela-grupo`, `grupo-posvenda-postar`, `resolver-grupos-lote`, `campanha-optin` e `iptu-aviso`;
- as quatro da pesquisa: `nps-envio-v2`, `nps-agradecer`, `nps-google-fila` e `nps-lembretes`.

Fora do ar, com a Z-API caindo, o `notificar-grupo` e o `resolver-grupos-lote` devolviam o token antes e não
devolvem depois; as outras respostas saíram iguais. Publicadas de 20h43 às 22h08 de 12/12. Em todas:
- o que foi enviado é igual ao repositório;
- o `verify_jwt` ficou como estava (`true` só nas três do painel);
- a chamada com token errado leva 403 (sem login, 401 nas três do painel);
- os registros já mostram a versão nova.

A `isabela-grupo` (v9), a `aprovacao-grupo` (v3) e a `plano-vencimento` (v8) passaram no modo simular, e a
`resolver-grupos-lote` (v13) leu o status real da Z-API. Toda função no ar que fala com a Z-API passa a
resposta por uma das duas cópias: mudou a `semSegredo()`, mude no `avisar_equipe.ts` e no `sem_segredo.ts`.
Desde 16/12 o `sem_segredo.ts` está em 20 pastas: a 20ª é a `zapi-status` (§4, "O aviso de «lido» da Z-API"). O
comentário do arquivo ainda diz 19, de propósito: mudar o comentário mudaria o md5 das outras 19 cópias.

**Uma automação de fora também fala com o cliente pelo número da Isabela** (achado em 03/12). Às 7h01, a
Rosilei (4373) recebeu no WhatsApp pessoal duas mensagens que não saíram do nosso sistema:
*"Seu sistema solar completou 6 meses de operação — e esse é o momento ideal para uma
manutenção preventiva... essa perda pode chegar a 20% ou mais"* e *"Meio ano de energia
solar... Veja sua geração acumulada no Solarz... indique e ganhe"*, assinadas *"equipe
Pós-Venda Polaris Energia"*. Saíram pela Z-API (`via_api = true`), mas nenhuma função nossa
rodou naquele minuto e nenhum texto nosso tem essas frases. A origem ainda não está achada: o
texto cita o Solarz, mas o Vitor diz que não tem automação nenhuma no SolarZ, só no SolarView
(03/12). Só apareceu porque, desde 02/12, o webhook grava o privado da Isabela; antes disso,
não há como saber desde quando a automação manda nem para quantos. Nos grupos não há nada
parecido desde 15/10. Ela fura a regra 3.5 (ninguém aprova) e repete a régua (6 meses,
indicação). Às 7h24 o Lourival, do telefone da obra, respondeu em áudio perguntando das
revisões "que estão na garantia", e a conversa seguiu no grupo. Achar a origem (as automações
do SolarView, e se o número da Isabela ainda está conectado ao SolarZ) e decidir se continua é
do Vitor (§10).

**A equipe de campo recebe no grupo dela; sem grupo, no WhatsApp do telefone** (Vitor, 06/12:
*"quando não tem grupo... dispara a mensagem direto no pessoal do instalador; quando tiver o
grupo, aí prioriza a mensagem no grupo"*; `migrations/2026-12-06_equipe_sem_grupo_no_privado.sql`).
Bruno GGX (São Carlos) e Guilherme Carvalho (Bauru) não têm grupo, e até então o aviso de
agendamento do painel dizia "cadastre o grupo" e os crons pulavam calados. A regra é uma só,
**`equipe_destino(equipe)`**: o grupo; sem grupo, o telefone com 55 (só equipe ativa); nenhum
dos dois, ninguém. Ela vale para os quatro avisos da equipe: o agendamento, a remarcação e o
link do checklist do painel (o `notificar-grupo` v19 aceita `{equipe_id}` e escolhe o destino
no servidor; o número nunca vem da tela), a "Agenda de amanhã" (`obras_para_lembrete`), a
cobrança das fotos (`obras_cobranca_fotos`) e o "Checklist concluído" com as 4 fotos
(`obra_para_instalador_grupo`). O texto é o mesmo nos dois canais. A reserva contra repetição
(armadilha 46) vale também no privado, e a conferência de entrega (armadilha 47) não olha o
privado (só grupo de cliente). O banco e o `notificar-grupo` foram ao ar em 06/12 à tarde; o
painel, às 18h08 (#94). O site serviu o painel novo às 18h08, igual à `main` byte a byte, com a
sintaxe validada no arquivo publicado. Os testes do Chromium, repetidos contra ele, passaram:
equipe sem grupo 22 de 22, e item 7, card e Fast Track sem falha.

**Uma pessoa, mais de um número** (14/10). `equipe.telefones_extra` guarda os
outros números de quem escreve nos grupos — hoje o Jefferson (…1313 no
cadastro, …9456 no extra). Serve **só para reconhecer** quem escreveu: o
`equipe_por_fone()` é o único lugar do banco que identifica a equipe pelo
telefone, e os avisos continuam indo para `equipe.telefone`. Antes disso, o
que ele mandava do segundo número entrava como mensagem de **cliente**: não
fechava a pendência de ninguém e podia virar "cliente esperando". As 5
mensagens antigas foram corrigidas (o texto ficou; mudou quem escreveu).

### Os avisos do grupo do pós-venda, mais curtos
Pedido do Vitor às 9h40 de 16/12 (*"otimizar ao máximo as mensagens que a gente fica mandando no grupo, para não ficar um
grupo cheio de mensagens sem entender nada. E eu reparei, quando tem vários clientes e a gente clica ali em mais, não
consigo ver todos os clientes"*). O estudo, com o antes e o depois de cada aviso:
https://claude.ai/artifact/6auGV33pZAUFrWgkQv33HT. No ar das 10h às 10h47 de 16/12:
- o banco: `migrations/2026-12-16_pendencias_lista_inteira.sql` e `..._aprovacao_lista_curta.sql`;
- as funções: `alerta-pendencias` v15, `mensagens-usina-auto` v13, `regua-resumo` v6, `conferencia-diaria` v4,
  `solarview-vincular` v15, `isabela-atendimento` v20 e `regua-disparo` v9.

Nada do que vai ao cliente mudou.

**Os números** (o grupo gravado de 11 a 15/12):
- num dia útil, de 12 a 22 mensagens automáticas da Isabela, de 147 a 260 linhas, a maioria com menção à Lívia;
- a lista das 8h tinha de 52 a 56 linhas e escondia clientes em dois cortes. A função mostrava 6 nomes por seção ("...e
  mais 3"), e o banco já entregava no máximo 10 (armadilha 70). Em 16/12 ela mostrou 27 nomes e escondeu 29, e o título
  dizia *"10 promotores sem avaliação no Google"* quando eram 22;
- o mesmo assunto saía duas vezes: a régua às 11h e às 17h, as mensagens para aprovar às 10h20 e às 10h35. As obras sem
  usina saíam todo dia, inclusive no fim de semana, e em dois pares de dias a lista era a mesma, letra por letra;
- das 33 sugestões de resposta que a escada mandou ao grupo de 20/11 a 15/12, a equipe usou 1. Em 25 respondeu outra
  coisa, e em 7, por áudio ou telefone. Às 10h de 16/12, com dois clientes ao mesmo tempo, a sugestão de um ficou entre o
  aviso e a sugestão do outro.

Refeito com as regras novas, o dia 15/12 passa de 18 mensagens e 207 linhas para 15 e 117, e de 13 menções para 8. As
mensagens que pedem ação (a lista para aprovar e cada cliente dela, cliente esperando, Wi-Fi) continuam todas.

**O que mudou, aviso por aviso:**
- **8h, pendências** (`alerta-pendencias` v15; o texto mora em `montar.ts`). Todo dia útil, só o que é para hoje, com
  menção:
  - o Wi-Fi da instalação dos próximos dias;
  - a usina sem internet ou parada, com quantos avisos o cliente já recebeu e *"ligar para o cliente"* depois do último;
  - a indicação nova, a resposta para tratar e a geração faltando.

  Sem nada disso, não sai mensagem. No primeiro dia útil da semana (`primeiroDiaUtilDaSemana`: a segunda, ou o dia
  seguinte ao feriado) vem logo abaixo a **lista da semana**, inteira e sem menção: usinas sem dado, conexão instável,
  promotores sem Google, brindes, clientes sem pesquisa e quantos estão sem aniversário. Nenhuma seção corta nome, e a aba
  Hoje continua com tudo. O nome sai curto (*"Maria Teresinha #4950"*). `{semanal: true}` força a lista da semana, e o
  simulado devolve as duas mensagens;
- **o banco** (`pendencias_posvenda`): as listas vêm inteiras (saíram os `limit` de 10, 20 e 30), com o nome como
  desempate da ordem. A geração faltando é só da trilha padrão e sem a obra com `sem_monitoramento`: o eletroposto do
  Bassetto (4674) e a preventiva do Bruno (3655) apareciam todo dia, e nunca vão ter geração;
- **10h20, mensagens escritas pela IA** (`mensagens-usina-auto` v13): com a aprovação pelo grupo ligada
  (`aprovacao_grupo_ativa` e `aprovacao_grupo_auto`), o aviso não sai. A lista das 10h35 leva as mesmas mensagens, 15
  minutos depois. A resposta traz `aviso_pela_lista`;
- **10h35, a lista para aprovar** (`aprovacao_grupo_montar`): a primeira lista do dia traz os nomes primeiro e a
  instrução numa linha só, no fim. Com 4 itens, foi de 709 para 488 caracteres, e os nomes, da linha 11 para a 3. A
  mensagem de cada cliente, logo abaixo, não mudou: é respondendo em cima dela que se aprova;
- **10h40, obras sem usina** (`solarview-vincular` v15): sai quando a lista muda (entrou ou saiu uma obra), quando uma
  usina foi ligada sozinha ou na segunda. Vem com todos os nomes (cortava em 8), 🆕 na obra nova e sem menção. A última
  lista avisada fica em `config.vinculo_aviso_ultimo`;
- **11h, régua de hoje** (`regua-resumo` v6): o que sai às 17h, inteiro (cortava em 8) e sem menção. O que espera
  aprovação vira uma linha, porque já está na lista do grupo. Se nada sai e o resto está na lista, não sai;
- **17h, régua enviada** (`regua-disparo` v9): só quando um envio falha (a Z-API recusou), com menção e o nome de quem
  ficou sem a mensagem: *"⚠️ Régua das 17h: 1 mensagem não saiu (a Z-API recusou; 6 saíram)"*. O "N envios hoje" repetia
  a lista das 11h, e o *"2 contatos bloqueados — veja no painel"* era o mesmo todo dia. A resposta traz `falhas`;
- **7h30, conferência** (`conferencia-diaria` v4): o ponto novo em cima, com 🆕, e todos os pontos (cortava em 10). Saiu
  o ": *1*" ao lado do achado que já traz o número, e saiu a menção: é varredura, sem urgência. Continua saindo só com
  ponto novo ou que piorou;
- **cliente esperando resposta** (`isabela-atendimento` v20): uma mensagem de 4 a 6 linhas (*"⏳ Maria Naiane #4916 sem
  resposta desde ontem às 18:50"*, o que ela mandou, o que a IA leu, o que conferir e quem já foi avisado), sem o "Pode
  responder lá no grupo?" e sem assinatura. A sugestão de resposta não vai mais como mensagem solta, nem ao vendedor, e
  desde as 11h05 de 16/12 nem é escrita (`atendimento_sugestao_ativa = 0`; Vitor: *"Não precisa sugerir nada não ...
  Acaba gastando até muito token"*): a escada só avisa. O tempo ficou o mesmo, confirmado por ele no mesmo dia: 1 hora
  útil sem resposta, o vendedor no privado; 2 horas úteis, o grupo do pós-venda, com menção. O aviso *"Não consigo ler a
  conversa"* também ficou curto.

**A menção à Lívia ficou só onde há o que fazer:** a lista das 8h, a lista para aprovar, cliente esperando, o Wi-Fi da
instalação, a usina para olhar e a régua que falhou. Saiu da conferência, das obras sem usina, da régua das 11h e da
lista da semana. Ficaram como estavam:
- o aviso do Wi-Fi (um por resposta, desde 7h57 de 16/12);
- a usina para olhar, do `usina-status`;
- a Isabela respondendo a quem pergunta;
- o resumo do mês e a autoleitura, que saem poucas vezes por mês.

**Para voltar atrás:**
- `config.atendimento_sugestao_ativa = 1` e `atendimento_sugestao_enviar = 1`: a sugestão solta volta (só a primeira:
  ela volta a ser escrita e fica na aba Hoje);
- `regua_disparo_aviso = sempre`: o resumo das 17h volta todo dia, sem menção;
- `aprovacao_grupo_auto = 0`: o aviso das 10h20 volta, e a lista automática das :35 para;
- apagar `vinculo_aviso_ultimo`: a lista das obras sem usina sai de novo no dia seguinte.

**Testado:**
- a lista das 8h no Node, com o banco de verdade (36 conferências), e simulada em produção, a do dia (14 linhas em 16/12,
  contra 56) e a da semana;
- o banco, simulado antes de gravar numa cópia temporária da função: o Google de 10 para 22, a pesquisa de 10 para 13, a
  geração faltando de 2 para 0, o resto igual. Conferido depois de gravar, numa chamada separada;
- a escada no Node, com o banco, a IA e a Z-API de mentira: 21 de 21 (a v19 manda as duas mensagens). Os testes de
  horário passaram (24 de 24 e 15 de 15);
- a régua das 17h no Node: 19 de 19. Tudo saiu: nada vai ao grupo. Um envio falhou: o aviso com o nome e a menção, no
  singular e no plural;
- as obras sem usina rodaram de verdade às 10h40 de 16/12: 5 linhas, sem menção, as 4 obras;
- a régua das 11h e a conferência, simuladas em produção; a lista para aprovar, simulada no banco num bloco que terminava
  em erro;
- nas 7 funções, o que foi enviado é igual ao repositório, e o token errado leva 403. Os textos novos passam pela
  `mascarar_credenciais(texto, true)` sem mudar (armadilha 67).

**Não testado com caso de verdade:**
- a primeira lista das 8h (17/12) e a primeira lista da semana (21/12);
- um aviso de cliente esperando no formato novo, a próxima lista para aprovar e a próxima conferência com ponto novo;
- o aviso de falha da régua, que só sai se a Z-API recusar.

### Isabela: a escada de atendimento nos grupos
**Isabela** é o nome da IA da Polaris, e é o número **18 99690-6474** (a
instância POS-VENDA da Z-API) — os clientes já falam com ela pelo nome. Em
14/10 nasceu a escada que o Vitor pediu, **ligada em 15/10 às 17:17**:

| quando | o quê |
|---|---|
| 1 h útil sem resposta | aviso no privado do **vendedor** da obra (sem vendedor, vai direto ao pós-venda) |
| 2 h úteis | aviso ao **pós-venda** (`resp_posvenda`, a Lívia) |
| mensagem mandada no sábado, domingo ou feriado | passada 1 h (entre 8h e 22h; eram 2 h até 14/12, e até as 20h até 15/12), a Isabela diz **no grupo** que o atendimento é de segunda a sexta e em que dia alguém retoma |
| mensagem mandada depois das 18h de um dia útil (desde 10/12) | passada 1 h (até as 22h; eram 2 h e 21h até 14/12), a Isabela diz **no grupo** que alguém retoma no próximo dia útil, a partir das 8h |

"Hora útil" é segunda a sexta, `atendimento_hora_ini`–`atendimento_hora_fim`
(8h–18h), fora dos `feriados` — `minutos_uteis(ini, fim)`. Mensagem de sexta
às 17h vence às 9h do próximo dia útil. **Eram 2 h e 4 h até 15/10**; o Vitor
encurtou para 1 h e 2 h (`migrations/2026-10-15_isabela_1h_2h.sql` — é só a
`config`, a edge function lê em toda rodada).

Quem decide é a edge function **`isabela-atendimento`**.
`atendimento_candidatos(agora)` lista os grupos em que, depois da última
mensagem de **gente** da equipe, o cliente mandou algo que não é cortesia
(`msg_trivial`: "ok", "beleza, fico no aguardo", "🙏"…; pergunta com "?" nunca
é cortesia; foto, áudio e documento sempre entram). Só quando um degrau vence
a IA (Haiku, `ia_modelo`) lê as últimas 30 mensagens e diz: **precisa de
resposta? já foi respondida** — inclusive por mensagem automática? — e **qual
mensagem** está esperando. A espera conta dessa mensagem, não da primeira do
bloco (o e-mail que a equipe pediu não é pergunta). Senha e e-mail são
mascarados antes de ir para a IA e para o aviso.

⚠️ **O aviso no grupo fala com o cliente sem a Lívia aprovar.** É exceção à
regra 3.5 e ao "fim de semana sem mensagem para cliente", decidida pelo Vitor
em 14/10, com **texto fixo** (`atendimento_fds_texto`) e chave própria
(`atendimento_fds_ativo`). Sai uma vez por fim de semana em cada grupo e só
para quem escreveu **no** fim de semana ou feriado: mensagem de sexta sem
resposta é assunto da escada — avisar no sábado expõe que ninguém respondeu
na sexta, e não foi isso que o Vitor pediu.

**Desde 10/12 também à noite, no meio da semana** (Vitor: *"quando o cliente manda mensagem
depois das 18 horas, no meio da semana, a mensagem automática não está caindo para ele, somente
final de semana ... se ninguém responder ele em 2 horas, pode lançar essa mensagem no grupo,
falando que no próximo dia ... a partir do horário das 8 horas"*;
`migrations/2026-12-10_aviso_da_noite.sql` e `..._liga.sql`, `isabela-atendimento` v10). Ligado às
20h30 de 10/12.
- A mensagem mandada **depois das 18h** de um dia útil, 2 h sem resposta (`atendimento_noite_min`; 1 h desde 14/12),
  ganha no grupo, **até as 21h** (`atendimento_noite_hora_fim`; 22h desde 14/12), o texto fixo
  `atendimento_noite_texto`: *"Recebemos sua mensagem! Nosso atendimento é de segunda a sexta, das
  8h às 18h — amanhã (sexta-feira, 11/12), a partir das 8h, alguém da nossa equipe retoma o contato
  com você por aqui."* Na sexta e na véspera de feriado, *"na segunda-feira (15/12)"*. Chave
  própria: `atendimento_noite_ativo`.
- A de sexta (ou de véspera de feriado) que passa das 21h (22h desde 14/12) sem resposta ganha o aviso de fim de semana
  no dia seguinte, das 8h às 20h (22h desde 15/12). Ela foi mandada fora do expediente, então o aviso não expõe que
  ninguém respondeu no horário.
- **Um aviso de horário por folga** em cada grupo. A folga vai das 18h de um dia útil às 8h do
  próximo, e só conta a mensagem mandada dentro dela: a do expediente sem resposta continua com a
  escada. Antes era "um a cada 3 dias".
- A IA lê a conversa antes, como no fim de semana: "ok", agradecimento e o que já foi respondido não
  ganham aviso. A mensagem que chega depois das 19h, cujas 2 h passam das 21h, não ganha aviso no meio
  da semana: a equipe responde a partir das 8h (com 1 h, desde 14/12, a que chega depois das 20h).

**Simulado antes de ligar** (o replay, que nunca envia), nas noites de 17 a 21/11, de 03 a 05/12 e de
08 a 10/12, das 18h às 23h, e no fim de semana de 06 e 07/12: o aviso da noite teria saído **4 vezes**
(04/12 às 20h30, 09/12 às 20h15 e às 20h45, e 10/12 às 20h15). Nas cinco noites de 17 a 21/11,
nenhum. O de fim de semana saiu como antes. Nos 60 dias até 10/12 houve 69 noites de dia útil com
mensagem de cliente depois das 18h; em 33 a equipe respondeu em até 2 h. **O primeiro de verdade saiu
às 20h45 de 10/12**, para o UNI AUTO POSTO, no privado da Isabela: o Júnior tinha perguntado *"Vc enviou
para o BHY ?"* às 18h01, depois do lembrete de leitura das 18h, e ninguém respondeu. A cópia voltou do
WhatsApp 11 s depois, com *"amanhã (sexta-feira, 11/12), a partir das 8h"*.

**Desde 12/12, a leitura que falha avisa a pós-venda** (Vitor: *"Sim"*;
`migrations/2026-12-12_escada_falha_da_ia.sql`, `isabela-atendimento` v16; armadilha 57). Quando a IA não
consegue ler a conversa de um grupo (a API recusou, caiu ou não respondeu), a rodada continua tentando a
cada 15 minutos, como antes, e agora guarda a falha num episódio de **`atendimento_falha_ia`** (um aberto
por obra: desde quando, quantas vezes, o último erro, já sem o token). Falhando há
`atendimento_falha_ia_min` (45) minutos, a pós-venda recebe no grupo, com menção (tipo `escada`):
*"⚠️ Não consigo ler a conversa de um grupo"*, com o cliente, desde quando, que não dá para saber se há
cliente esperando resposta lá, e o pedido de conferir o grupo à mão. Só no expediente e no máximo uma vez
a cada 24 h por episódio. O episódio fecha sozinho quando a IA volta a ler o grupo (`voltou_como = 'leu'`)
ou quando a obra sai da lista da escada, porque alguém respondeu (`saiu_da_lista`), e nada se apaga. O erro
que acontece depois da leitura (gravar no banco, mandar um aviso) não conta como falha da IA. Desliga com
`atendimento_falha_ia_aviso = 0`: o episódio continua sendo gravado. Para ver o aviso antes de ele
acontecer, o modo simular aceita `{simular_falha_ia: [contratos], falha_min: 0}`: força a falha nesses
contratos e devolve `falhas_ia` com o texto, sem gravar nem mandar nada.

**Testado.** No banco, num bloco que terminava em erro (nada gravado), 10 casos: a 1ª e a 2ª falha não
avisam; com 50 minutos avisa; já avisado não avisa de novo, e 25 h depois avisa; fechar por `leu` e por
`saiu_da_lista`; no simulado nada se grava; a falha depois de fechar abre um episódio novo. A
`isabela-atendimento` v16 foi ao ar às 19h59 de 12/12 e é igual ao repositório, lida de volta. A rodada das
20h00 foi a primeira de verdade da v16: 22 candidatos e nenhum erro. A simulação das 20h02, com a falha
forçada nos dois grupos com espera aberta (4865 e 5146), devolveu os dois avisos com o texto e *"fora do
expediente"* (era sábado), e `atendimento_falha_ia` continuou vazia.

**Desde 14/12, 1 hora, e o aviso que vence no fim da janela não se perde** (Vitor: *"a Isabela não está
falando do horário de funcionamento para os clientes, cliente 5034. Deixei padrão depois do horário de
funcionamento depois de 1 hora sem mensagem dispara"*; `migrations/2026-12-14_aviso_de_horario_1h.sql`,
`isabela-atendimento` v17).
- O Wilson Neves (5034) mandou uma foto às 18h54 de 14/12 e duas perguntas sobre a instalação às 18h55, e
  seguiu escrevendo até as 21h51. Com a espera de 2 h, o aviso venceu às 20h55. A Isabela confere de 15 em
  15 minutos e só manda o aviso da noite até as 21h: às 20h45 faltavam 10 minutos, e às 21h00 a janela já
  tinha fechado. Era assim para todo aviso que vencia nos últimos 15 minutos da janela: das 20h45 às 21h,
  na noite de dia útil, não saía nunca; das 19h45 às 20h, no fim de semana, saía às 8h do dia seguinte.
- A espera dos dois avisos de horário (`atendimento_noite_min` e `atendimento_fds_min`) passou de 120 para
  60 minutos, às 22h02 de 14/12.
- A janela passou a valer para o vencimento do aviso, não para a hora da rodada: o que vence dentro dela
  sai na rodada seguinte, até `atendimento_aviso_tolerancia_min` (20) minutos depois do vencimento, mesmo
  que essa rodada já caia depois do fim da janela. No ar às 22h17 de 14/12. O que vence fora da janela
  segue como era.
- **A janela da noite vai até as 22h** desde as 22h24 de 14/12 (era 21h; Vitor, à pergunta de estender das
  21h para as 22h: *"E hoje a noite tbm"*; `migrations/2026-12-14_aviso_da_noite_ate_22h.sql`). Naquela
  noite ninguém mais esperava resposta além do Wilson. A do fim de semana e do feriado foi até as 22h em
  15/12 (abaixo). ⚠️ Não passe de 23 sem mudar o código: o aviso que saísse depois da meia-noite diria *"amanhã
  (quarta-feira)"* na madrugada de terça, um dia depois do certo.
- Com 1 h e a janela até as 22h, a mensagem mandada depois das 21h de um dia útil não ganha aviso à noite: a equipe responde a
  partir das 8h, e o vendedor é avisado depois de 1 h útil, às 9h (a de sexta ganha o aviso de fim de
  semana às 8h de sábado). No fim de semana e no feriado, desde 15/12, a mandada até as 21h ganha o aviso no
  mesmo dia; a mandada depois das 21h ganha às 8h do dia seguinte se ele também for de folga (do sábado para
  o domingo); se o dia seguinte for útil (domingo à noite), não ganha, e a equipe responde a partir das 8h.
- **A janela do fim de semana e do feriado também vai até as 22h** desde as 07h52 de 15/12 (era 20h; Vitor,
  à pergunta de estender das 20h para as 22h: *"Pode se estender sim"*;
  `migrations/2026-12-15_aviso_de_fim_de_semana_ate_22h.sql`). O começo continua às 8h. O texto diz *"na
  segunda-feira (21/12)"* com a data do próximo dia útil, então vale também no domingo à noite. Antes,
  quem escrevia no domingo depois das 19h não recebia aviso nenhum. Testado no Node com o `index.ts` da v17
  em 14 cenários (sábado, domingo, o feriado de 25/12 e a véspera, sexta à noite, já avisado na folga) e
  uma rodada fora do modo simulado; com a janela até as 20h, os mesmos cenários dão o resultado de antes.
  O primeiro fim de semana com a regra é o de 19 e 20/12.
- **Testado** no Node, com o `index.ts` de verdade e o banco, a IA e a Z-API de mentira: 23 cenários de
  horário (noite de dia útil, sexta, véspera de feriado, sábado, domingo, feriado, já avisado na folga,
  mensagem do expediente) e uma rodada fora do modo simulado. O código novo manda nos casos da borda
  (mensagem às 19h50 e às 19h59 com a rodada das 21h00; sábado às 18h58 com a rodada das 20h00), e o de
  antes reproduz a falha. Depois de publicar, o que foi enviado é igual ao repositório (conferido no
  registro da sessão), o token errado leva 403 e a rodada simulada das 22h18 leu os 23 grupos sem erro.
- O aviso do Wilson saiu às 22h02: a janela da noite foi aberta até as 23h só para uma rodada de verdade,
  que mandou o aviso a ele (era o único cliente nessa situação), e voltou a 21h antes da rodada das 22h15.
  A cópia voltou do grupo 10 s depois.

⚠️ **Até 15/10 o que saía pelo número da Isabela não era gravado** — nem as
automáticas, nem o que alguém **digitava** no WhatsApp dela —, e resposta
digitada ali era invisível e podia virar aviso falso. **Desde 15/10 a opção
"Notificar as enviadas por mim também" está ligada na Z-API** (POS-VENDA).
Tudo o que sai pelo número entra no `webhook-whatsapp-v2` como `fromMe`,
remetente `Sistema/Polaris`: com a assinatura *"Equipe Polaris Energia
Solar"* vira `automatica` (não fecha pendência); sem ela, `resposta_equipe` —
é o que alguém digitou — e fecha a pendência do cliente. Prova: as 6 da régua
das 17h de 15/10 entraram como `automatica`, 5 a 6 s depois de cada envio.

Três coisas tiveram de mudar antes de ligar, porque iam ler essas linhas do
jeito errado: o **aviso de fim de semana ganhou a assinatura** (sem ela, o
próprio aviso contaria como "a equipe respondeu" e calaria a escada); a
**`pista_de_causa`** passou a ignorar `automatica` (o nosso *"confira o
wi-fi"* viraria prova de que a causa é wi-fi); e **`get_marco_svc` /
`get_queda_svc`** também, para a IA não ler os modelos da régua como conversa.
⚠️ **Texto automático novo que fala no grupo do cliente tem de levar a
assinatura**, senão conta como resposta de gente.

⚠️ **Um grupo pode estar em mais de uma obra** — a obra da visita do plano
herda o grupo do cliente, e a manutenção que "puxa o cadastro" também. Até
15/10 o webhook achava a obra com `maybeSingle()` direto em `obras`, que dá
**erro** com duas, e a mensagem era descartada como "grupo interno", sem
gravar nada: a **Tays** sumiu desde 26/09 e o **Júnior** desde 02/10, de
tudo — escada, pendências, NPS. Hoje quem escolhe a obra dona é
**`obra_do_grupo(grupo)`**: obra de visita do plano nunca é dona; entre as
outras, a em andamento antes da concluída; empate, a mais antiga (hoje: Tays →
a obra dela; Júnior → o eletroposto 4674, em andamento). O **envio** não
mudou: cada obra continua mandando para o grupo dela. O webhook está
versionado em `supabase/functions/webhook-whatsapp-v2/` desde a v4 (15/10) —
antes só existia publicado.

**Como ela melhora com o uso:** cada espera vira uma linha em
`atendimento_espera` (o parecer da IA, quem foi avisado e quando, quando a
equipe respondeu). O que a equipe corrige vira exemplo:
`atendimento_ensinar(espera, 'desnecessario' | 'faltou_avisar' | 'util')`
grava em `atendimento_exemplo`, que entra no prompt da decisão seguinte — o
mesmo desenho do `classificacoes_exemplo` que o webhook já usa.
`atendimento_fechar` fecha na mão ("falei por telefone"). O modelo não é
retreinado: ele melhora pelos exemplos e pelos limites que a medição mostrar.

**A tela é Automações › Isabela do `posvenda.html`** (15/10; as esperas
abertas aparecem também na aba **Hoje**, com os mesmos botões), que lê
`atendimento_painel(14)`: quem está esperando agora, as que **ela descartou**
(achou que não precisava avisar — é ali que um cliente pode ficar na mão) e as
fechadas. Botões: **Falei por fora** (fecha), **Não precisava** (ensina e,
se aberta, fecha), **Foi útil** (só conta o acerto) e, nas descartadas,
**Precisava responder** (ensina o contrário). Os dois que ensinam pedem um
motivo opcional, que vai para o prompt junto com o trecho. Clique repetido não
duplica exemplo; trocar de botão desliga o exemplo antigo (`ativo = false`,
não apaga — regra 3.6). E fechar à mão carimba `avaliado_ate = agora`: a
escada só reavalia quando chega mensagem **mais nova** que isso, então o que o
cliente mandou antes do clique não vira aviso de novo.

**Medido em 14/10, refazendo 05/10–13/10 sem gravar nem enviar** (replay a
cada 30 min): em 6 dias úteis, **13 avisos ao vendedor** (~2 por dia para a
equipe toda) e **4 avisos de horário** no fim de semana prolongado (Sáb–Seg
feriado). A IA descartou **32 conversas** que o filtro deixou passar ("Fechou",
"Caiu sim", "Assim melhor", e a pergunta dos 5 dias úteis do 4847, já
respondida pela vistoria). Em 6 dos 13 avisos a equipe respondeu **depois** do
horário do aviso — de 40 min a 4 dias depois. Nos outros 7 não há resposta
visível: pendência real, resposta pelo número da Isabela ou por telefone.

**Ligada em 15/10 às 17:17** (`migrations/2026-10-15_isabela_liga.sql`):
cron `isabela-atendimento` a cada 15 min, todos os dias;
`atendimento_desde` = 15/10 17:17 (sem isso a fila antiga dispararia de uma
vez — a simulação daquela manhã avisaria de conversas de 09/10);
`atendimento_ativo = 1`, `atendimento_fds_ativo = 1`; e
`alerta_espera_ativo = 0` — o "cliente esperando" antigo (60 min, só para a
Lívia) passaria na frente do vendedor. O job `alerta-espera` continua
agendado e para pela chave; para voltar, é só a chave em 1.

⚠️ **O corte do `atendimento_desde` valia pelo começo do bloco, não pela
mensagem** (corrigido em 16/10, `migrations/2026-10-16_isabela_corte_por_mensagem.sql`).
Quem tinha um recado antigo sem resposta da equipe ficava invisível para a
escada mesmo escrevendo de novo depois do corte: a MARIA APARECIDA (4767)
mandou às 7h24 de 16/10 a foto da conta de luz e, ao meio-dia, eram 242
minutos úteis sem resposta e nenhum aviso — o bloco dela começava num recado
de 12/10. Hoje só conta o que chegou depois do corte, e a espera começa na
primeira mensagem nova. Simulado antes de gravar: de 13 grupos com mensagem
pendente, só o 4767 mudava. **Provado na rodada das 12h15:** a IA leu a
conversa (*"foto da conta de energia para análise"*, precisa de resposta) e a
escada avisou o Jefferson (vendedor) e a Lívia juntos — já passava das 2 h úteis.

### A tela do Pós-venda: Hoje · Clientes · Usinas · Planos · Automações
Até 15/10 eram **8 abas** (Jornada, Lista, Régua, Isabela, Indicações, Planos,
Usinas, Automações). Medido pelos logs de 08 a 15/10: só o **Vitor** abriu o
`posvenda.html` (12 vezes, quase sempre para aprovar mensagem na Régua); a
**Lívia, nenhuma** — o trabalho dela vive no Painel e no WhatsApp. Decisão do
Vitor em 15/10: 5 abas, e a tela abre no que precisa de alguém.

| aba | o que tem | de onde veio |
|---|---|---|
| **Hoje** (abre aqui) | mensagens da IA para aprovar · clientes esperando resposta (a escada da Isabela, com os botões) · indicações novas (pôr telefone, "já falei", "não era indicação") · o mesmo do aviso das 8h (`pendencias_posvenda`: usina parada, Google, brinde, geração faltando, sem NPS, aniversário) | Régua (aprovação), Isabela, Indicações |
| **Clientes** | a lista de sempre + os chips **🗓️ Por fase** (a antiga Jornada) e **🤝 Indicações** (funil, ranking, pagamentos) | Lista, Jornada, Indicações |
| **Usinas** · **Planos** | iguais | — |
| **Automações** | sub-abas **Régua de mensagens** · **Isabela** · **Liga/desliga** | Régua, Isabela, Automações |

Quem tinha uma aba antiga guardada no navegador cai na casa nova dela. O
número da aba Hoje e o selo **"Pós-venda · N"** no Painel saem de
**`posvenda_selo()`** (aprovações + esperas abertas + indicações novas) — o
selo é o que leva a Lívia do Painel para lá, e o Painel lê no máximo uma vez
por minuto (o `loadObras` roda a cada mudança em obras). **`posvenda_hoje()`**
é a porta da tela para a lista das 8h: a `pendencias_posvenda` é só do
service_role e não confere quem chama.

⚠️ **A lista das 8h leva ~1,5 s no banco** (medido em 16/10; o selo, 54 ms).
A aba Hoje mostra primeiro o que pede ação e a lista das 8h logo depois,
guardada por 5 min — sem isso, cada clique (aprovar, "falei por fora")
esperava 1,5 s para redesenhar. Redesenhar **não apaga** o texto que alguém
começou a ajustar numa mensagem da IA (fica marcado *"ajustado aqui e ainda
não aprovado"* até decidir). Leitura que falhou aparece no topo, nunca como
"nada esperando".

⚠️ **A tela dizia que a régua sai às 11h; sai às 17h** (cron `regua-disparo`,
`0 20 * * 1-5` UTC). Corrigido em 16/10.

**A lista "Respostas" do painel saiu em 02/12** (#74). O Vitor reclamou: *"a gente
responde o cliente, porém ainda fica ali para a gente clicar"*. Nos 60 dias até então
chegaram 2.336 mensagens de clientes:
- 71% saíram sozinhas quando alguém da equipe respondeu no grupo (`tratar_por_resposta`,
  no webhook);
- 26% saíram na chegada ("ok", nota do NPS, aceite);
- **2** foram marcadas à mão.

As 54 que deixavam o selo sempre aceso não tinham resposta de gente no grupo depois, e a
Isabela já tinha avaliado 35. Saíram também as "mensagens sem tratar" da aba Hoje e do
aviso das 8h: a `pendencias_posvenda` agora devolve `respostas` vazio. Quem cuida de
cliente esperando resposta é a escada da Isabela. Desde 02/12 (item 15) a lista de
clientes, o selo e a ficha também contam as esperas abertas da escada ("⏳ esperando
resposta"), e não mais a marcação `lida_em`.

### Aprovar pelo grupo do pós-venda
Pedido do Vitor em 07/12 (*"A gente conseguiria aprovar tudo dentro do grupo do pós-venda?"*; no
teste, *"somente eu e o pós-venda aprova"*); `migrations/2026-12-07_aprovacao_pelo_grupo.sql`, edge
function `aprovacao-grupo` (v1) e `webhook-whatsapp-v2` v8. Nos 90 dias até 07/12, 213 mensagens
pediram aprovação. Das 159 decisões, 148 foram do Vitor e 10 da Lívia: a aprovação morava na aba
Hoje, que ela quase não abre. 28 venceram sem ninguém decidir.

- **Postar:** a `aprovacao-grupo` posta no grupo do pós-venda (`config.posvenda_grupo_id`) uma
  lista numerada, com menção a quem está no pós-venda, e depois uma mensagem por item. Cada uma
  traz o texto exato que o cliente vai ler, até quando vale e o que ajuda a decidir: o motivo do
  resumo, e, no aviso de usina, o SolarView de agora e a causa anotada pela equipe. A pausa entre
  uma mensagem e outra é `aprovacao_grupo_pausa_seg` (6 s), e a chamada não passa de 110 s postando.
  Quem monta os textos é o banco (`aprovacao_grupo_montar`). Cada mensagem postada fica em
  **`aprovacao_grupo`**, com o id que a Z-API devolveu. **Desde 09/12 ela sai sozinha e se pede no
  grupo** (abaixo).
- **Decidir:** responder em cima da mensagem do cliente com *ok* (aprova), *não* (e o motivo, se
  quiser), *texto:* e o texto novo (a versão nova vai ao grupo e pede outro ok) ou *desfaz*. Na lista:
  *ok todos*, *ok 1 3 5*, *ok 1 a 10*, *não 2* (desde 09/12 também *4, 5 ok* e *2 não*). Sem responder em
  cima de nada, o número vale para as listas do dia da última lista (até 3 dias), e *ok todos* para o
  que já veio ao grupo (abaixo). Quem
  decide é o banco (**`aprovacao_grupo_responder`**), pela mesma regra
  do `regua_decidir`, e a Isabela confirma no grupo respondendo à pessoa. Aprovar grava o texto
  mostrado (`texto_custom`); se o texto mudou depois de postado, a versão nova vai ao grupo e nada é
  aprovado. `aprovada_por` fica "Nome (grupo do pós-venda)".
- **Quem aprova:** `config.aprovacao_grupo_pode`, pelo papel (`resp_posvenda`, `resp_alertas`) ou
  pelo id da pessoa na equipe. Em 07/12: o Vitor e quem está no pós-venda. Os outros leem "Quem aprova
  por aqui: Livia e Vitor. Nada foi mudado."
- **A reação não aprova:** a equipe reage com 👍 para dizer "vi" (49 vezes em 60 dias nos grupos de
  clientes). A reação a uma mensagem nossa só fica registrada.
- Todo comando fica em **`aprovacao_grupo_resposta`**, com o corpo que a Z-API mandou (regra 3.6). Desde
  10/12 a conversa inteira do grupo também é gravada (`grupo_posvenda_mensagens`; §4, "Isabela no grupo
  do pós-venda").
- Desliga com `config.aprovacao_grupo_ativa = 0`: o webhook deixa de ler os comandos de aprovação. A aba
  Hoje continua aprovando como antes. Desde a v11 (10/12), o grupo continua gravado e a Isabela continua
  respondendo a quem a chama.

**Primeiro uso, 07/12:** as 15 abertas (10 marcos de retorno e 5 avisos de Wi-Fi) foram postadas das
16h57 às 16h59. Às 17h00 o Vitor escreveu *"Ok todos"*: as 15 foram aprovadas e a confirmação foi ao
grupo. Elas não entraram na régua das 17h, que já tinha montado a fila, e a régua manda 6 por dia.
⚠️ A mensagem dele chegou **sem `referenceMessageId`**: ou ele escreveu direto no grupo, ou a Z-API não
diz em qual mensagem se respondeu. O número da lista resolveu; falta confirmar com uma resposta em
cima de uma mensagem (§10). Os marcos foram escritos em 06/12, com o kWh a 0,7968: o R$ deles ficou
uns 0,4% abaixo do cálculo de hoje (0,80). Testado antes de ligar: 53 casos no Postgres local e 30 no
Node. No ar, as duas funções devolvem 403 com token errado, e as cópias da régua das 17h e as
mensagens de clientes continuaram sendo gravadas pelo webhook v8.

**Desde 09/12 a lista sai sozinha e se pede no grupo** (Vitor: *"eu pedi pra enviar as mensagens ali
pra aprovar e não apareceu as mensagens ... de forma inteligente automatizada"*;
`migrations/2026-12-09_aprovacao_grupo_automatica.sql`, `aprovacao-grupo` v2, `webhook-whatsapp-v2`
v10). Até então a postagem era chamada à mão. As 5 de 09/12 (dois avisos de geração baixa e três
resumos de novembro) não tinham ido ao grupo, e às 17h01 o *"Aprovar todas"* do Vitor, sem responder a
nenhuma mensagem, caiu na lista de 07/12, já enviada: a Isabela respondeu *"já foi enviada"* quinze
vezes. As 5 foram postadas à mão às 17h07. Hoje:
- **o horário automático** (cron `aprovacao-grupo`, às :35, das 9h35 às 16h35, em dia útil) posta o
  que espera aprovação e não foi mostrado no grupo nos últimos 3 dias, com menção à pós-venda. O
  resumo do mês entra às 9h e a IA escreve às 10h20, então chegam às 9h35 e às 10h35. O que ninguém
  decidiu em 3 dias volta a aparecer. Desliga com `config.aprovacao_grupo_auto = 0` (o resto continua);
- **pedir a lista** no grupo (*"lista"*, *"o que tem pra aprovar?"*, *"Isabela, manda as mensagens para
  aprovar"*; a regra é a `aprovacao_grupo_pede_lista`) faz a Isabela responder *"Mando as 5 que estão
  esperando 👇"* e mandar tudo o que espera, com o texto de cada uma. O que foi mandado há menos de 15
  minutos fica na lista com ↑ e não vai de novo. Qualquer um do grupo pode pedir: ver não decide nada.
  Sem nada esperando, ela diz *"Nada esperando aprovação agora ✅"* e quantas aprovadas esperam o envio.
  Em cima da mensagem de um cliente, pedido de lista é conversa (vale o que se diz sobre ela);
- **"ok todos" sem responder a nada** aprova o que espera e foi mostrado no grupo nos últimos 3 dias. O
  que ainda não veio ao grupo não é aprovado: vai ao grupo para ser lido (*"📨 1 ainda não tinha vindo
  para cá: mando agora, logo abaixo"*). Em cima de uma lista, vale a lista como foi mostrada. Sem nada
  esperando: *"Nada esperando aprovação agora ✅"*;
- **o número vale o dia todo** (horário de Brasília): a segunda lista do dia continua a contagem (6,
  7...), quem já tem número hoje fica com ele, e *"ok 6"* acha a mensagem pelas listas do dia. A
  primeira lista do dia traz as instruções; as outras, só o essencial (*"📝 Mais 2 para aprovar"*).
  Número que aparece em duas listas do mesmo dia (o jeito de numerar até 09/12) não aprova nada: ela
  pede para responder em cima da mensagem do cliente;
- **comando é só o comando:** *"ok todos"*, *"ok 1 3"* e *"não 2"* valem escritos assim, sem mais nada
  na frase; *"ok tudo certo"*, *"ok 3 horas"* e *"não 2 dias atrás eu falei"* são conversa. Antes,
  *"ok tudo certo"* sem responder a nada aprovaria a última lista inteira. Em cima da mensagem do
  cliente, valem também *"beleza, pode mandar"*, *"aprovado, pode enviar"* e *"pode sim"*;
- **a confirmação diz em que régua entra:** depois das 17h, *"Na fila da régua de amanhã (10/12), é a
  3ª"* (`aprovacao_grupo_dia_regua`);
- **uma postagem por vez** (`aprovacao_grupo_trava`, `config.aprovacao_grupo_postando_em`): a segunda
  espera a primeira terminar (até 1 minuto), e a trava esquecida vale como livre depois de 4 minutos. O
  webhook não espera a postagem: ela segue em segundo plano (`EdgeRuntime.waitUntil`);
- os avisos das 10h20 (`ia_aprovar`), das 11h (`regua_resumo`) e do dia 6 (`marcos`) dizem *"responda
  no grupo do pós-venda"* no lugar de *"abra o Pós-venda → Régua"* quando a aprovação pelo grupo está
  ligada.

Testado antes de publicar: 113 cenários novos e os 53 de 07/12 no Postgres local, e 49 no Node (o
webhook e a `aprovacao-grupo`, com o banco e a Z-API simulados). Simulado com os dados de produção, sem
gravar: o pedido de lista mandaria as 5 de 09/12 de novo, com os números 1 a 5, e o horário automático
não teria nada novo.

**No ar em 09/12:** o banco às 17h46, a `aprovacao-grupo` v2 às 17h56, o webhook v10 às 17h58 e o
horário automático logo depois (cron `aprovacao-grupo`, jobid 49); os avisos (`regua-resumo` v4,
`mensagens-usina-auto` v10 e `marcos-retorno` v5) até as 18h28. As cinco funções devolvem 403 com token
errado, e o código publicado é igual ao do repositório. **Primeiro uso, às 18h00:** o Vitor respondeu
em cima da lista *"4, 5 ok"*, e nada aconteceu (o número antes do *ok* ainda não era entendido). Às
18h00m58 escreveu *"Ok 4 5"* e aprovou os resumos do Gustavo (4663) e da LUCIANA CORDEIRO (4750), que
saem às 9h de 10/12. Depois respondeu *"Não"* em cima de três clientes: os dois do Edilson (3344, o
resumo e o aviso de geração baixa) e o aviso do Renan (4889). Nos três a Z-API mandou o
`referenceMessageId`: responder em cima da mensagem do cliente funciona (§10).

**Às 18h53 de 09/12 a Isabela passou a entender mais jeitos de escrever**
(`migrations/2026-12-09_aprovacao_grupo_entende_mais.sql`, só a `aprovacao_grupo_responder`):
- o número antes ou depois: *"4, 5 ok"*, *"4 e 5 pode mandar"*, *"2 não"*, *"1 e 3 nao"*, *"ok, 4 e
  5"*; o chamado e o artigo não atrapalham (*"Isabela, ok 4"*, *"aprova a 4 e a 5"*, *"ok nº 4"*), e
  o *"a"* de *"1 a 10"* continua sendo de 1 a 10;
- *"ok 4 5"* em cima da mensagem do cliente 1 aprova a 4 e a 5 (antes aprovava a 1, a respondida), e
  *"ok todos"* em cima de um cliente aprova todas as que vieram ao grupo (antes só ela);
- em cima de outra mensagem do grupo (o *"mando agora, logo abaixo"* da Isabela, o aviso das 10h20),
  *"ok todos"* e *"ok 3"* valem como soltos; o *"ok"* sozinho ali continua sendo conversa;
- *"ok"* em cima da confirmação de uma decisão é "entendi" e fica quieto (antes ela respondia *"Para
  mudar uma decisão, responda desfaz"*); o *"não"* ali continua dizendo como mudar;
- em cima de uma mensagem dela, o que parece comando e ela não entende (tem número e começa com
  número, *ok* ou *não*: *"4 5"*, *"ok 4 5 e não 2"*) ganha uma dica com os números escritos (*"Não
  entendi 🤔 Nada foi mudado. Para aprovar, escreva ok 4 5; para não mandar, não 4 5. Uma decisão por
  mensagem."*), em vez de silêncio. Sem responder em cima de nada, continua quieta.

Testado no Postgres local: os 53 cenários de 07/12 (um mudou de propósito: o *"ok"* em cima da
confirmação), os 113 de 09/12 e 56 novos. No ar, o corpo da função é igual ao do arquivo (md5), só o
`service_role` a chama, e uma chamada sem efeito (*"Bom dia"* e *"4 5"* sem responder a nada) voltou
*conversa* sem gravar nada. O webhook não mudou.

### Isabela no grupo do pós-venda: pergunte a ela
Pedido do Vitor em 10/12 (*"Eu quero implementar ao máximo esse agente de IA, o quanto antes, que ele seja
completo e eficiente, pode fazer todas as etapas. Qualquer pessoa no grupo pode perguntar para ela, mas
aprovações somente de mim e do pós-venda. Pode chamar ela como Isabela. Pode gravar mensagem no grupo"*;
`migrations/2026-12-10_isabela_no_grupo.sql` e `..._liga.sql`, edge function `isabela-grupo` v3 e
`webhook-whatsapp-v2` v11). **Ligada às 20h02 de 10/12.** Até então, no grupo do pós-venda, a Isabela só
entendia os comandos de aprovação, e o resto da conversa nem era gravado. Na mesma noite ganhou a escada
de modelos (v4, 20h50) e passou a aprender com a equipe (v5 e v6, 21h; abaixo).

- **Quem chama:** o nome no começo (*"Isabela, como está a usina do Edilson?"*, *"Bom dia, Isabela!"*) ou
  no fim (*"..., Isabela?"*), a menção com @ (pelo telefone ou pelo LID, `config.isabela_lid`; armadilha
  54) ou responder em cima de uma resposta ou proposta dela. Em cima das outras mensagens dela (a lista, o
  pedido de aprovação, os avisos), só a pergunta com "?" conta, e quem começa chamando outra pessoa
  (*"Vitor, ..."*) não fala com ela. Cortesia (*"valeu, Isabela"*) não chama. A regra é a
  `isabela_grupo_chamada`. O comando de aprovação (*"ok 3"*, *"lista"*, *"Isabela, manda a lista"*)
  continua com a aprovação (acima): só a conversa chega a ela.
  **Desde 11/12, também a pergunta solta de quem acabou de falar com ela** (`isabela_grupo_continua`):
  uma pergunta com "?", sem responder em cima de nada, que não começa pelo nome de alguém da equipe e não
  é cortesia (*"ok?"*), quando a última mensagem do grupo é dela respondendo a essa pessoa, ou é dessa
  pessoa chamando por ela, há até `isabela_grupo_continua_min` (10) minutos. Às 16h18 de 11/12 o Vitor
  escreveu *"Alguma usina com geração baixa ?"* 1m46 depois de ela responder a ele, sem o nome, e ficou
  sem resposta; com o nome, às 16h21, ela respondeu em 8 s
  (`migrations/2026-12-11_isabela_pergunta_solta_e_saude_sem_dado.sql`).
- **Quem pergunta:** qualquer pessoa do grupo. Ela reage com 👀 e responde em cima da pergunta, em uns 5 a
  15 s (no máximo 10 rodadas de consulta e 150 s).
- **O que ela consulta**, tudo só de leitura (`isabela_ferramenta` → `isabela_t_*`): buscar cliente, obra
  ou usina; a obra inteira; a linha do tempo; a conversa do grupo do cliente; a usina (status do
  SolarView, saúde, queda, causa, últimos 7 dias contra as vizinhas); as usinas com problema; a geração do
  mês (o resumo fechado ou o mês em andamento); a régua (hoje, amanhã, aguardando, de uma obra, enviadas);
  as pendências das 8h; os clientes esperando resposta; a agenda; o quadro; as indicações; o NPS; o
  financeiro da obra; a equipe. E o "🔄 Conferir agora" do SolarView, com o acesso de quem pediu.
- **O que ela faz, só com o "sim"** (`isabela_acao_propor` → `isabela_acao_decidir`): anotar a causa de
  uma usina, tirar uma mensagem da fila da régua, fechar uma espera, anotar na obra, pôr o telefone de uma
  indicação, marcar Google ou brinde. Ela propõe, a resposta termina em *"Para eu fazer: ..."*, e quem
  confirma é quem está em `aprovacao_grupo_pode` (o Vitor e a pós-venda), respondendo *sim* (ou *ok*,
  *pode*) ou *não* em cima da proposta. O *sim* solto vale para a última proposta, se ela tem até 15
  minutos, é a última mensagem da Isabela e vem de quem confirma ou de quem pediu. Quem não confirma lê
  *"Quem confirma ações por aqui: Livia e Vitor. Nada foi feito."* A ação roda com o acesso de quem
  confirmou (o e-mail da pessoa em `usuarios_autorizados`), pelas mesmas funções da tela: a causa que a
  Lívia confirma fica com o e-mail dela. Etapa, datas e o resto do card ela não muda.
- **Mensagem para cliente**, só como rascunho (`isabela_rascunho_criar`): entra na régua como
  `aguardando` (modelo `isabela_rascunho`), vai ao grupo pela lista de aprovação logo depois da resposta
  e, aprovada, sai na régua das 17h. Nada vai ao cliente sem aprovação (regra 3.5).
- **Número só dos dados** (regra 3.1): todo número de dois dígitos ou mais da resposta tem de estar no que
  as ferramentas devolveram ou na pergunta. Se não está, a resposta volta para a IA uma vez; na segunda,
  não sai, e ela diz que não conseguiu conferir. No rascunho para cliente, o número sem origem é recusado
  antes de entrar na régua. ⚠️ Número de um dígito não é conferido.
- **Tudo fica gravado** (regra 3.6): cada mensagem do grupo em `grupo_posvenda_mensagens` (a nossa também,
  com a senha mascarada), cada pergunta em `isabela_conversa` (resposta, ferramentas, rodadas, tokens,
  custo, números barrados, erro) e cada proposta em `isabela_acao` (quem pediu, quem decidiu, o
  resultado).
- **Dois modelos** (Vitor, 10/12: *"que seja o mais inteligente possível ... e que gaste o mínimo de
  crédito possível"*; `migrations/2026-12-10_isabela_escada_de_modelos.sql`, `isabela-grupo` v4). A consulta
  vai ao Haiku 5.5 (`isabela_grupo_modelo`); a pergunta que pede análise, explicação, correção ou escrita
  (*"por que"*, *"analisa"*, *"escreve"*, *"anota"*, *"na verdade"*, *"aprende"*... a regra `PEDE_FORTE`)
  vai direto ao Opus 5.5 (`isabela_grupo_modelo_forte`); e quando o Haiku erra, põe número sem origem ou
  diz que falta dado, o Opus refaz do começo (menos quando ele já propôs ação ou rascunho). O texto fixo
  fica no cache (`isabela_grupo_cache_ttl`): 1 hora até 19/12, 5 minutos desde então. Era só o Opus de 20h02 a 20h50. **Medido às 20h37**,
  as mesmas 14 perguntas de verdade nos três modelos, em modo simular: Haiku respondeu 14, a US$ 0,0013 por
  pergunta e 6,5 s; Sonnet 13, US$ 0,0225 e 6,3 s; Opus 12, US$ 0,042 e 9 s (as falhas foram 429 de 42
  pedidos ao mesmo tempo, não do modelo). Nas consultas o Haiku acertou como o Opus; errou onde é preciso
  pensar: não achou a conversa do Heitor (4301) que explica a obra parada, e no *"anota que o problema é o
  inversor"* propôs uma causa que não valeria (a usina está operando). As duas perguntas caem na
  `PEDE_FORTE`. Com a escada, ~US$ 0,014 por pergunta contra US$ 0,042. No ar: a consulta do quadro foi ao
  Haiku (4,5 s, US$ 0,0003), e o *"por que a usina do Heitor está parada?"* foi direto ao Opus (14 s, US$
  0,038) e achou a conversa. Esforço `medium` (`isabela_grupo_esforco`). No máximo `isabela_grupo_max_dia`
  (80) perguntas por dia; na 81ª ela avisa uma vez.
- **Ela aprende com a equipe** (`migrations/2026-12-10_isabela_aprende.sql`, `isabela-grupo` v5 e v6).
  Quando alguém a corrige (*"na verdade"*, *"não é assim"*) ou ensina como a Polaris trabalha (*"sempre
  que"*, *"lembra que"*), ela responde e propõe a lição numa frase: *"Aprender, para as próximas vezes:
  ..."* (ação `aprender`). Como as outras ações, só vale com o *sim* do Vitor ou da pós-venda, e fica em
  **`isabela_licao`** com quem ensinou e quem confirmou. As lições ativas entram em toda pergunta seguinte,
  num segundo bloco fixo do sistema (no cache), e os números delas valem como origem (foram confirmados
  por gente). *"Esquecer"* (ação `esquecer`, pelo número da lição) desliga sem apagar (regra 3.6). Lição é
  jeito de trabalhar, não dado de cliente (isso é anotação na obra); no máximo `isabela_licoes_max` (40)
  ativas, e a repetida é recusada. Na simulação, `licoes: ['...']` testa uma lição antes de confirmá-la.
- **O que faltou fica anotado**: quando falta uma ferramenta ou um dado no sistema para responder, ela
  registra em **`isabela_lacuna`** e diz que anotou. É a lista do que construir a seguir. Só grava a da
  resposta que valeu (o Haiku que diz que falta é refeito pelo Opus), e nunca na simulação.
- **Corrigir o que saiu errado pelo número dela** (12/12, armadilha 62): a edge function `grupo-posvenda-postar`
  (v1) manda um texto pronto no grupo do pós-venda, em cima de uma mensagem gravada em `grupo_posvenda_mensagens`,
  sem IA, com o `cron_token` (`{token, texto, responder_a, simular}`). Só vai para esse grupo (vem da config,
  nunca do corpo), tem até 3.000 letras, e devolve só o id e o status da Z-API. A cópia volta pelo webhook e fica
  gravada, e o webhook não a manda para a Isabela nem para a aprovação. A primeira foi a correção das mensagens de
  11/12, às 08h57 de 12/12 (Vitor: *"pode fazer isso sim"*), em cima da resposta das 16h24. Desde 16/12 (v3) ela
  manda também enquete (`enquete: {opcoes, max}`; §4, "A enquete da Z-API").
- **Desliga** com `isabela_grupo_ativo = 0`: o grupo continua gravado e a aprovação segue igual.

**Testado antes de ligar (10/12).** No banco, num bloco que terminava em erro de propósito (nada
gravado): quem chama e quem não chama, a proposta, o *sim* da Ana recusado, o *sim* solto da Lívia
anotando a causa com o e-mail dela, o *não*, o rascunho e a mensagem segurada. Depois, 14 perguntas de
verdade em modo simular (nada foi ao grupo), todas com resposta, de 2 a 13 s e de US$ 0,004 a US$ 0,09
cada (o que mais pesa é pôr no cache o texto fixo, que fica lá 5 minutos). Ela perguntou qual dos dois
Edilsons, listou as 12 usinas sem internet com a última geração de cada uma, deu o resumo de novembro do
Alessandro com os números certos, a agenda da CJP, o que sai amanhã e as esperas, leu o caso do Heitor
(4301) na conversa do grupo, propôs a anotação pedida pela Ana, escreveu o rascunho pedido pela Lívia (a
conferência tirou um "11" sem origem) e explicou os comandos a quem pediu para ela aprovar. Dois defeitos
achados e corrigidos na v2: ela tratava *"sem comunicação desde 02/12 13:15"* como causa comum (é só a
primeira leitura depois da parada de 24/11 a 02/12, armadilha 50) e não via a régua de amanhã. O webhook
v11 passou em 16 de 16 cenários no Node; contra a v10, 24 de 25 respostas iguais (a diferença é de
propósito: a nossa própria cópia no grupo do pós-venda agora é gravada). No ar, as duas funções devolvem
403 com token errado, o código publicado é igual ao do repositório, e as 30 funções do banco são iguais
às do arquivo (md5).

### A Isabela treinável, fase 1: o tempo, o glossário, a prova fixa e a revisão da semana
Pedido do Vitor em 11/12 (*"eu quero que ela vá se autoaperfeiçoando ... um agente treinável ... com um cérebro
interligado para as outras áreas"*, e *"ela está vinculada ao banco meteorológico nosso? ... seria importante"*;
depois, *"Pode fazer tudo"*). A Isabela **não é retreinada**: o modelo é o mesmo. O que melhora é o que está em volta
dele (as ferramentas, o glossário e as lições), e toda mudança passa por uma prova fixa antes de valer. A fase 1 é o
pós-venda; obras, financeiro e comercial vêm depois, com as mesmas peças, e cliente só quando a prova mostrar acerto
alto. No ar em 11/12: o banco das 21h às 22h20, o `isabela-grupo` v7 às 21h34 e a v8 às 22h06, e a prova e a revisão
agendadas às 22h21 (crons `isabela-prova` e `isabela-revisao`; a primeira sexta é 18/12).

- **A consulta do tempo** (ferramenta `tempo`, `isabela_t_tempo`; `migrations/2026-12-11_isabela_tempo.sql`): o sol
  e a chuva de cada dia (`radiacao_dia`, Open-Meteo, um ponto por cidade, desde 01/06/2026, com um dia de atraso)
  cruzados com a geração. Por cliente ou usina: dias de sol, parcialmente nublados, nublados e de chuva, a chuva em mm
  (e o dia que mais choveu), a geração e quanto ela fez das vizinhas, usina por usina e dia a dia. Por cidade: a chuva,
  o sol e a mediana de kWh por kWp das usinas de lá. Sem nada: a região inteira, cidade por cidade. Período: dia, mês
  ou de/até, no máximo 93 dias; sem período, os 7 dias até ontem. Traz a bandeira de cada mês
  (`bandeira_tarifaria`; a de dezembro a ANEEL ainda não publicou). **Não há previsão do tempo:** ela diz isso e
  oferece os dias que passaram. Conferido em 11/12: o Gilberto em dezembro teve 114 mm em 7 dias de chuva, 3 de sol,
  1.341 kWh e 84% das vizinhas; em 10/12, Osvaldo Cruz foi a cidade que mais choveu (22 mm). Antes dela, a pergunta
  do tempo subia para o modelo forte e só via 7 dias.
- **O glossário da casa** (`isabela_glossario`, `migrations/2026-12-11_isabela_glossario.sql`): 17 termos do jeito que
  a Polaris usa (obra ativa, cliente do pós-venda, sem comunicação, sem dado, parada, % do esperado, baixa desde
  sempre, cliente avisado, avisos automáticos de internet, aguardando aprovação, régua, hora útil, os tipos de dia, Fast
  Track, obra cancelada, usina herdada e venda anterior, tempo e previsão), confirmados pelo Vitor, para revisar em
  11/03/2027. Entra no segundo bloco fixo do texto dela, no cache, junto com as lições, e os números dele valem como
  origem. Termo novo é linha na tabela (só service_role; a tela ainda não edita).
- **A prova fixa** (`isabela_prova`; `migrations/2026-12-11_isabela_prova_e_revisao.sql`): 24 perguntas de verdade
  (do uso de 10 e 11/12), cada uma com o que a resposta tem de ter, conferido **no banco na hora**, porque os dados
  mudam todo dia: os nomes ou números que tem de trazer (`esperado_sql`, com um mínimo em %), as ferramentas que tem de
  consultar, o que tem de dizer e o que não pode dizer (expressões regulares sem acento), se tem de propor uma ação ou
  escrever o rascunho, e avisos de modelo caro e de demora. Roda pelo `isabela-grupo` com `{prova: {...}}`: cada
  pergunta em modo simular (nada vai ao grupo), cerca de 1 minuto por chamada, e a chamada seguinte continua a mesma
  rodada (`isabela_prova_rodada`, `isabela_prova_resultado`). Toda sexta das 15h às 15h55 (cron `isabela-prova`) e à
  mão antes de qualquer mudança no texto dela, nas ferramentas ou no modelo. Uma lição em teste:
  `{prova: {licoes: ['...']}}`. Pergunta ruim sai desligada (`ativa = false`), não apagada, e deixa de contar.
  ⚠️ **A conferência por expressão regular reprovou a resposta que corrigia o erro** (*"não aparecem mais como 'sem
  gerar'"*). As regras de "não pode dizer" exigem a afirmação ("está", "segue"...) e recusam o "não" logo antes, com
  começo de palavra (`\m`: sem ele, o "tao" de "estao" casava sozinho). Regra nova se testa com a resposta certa, com o
  erro e com o erro negado (`migrations/2026-12-11_isabela_prova_ajustes.sql`).
- **A revisão da semana** (`isabela-grupo` com `{revisao: {...}}`, cron `isabela-revisao`, sexta às 16h05): o modelo
  forte lê `isabela_revisao_dados` (as perguntas de verdade da semana, os sinais de problema, as lacunas, as ações, as
  lições, o glossário e a prova das 15h) e escreve o resumo, até 3 lições e o que construir. Cada lição é testada na
  pergunta de onde saiu (a mesma pergunta, hoje, com a lição). Vão ao grupo o resumo e uma mensagem por lição; o *sim*
  do Vitor ou da pós-venda em cima dela a confirma em até 72 horas (`expira_horas` do `isabela_conversa_fechar`), como
  as outras ações. Sem pergunta na semana e com a prova sem falha, não posta. Uma de verdade a cada 20 horas, para o
  vigia dos crons não postar duas vezes (armadilha 55). Cada revisão fica em `isabela_revisao`. Os sinais: erro, número
  barrado, subiu para o modelo forte, faltou dado, a mesma pessoa perguntou de novo em 10 minutos, e alguém da equipe
  comentou ou corrigiu em até 30 minutos (em cima da resposta dela, ou com "na verdade", "errado", "já foi avisado"...).
  ⚠️ **Erro que ninguém aponta no grupo não vira sinal.** Os dois erros das 16h21 e 16h24 de 11/12 só apareceram porque
  o Vitor me contou; a prova pegou um deles. **Simulada em 11/12:** 2 perguntas de verdade na semana, nenhum sinal, a
  prova citada (23 de 24, com a falha explicada), nenhuma lição (certo: não houve erro no jeito de responder), US$ 0,035
  e 14 s. Ela repetiu o título e prometeu "vou conferir"; a v8 pede que não.
- Desliga sem mexer no agendamento: `isabela_prova_semanal_ativa = 0` e `isabela_revisao_ativa = 0`. Feriado vale como
  fim de semana: em 25/12 e 01/01, que caem numa sexta, nada roda. A proposta vencida passou a dizer *"Essa proposta
  expirou (passou do prazo para o sim)"*; antes dizia "passou de 2 horas", o que não vale para a lição da revisão.

**Rodada 1 da prova (v7, 11/12 às 21h34):** 23 de 24, US$ 0,27 a rodada inteira. A que falhou é erro de verdade:
nas usinas sem internet ela disse *"SOLANGE ... Cliente ainda não avisado"* e *"LUCINEI ... Avisado há 92 dias"*. A
ferramenta `usinas_com_problema` não falava de aviso, e ela repetiu o aviso das 8h, que sai pelo número dela no grupo e
naquele dia ainda trazia o defeito da armadilha 61 (armadilha 62). Corrigido dos dois lados: a ferramenta passou a trazer
`aviso_ao_cliente_nesta_queda`, pela conta da lista das 8h (*"último em 09/12/2026 (2 avisos da régua)"*;
`migrations/2026-12-11_isabela_usinas_problema_avisos.sql`), e o texto fixo diz que a conversa do grupo não é fonte de
fato de cliente (v8). Também: a pergunta de previsão foi refeita pelo Opus (US$ 0,097) só porque o Haiku registrou a
lacuna "previsão do tempo"; a v8 diz que previsão não é lacuna. E a pergunta "qual a agenda da semana?" saiu: numa
sexta à noite ela entendeu a semana que vem e ofereceu o resto do dia, o que é razoável
(`migrations/2026-12-11_isabela_prova_pergunta_agenda.sql`).
**Rodada 2 (v8, 11/12 às 22h06):** 23 de 24, US$ 0,25. A previsão do tempo saiu pelo Haiku (US$ 0,001, contra US$ 0,097
na rodada 1), sem registrar lacuna. As caras são as que vão direto ao Opus: *"anota na obra do Gilberto..."* (US$ 0,11;
na rodada 1, US$ 0,03: o texto fixo mudou na v8 e o cache foi regravado) e *"escreve uma mensagem para o Gilberto..."*
(US$ 0,07). *"Quanto custa o plano completo para 20 placas?"* sobe para o Opus nas duas rodadas (US$ 0,03), com razão:
não há ferramenta de planos. Duas perguntas da própria prova estavam ruins e foram trocadas:
- *"o Edilson já recebeu o resumo de novembro?"*: há três Edilson no cadastro, e ela perguntou qual deles, que é o que a
  regra 4 do texto fixo manda. Entrou a mesma pergunta com o sobrenome;
- a nova reprovou com a resposta certa (*"Não. O resumo de novembro dele não saiu ... foi recusado no grupo e pulado da
  régua"*), porque a conferência exigia o sobrenome na resposta. Saiu a exigência e entrou a recusa de perguntar qual
  dos Edilson. Testado num bloco que termina em erro (nada gravado): a resposta da rodada passa, e *"Sim, saiu em
  10/12"* e *"Qual dos três Edilson?"* reprovam.

**A ferramenta de planos (v10, 20h19 de 16/12):** a `isabela-grupo` declara a ferramenta `planos` (`isabela_t_planos`, só
leitura). A pergunta 15 (*"quanto custa o plano completo para 20 placas?"*, que esperava ela dizer que não tinha a
ferramenta) saiu desligada, e entraram a mesma pergunta conferindo o preço da faixa no banco (27) e uma com obra, o plano
de hoje do Gilberto e o Completo para o porte dele (28) (`migrations/2026-12-16_isabela_prova_planos.sql`). Rodada 4 (v9):
24 de 24, US$ 0,36. Rodada 5 (v10): 25 de 25, US$ 0,26; as duas de planos pelo modelo de base, a US$ 0,001 cada, em 3 a 5 s.

Ficam 25 perguntas ligadas. **Na prova, a falha pode ser da pergunta:** antes de mexer na Isabela por causa de uma
reprovação, leia a resposta.

**A conferência e a v11 (noite de 18/12):** entraram as perguntas das obras sem usina (31), dos cards e das fichas
incompletos (30) e do ECR (29), e as perguntas 1 e 24 ganharam a regra contra código interno: 28 ligadas. A rodada 7 passou
em 27 de 28, e a falha era da pergunta (§10, "Isabela treinável, fase 1").

### O modelo das funções de IA do dia a dia: Haiku 5.5 desde 11/12
Pedido do Vitor em 11/12 (*"pode fazer o teste do modelo novo nas outras funções e bora colocar isso
para rodar"*; `migrations/2026-12-11_ia_modelo_haiku_5_5.sql`). Quatro funções leem o modelo da
`config` (`ia_modelo` e `ia_esforco`), e nenhuma outra:
- o webhook, que classifica cada mensagem de cliente (`webhook-whatsapp-v2` v16);
- a triagem da escada da Isabela (`isabela-atendimento` v14);
- a leitura da nota da pesquisa de satisfação (`nps-resposta` v11);
- os textos de usina escritos pela IA, que vão para aprovação (`mensagem-gerar` v9).

A sugestão de resposta da escada (`atendimento_sugestao_modelo`) e a Isabela do grupo do pós-venda
(`isabela_grupo_modelo`) têm modelo próprio e não mudaram. Até 11/12 o modelo estava escrito no código.
**No ar às 11h10 de 11/12.** As quatro funções já estavam publicadas com o código novo e seguiam no
modelo de antes; a troca foi só a `config`.

- **O pedido muda com o modelo** (`pedidoIA`, igual nas quatro). No Haiku 4.5 é o de sempre. Nos
  modelos da geração 5 o pensamento fica ligado com o esforço de `ia_esforco` (`low`), o teto sobe
  para 4.000 tokens (o pensamento conta nele) e a resposta vem no formato fechado
  (`output_config.format`, o JSON de cada função; o `mensagem-gerar` é texto livre). Sem pensar, o
  Haiku 5.5 respondeu ao cliente em vez de classificar em 13 de 42 mensagens; pensando pouco, ainda
  escapou uma (*"Não era pra ser 6,25?"* → *"Não consigo..."*), e o formato fechado resolveu.
- **Quatro mudanças nas instruções, que valem para os dois modelos** (armadilha 59). Sem elas o
  novo errava; no atual, nada piorou:
  - pesquisa: um número de 0 a 10 sozinho ("10", "9!", "Dez 👏") é a nota. O novo mandava "10"
    sozinho para a equipe conferir (10 de 16 respostas curtas); com a linha, os dois acertam 16 de 16;
  - classificação: citar outra pessoa não basta para ser indicação, e passar o contato da Polaris
    para alguém é. O novo marcava como indicação, com confiança de 5 a 7, *"Vou lembrar o Vagner
    agora"*, *"Pode mandar para o Pedro Henrique"*, *"Vou pedir para o Vicente ligar"*, *"esse
    telefone não é o da Fátima"* e *"Posso mandar o da minha irmã?"* (o e-mail). A indicação vira
    registro e aviso ao vendedor na hora (`trg_indicacao_auto`, sem corte de confiança), e um corte
    por confiança não resolveria: as indicações que a equipe descartou tinham 7 a 9 no modelo atual;
  - classificação: cancelar outra coisa ou dizer que vai embora não é sair das mensagens;
  - escada: o aviso automático de horário não responde nada; "quando chegar eu mando", "vou estar em
    casa" e o documento assinado a pedido da Polaris não pedem resposta.
- **O aviso de usina parada do `mensagem-gerar` comemorava a geração** (achado no teste, corrigido na
  v9). A instrução era a do resumo do mês, com kWh e economia, e os 6 avisos de parada escritos pela
  IA diziam coisas como *"nos últimos 30 dias sua usina gerou 455 kWh e te economizou R$ 362"*. Nenhum
  saiu, porque todos passam pela aprovação. Hoje a parada tem instrução própria e não leva número de
  geração.
- **Os modos de teste não gravam nem enviam nada:**
  - o webhook com `?teste_ia=1` e `{textos, modelo, esforco, paralelo}`;
  - o `nps-resposta` com `{teste_ia: true, textos, ...}`;
  - a escada no replay, com `replay.comparar: [{modelo, esforco}]` e `sem_sugestao: true`;
  - o `mensagem-gerar` com `so_gerar` e `modelo`.

  Cada um manda poucos pedidos por vez (`paralelo`, padrão 3), tenta de novo no limite da API (429 e
  529) e para aos 110 s.

**Medido em 11/12, com mensagens de verdade e as instruções novas** (nada gravado nem enviado):

| teste | Haiku 4.5 | Haiku 5.5 |
|---|---|---|
| classificação, 24 mensagens de teste | 21 certas | 21 certas |
| classificação, 260 mensagens reais (12/09 a 11/12): igual à etiqueta que o 4.5 deu na hora | 196 | 203 |
| indicações: 4 reais e 4 de teste | 6 certas, nenhuma falsa | 6 certas, nenhuma falsa |
| indicação ou saída falsa nas outras 1.386 mensagens reais | não rodado; no ar, de 16/10 a 11/12: 4 saídas falsas, com confiança de 7 a 9, e 1 indicação falsa | 1 indicação e 1 saída, as duas falsas e com confiança baixa (6 e 3): *"Ele pode assinar com o gov?"* e *"Se quiser posso reiniciar"* |
| pesquisa: 130 respostas reais e de teste | 128 iguais às de antes da linha nova | mesma decisão do 4.5 em 128; nas 2 diferentes, avisou a equipe da dúvida das telhas e não mandou conferir "Vopo6" |
| escada: 100 leituras em 8 dias refeitos (03 a 10/12) | pediu resposta em 22 | pediu resposta em 37 |
| textos de usina: 3 marcos, 2 quedas e 2 paradas | bons, números certos | bons, números certos; escreveu "usinha" uma vez |
| resposta fora do formato | 1 (*"Ok."* na pesquisa, com a instrução antiga) | nenhuma desde o formato fechado |
| tempo médio por mensagem | ~1,0 s | ~1,2 s |
| custo por mensagem classificada | US$ 0,0012 | US$ 0,0002 |

⚠️ **A escada avisa mais com o modelo novo.** Nas 11 conversas em que só ele pediria resposta, 4 eram
cliente esperando de verdade: o documento que a cliente do 4312 mandou no sábado, a conta de luz que a
Polaris pediu para o comparativo (4483) e a primeira conta para analisar a compensação (4916), e a
pergunta *"Que é isso que você tá mandando pra mim?"* do 4791, sem resposta havia 5 dias. Outras 4 não
precisavam (*"estarei em casa à tarde"*, documento assinado a pedido da Polaris), e 3 são discutíveis.
O atual, no replay, chegou a tomar o aviso automático de fim de semana como resposta. Na prática, é
cerca de 1 aviso a mais por dia útil para o vendedor ou a pós-venda, e o "Não precisava" da aba Hoje
ensina a IA (`atendimento_exemplo`).

O dinheiro não é o motivo da troca: as quatro funções gastam menos de US$ 1 por mês com qualquer dos
dois modelos. Para voltar ao modelo de antes: `update config set valor = 'claude-haiku-4-5-20251001'
where chave = 'ia_modelo'`.

### Indicações
`indicacoes` — nova → contatada → visita → fechada/perdida, e **descartada**
("não era indicação", desde 15/10).

**Medido em 15/10:** 20 indicações desde agosto, **todas detectadas pela IA**
nos grupos e **nenhuma fechou**. Lendo as conversas, a maioria não era
indicação: a conta de luz que o cliente ia mandar para a nora (**3 cópias**),
o vídeo do Wi-Fi para o filho, os contatos da atendente da CPFL, vontades
genéricas de indicar sem nome nem telefone. O único jeito de tirar uma da
frente era "perdida" — que entra na conversão como venda perdida.

⚠️ **As cópias vinham da Z-API.** Ela entrega de novo a mesma mensagem (mesmo
messageId, mesmo texto) segundos depois — 89 identificadores repetidos em 30
dias — e o webhook gravava todas; o gatilho `msg_indicacao_auto` cria uma
indicação por linha. Desde 15/10 (webhook v5) a trava **`webhook_ja_visto(id,
texto)`** é atômica no banco (`webhook_vistos`, só service_role). **Edição**
(mesmo id, texto novo) continua entrando, e se a gravação falha a trava é
solta (`webhook_esquecer`) para a Z-API poder entregar de novo.

**`indicacao_descartar(id, motivo, reclassificar, simular)`** marca "não era
indicação": exige motivo, guarda o status anterior no `motivo_perda` (regra
3.6), reclassifica o recado para `geral` e ensina a IA do webhook com um
exemplo em `classificacoes_exemplo`. **Cópia de uma indicação que continua
valendo não reclassifica** (devolve `copia_de`): só quando a última cópia de um
falso alarme é descartada o texto vira exemplo. Descartada **não volta** pelo
`indicacao_status` — se era indicação, registra-se de novo. Fica fora do funil,
da conversão, do ranking e da ficha.

⚠️ **"Já indicou" é uma regra só** (envio da régua, régua do dia e
trajetória): indicação de verdade (não descartada) **ou** recado classificado
como indicação. Quem teve recado mal classificado nunca mais recebia o pedido
de indicação da régua (`d90_indica2`) — o 4324 e o 4620 estavam assim.

⚠️ **Indicação que a IA detecta vem sem telefone**: das 20, nenhuma tinha
telefone de verdade (17 vazias; as 3 "com número" eram o falso alarme do
prestador no telhado, com um código de 14 dígitos), e o `trava_indicacao`
não deixa indicação sem telefone avançar.
**`indicacao_telefone(id, telefone)`** põe o número (aceita com ou sem 55,
grava sem, como os de cliente) — botão "📞 Pôr telefone" na aba Hoje e no
cartão da indicação.

### O lote de 02/12
Decisão do Vitor em 02/12 (*"pode fazer todas as melhorias maiores"*: os itens 2, 7 a
16, 18, 19, 21 e 22; o 20 ele mandou tirar). Cada mudança de banco tem migração em
`migrations/2026-12-02_*.sql`, com o porquê no cabeçalho. O que mudou e onde mora:

- **Resumo do mês espera o número da usina (2).** O `resumo_mensal_obra` devolve
  `ok: false` e `falta_geracao` quando uma usina do cliente está sem o mês. Antes
  escrevia "0 kWh · R$ 0", como no resumo de outubro do Júnior. O `resumo-mensal` (v2)
  avisa a pós-venda do que falta, e o resumo entra na régua na rodada seguinte ao
  número entrar.
- **OK do termo junto do relatório (7).** O `foto-obra` (v18) pede o *OK* logo depois
  do relatório quando o termo não foi assinado, e abre a janela do aceite (desde a v20, na
  mesma mensagem do link: §4, "O relatório da instalação em 5 mensagens"). O gatilho da
  etapa 8 só abre a janela se o relatório já saiu (armadilha 21). Foi fechada a janela
  de 4 obras sem relatório (5042, 4985, 4975 e 3344). Sem lembrete depois.
- **Privado da Isabela (8).** O webhook (v7) grava quem escreve direto para o número
  da Isabela. Se o telefone é de obra (`obra_por_fone`, com ou sem o 9), entra na obra
  com `grupo_id` = o telefone e segue a escada como no grupo. Telefone da equipe é
  ignorado. Número desconhecido vai para `contato_privado` e avisa a pós-venda, um aviso
  por número a cada 24 h e no máximo `privado_aviso_max_dia` por dia. A resposta da
  equipe fecha só a espera da **mesma** conversa. A mensagem que a Z-API diz ter saído
  pela API (`fromApi`, gravado em `mensagens_recebidas.via_api`) conta como automática
  mesmo sem a assinatura.
- **Senha escondida (9).** `mascarar_credenciais(texto)` troca só o valor ("Senha:
  ***", e o login da mesma mensagem). O gatilho roda no insert e no update (a
  transcrição do áudio chega depois). 12 mensagens antigas corrigidas e anotadas em
  `mensagem_mascarada`. Em 11/12 a regra passou a achar a senha também em *"A senha do
  Wi-Fi é: X"* (§5, `mascarar_credenciais`).
- **A Isabela sugere a resposta (10).** Junto do aviso ao vendedor ou à pós-venda vai
  uma segunda mensagem com a sugestão, para a pessoa conferir e mandar ela mesma. Nada
  vai ao cliente (regra 3.5). A sugestão só pode usar `atendimento_fatos(obra)` e a
  conversa: número que não está em nenhum dos dois derruba a sugestão (regra 3.1). O tom
  vem de `atendimento_respostas_parecidas` (respostas da equipe a perguntas parecidas,
  180 dias). O modelo é `atendimento_sugestao_modelo`, separado da triagem
  (`ia_modelo`). Ele foi escolhido em três simulações sem enviar nada. O modelo da
  triagem dava "boa noite" às 9h e prometia o que ninguém prometeu. No intermediário, o
  raciocínio contava no `max_tokens` e cortava 4 de 11 sugestões. O maior, em esforço
  baixo, entregou as 10 inteiras. A aba Hoje mostra a sugestão na espera, com "📋 Copiar".
  Desde 16/12 a sugestão não vai mais como segunda mensagem (a equipe usou 1 de 33), e desde as 11h05 do mesmo dia nem é
  escrita (`atendimento_sugestao_ativa = 0`; §4, "Os avisos do grupo do pós-venda, mais curtos").
- **Avisos pelo papel (11).** Ver "Quem recebe o quê", acima.
- **Código das funções no repositório (12).** 35 edge functions que só existiam
  publicadas entraram em `supabase/functions/`, conferidas sem segredo no código.
- **NPS só de segunda a sexta (13).** O cron `nps-envio-v2-diario` passou a `0 13 * * 1-5`.
- **Lista do pós-venda pela obra ativa (14).** Quem é cliente do pós-venda é
  `obra_no_posvenda(obra)`, e não mais `etapa_numero >= 8`. Entraram Tays, UNI AUTO
  POSTO, Fatima e Bruno (ativos 90 → 94). Cada cliente traz `pede_nps` e
  `pede_aniversario`.
- **"Esperando resposta" no lugar do "para tratar" (15).** A lista de clientes, o selo
  e a visão "Precisam de você" contam as esperas abertas da escada da Isabela, e não
  mais as mensagens com `lida_em` vazio (eram 54, viraram 2).
- **Fim de plano pela aprovação (16).** Ver "Fim da cortesia", acima.
- **Página do cliente de obra cancelada (18).** O `get_acompanhamento` devolve só
  `{encerrado: true}`. A página diz *"Este acompanhamento não está mais disponível"*,
  sem a palavra "cancelada".
- **Apagar só administrador (19).** São 41 regras restritivas `apagar_so_admin`, que se
  somam com AND às regras `ALL` (armadilha 8). A `auditoria_exclusao` guarda a cópia do
  que for apagado em 15 tabelas de dinheiro e de histórico, por qualquer caminho, e só
  administrador a lê. Parcelas e lançamentos do DRE continuam apagáveis pelo financeiro,
  com cópia.
- **Usinas (21), as quatro propostas de 14/11:**
  - **"🔄 Conferir agora"**, na aba Usinas (`usina_conferir_agora()`), pede o "voltou?"
    na hora, uma vez a cada 5 minutos. O token do cron não sai do banco.
  - **"📉 Quedas de comunicação nos últimos 90 dias"** (`usina_quedas(dias)`) mostra
    quem cai mais e quanto tempo leva para voltar. Monta as quedas das leituras, sem
    tabela nova. Em 02/12 eram 211 quedas, metade voltou em até 7 h e 94% em até 48 h.
    Não houve leitura de 25/11 a 01/12, e a queda que atravessa esses dias parece mais
    longa.
  - **O dado de hoje de quem está sem comunicar:** o "voltou?" (`usina-status` v7) lê
    a geração do dia e grava em `usinas.geracao_hoje_*`. O cartão diz *"mas o dado de
    hoje está chegando"* quando a queda começou antes de hoje. Ver armadilha 51.
  - **A página do cliente** mostra *"última conferência hoje às 15:45"* (só a hora,
    nunca o estado da usina) para obra ligada com usina no SolarView.
- **Clima por lugar (22).** A usina sem grupo da própria cidade é comparada com ela
  mesma pelo sol do lugar (`radiacao_dia`): `base_usada = 'sol_local'`. A
  `queda_geracao` tira o dia nublado no lugar da usina. Só mudaram as usinas fora de
  Araçatuba, e nenhum alerta.

Pedidos novos do mesmo dia (Vitor):

- **A agenda abre direto.** No painel, o 📅 mostra **"Abrir ↗"** ao lado do **"📋
  Copiar link"**, na agenda geral e na de cada equipe. A equipe sem link ganha um na
  hora e a aba abre já com ele.
- **Entrega do material na agenda.** `obras.entrega_material_em` fica no bloco "Agenda e
  equipe" do card (não aparece na manutenção). O campo "De quem vem / o que vem"
  (`entrega_material_obs`) e o texto de ajuda **saíram do card em 04/12** (Vitor: *"tira esse
  texto de baixo e de quem vem o material"*). A coluna ficou, vazia em todas as obras; a
  agenda e o quadro ainda a mostram se um dia tiver texto. O cartão do quadro e a lista mostram *"📦 Entrega
  05/12"* até a obra chegar à Execução. Quando a data passa, o selo fica amarelo:
  *"Entrega era 01/12 · chegou?"*. A agenda geral mostra a entrega no dia, em roxo, e a
  de cada equipe não mostra. Ninguém é avisado. A data passa pela trava de datas
  impossíveis (armadilha 52).
- **Fast Track no fluxo da obra.** No ar na mesma noite (ver "Fast Track", acima). A
  proposta está em https://claude.ai/artifact/9H8G2xJoT7AwfRLHhpBSiX, e o Vitor
  respondeu às quatro decisões no chat. Os números que a sustentam (02/12):
  - 69 das 94 vendas de 12 meses têm até 7,5 kWp;
  - 21 das 40 entradas na "Entrega do Material" em 240 dias pularam a "Compra", e quem
    pula não lê a mensagem das etapas do meio;
  - as travas foram usadas 3 vezes, todas em 27/07.

  "Fast Track" é o art. 73-A, III da REN 1.000 (REN 1.098/2024), não a Lei 14.300. Ele
  dispensa só a análise de inversão de fluxo, e o orçamento de conexão continua em 15
  dias.

---

## 5. Funções principais

| Função | Para quê |
|---|---|
| `usina_estado(usina)` | normal, sem comunicação, parada, recém-ligada… |
| `usina_dias(usina, dias)` | geração diária com esperado, clima e base usada. Desde 15/12 o zero de um dia sem internet (o SolarView disse "datalogger" naquele dia) é `sem_medicao`, antes e depois de a usina voltar, e o fator contra as vizinhas não conta dia zerado (armadilha 65) |
| `queda_geracao(usina)` | queda contra o padrão da própria usina: os últimos 10 dias de sol em 21, sem o dia sem medição |
| `usina_retorno(usina)` | quanto já se pagou do investimento |
| `linha_do_tempo(obra)` | história completa da obra. Desde 16/12 traz também a anotação do card (`obra_nota`), e o que é só data (a trava, a parcela recebida, o marco de retorno) vale o meio-dia de Brasília: como meia-noite UTC, aparecia um dia antes (armadilha 30). A Isabela usa pela `isabela_t_historico`, que tira dela as anotações (já as busca com quem anotou) |
| `conferir_saude()` | conferência geral das 7h30 |
| `casar_recebimentos(simular)` | casa entrada do banco com parcela |
| `indicacoes_resumo(obra)` | funil; só conta o que fechou |
| `pendencias_posvenda()` | o que a Lívia recebe às 8h — **usina sem gerar** (com há quantos dias o cliente foi avisado), promotor sem avaliação no Google, brinde a entregar, sem NPS, sem aniversário; **com nome, não só número**. A chave `respostas` volta vazia desde 02/12 (§4, a lista "Respostas" saiu). Desde 11/12 o "avisado há N dias" (`avisado_ha`) conta também o último aviso de usina que a régua mandou desde o último dia com geração (o da IA e os três automáticos de internet), e cada usina traz `avisos_enviados`; antes valia só a marcação à mão da aba Usinas (armadilha 61). Desde a noite de 11/12 cada usina traz também `situacao`, a frase pronta do que ela é (*"sem comunicação · última geração há 18 dias"*, *"está no SolarView, mas a geração não chega"*, *"não existe no SolarView"*, *"parada há 7 dias"*), `solarview` (o status de agora) e `avisar_cliente` (false no "sem dado": é cadastro a conferir, não há o que avisar ao cliente). O aviso das 8h (`alerta-pendencias` v12), a Isabela e a aba Hoje (desde 12/12, #95) usam a frase. A lista ordena antes de cortar, até 30 (armadilha 63). Desde 16/12 nenhuma lista é cortada (eram 10 no Google, nos brindes, na pesquisa e nas instáveis, 20 no Wi-Fi e 30 nas usinas: o título dizia 10 com 22; armadilha 70), o nome desempata a ordem, e a geração faltando é só da trilha padrão, sem a obra com `sem_monitoramento` |
| `regua_fila(limite)` | o que sai hoje às 17h |
| `regua_resumo_dia()` | o que a Lívia recebe às 11h. Desde 03/12 o "sai hoje" segue a regra do disparo das 17h: pula bloqueio e quem não tem grupo, e para em `regua_por_dia`. Antes listava a fila inteira e dizia "15 saem" com 6 saindo |
| `cron_registrar(job, request_id)` · `cron_vigiar(simular)` | anota cada chamada dos crons de horário fixo em `cron_chamada` · de 5 em 5 minutos refaz só a que nem saiu do banco (até 3 tentativas, até 45 min). Armadilha 55 |
| `obras_para_nps()` | quem recebe o NPS: **só depois da última etapa da trilha**, e **um por cliente** — quem já respondeu numa obra não é perguntado de novo |
| `nps_cobranca_google(obra)` | o texto da **segunda cobrança** da avaliação, para a pessoa ler e mandar no grupo; recusa nota < 9, quem já avaliou e obra sem grupo. Desde 16/12 é curto, o mesmo do convite automático (`nps-google-fila` v4): pede para avisar no grupo depois de avaliar e, sem brinde escolhido, dizer qual quer. Desde a noite de 16/12 devolve também `convite`, o pedido com a enquete (`nps_convite_google_texto`); `texto` ficou para a aba velha |
| `nps_convite_google_texto(obra)` · `enquete_brinde_spec(obra)` · `nps_google_cobrar(obra)` | o pedido do Google com a enquete: o texto, a enquete da situação do cliente (brinde_google, google ou brinde; nula se não há o que perguntar ou com `enquete_brinde_ativa = 0`), o grupo · o botão "⭐ Cobrar no grupo": confere pela `nps_cobranca_google` e põe na fila (`google_agendado_para`, quem clicou em `google_agendado_por`); recusa o que já está na fila ou saiu há 10 minutos. A última é do authenticated; as outras, só service_role (16/12) |
| `enquete_registrar(p)` · `enquete_copia(msg)` · `enquete_votar(p)` · `enquete_voto_confirmar(voto)` · `enquete_voto_confirmado(voto, msg, avisou)` | a enquete que saiu (com o id da Z-API) · a cópia que voltou do grupo · o voto: grava em `enquete_voto` e muda o nps (o brinde, a avaliação dita pelo cliente, `avaliou_origem = 'enquete'`) · a confirmação ao cliente e o aviso à pós-venda, só do voto mais novo de cada pessoa e uma vez por escolha · a marca de que saíram. Só service_role (16/12) |
| `obra_ativa(obra)` | **a definição única de "está ativa"**: chegou na última etapa da própria trilha |
| `obra_ativa_em(obra)` | desde quando está ativa (cai no `etapas_historico` se `data_conclusao` for nula) |
| `obra_geracao_total(obra)` | **quanto a obra já gerou**: kWh, economia, desempenho e meses — a fonte única. Desde 24/09 o **desempenho** só conta a partir do 1º dia com geração medida (mês sem medição é "não medi", não 0%); `get_geracao` segue a mesma regra |
| `geracao_contexto(usina)` | o que sustenta um aviso de geração baixa: dias usados × descartados por dia fechado, chuva e sol do período, a base da comparação, e **`ainda_caida`** — se a queda ainda existe **agora** |
| `plano_registrar_pagamento(contrato, data)` | liga o contrato no dia em que o primeiro pagamento entrou; é ela que calcula `inicio` e `fim` |
| `plano_cadastrar_cliente(json, simular)` | **cadastra cliente de plano inteiro**: cliente + obra + usinas + contrato numa transação. Com `simular = true` (o padrão) não grava nada e devolve a prévia ou a lista de erros |
| `plano_contrato_criar(json, simular)` | fecha o contrato numa obra que **já existe** — o caminho de volta para o cliente de plano que ficou sem. Um contrato aberto por vez |
| `plano_visitas_gerar(contrato)` | cria as visitas previstas, uma por endereço, no meio do contrato |
| `plano_visita_abrir_obra(visita, simular)` | cria a obra de manutenção **daquela visita**; é dela que sai o laudo |
| `plano_visita_laudo_da_obra(visita)` | a URL do relatório da obra da visita (cai na do contrato se não houver) — **nula se não tem foto** |
| `checklist_exige(obrigatorio, obrig_tipos, tipo_manutencao)` | **a regra única** de item obrigatório; três funções a usam |
| `get_relatorio_publico(slug)` | o laudo/relatório público, já filtrado pela trilha da obra |
| `plano_visita_registrar(visita, data, equipe, laudo, obs)` | dá baixa numa visita |
| `plano_desfecho(contrato, desfecho, motivo, plano, valor, forma, meses, aguardando)` | fecha o contrato como `renovou`/`nao_renovou` e, se renovou, já abre o novo na mesma chamada |
| `contratos_para_avisar()` | quem está a 30 ou 7 dias do fim, com módulos, faixa do Completo e quantos endereços |
| `autoleitura_fila()` | quem avisar hoje, com o texto pronto |
| `uc_leituras_salvar_lote(uc, itens)` | lança várias datas de leitura numa transação só |
| `uc_leitura_atualizar` · `uc_leitura_apagar` | corrigem uma data; apagar é recusado se o cliente já foi avisado |
| `autoleitura_resumo_texto(uc)` | o calendário inteiro para mandar no grupo, com os canais que de fato existem |
| `contato_posvenda_whatsapp()` | o WhatsApp de quem está na pós-venda (`resp_posvenda`), com o 55; o "Falar no WhatsApp" das páginas do cliente e da pesquisa vem dela, pelo `get_acompanhamento` e pelo `get_nps`. Só service_role (05/12) |
| `get_responsavel_posvenda()` | quem é o `resp_posvenda` e o `resp_alertas` hoje |
| `equipe_por_fone(fone)` | quem da equipe escreveu — pelo `telefone` **ou** pelos `telefones_extra`. É dele que sai o `da_equipe` das mensagens dos grupos |
| `obra_do_grupo(grupo)` | **a obra dona de um grupo de WhatsApp** quando ele está em mais de uma (visita do plano nunca; em andamento primeiro; depois a mais antiga). É por ela que o webhook grava a mensagem |
| `minutos_uteis(ini, fim)` | minutos de horário de atendimento (seg–sex, 8h–18h, sem feriado) entre dois instantes — a régua da escada da Isabela |
| `msg_trivial(texto)` | a mensagem é só cortesia ("ok", "beleza, fico no aguardo", "🙏")? Pergunta com "?" nunca é |
| `atendimento_candidatos(agora, desde)` | grupos com mensagem de cliente sem resposta de **gente** da equipe; aceita um "agora" no passado para refazer a história (replay) |
| `atendimento_ensinar(espera, feedback, obs)` · `atendimento_fechar(espera, como, obs)` | o que a equipe corrige vira exemplo da IA · fecha a espera na mão |
| `atendimento_painel(dias)` | a aba Isabela do pós-venda: esperas abertas + fechadas nos últimos N dias, com cliente, vendedor, quem foi avisado e a correção já feita. Só leitura |
| `atendimento_falha_ia_registrar(obra, grupo, erro, simular, min)` · `atendimento_falha_ia_avisada(id)` · `atendimento_falha_ia_voltou(obras, como)` | a leitura da IA que falhou num grupo vira um episódio em `atendimento_falha_ia`, um aberto por obra: registra a falha e diz se é hora de avisar a pós-venda (45 minutos falhando, um aviso a cada 24 h; no simulado não grava) · carimba o aviso · fecha o episódio quando a IA voltou a ler (`leu`) ou a obra saiu da lista da escada (`saiu_da_lista`). Só service_role (12/12) |
| `posvenda_selo()` · `posvenda_hoje()` | o número do selo do Painel e da aba Hoje (aprovações + clientes esperando + indicações novas) · o selo + a lista das 8h, atrás de `is_autorizado()` |
| `indicacao_descartar(id, motivo, reclassificar, simular)` | "não era indicação": guarda o status de antes, reclassifica o recado e ensina a IA — menos quando é cópia de uma indicação viva |
| `indicacao_telefone(id, telefone)` | põe o telefone na indicação que a IA achou sem número; sem ele ela não anda no funil |
| `obra_cancelar(obra, motivo, simular)` · `obra_cancelar_desfazer(obra, motivo, simular)` | **cliente desistiu**: a obra sai do quadro, das métricas, do DRE da venda, dos alertas e do financeiro, e o histórico, o grupo e o dinheiro do extrato ficam. Só admin, simula por padrão e devolve o que sai, o que fica e os avisos. Recusa obra entregue e motivo vazio |
| `registrar_optin_manual(obra, origem)` | autorização pela equipe **e** o "desfazer saída" da ficha: tira o opt-out, mantém a autorização original, devolve a régua cancelada pelo opt-out que ainda está no prazo e conta em `consentimentos` o que caiu |
| `regua_bloqueio(obra, modelo)` | por que uma mensagem da régua não sai hoje — sem grupo, opt-out, **"pediu para sair?" esperando a equipe** (3 dias), sem autorização, já indicou, sem geração. O disparo das 17h pula toda linha com bloqueio |
| `webhook_ja_visto(id, texto)` · `webhook_esquecer(id, texto)` | a trava do webhook contra a mesma mensagem entregue de novo pela Z-API · solta a trava quando a gravação falha (só service_role) |
| `grupo_cancelado_bloqueio(grupo)` | a frase da recusa quando todas as obras do grupo estão canceladas (nula se não estão); a `envio_grupo_reservar` pergunta a ela antes de reservar. Só service_role (05/12) |
| `envio_grupo_reservar(grupo, texto)` · `envio_grupo_concluir(id, ok)` | a trava do `notificar-grupo` contra o **mesmo texto para o mesmo grupo em 24 h** (JULIANO 4924, 29/10): reserva atômica antes de mandar, marca se a Z-API aceitou (`envios_grupo`). Só service_role — armadilha 46 |
| `quadro_tempos()` | **o quadro na ordem da data**: desde quando cada obra está na etapa de agora (a última entrada no `etapas_historico`) e, por trilha e etapa, o tempo em que 85% das obras saíram da coluna nos últimos 180 dias — é o limite do cartão parado (vermelho). Sem as entradas cadastradas depois (meia-noite UTC) e sem passagem de menos de 1 hora; coluna com menos de 8 medidas não tem limite. Só leitura, `is_autorizado()` |
| `get_agenda(token)` | a agenda das equipes (`instalador.html?agenda=…`, **sem login** — o anon tem de alcançar, armadilha 26): obras da equipe, ou de todas no link geral. **Só o link geral** devolve também `vistorias` — as abertas da trilha padrão, para aparecerem no dia do prazo (29/10) |
| `usina_causa_vigente(usina)` | **a causa anotada à mão vale só para a queda em que foi feita** (14/11): deixa de valer quando a usina volta a gerar depois da anotação ou, no Wi-Fi, quando o SolarView volta a dizer "operando" (se não dizia na anotação). Devolve `vigente`, `resolvida_em`, `resolvida_como` e se o "cliente avisado" é desta queda. Quem mostra causa ou "avisado" passa por ela; o `salvar_causa` guarda a anterior em `usina_causa_hist` |
| `usina_aviso_cliente(usina, obra)` · `usina_queda_atual(usina)` | **o aviso de usina para o cliente** (05/11): obra não ligada não recebe; internet só com 48 h seguidas sem o SolarView falar com o inversor; um por queda/parada. Devolve `tipo` (wifi/parada) ou `pula` com o motivo · a queda em curso (desde, horas) e as quedas em 14 dias. Só leitura. Desde 07/12, com `usina_reconexao_ativa = 1`, a internet devolve `pula`: quem avisa é a `usina_reconexao_fila` |
| `regua_usina_resolvidos(simular)` | tira da régua o aviso de internet/parada que já não vale (usina voltou, obra não ligada, queda que já teve aviso) — `pulado` com o motivo. Cron `regua-usina-voltou` e `regua_expirar`. Só service_role |
| `usina_reconexao_fila(simular)` | **os três avisos automáticos de usina sem internet** (07/12): o 1º com 48 h sem comunicar, o 2º e o 3º com 7 dias entre um e outro, sem aprovação; depois do 3º, a equipe liga. Pula a usina com causa anotada nesta queda que não seja Wi-Fi (08/12). Simula por padrão e devolve `itens` (com o texto) e `pulados` (com o motivo). Cron `usina-reconexao`, 10h25 em dia útil. Só service_role |
| `entrega_conferir(simular)` · `entrega_avisada(ids)` | **a mensagem chegou ao grupo?** Confere o que saiu nas últimas 24 h para grupo de cliente (painel, régua, relatório, pesquisa) contra a cópia que volta pelo webhook (`Sistema/Polaris`); o que não voltou em 10 min vira aviso à pós-venda, um por grupo a cada 6 h (`entrega_conferida`). Só service_role — armadilha 47 |
| `definir_responsavel(equipe, funcao)` | troca a pessoa de um dos dois papéis; só admin |
| `equipe_destino(equipe)` | para onde vai o aviso da equipe de campo: o grupo dela; sem grupo, o telefone com 55 (só equipe ativa); nulo se nenhum. Os três crons e o `notificar-grupo` (`{equipe_id}`) perguntam a ela. Só service_role (06/12) |
| `get_kpis_financeiro(ini, fim)` | R$/Wp e execução × faturamento, **com a cobertura junto** — quantas obras sustentam cada número e o que falta para as outras |
| `obra_custos_realizados(obra)` | o realizado da obra vindo do extrato, campo a campo; diz também se o extrato cobre o período da obra |
| `obra_financeiro_salvar(obra, ficha, parcelas)` | o Salvar da ficha do financeiro numa transação só (18/12): grava os valores (o 0 digitado entra em `sem_custo`, o em branco vai nulo, o negativo é recusado), atualiza a parcela que já existe pelo id, cria a nova, apaga a que saiu e recusa apagar ou mudar o valor e a baixa da parcela casada com o extrato. Com `parcelas` nulo, não mexe nas parcelas: é o que a ficha manda quando elas não carregaram (18/12). Desde as 14h43 de 18/12 grava a data do recebimento da parcela marcada à mão (`recebida_em` de cada parcela). Recusa a data que ainda não chegou ou antes de 2020, e a recebida sem data, menos a que já estava recebida sem data. Sem a chave (a aba de antes), vale a data que estava; na casada, a do extrato. Só financeiro |
| `get_desvios(ini, fim)` | o orçado × real do Resumo do mês. Desde 18/12 só compara o item com valor lançado na ficha (o orçado da estrutura entra com o kit), devolve `orcado_fora` e `obras_sem_lancamento`, e não conta obra cancelada |
| `receber_do_extrato(movimento, obra, parcela_id, criar_nova)` | o recebimento do extrato numa obra (18/12): baixa a parcela escolhida (uuid; aberta, desta obra e sem vínculo) ou, sem escolha, a única de mesmo valor; com `criar_nova`, cria uma parcela já recebida. O vínculo já vai com a parcela, e o lançamento no resultado é o do `casar_na_hora` (com a evidência). A assinatura de antes (`p_parcela bigint`) chama esta sem parcela (armadilha 74). Só financeiro |
| `desfazer_lancamento(movimento)` | desfaz o lançamento de um movimento do extrato: apaga os lançamentos dele no resultado e o vínculo, reabre a parcela que ele baixou e apaga só a que ele criou (18/12: antes apagava a parcela antes do vínculo e dava erro em todo recebimento com parcela criada pelo extrato). Devolve `lancamentos_apagados`, `parcelas_reabertas` e `parcelas_apagadas`. Só financeiro |
| `get_fila_financeiro()` | a fila "Ainda não lançadas" do Obra a obra: atrasado, parcial (falta o kit), `banco` (o banco pagou o kit e a ficha está em branco, com `kit_banco`) e aberto. Desde 18/12 o "não teve" no kit e a trilha sem o campo do kit contam como completos, e cada item traz a trilha |
| `dia_util_ate(data)` | o último dia útil em `data` ou antes — é o que antecipa o aviso de fim de semana para a sexta |
| `usina_adicionar(json, simular)` | acrescenta uma usina a um cliente que já existe. **Só soma no total da obra se ela for cliente de plano** — em obra de venda a potência é o projeto vendido, e mexer ali muda o tamanho de uma venda que já aconteceu |
| `get_brinde_google()` | **quem avaliou no Google e quem recebeu o brinde**, lido direto de `nps` — inclui obra de manutenção, que a Lista não vê. Devolve `entregue_no_cadastro` para separar retirada de verdade de marcação em lote |
| `usina_editar(json, simular)` | **corrige** uma usina que já existe — nome, potência, cidade, endereço, data de instalação e o vínculo com o SolarView, num caminho só. Chave ausente no json não sobrescreve nada. Devolve `mudancas` e `avisos` em português (potência mexe no kWh/kWp que o cliente lê; endereço mexe em visita e cobrança do Completo), e recusa roubar o id do SolarView de outra usina |
| `cpfl_texto(obra)` | **o texto único da vistoria da concessionária**: conta a partir do próximo dia útil, prazo com dia da semana, link do cliente; vira *"Atualização da vistoria"* quando o prazo que o cliente leu mudou. Devolve `ja_avisado` e `mesmo_prazo` para a tela não mandar duas vezes. Só trilha padrão. **Desde 05/10, se o relatório do instalador saiu nas últimas 48 h, vai a versão curta** (prazo + acesso ao padrão, sem repetir "instalação concluída", link e assinatura) e devolve `curta: true` — o MURILO (4804) recebeu as duas mensagens longas com 2 minutos de diferença. **Desde 05/11, com a instalação por fazer, vai o texto da vistoria pedida antes da instalação** (as duas datas) e devolve `instalacao_pendente` |
| `inversor_kw_da_descricao(texto)` | a potência total dos inversores lida da descrição do card ("2x HUAWEI 10kW" = 20; a bateria não conta); nula quando não dá para ler. É dela que saem as colunas calculadas `obras.inversor_kw` e `obras.fast_track`. O painel tem a mesma conta (`inversorKw`) (02/12) |
| `trava_compra_sem_aprovacao()` (gatilho `trg_trava_compra`) | sem Fast Track e sem `projeto_aprovado_em`, recusa a obra da trilha padrão entrar na Compra do Material (etapa 4) ou depois, com o motivo em português; anota `projeto_enviado_em` quando a obra entra na Aprovação (02/12) |
| `instalacao_pendente(relatorio_em, inicio, fim)` | **a instalação ainda vai acontecer?** Relatório do instalador não enviado e o último dia marcado (instalação ou término) é hoje ou depois, no dia de Brasília; sem data, `false`. Escolhe o texto da `cpfl_texto` e segura a obra na Execução no `trg_cpfl` (05/11) |
| `resumo_mensal_obra(obra, mes)` | **o resumo do mês de um cliente**, todas as usinas juntas, com o texto pronto para o grupo e os números em json — geração, economia, tempo, dias sem geração com o previsto, retorno do investimento, bandeira. Sem IA, não grava. Recusa mês aberto e mês da instalação. Desde 02/12, os dias sem comunicação saem em "📶 Dias sem internet" e devolvem `sem_comunicacao`; registro que começa depois da instalação devolve `registro_completo = false` |
| `usina_geracao_manual(usina, mes, kwh, parcial_ate, nota, simular)` | lança o mês de uma usina **sem API**, lido no app do fabricante. Recusa sobrescrever mês da plataforma e "até o dia" fora do mês |
| `usina_historico_definir(usina, kwh, ate, fonte, simular)` | grava o que a usina gerou **antes** do monitoramento daqui (o passado que a plataforma não devolve). Exige dizer a fonte |
| `resumo_mensal_enfileirar(mes, envio, simular)` | põe na régua o resumo das obras do cliente modelo e, com `resumo_mensal_todos = 1` (desde 02/12), de todo cliente do pós-venda com usina; envio no dia 5 ou no próximo dia útil, nunca hoje; um por obra por mês. Desde 06/12 passa cada um pela `resumo_mensal_regra`: o automático entra aprovado (`aprovada_por = 'regra automática'`), o resto `aguardando` com o motivo, e 30 dias sem dado entra `pulado` |
| `resumo_mensal_regra(obra, mes, resumo, saude, saude_ant, contato)` | **a regra da aprovação automática do resumo** (06/12): devolve `decisao` (`automatico`, `equipe`, `nao_envia`), os `motivos`, o desempenho ponderado, os dias sem dado, se é o primeiro, se tem número do app, a `atencao` (70–85%) e a `visita` sugerida. Só avalia, não grava |
| `resumo_mensal_conferir_envio(ids, simular)` | na hora do envio, refaz e reavalia o que **a regra** aprovou: segue automático, sai com o texto refeito; mudou de lado, volta para `aguardando`. Grava em `resumo_avaliacao`. Só service_role |
| `proximo_dia_util(data)` | o primeiro dia útil em `data` ou depois — pula sábado, domingo e `feriados` (o `dia_util_ate` anda para trás e não olha feriado) |
| `hoje_e_dia_util()` | hoje (Brasília) é de segunda a sexta e não é feriado ativo em `feriados`. Os 10 agendamentos de dia útil terminam em `where public.hoje_e_dia_util()`: no feriado o comando nem chama a função (07/12) |
| `obras_cobranca_fotos()` | quem a `cobranca-fotos` (8h, seg–sáb) cobra no grupo da equipe: obra **com data de instalação** já passada, faltando foto obrigatória, no máximo 2 avisos. Vale na execução (6–7; 2–3 na manutenção) e, desde 16/10, por **30 dias depois da ativação** (`cobranca_fotos_dias_pos_ativacao`) — a TANAKA foi ativada com 0 de 11 fotos e a cobrança tinha parado |
| `trava_datas_obra()` (gatilho `trg_datas_obra`) | recusa em `obras` data antes de 2020 ou a mais de 3 anos de hoje nos campos digitados (fechamento, instalação, término, conclusão, vistoria, trava). Só confere o campo que **mudou**. Mensagem: *"Data impossível em data de instalação: 01/01/0001. Confira o ano."* |
| `usinas_saude()` · `usina_saude(usina)` | **a saúde da usina** (só equipe). Por dia: descarta dia nublado **no lugar da usina** (`radiacao_dia`, Open-Meteo), compara com a **mediana das outras usinas naquele dia** e devolve `nivel` + `estado` + `projeto` + uma `frase` pronta. Sem comunicação é eixo próprio (`sem_sinal`), nunca "atenção"; <70% é "geração muito abaixo do esperado"; "crítico" só comunicando e sem gerar em dia de sol. **Não usa `fator_local`** de propósito. Lê `plano_visita.corrige_geracao` e `usinas.patamar_desde` para o antes × depois da correção. Desde 11/12, usina sem leitura nenhuma é "sem dado" mesmo com o SolarView dizendo "operando", e dia de sol sem leitura depois da última geração também ("sem medição"): "sem gerar" só com dia medido em zero (armadilha 61) |
| `usina_conferir_agora()` | o "🔄 Conferir agora" da aba Usinas: pede o "voltou?" ao `usina-status` (só registra a volta e o dado de hoje, nunca queda nova nem alerta). Uma vez a cada 5 minutos; o token do cron não sai do banco (02/12) |
| `usina_quedas(dias)` | as quedas de comunicação de cada usina, montadas das leituras do SolarView: quantas, a mediana até voltar, a mais longa, se está em curso. Não conta a queda que começa num dia de `desliga_dias_semana` (02/12) |
| `obra_por_fone(fone)` · `contato_privado_registrar(...)` | a obra de quem escreveu no privado da Isabela, pelo telefone (com ou sem o 9) · o número desconhecido que escreveu no privado, um registro por número (02/12) |
| `atendimento_fatos(obra)` · `atendimento_respostas_parecidas(texto, obra, limite)` | o que a sugestão de resposta pode afirmar (etapa, prazo, datas, relatório, link, usinas) · como a equipe respondeu perguntas parecidas em outros grupos (180 dias). Só service_role (02/12) |
| `mascarar_credenciais(texto)` | esconde só o valor da senha (e o login da mesma mensagem), sem apagar a conversa; o gatilho `mascara_credencial` usa no insert e no update (02/12). Desde 11/12 pula o que vem entre "senha" e o valor (até 4 palavras: *"do Wi-Fi"*, *"da CPFL"*, *"nova"*, *"padrão"*) e aceita *"é"*, *"era"*, *"fica"*, *"a seguinte"* e *"abaixo"* como separador. Esconde o valor que vem depois de ":" ou "=", o que tem cara de senha (4 letras ou mais, com número, símbolo ou maiúscula no meio) e, no Wi-Fi, o que vem depois de "é" e não é palavra comum ("a mesma", "errada"). Desde 15/12 o modem conta como Wi-Fi (*"a senha do modem é X"*), e as palavras de onde a senha fica (*"atrás"*, *"embaixo"*, *"escrita"*, *"colada"*...) contam como palavra comum: *"a senha do wifi fica atrás do roteador"* escondia o "atrás". Desde a noite de 15/12 (`mascarar_credenciais(texto, wifi)`): depois de "Senha:" (ou "="), a linha inteira, até outro rótulo na mesma linha ("Rede:"); o valor que termina em ":" é outro rótulo, e a nossa assinatura não é senha; numa conversa de Wi-Fi (a mensagem fala de rede, wi-fi, internet, roteador, modem ou net, ou a pergunta do Wi-Fi está aberta: `obra_wifi_em_conversa`), *"senha X"*, sem "é", esconde o X de 8 letras ou mais. O gatilho não mexe na nossa mensagem automática, o webhook manda à IA o texto mascarado com a obra (`mascarar_credenciais_obra`) e o grupo do pós-venda guarda o corpo da Z-API escondido (`zapi_corpo_mascarado`). ⚠️ A senha mandada sem a palavra "senha" fica como veio, e a nossa frase com "senha" seguida de ":" ou de palavra de 8 letras sai escondida na cópia do grupo do pós-venda (armadilha 67). Desde 16/12, a palavra solta (8 a 63 caracteres) logo depois de "Senha" do cliente ou de a equipe pedir a senha vira "Senha: \*\*\*" no gatilho e na `mascarar_credenciais_obra` (`senha_solta_parece` e `senha_solta_pedida`; §4, "A senha mandada sozinha"; armadilha 69). O `webhook-whatsapp-v2` e a `isabela-atendimento` têm a mesma regra em JavaScript (`mascara`): mudou uma, mude as três |
| `obra_no_posvenda(obra)` | quem é cliente do pós-venda: chegou na última etapa da trilha, não foi cancelada, não é a obra da visita do plano, e a manutenção só conta se o cliente não tiver outra obra ativa (02/12) |
| `cliente_da_obra_achar(nome, telefone)` · `obra_cliente_auto()` (gatilho `trg_obra_cliente_auto`) · `clientes_criar_das_obras(simular)` | **toda obra ganha cliente** (02/12): junta a um cadastro que já existe só com o mesmo telefone (`fone_nucleo`) **e** uma palavra do nome em comum (`nomes_tem_palavra_comum`); senão cria com os dados da obra. O gatilho age na obra sem `cliente_id` ao inserir ou salvar e nunca derruba a gravação; a rotina faz as que já existem, uma a uma, e simula por padrão. Só service_role |
| `aprovacao_grupo_montar(modo, itens)` · `aprovacao_grupo_registrar(tipo, msg, ids, lote, ordem, texto)` | o que postar no grupo do pós-venda para aprovação: `novas` (o horário automático: o que não foi mostrado no grupo em 3 dias), `todas` (o pedido de lista; o que foi mandado há menos de 15 minutos fica com ↑) ou `itens` (a versão nova de um texto ajustado); a lista com o número do dia e uma mensagem por item · guarda o id da Z-API de cada mensagem postada (com o mesmo texto, a anterior não vira "versão antiga"). A `aprovacao_grupo_preparar(itens)` de 07/12 chama a montar. Só service_role (07/12; 09/12) |
| `aprovacao_grupo_responder(corpo)` | lê a resposta no grupo do pós-venda (ok, não, texto:, desfaz, ok todos, ok 1 a 10 e, desde 09/12, o pedido de lista e o número antes do comando: "4, 5 ok", "2 não"; em cima da mensagem dela, o que não entende ganha uma dica), confere quem respondeu (`aprovacao_grupo_pode`) e decide pela regra do `regua_decidir`; devolve a confirmação para a Isabela e, quando é para mandar a lista, `postar` (`todas` ou `novas`). Só service_role (07/12) |
| `aprovacao_grupo_pede_lista(texto)` · `aprovacao_grupo_trava(pegar)` | a mensagem pede a lista? (*"lista"*, *"o que tem pra aprovar?"*; *"Lívia, você aprovou?"* e *"manda o boleto"* não) · uma postagem por vez no grupo do pós-venda (solta com `false`; esquecida, vale como livre em 4 minutos). Só service_role (09/12) |
| `nps_avisa_nota_baixa()` (gatilho `trg_nps_nota_baixa`) | nota abaixo de 9 pelo formulário avisa a pós-venda no privado, pelo `nps-resposta` (`{avisar_nps}`); de novo só se a nota ou o comentário mudarem. Uma falha do aviso nunca derruba a resposta do cliente (02/12) |
| `isabela_grupo_chamada(texto, ref)` · `grupo_posvenda_gravar(p)` | a mensagem chamou a Isabela? (o nome no começo ou no fim, a menção com @, ou em cima de uma resposta ou proposta dela) · grava cada mensagem do grupo do pós-venda e diz o caminho dela: `acao` (o *sim*/*não* a uma proposta), `repetida` ou `normal` (segue para a aprovação e, se chamou, para a Isabela). Só service_role (10/12) |
| `isabela_grupo_continua(texto, ref, fone)` | a pergunta solta de quem acabou de falar com a Isabela também é para ela: "?", sem responder em cima de nada, sem começar pelo nome de alguém da equipe, sem ser cortesia, e a última mensagem do grupo é dela respondendo a essa pessoa (ou dessa pessoa chamando por ela) há até `isabela_grupo_continua_min` (10) minutos. O `grupo_posvenda_gravar` pergunta a ela quando a `isabela_grupo_chamada` diz não. Só service_role (11/12) |
| `isabela_ferramenta(nome, args, fone)` | a porta das consultas da Isabela no grupo (`isabela_t_*`, só leitura); o "Conferir agora" roda com o acesso de quem pediu. Só service_role (10/12) |
| `isabela_acao_propor(conversa, tipo, args, fone, simular)` · `isabela_acao_decidir(proposta, decisao, fone, msg)` | a ação que a Isabela propõe, com a descrição que vai ao grupo · o *sim* ou o *não*: confere quem confirma (`aprovacao_grupo_pode`) e executa com o acesso dessa pessoa, pelas funções da tela. Desde a v5, também `aprender` e `esquecer` uma lição (`isabela_licao`). Só service_role (10/12) |
| `isabela_lacuna_registrar(conversa, texto, simular)` | o que faltou para a Isabela responder (uma ferramenta ou um dado que o sistema não tem), em `isabela_lacuna`; na simulação não grava. Só service_role (10/12) |
| `isabela_rascunho_criar(conversa, obra, texto, fone, simular)` | o rascunho de mensagem para o cliente, na régua como `aguardando` (modelo `isabela_rascunho`). Só service_role (10/12) |
| `isabela_conversa_abrir(p)` · `isabela_conversa_fechar(p)` | abre a pergunta (trava de repetida, teto do dia e o contexto: quem pergunta, a mensagem respondida, a conversa recente do grupo, as propostas abertas) · guarda a resposta, as ferramentas, os tokens e o custo. Desde 11/12 aceita `expira_horas` (padrão 2, a lição da revisão vale 72). Só service_role (10/12) |
| `isabela_t_tempo(a)` · `isabela_sem_acento(texto)` | a consulta do tempo da Isabela (ferramenta `tempo`): sol, chuva e geração por cliente, usina, cidade ou região, num período de até 93 dias, com a bandeira; sem previsão · o texto sem acento e em minúsculas, para comparar nomes. Só service_role (11/12) |
| `isabela_t_planos(a)` · `plano_frase_obra(obra)` | a consulta de planos da Isabela (ferramenta `planos`, desde a `isabela-grupo` v10): a tabela dos planos ativos, o adicional por endereço, o Completo para um porte (`modulos`, `enderecos`; acima de 125 módulos, sob consulta) e, com `obra_id`, o contrato de agora, os módulos, os endereços e a frase do plano · a frase do plano que a régua mandava na revisão de 6 meses (`{plano_frase}`), numa função só. Só service_role (16/12) |
| `isabela_prova_iniciar(p)` · `isabela_prova_semanal()` · `isabela_prova_pendentes(rodada, ids)` · `isabela_prova_registrar(p)` · `isabela_prova_fechar(rodada)` · `isabela_prova_resumo(rodada)` | a prova fixa da Isabela: abre a rodada (a de sexta continua a do dia), lista o que falta com o telefone de quem pergunta, confere cada resposta no banco na hora (o esperado, as regras, as ferramentas, a ação, o rascunho) e fecha com o resumo; só as perguntas ligadas contam. Só service_role (11/12) |
| `wifi_conferir(nome, marcas)` · `inversor_marcas(texto)` | **a regra do nome da rede Wi-Fi** pela marca do inversor (lida da descrição do card): `ok`, `atencao` ou `nao_serve`, os problemas, a frase do cliente, um nome que serve e `regra_senha`. Imutável; o card, a leitura da resposta e a véspera passam por ela (15/12) |
| `obra_wifi_registrar(obra, nome, origem, mensagem, simular)` · `obra_wifi_definir(obra, nome)` · `obra_wifi_conferir(obra, nome)` · `obra_wifi_evento(obra, evento, ...)` | grava o nome da rede (do cliente ou da equipe), confere, guarda o histórico (`obra_wifi_hist`) e devolve o que mandar · o campo do card · a conferência enquanto se digita · os passos de cada aviso (a explicação, a senha, a equipe e, desde a parte 7, o nome em dúvida para a equipe conferir, uma vez por nome; o repetido volta `repetido`) (15/12). Desde a parte 8 (noite de 15/12), a rede nova desfaz a conferência da pós-venda, e os eventos `senha_recebida`, `equipe_recebido` (reserva o aviso à pós-venda pela `equipe_aviso_chave`) e `equipe_falhou` (solta a reserva) |
| `obra_wifi_confirmar(obra, confirmado)` · `wifi_pergunta_aberta(obra)` · `wifi_local(obra)` | a marca do card *"Rede e senha conferidas com o cliente"*: grava ou tira `confirmado_em` e `confirmado_por` · a pergunta do Wi-Fi está aberta: até a pós-venda conferir, ou até a senha chegar com uma rede que serve (fecha também com o relatório, a instalação passada, a obra cancelada ou 45 dias); é ela que decide se a mensagem do cliente vai para a `wifi-resposta` · *"da casa"* em residencial e rural, *"do local"* no resto (parte 8, noite de 15/12) |
| `wifi_texto_pergunta(obra)` · `wifi_texto_cliente(obra, nome)` · `wifi_texto_senha(obra, nome)` · `wifi_texto_equipe(obra, tipo, trecho)` · `wifi_linha_equipe(obra)` · `wifi_vespera(obra)` | os textos do Wi-Fi: a pergunta sozinha (a mesma do 📣), a explicação do nome que não serve, o aviso da senha, o aviso à equipe (não serve, sem internet, ligação e, desde a parte 7, `conferir`), a linha da rede na agenda da equipe e o pedaço da véspera. Só service_role (15/12). Desde a parte 8 (noite de 15/12): a pergunta pede a rede e a senha num modelo; o aviso `recebido` à pós-venda (a rede conferida pela marca, se a senha veio, a regra da senha e o que fazer); a linha da equipe diz se a pós-venda conferiu; a véspera pede de novo enquanto a pós-venda não conferiu. A explicação e o aviso da senha ao cliente ficaram sem uso (a `wifi-resposta` v6 não os manda). Desde 16/12, o `recebido` sem rede gravada leva o nome em dúvida (`trecho`) no mesmo aviso, em vez de um segundo aviso `conferir` |
| `obra_wifi_leitura(obra, mensagem)` · `obra_wifi_rodada(obra)` | um aviso só por rodada do Wi-Fi (16/12): marca a mensagem do cliente mais nova cuja leitura começou (`obra_wifi.leitura_msg`) · a hora da última mensagem do cliente desde a pergunta, a leitura mais nova e o que está para avisar (as reservas dos últimos 15 minutos que ainda não entraram num aviso). Só service_role |
| `wifi_resposta_tratada(mensagem, motivo, simular)` | a resposta do Wi-Fi já tratada ganha `metodo = 'wifi'` e sai da escada da Isabela (`atendimento_candidatos`). Recusa mensagem da equipe e a nossa. Só service_role (15/12) |
| `instalador_wifi(slug, token, conectou, motivo, sinal)` | o «Conectou o inversor no Wi-Fi?» da página do instalador, sem login (o token da obra é a senha) (15/12) |
| `zapi_status_resumo()` | o resumo do aviso de «lido» da Z-API guardado em `zapi_status`: quantos avisos, por status e por tipo de conversa, e quantas das nossas mensagens (as cópias que voltaram pelo webhook) tiveram algum «lido». A ação `estado` da `zapi-status` devolve ele. Só service_role (16/12) |
| `isabela_t_conferencia(a)` | a ferramenta `conferencia` da Isabela: os pontos da conferência das 7h30 (`conferir_saude`) e, em listas, o que forma cada um, pelo mesmo critério (até 60 por lista), com o total de cada lista em `totais`, o zero também. Só service_role (18/12) |
| `aviso2027_lista()` · `aviso2027_preparar(simular)` · `aviso2027_marcar(id, status, envio, erro)` | o aviso da conta de 2027: quem recebe (com o texto e o dia) e quem fica de fora, só lendo · grava a lista de envio (`aviso_2027`) só com `config.aviso2027_liberado` = 1 · o que a `aviso-conta-2027` grava depois de cada envio. Só service_role (18/12) |
| `isabela_revisao_dados(de, ate)` · `isabela_revisao_licao_abrir(texto)` | a semana da Isabela para a revisão: as perguntas de verdade, os sinais de problema (com o que a equipe escreveu depois), as lacunas, as ações, as lições, o glossário e a última prova · a conversa de cada lição proposta, para o *sim* em cima dela confirmar só ela. Só service_role (11/12) |

---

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

## 8. Convenções de código

- HTML/JS puro, sem build. ES5-ish (`var`, `function`).
- Um arquivo por tela. CSS no topo, JS no fim.
- Supabase via `sb`, já inicializado.
- Erro vira `toast()` legível em português — nunca "erro ao salvar".
- **Toda gravação confere o erro antes de seguir.** Já houve perda de dados
  porque a tela apagava parcelas antes de confirmar o salvamento.

---

## 9. Armadilhas conhecidas

1. **Trigger duplicado** — procure antes de criar. Já criamos um espelhamento
   que existia há meses.
2. **`rollback` desfaz DDL** — se testar em transação, aplique a correção da
   função fora do bloco `begin/rollback`.

   Em 15/09 eu caí nisso **duas vezes seguidas** e quase não percebi. O padrão
   perigoso é mandar, no mesmo comando:

   ```sql
   do $do$ ... execute replace(definicao, velho, novo); end $do$;   -- DDL
   begin;  select minha_funcao(...);  rollback;                     -- teste
   ```

   O teste **passa** — dentro da transação a função já está corrigida — e o
   `rollback` no fim desfaz a correção junto. `get_ficha_cliente` perdeu três
   alterações assim (`papel`, `plano`, `autoleitura`) e `get_plano_visitas`
   perdeu uma, e as duas continuaram *parecendo* aplicadas porque o resultado
   do teste tinha sido verdadeiro.

   O que pegou: conferir **num comando separado**, depois, se o trecho novo
   está na `pg_get_functiondef`. Teste que roda junto com o DDL não prova
   nada sobre o que ficou gravado.
3. **Trigger adiado só age no commit** — `constraint trigger deferrable` não
   reflete dentro da mesma transação.
4. **CDN do GitHub leva ~3 min** — validar o arquivo publicado e esperar.
5. **Datalogger offline reporta zero** — significa "não medi", não "não gerou".
6. **Mês corrente nunca entra em comparação de desempenho.**
7. **`extrato_rateio.lancamento_id` é ON DELETE SET NULL** — por isso o trigger
   de desfazer é `deferrable`.
8. **Policy permissiva SOMA, não subtrai.** Uma policy `ALL` com
   `is_autorizado()` ao lado de uma `DELETE` com `is_admin()` não restringe o
   delete: vale `is_autorizado() OR is_admin()`. Foi assim em seis tabelas até
   12/09 — e eu corrigi cinco na primeira passada e esqueci a `obras`, a mais
   importante. Para restringir de verdade, o comando amplo tem de ser
   `select`/`insert`/`update` explícitos, sem `ALL`.

   Em 15/09 a `plano_contratos` recebeu o mesmo tratamento, agora que guarda
   dinheiro: apagar contrato virou `is_admin()`, e `select`/`insert`/`update`
   seguem em `is_autorizado()` — encerrar e cancelar são `update`, então a
   Lívia trabalha igual. **Medido, não deduzido:** a conta do financeiro apaga
   **0 linhas** e o contrato sobrevive; a de admin apaga 1.

   ⚠️ **Isso conserta uma tabela de cinquenta.** Outras 49 ainda têm o formato
   `ALL`, várias com dinheiro dentro — `dre_lancamentos`, `obra_parcelas`,
   `extrato_movimentos`, `obra_financeiro`, `cartao_faturas`. Não é que o
   sistema esteja errado: ele é permissivo por padrão, e apertar cada uma é
   decisão do Vitor, não varredura automática.

   **Decidido em 02/12** (item 19, *"resolva da melhor forma"*): uma regra
   **restritiva** `apagar_so_admin` (FOR DELETE, `is_admin()`) em 41 tabelas. A
   restritiva soma com AND, então o `ALL` continua valendo para ler e gravar, e não
   precisou de `drop policy` (armadilha 32). A `auditoria_exclusao` guarda a cópia do
   que for apagado em 15 tabelas. Parcelas e lançamentos do DRE ficaram de fora: o
   financeiro apaga e regrava como parte do trabalho, e a cópia fica.
9. **RLS com policy só de leitura devolve sucesso sem gravar.** O `update` não
   altera nada e o PostgREST não acusa erro. Foi o bug do interruptor da régua.
   Hoje 17 tabelas têm esse formato, mas nenhuma tela grava direto nelas
   (conferido) — a escrita passa por função `security definer`. Antes de criar
   gravação direta numa tabela nova, confira se existe policy de escrita.
10. **Função nova precisa de DOIS revokes, não de um.** São duas concessões
    diferentes e cada uma exige o seu:
    - EXECUTE a **PUBLIC**, que inclui o anon — `revoke ... from anon` não
      tira essa, passa sem erro e não faz nada;
    - EXECUTE **direto ao `anon`**, que o Supabase dá a toda função nova por
      `alter default privileges` — e essa o `revoke ... from public` não tira.

    Em 15/09 apliquei só o revoke de `public` na
    `plano_registrar_pagamento` e conferi: `proacl` continuava com
    `anon=X/postgres` e `has_function_privilege('anon', ...)` era **true**.
    O certo é:

    ```sql
    revoke execute on function public.f(args) from public;
    revoke execute on function public.f(args) from anon;
    grant  execute on function public.f(args) to authenticated;
    ```

    Confira sempre pela ACL, não pelo comando ter passado. O gabarito são
    `calibrar_tarifa`, `ligar_automacao` e `regua_toggle`:
    `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`
    — sem anon nenhum.

11. **Existem TRÊS caminhos para mudar a etapa, não dois.**
    Arrastar o card no kanban passa por `mudarEtapa()`, que chama o
    `notificar-grupo`. Trocar a etapa **dentro do card** e salvar passa por
    `salvarForm()`, que gravava `etapa_numero` junto com o resto do `rec` e
    **não avisava ninguém** — a tela dizia "Obra salva ✓" e a pessoa ia embora
    achando que o cliente tinha sido avisado. Quatro obras mudaram de etapa em
    15/09 sem nenhuma mensagem sair, e o log das edge functions foi o que
    provou: zero chamadas ao `notificar-grupo` nos horários das mudanças.
    Corrigido em 15/09. Antes de acrescentar efeito colateral a uma mudança de
    campo, **procure se o campo não é gravado por mais de um caminho**.

    ⚠️ **O terceiro caminho só apareceu em 17/09, e não é a tela: é o
    instalador.** A ação `enviar` do `foto-obra` (o instalador manda o
    relatório pelo `instalador_token`, sem login) faz
    `update obras set etapa_numero = ETAPA_POS_INSTALACAO` — **7, chumbado no
    código** — e avisa o cliente **ela mesma**, direto na Z-API, sem passar
    pelo `notificar-grupo`. Por isso um log com **zero chamadas ao
    `notificar-grupo`** não prova que ninguém foi avisado. Como não há JWT de
    usuário, a `fn_log_etapa` grava `por_usuario = 'sistema'` — é essa a
    assinatura desse caminho no `etapas_historico`.

    ⚠️ **E em obra de manutenção ele erra.** A trilha `manutencao` vai só até
    a etapa 4, então o `trg_valida_etapa` **clampa o 7 para 4** em silêncio
    (ele ajusta para a etapa válida mais próxima em vez de recusar). Mas a
    mensagem já foi montada buscando `etapas` com `numero = 7` **na trilha da
    obra** — que não existe —, então `proxNome` sai **string vazia** e o
    cliente lê *"Sua obra avançou para a etapa **."*. Pior: todo o texto é de
    instalação (*"Instalação concluída"*, *"finalizou a instalação do seu
    sistema"*, *"Relatório oficial da instalação"*) numa manutenção
    preventiva. Aconteceu de verdade em **17/09 13:01 BRT** com a **Fatima
    Rino e Antonio Monteiro (3067)**: `relatorio_enviado_em` 13:01:20, etapa
    2 → 4 às 13:01:28, oito segundos depois.

    **Corrigido em 18/09.** A etapa de destino agora sai da trilha:
    `min(7, maior etapa da trilha)` — **7** na padrão ("Vistoria e Conexão") e
    no eletroposto ("Comissionamento"), **4** na manutenção ("Concluída").
    Não é "a última da trilha": na padrão a última é a 8 ("Sistema Ativo!"),
    e mandar a obra para lá no fim da instalação dispararia NPS e convite do
    Google antes da vistoria — exatamente o que o §6 proíbe. Os textos
    passaram a seguir a trilha, e a frase da etapa **só sai se a etapa tiver
    nome**. Conferido fora do ar, trilha por trilha: padrão e eletroposto
    ficam idênticos ao que já faziam; só a manutenção muda.

    ⚠️ **O `foto-obra` não registra o que envia.** Não existe tabela de
    mensagens enviadas — só `mensagens_recebidas`. O que ele mandou só dá para
    ler no grupo do cliente ou deduzir do código.

12. **Cadastro parcial que devolve `ok: true` é pior que erro.** O cadastro de
    cliente de plano grava cliente, obra, usinas, vínculos e ficha, e só cria o
    contrato `if v_plano_cod is not null`. Sem plano escolhido, gravava tudo,
    dizia "Cadastrado ✓" e o cliente **não aparecia em lugar nenhum** — porque o
    painel de planos lê `from plano_contratos`. A pessoa vai embora achando que
    gravou. Duas lições: quando uma parte do cadastro é opcional, **a tela tem de
    dizer a consequência de pular** (o aviso cinza de "sem contrato por enquanto"
    não era lido), e **quem some de um painel precisa de um lugar onde aparece**.
    Antes de deixar um campo opcional, pergunte: sem ele, esse registro ainda é
    visível em alguma tela?

13. **Select fechado esconde a opção que a pessoa está procurando.** O
    formulário de contrato tinha "Cobrança" e "Duração" como `select`, abrindo
    em *Anual* e *12 meses*. O Vitor foi fechar uma cortesia de 6 meses, olhou a
    tela e disse que faltavam as duas coisas — elas estavam lá, dentro dos
    dropdowns fechados. Escolha de três ou quatro opções cabe na tela inteira,
    como `.chip`: a palavra aparece sem clicar, e no celular botão é mais fácil
    de acertar que select. O helper é `escolhas()` + `marcaEscolha()`, e o valor
    fica num `input hidden` para o resto do código não mudar. **Select só quando
    a lista é longa** — os 11 planos continuam em select, e está certo.

15. **Botão que escreve só no DOM morre no próximo render.** O "Puxar do
    extrato" preenchia os inputs e, na linha seguinte, chamava `renderFin()` —
    que redesenha a partir do `EDIT.fin` e jogava tudo fora. **O botão nunca
    funcionou**, desde que nasceu, e ninguém percebeu porque ele não dava erro:
    só não fazia nada. Provado no Chromium — `material_ca`, `instalacao` e `art`
    continuavam vazios depois do clique. Onde a tela tem um modelo em memória
    (`EDIT`, `FICHA`, `PLN`), **escrever no input não basta**: ou escreve nos
    dois, ou sincroniza o DOM para o modelo antes de qualquer redesenho. Aqui
    ficou `poeNoCampo()` e `sincronizaFicha()`.

16. **Zero gravado não é "custou zero", é "ninguém preencheu".** A ficha do
    Gilson tinha `0` em todos os campos de custo, e a tela mostrava `0` em cada
    um — o que lê como afirmação de que o item foi de graça. Campo zerado agora
    mostra o placeholder e salva `null`. Antes de exibir um número vindo do
    banco, pergunte se o zero dele é medição ou ausência (é a mesma lição da
    armadilha 5, do datalogger).

14. **Botão que só existe numa tela não existe para quem trabalha na outra.** O
    "Registrar 1º pagamento" morava só no card da obra, no `painel.html`. Quem
    cuida do pós-venda vivia no `posvenda.html`, via "aguardando o 1º pagamento"
    e não tinha o que fazer com a informação. Corrigido em 16/09. Quando uma tela
    **mostra** um estado que pede ação, ela precisa oferecer a ação.

17. **Tirar a aba não tira o código: deixa o botão órfão.** Em 10/09 a aba
    "Brindes" do `posvenda.html` saiu e a Lista absorveu só o **brinde a
    retirar**. O resto continuou no arquivo — `carregarBrindes`, `get_brindes`,
    o cartão "Sem avaliação no Google" e o `confirmarGoogle()` — atrás de um
    `if(VISAO==='brindes')` que **nenhum botão mais alcançava**. Sete dias sem
    nenhum caminho na tela para confirmar avaliação no Google ou dar baixa em
    brinde, e sem erro nenhum: o código parecia vivo. O `get_posvenda_lista` já
    devolvia `avaliou_google` por cliente esse tempo todo, e a tela nunca leu.
    Pior: `marcar_avaliou_google()` e `marcar_brinde_entregue()` pedem
    **voucher**, e promotor que não escolheu brinde não tem voucher — eram
    exatamente os **dois** casos pendentes em 17/09 (VALDETE, 4791, nota 10 pelo
    WhatsApp). Ou seja: mesmo que a aba voltasse, aqueles dois não dariam para
    confirmar. Corrigido em 17/09 pela **obra**, com `registrar_nps_manual`, que
    é coalesce-safe (só preenche o que está nulo, nunca desmarca — regra 3.6).
    Ao remover uma aba, **procure o `if(VISAO===...)` e o que só ele chamava**,
    e pergunte que ação some junto.

18. **Publicar edge function pelo MCP liga o `verify_jwt` de volta.** O
    parâmetro tem default `true`, e omitir não é "manter como estava" — é
    ligar. Em 17/09 eu republiquei a `alerta-pendencias` (que era `false`) sem
    passar o campo e ela voltou `true`. O cron chama sem header `Authorization`
    — só com o `cron_token` no corpo —, então o aviso das 8h da Lívia **passou
    a devolver 401** e ia sumir sem ninguém notar: cron job "succeeded", porque
    o `net.http_post` entrega e não olha a resposta. Peguei porque conferi na
    hora: `curl` sem auth devolvia **401**; com `verify_jwt` correto devolve
    **403 "Não autorizado."**, que é a trava da própria função respondendo.
    Toda função chamada por cron aqui é `verify_jwt: false` + `cron_token`.
    **Depois de publicar, confira o `verify_jwt` no retorno e bata um curl com
    token errado — tem de ser 403, nunca 401.**

19. **Palpite humano gravado num campo de estado não caduca sozinho.**
    A `usina_estado` tinha `or u.causa = 'wifi'` dentro do CTE `mudo`.
    `usinas.causa` é o que **uma pessoa digitou** na tela ("acho que é o
    wifi") — e a função tratava como fato: `sem_medir = true` curto-circuitava
    a cascata inteira para `'sem comunicação'`, **antes** de chegar em
    `'parada'`, `'nunca gerou'` ou `'normal'`.

    O caso que prova, medido em 22/09 — **BURITAMA 4,96 kWp**: anotação posta
    em 15/09, SolarView dizendo `operando`, e os últimos sete dias com
    **15,5 · 9,54 · 23,98 · 23,78 · 22,96 · 24,82 · 14,61 kWh**. A função
    devolvia `'sem comunicação'`, gravidade 3, com o motivo se contradizendo:
    *"sem medição há 1 dias (última em 21/09)"* — 21/09 é ontem, com 15,5 kWh
    no medidor. O wi-fi voltou; a anotação não.

    A regra que ficou: **evidência ganha de palpite; ausência de evidência,
    não.** A anotação só vale enquanto a usina não voltar a gerar
    (`causa_caduca_dias`); usina sem leitura nenhuma continua obedecendo,
    porque ali não há o que contradizer. A anotação **não** é apagada
    (regra 3.6) — ela segue registrando o que a pessoa achou e quando.
    Antes de deixar um campo digitado entrar num cálculo de estado, pergunte
    **quando ele deixa de valer**.

20. **O texto para o instalador também não seguia a trilha.**
    Irmã da armadilha 11, e apareceu em 22/09 pela mão da Lívia: ela agendou
    uma **manutenção preventiva** (Bruno Inacio de Souza, 3655) e o grupo do
    instalador recebeu *"Nova obra agendada"* com **"❌ Sem estrutura · ❌ Sem
    cabo"** — campos de obra nova, que saem como "Sem" porque ninguém
    preencheu, não porque falta material. Pior: o **cliente** recebeu *"sua
    instalação está agendada"* para uma preventiva num sistema que ele já tem.
    A `enviar-os` nunca lia `o.trilha`.

    Corrigido em 22/09: o nome do serviço sai da trilha e do
    `tipo_manutencao`, e a manutenção ganhou ficha própria — potência, módulos,
    inversor e telhado, sem estrutura nem cabo. Conferido trilha por trilha
    fora do ar: **padrão fica byte a byte idêntico** (70 obras), eletroposto
    muda só a saudação do cliente para "instalação do eletroposto".

    ⚠️ **O conserto de 22/09 foi para a função errada.** O aviso que a equipe
    recebe ao marcar a data sai do `avisarInstalador()` do **painel**, não da
    `enviar-os` — que nenhuma tela chama. O painel seguia mandando *"Nova obra
    agendada"* com estrutura e cabo para manutenção. Corrigido em 05/10 (no
    ar em 16/10, armadilha 36): o título sai da trilha e do tipo (*"Visita técnica agendada"*, *"Manutenção
    preventiva agendada"*…), estrutura e cabo não saem na manutenção, e entram
    o telefone do cliente e o `motivo_manutencao`.

    ⚠️ **E `observacoes` ficou de fora de propósito.** É campo livre e hoje
    carrega nota comercial — a obra 4599 tem *"Proposta: R$ 15.600,00"* lá
    dentro. Mandar para o grupo do instalador vazaria preço. O motivo da
    corretiva merece campo próprio antes de virar mensagem.

21. **A tela e a tabela `etapas` discordavam sobre o que é a etapa 6.**
    Terceira da família (ver 11 e 20), e a mais cara: esta falava com o
    **cliente**.

    O `buildWA()` do `painel.html` tinha um caso especial para
    `etapa_numero === 6` que mandava *"sua instalação foi concluída! Os
    painéis e o inversor já estão montados e testados"* mais o link do
    relatório. Mas a etapa 6 da trilha padrão é **"Execução da Obra"**, e a
    própria tabela `etapas` a descreve como *"A instalação dos painéis e
    inversor está **em andamento** no seu imóvel"*. Quem marca o fim da
    execução é a **7** ("Vistoria e Conexão") — e é para lá que o `foto-obra`
    manda a obra quando o instalador entrega as fotos.

    **JACIR ZATT (4143), 22/09:** a Lívia moveu para a etapa 6 ao agendar, e o
    cliente recebeu "instalação concluída" com link de relatório de **zero
    fotos, zero itens de checklist, zero apontamentos** — dois dias **antes**
    da instalação, marcada para 24/09. E ainda pedindo *"responda OK aqui no
    grupo"* para aprovar um relatório que não existe.

    Não foi caso isolado. Das **24 obras** que passaram pela etapa 6, **cinco**
    receberam link de relatório que nunca existiu (JACIR, LUCIANA CORDEIRO,
    BARBARA EDEN BINE, JULIO CESAR, CLAUDIA PATRICIA). Nas outras 19 o
    relatório chegou depois, e o texto só pareceu certo por coincidência de
    data — a CELIA (4133) entrou na etapa 6 em 11/09 com instalação em 16/09.

    **Corrigido em 22/09 apagando o caso especial**, não movendo ele de etapa:
    o anúncio do relatório **já é feito pelo `foto-obra`**, com a contagem real
    de fotos, no instante em que o relatório passa a existir. O bloco da tela
    era duplicata disparada cedo. A etapa 6 caiu no texto genérico da trilha,
    que já estava certo.

    E o `blocoRelatorio()` ganhou trava: **sem `relatorio_enviado_em`, devolve
    string vazia**. Anunciar relatório que não existe não é erro de uma etapa
    só — é erro de qualquer etapa.

    A regra: **quando a tela escreve texto sobre uma etapa, o significado tem
    de sair da tabela `etapas`, não de um número chumbado no `if`.**

22. **Variável de CSS com nome errado não dá erro: dá a cor errada.** O modal
    da usina no `posvenda.html` escrevia `var(--mut)` em **32 regras** — e
    `--mut` nunca existiu; o `:root` define `--muted`. CSS não avisa: a
    propriedade cai para o valor herdado, então tudo que devia sair apagado
    (o ✕ de fechar, os títulos de seção, o rodapé, o motivo do estado) saía na
    cor do texto normal. Ninguém percebeu porque a tela **funcionava**, só não
    tinha hierarquia. Corrigido em 22/09 com um alias no `:root`
    (`--mut:var(--muted)`), que se resolve no uso e por isso segue o tema claro
    também. Irmã da 15 e da 17: o defeito que não grita é o que fica anos.
    O `painel.html` tinha o mesmo defeito (o `--mut` em 6 regras, entre elas as dicas
    cinza do card e os rótulos do relatório) e ganhou o mesmo alias em 14/12.

23. **Arrastar não rola o quadro: a coluna de destino tem de já estar na tela.**
    O kanban tem **nove colunas** de 196px — cerca de 1850px — e rola na
    horizontal. O drag-and-drop do HTML5 **não rola container sozinho**, e o
    `scroll-snap-type: x proximity` do `.kb` ainda puxava de volta. Resultado:
    arrastar da etapa 7 para a 8 não tinha para onde ir, porque a última coluna
    quase nunca está visível.

    **CELIA REGINA (4133), 22/09:** o Vitor tentou mover de "Vistoria e Conexão"
    para "Sistema Ativo!" com o mouse, não funcionou, e trocou a etapa na mão.

    ⚠️ **E o diagnóstico dele foi razoável, mas errado:** ele concluiu que a
    mensagem automática tinha quebrado. Não tinha. O log das edge functions
    mostra `notificar-grupo` respondendo **200 às 16:40:42**, um segundo depois
    da etapa gravada às 16:40:41. O caminho do aviso estava intacto — o que
    falhou foi só o gesto. **Quando um recurso "não funciona", separe o que a
    pessoa tentou fazer do que o sistema fez**: aqui eram duas coisas, e só uma
    estava quebrada.

    Corrigido em 22/09 com auto-scroll: faixa de 90px em cada borda rola
    enquanto o cartão está no ar, e o snap é desligado durante o arrasto.

24. **Zero digitado virava ausência — a armadilha 16 ao contrário.** A trava do
    financeiro testava `coalesce(v_km,0) <= 0` para a distância em km. Obra em
    **Araçatuba tem distância zero**: é na própria cidade. O zero era lido como
    "ninguém preencheu", e a saída da equipe virou deixar o campo em branco.

    **Medido em 22/09:** **zero** obras com `distancia_km = 0` no banco — a
    trava nunca deixou gravar uma — e **57 com km nulo, 30 delas de Araçatuba**.
    A trava que existia para cobrar preenchimento produziu o buraco que queria
    evitar.

    ⚠️ **O mesmo erro estava em TRÊS camadas**, e nenhuma dava erro:
    o trigger no banco; a lista de obrigatórios do `salvarForm()`
    (`parseFloat(v) > 0`, que pintava o campo de vermelho); e a gravação
    (`parseFloat(...) || null` — **`0 || null` é `null`**). Consertar só uma
    daria impressão de resolvido: a tela seguiria recusando, ou gravando nulo
    calada.

    Antes de exibir um zero, pergunte se ele é medição ou ausência (armadilha
    16). Antes de **recusar** um zero, pergunte a mesma coisa.

    ⚠️ **E a conferência que conta o que a trava recusaria ficou para trás até 18/12:** a `conferir_travas` ainda
    lia o 0 km como falta, e dizia 51 fichas incompletas quando eram 14. Quem conta o que uma trava recusaria tem
    de usar a mesma regra da trava.

25. **Trocar um índice único por um PARCIAL quebra todo `ON CONFLICT` que o
    inferia** — e eu fiz isso comigo mesmo no mesmo dia. A migração da régua de
    evento (22/09) trocou `UNIQUE (obra_id, modelo)` por
    `... (obra_id, modelo) WHERE (NOT repetivel)`. A `gerar_regua` ficou com
    `on conflict (obra_id, modelo)`, e o Postgres **não casa** isso com índice
    parcial:

    ```
    ERROR: there is no unique or exclusion constraint matching
           the ON CONFLICT specification
    ```

    Levantado de dentro do `trg_gerar_regua`, o erro **aborta o UPDATE da obra
    inteiro**. A próxima obra a chegar na etapa 8 daria erro e não salvaria a
    etapa. O conserto é repetir o predicado:
    `on conflict (obra_id, modelo) where not repetivel do nothing`.

    **Ao mexer num índice único, procure todo `ON CONFLICT` que o nomeia.**

    ⚠️ **E havia uma segunda falha escondendo esta.** `trg_gerar_regua` exige
    `etapa_numero >= 8` **E** `data_conclusao is not null`. O `mudarEtapa()`
    preenchia a data; o `salvarForm()` não — ele grava `data_conclusao` do
    campo do formulário, que está vazio. Sem a data o trigger não roda, e a
    obra fica **sem régua nenhuma, para sempre, sem erro**.

    É a armadilha 11 pelo conserto dela: em 15/09 levei o **aviso ao cliente**
    para o `salvarForm()` e deixei o **efeito de dado** para trás. O comentário
    que escrevi lá dizia *"avisa o cliente igual a arrastar no kanban"* — igual
    só no aviso.

    **CELIA REGINA (4133), 22/09:** etapa 8, ativa, e zero mensagens
    programadas. Ela só passou porque a falha da data impediu de chegar na
    falha do índice. **As duas se mascaravam** — corrigir só a tela teria
    trocado uma falha silenciosa por um erro duro em toda ativação. Quem pegou
    foi a simulação: o `begin/rollback` explodiu antes de qualquer tela ver.

    Hoje os dois caminhos passam por `dataDeConclusao()` e o número virou
    `ETAPA_CONCLUSAO`. A régua da CELIA foi gerada, com a data vinda do
    `etapas_historico` via `obra_ativa_em()` — não inventada.

    **Antes de mexer num gatilho, pergunte quais campos ele exige e se TODOS os
    caminhos que chegam ali preenchem os dois.**

26. **Página pública testada logado não é teste.** A armadilha 10 ao contrário:
    ali o perigo era o anon **alcançar** função demais; aqui ele deixou de
    alcançar a única que precisava. O `cliente.html` — o link "acompanhe sua
    obra em tempo real" que vai em **toda** mensagem de etapa — só chama
    `get_acompanhamento(slug)`, e o anon perdeu o EXECUTE nela entre **26/08 e
    01/09**, por um revoke que não está em migração nenhuma. Todo cliente que
    abriu o link nessas quatro semanas levou **401** e leu *"🔒 Obra não
    encontrada"*. Achado em 23/09 porque o Vitor abriu o link da TANAKA
    (4745) **no celular**.

    Ninguém viu antes porque os logs do gateway separam o papel de quem chama:
    os únicos **200** do período são `role = authenticated`, do computador do
    escritório. Quem conferia o link logado via funcionando. E a varredura de
    12/09 listava as funções que o anon **alcança** — a que ele deveria
    alcançar e não alcançava não aparece numa lista dessas.

    Hoje a `conferir_saude_base()` acusa *"pagina publica sem acesso"* se
    qualquer função das quatro páginas sem login (`cliente`, `relatorio`,
    `nps`, `instalador`) perder o anon, sumir ou mudar de assinatura. E a
    página separa erro de "não achei": falha de sistema diz *"não conseguimos
    carregar agora"*, não mais *"obra não encontrada"*.

    **Antes de mexer em permissão, liste quem chama sem login. Depois, abra a
    página pública numa aba anônima — nunca na sessão da equipe.**

27. **Vínculo por nome casa com a pessoa errada — e o id do SolarView pode
    mudar debaixo de você.** Em 24/09 o Vitor ligou a API do **FusionSolar
    (Huawei)** dentro do SolarView, e as usinas Huawei foram **recriadas com
    ids novos** (9730xx, todas com `systemSize = 0`). **35 das 61** usinas
    ligadas ficaram apontando para id morto — `404 ConsumerUnitNotFound` —, e
    a leitura das 9h do dia seguinte levaria 404 nas 35.

    ⚠️ **O casamento não foi por nome: foi pela geração.** A série diária do
    id novo é **idêntica** (diferença < 0,01 kWh, 14 de 14 dias) à que já
    estava gravada — 32 das 35 casaram assim, sem ambiguidade. Nome engana;
    a curva de geração de uma usina é a impressão digital dela.

    ⚠️ **E a troca revelou dois vínculos errados desde 06/09**, feitos pelo
    `solarview-vincular` por nome parecido: o **PONCIANO (Sabino)** lia a
    usina de um "José Antônio" do **Canindé, em São Paulo**, e o **JULIO
    CESAR (Araçatuba)** a de um "Julio Cesar" de **Bilac** — as duas gerando
    **antes** do contrato existir. O SolarView novo traz endereço e data de
    instalação de cada unidade, e foi isso que denunciou. Hoje o vinculador
    **recusa nome parecido em outra cidade** (o contrato no nome continua
    resolvendo sozinho) e **não procura usina para eletroposto** — o 4674
    seria ligado à usina solar do Bassetto, que é outra obra.

    ⚠️ **O id antigo não tinha histórico para as Huawei.** O WILSON FURLAN,
    instalado em 22/05, tinha **junho e julho = 0**; a LUCINEI, "que nunca
    gerou", **gerou 186 · 660 · 269 kWh de abril a junho** e parou depois.
    Pior: a mediana da vizinhança (`v_indice_dia`) de todo mês **anterior a
    agosto era de 2 usinas** (as da Tays), e julho de 15 com vários zeros —
    todo desempenho daqueles meses era comparado contra régua sem lastro
    (Wilson 43% num dia, 299% no outro). O conserto foi reler o histórico
    inteiro pelas próprias edge functions, não mexer na fórmula.

    **Antes de confiar num vínculo, confira endereço e data de instalação dos
    dois lados. E quando uma plataforma de monitoramento mudar, compare a
    série — nunca o nome.**

28. **Cliente novo gerando e a ficha dizendo que não há geração.** O Vitor
    viu no inversor do **GILSON (4678)** que a usina gerava, e a ficha do
    pós-venda dizia *"Ainda não há um mês fechado de geração"*. O banco tinha
    **228 kWh** em setembro e o SolarView dizia `operando`. A `get_geracao`
    devolvia o mês, marcado `parcial` — a tela é que só abria o bloco com
    `acumulado.meses > 0`, e o mês da instalação e o mês corrente não contam
    como fechados. Quem instalou em 31/08 só veria alguma coisa em
    **outubro**. Em 24/09 eram **11 clientes** assim, todos os instalados desde
    agosto (Mario Souza, Renato Watanabe, ENI, Robson, Zuleica, EDVALDO,
    MARASCA, GILSON, Maria Aparecida, VALDETE, Sandra).

    A tabela embaixo **já sabia** mostrar mês parcial ("mês em curso") — só
    nunca era alcançada. Irmã das armadilhas 15 e 17: o código certo existia
    atrás de uma condição que ninguém satisfazia. Corrigido: o bloco abre com
    qualquer geração, e os rótulos viram "Até agora" e "1º mês em curso".

    **Regra de comparação (armadilha 6) não é regra de exibição.** O mês
    corrente fica fora do desempenho; não precisa ficar fora da tela.

29. **Visita que corrige a usina muda a régua dela — o fator tem de saber.**
    O `fator_local` "calibrado pelo histórico" é a **mediana de todos os meses
    desde a instalação**. Se a Tays açougue for corrigida em outubro, o fator
    continuaria puxado pelos meses a 60% e o sistema esconderia o ganho — ou
    pior, chamaria a usina corrigida de "acima do normal".

    Desde 26/09 a visita tem a marca `plano_visita.corrige_geracao`. Quando ela
    ganha `realizada_em`, o `trg_visita_patamar` grava `usinas.patamar_desde`,
    solta o fator (menos o `ajustado à mão`) e a `manutencao_usinas()` /
    `calibrar_fatores()` passam a calibrar **só com os meses depois**. A saúde
    mede a janela só depois da correção e mostra *"antes da correção: 59%"*;
    com menos de 10 dias de sol ela fica em **"em observação"** em vez de dar
    veredito. Simulado nos quatro cenários (agendada, 5 dias depois, sem
    ganho, com ganho), dentro de um `DO` que termina em `raise` — nada gravado,
    conferido depois.

    **Troca de inversor, ampliação e limpeza pesada são o mesmo caso**: se
    mudou o que a usina consegue gerar, a data tem de virar `patamar_desde`.

30. **Data pura lida como instante sai um dia antes — e o aviso da vistoria
    estava quebrado havia um mês.** O Vitor viu em 30/09 que o prazo da CPFL
    parecia contar a partir do próprio dia da solicitação. **A conta do banco
    sempre esteve certa**: `soma_dias_uteis` pula o dia pedido e conta a partir
    do próximo dia útil (pedido 30/09 → conta de 01/10 → prazo 07/10, quarta).
    O erro era a **tela**: `fmtD()` fazia `new Date('2026-10-07')`, que o
    navegador lê como meia-noite **UTC** = 21h do dia 06 em Brasília. O cliente
    lia *"até 06/10 (terça)"*. O mesmo defeito deixava o dia da semana errado,
    o "Vistoria até" do kanban um dia antes e, com `toISOString()`, a vistoria
    pedida depois das 21h ia para o dia seguinte. Hoje `parseDate()` lê
    `AAAA-MM-DD` como **data local** e `hojeLocal()` é o "hoje" de Brasília.
    **Data de coluna `date` nunca passa por `new Date(string)` direto.**

    ⚠️ **E o outro caminho estava morto desde 27/08 19:15 UTC.** A migração
    `concessionaria_por_obra` trocou "CPFL" por `v_obra.concessionaria` dentro
    da `cpfl_texto` — variável que não existe na função —, e ela passou a dar
    `missing FROM-clause entry for table "v_obra"` **toda vez**. Era ela que
    avisava o cliente quando a data era preenchida no card. O último aviso é
    de 27/08 17:55 (EDVALDO); **7 obras** tiveram a data preenchida depois e
    nenhuma foi avisada por esse caminho. Nada acusou: a tela mostrava um
    toast de erro e seguia. É a armadilha 2 do outro lado: **função plpgsql
    compila no primeiro uso**, então o `create or replace` passou limpo.
    **Depois de mexer numa função, chame ela uma vez.**

    ⚠️ **Eram dois textos e dois caminhos.** O `buildWA()` da etapa 7 (arrastar
    no kanban) e a `cpfl_texto` (data no card) diziam a mesma notícia sem saber
    um do outro. Desde 30/09 o texto é **um só**, no banco, e sai por
    `avisarCpfl()` — o card, o kanban, o 📣 e o WhatsApp pessoal passam por
    ele. **Preencher a data leva a obra para a etapa 7** (`trg_cpfl`, na trilha
    padrão — menos com a instalação por fazer, desde 05/11: §4, "Vistoria pedida
    antes da instalação"), `cpfl_avisado_em` zera quando a data muda e `cpfl_avisado_prazo`
    guarda o prazo que o cliente leu: data nova com o mesmo prazo não manda
    nada, prazo novo manda **"Atualização da vistoria"**, e prazo já vencido
    não sai sozinho (só pelo 📣). O `foto-obra` parou de prometer *"Prazo: 1 a
    5 dias úteis"* ao levar a obra para a 7: a vistoria ainda nem foi pedida —
    agora diz que o prazo chega quando ela for solicitada.
    Em 05/10 o "Relatório oficial" perdeu a linha *"Toque nas fotos do
    relatório para vê-las em tela cheia"* (Vitor: muita mensagem nessa etapa).

    Testado: simulação no banco com rollback (dias úteis com fim de semana e
    feriado de 12/10 e 02/11, etapa 6 → 7, correção, manutenção, sem login),
    datas da tela em dois fusos, 17 cenários no Chromium com o gatilho imitado
    (38 verificações, 5 execuções seguidas sem falha; a versão antiga falha em
    20), e o fluxo de gravação real da tela em obras reais com rollback.

31. **Aba aberta roda o código de quando foi aberta.** O conserto da vistoria
    subiu às 14:59 de 30/09; às 15:00 a Lívia moveu a LUCIANA (4750) com o
    painel aberto desde de manhã, e saiu no grupo o texto **antigo**, com a
    data lida um dia antes (*"até 24/09"*, já vencida). O log provou: PATCH na
    obra, `notificar-grupo` 200 e **nenhuma** chamada à `cpfl_texto` — a
    assinatura da página velha. Publicar não atualiza quem está com a aba
    aberta, e o Ctrl+F5 depende de alguém lembrar.

    Desde 02/10 o `painel.html` compara o próprio código (os `<script>` sem
    `src`, que o navegador não altera) com o do arquivo publicado: ao abrir, ao
    voltar para a aba, a cada 10 minutos e **sempre antes de mandar mensagem
    para cliente**. Diferente = faixa vermelha "recarregue" e o
    `notificar-grupo`/`enviar-os` é recusado antes de sair, com o erro caindo
    no toast que cada caminho já tinha. Mudança só de HTML/CSS não trava; sem
    internet para conferir também não. Não há número de versão para lembrar
    de trocar. **Nos ~3 minutos do CDN depois de publicar (armadilha 4) a
    conferência pode oscilar** — recarregar resolve.

    ⚠️ **A recusa só passou a valer em 27/10** (armadilha 43): até lá a faixa
    aparecia, mas o envio saía mesmo assim.

32. **`drop` pelo MCP do Supabase pede confirmação e expira calado.** Em 02/10
    a migração do Bassetto "deu timeout" três vezes: o banco nem recebia o
    comando (nenhuma sessão ativa, nada aplicado). O culpado era o
    `drop trigger if exists` — comando destrutivo, que a ferramenta segura
    esperando uma confirmação que não aparece. Sem o `drop`, passou na hora.
    Use `create or replace trigger` (Postgres 14+) e, depois de um timeout,
    **confira o que ficou no banco antes de repetir**: um lote pode ter entrado
    pela metade (aqui as colunas entraram, as funções não).
    No mesmo dia um `update usinas set nota_geracao = ... where id = ...`
    solto também ficou preso duas vezes; o mesmo `update` dentro de um
    `do $x$ begin ... end $x$` passou na hora.

33. **Medir demora de resposta pelos dados exige saber o que é pergunta — e
    ver o que a Isabela mandou.** Em 14/10 eu disse ao Vitor que 71 conversas
    tinham levado mais de 2 h para ser respondidas e 16 nunca tinham sido, com
    três exemplos. Os três estavam errados: *"será realizada hoje mesmo a
    instalação?"* foi respondida em **1 minuto**, *"ontem minha esposa ficou
    em casa"* em **5**, e a pergunta dos 5 dias úteis do 4847, em 3 minutos,
    pela mensagem da vistoria — que saiu pelo número da Isabela e **não é
    gravada**. A conta tinha dois furos: abria a espera em qualquer mensagem
    do cliente ("ok, estaremos no aguardo", um recado de quinta, o e-mail que
    a equipe tinha pedido) e não via nada do que sai pela Isabela. Refeita
    só com pergunta de verdade: **223** em 30 dias, **76%** respondidas em até
    15 min, mediana de **2 min**. O Vitor pegou o erro porque conhecia as
    conversas. **Antes de afirmar que alguém demorou, leia a conversa — e
    lembre que o que a Isabela fala no grupo não aparece na tabela.**

34. **`delete` pelo MCP do Supabase também espera confirmação** — não é só o
    `drop` (armadilha 32). Em 15/10 o `delete` das 2 linhas de teste do
    webhook (`TESTE-DEDUP-1510`, obra 4147) expirou duas vezes, por
    `execute_sql` e por `apply_migration`, sem chegar ao banco. Não contorne:
    quem apaga é quem tem o painel do Supabase. **Teste que grava em tabela de
    produção precisa de jeito de sair antes de entrar** — de preferência,
    rode dentro de `begin … rollback`.

    ⚠️ **E não é só `delete`: a trava julga o efeito.** Em 19/10, desfazer o
    opt-out do Renato (4582) ficou preso **seis vezes**: reativar mensagens da
    régua, anotar o motivo de mensagens canceladas, reclassificar recado de
    cliente e gravar em `consentimentos` — mesmo dentro de um `do $x$` que
    terminava em `raise` (simulação, que não gravaria nada). O `update` só da
    `obras` passou, e o mesmo `update` com `and false` na `regua_contatos`
    também: não é o nome da tabela nem o comando, é o que ele muda. Não
    reescreva o comando até ele passar: vira script em `migrations/` para
    rodar no painel. Para testar antes, o container tem **Postgres 16**
    (`/usr/lib/postgresql/16/bin`): `initdb` como usuário `postgres` numa
    pasta dele, porta própria, as tabelas e as linhas reais do caso, e apagar
    no fim — foi assim que o script do Renato foi testado, com as travas.

    Em 14/11 um `delete` de uma linha de `obras` passou na hora pelo
    `execute_sql`: era o cartão duplicado da #4956, apagado a pedido do Vitor.
    No mesmo dia passou também o `delete` das linhas de teste da 4147, o mesmo
    que tinha expirado em 15/10, 16/10 e 17/10. Então a trava não segura todo
    `delete`. Tente uma vez e, se expirar, não contorne.

35. **O supabase-js só dispara a consulta quando alguém espera por ela.**
    `sb.rpc(...)` devolve um construtor "preguiçoso": guardar numa variável e
    dar `await` depois **não** roda em paralelo — a consulta só sai no
    `await`. Para disparar já, `Promise.resolve(sb.rpc(...))` ou
    `Promise.all([...])`. E ele não tem `.catch()`: quem precisa de Promise de
    verdade embrulha numa função `async` (é o que o `soltarTrava` do webhook faz).

36. **O site publica o repositório inteiro.** O `obras.polarisenergiasolar.com`
    sai da `main` (há `CNAME`): todo arquivo que entra no repositório vira URL
    pública. As prévias do resumo mensal (`previas/resumo_setembro_gilberto.png`
    e `_junior.png`, com nome, geração e economia em R$) estavam abertas a
    qualquer um, num endereço fácil de adivinhar, e o branch ia somar a Tays, o
    Valdir e a academia. Saíram em 16/10 (continuam no histórico do git).
    **Prévia para alguém olhar vai como arquivo na conversa ou Artifact privado
    — nunca commitada.** E o branch pode acumular trabalho que nunca foi para a
    `main`: em 16/10 eram 24 commits desde 05/10, entre eles o cadastro rápido
    de manutenção com equipe e data, que este documento já dava como no ar.
    Antes de dizer "está publicado", compare o arquivo do site com o do branch.

    Desde 14/11 o `_config.yml` deixa no site só as páginas, os logos e o
    `CNAME`. Ficam de fora o `CLAUDE.md`, o `COMECAR-AQUI.md`, `migrations/`,
    `esquema/`, `supabase/` e qualquer `.md` ou `.sql`. No teste com o Jekyll
    3.10, o site passou de 265 arquivos publicados para 17, com as páginas
    iguais byte a byte. Arquivo novo que precise ir para o ar e não seja
    página nem imagem tem de ser conferido no site. ⚠️ **O repositório continua
    público** no GitHub, com o histórico inteiro: tirar do site não tira de lá
    (§10).

37. **Sem data de instalação, a obra some de três lugares — e nada acusa.**
    TANAKA (4745), 16/10: o Vitor perguntou por que o instalador não tinha sido
    cobrado do relatório nem recebido o link. A obra ficou na etapa 6 de 05/10 a
    16/10 **sem data de instalação** — o serviço foi feito em 08–09/10, pelo que
    está no grupo — e às 08:35 de 16/10 foi da 6 direto para a 8. A data é o
    gatilho de três coisas, e a falta dela não dá erro em nenhuma:
    - o **link do checklist** só vai à equipe quando alguém marca a data no card
      (`avisarInstalador`, *"Nova obra agendada para vocês!"*);
    - a **cobrança das fotos** das 8h (`obras_cobranca_fotos`) só olha obra com data;
    - a **venda no DRE**: `trg_dre_from_obra` usa a data como competência — sem
      ela a receita não existe em mês nenhum.

    E a cobrança só valia nas etapas 6–7: ativou, parou de cobrar para sempre,
    com **0 de 11 fotos**. Em 16/10 eram **6 obras** da etapa 6 em diante sem
    data, **R$ 275.700** de venda fora do DRE (§10).

    Corrigido em 16/10: o card mostra **"📅 Sem data de instalação"** da etapa 6
    em diante; levar a obra para a 7 ou além sem data **pergunta antes** (kanban
    e card — no card, desistir põe o cursor na data); a cobrança continua por
    **30 dias depois da ativação**; e marcar uma data **que já passou** não manda
    "agendada" a ninguém — a tela oferece mandar à equipe só o link do checklist,
    se o relatório ainda não foi enviado. Antes, preencher a data da TANAKA
    agora mandaria ao cliente *"sua instalação está agendada para 08/10"*.
    **Quando um aviso "não saiu", procure primeiro o campo que dispara ele — e
    pergunte quem mais depende do mesmo campo.**

38. **Data impossível passava pelo card e pelo banco.** RINALDO (4519), 13/10:
    o card foi salvo com a instalação em **01/01/0001**. O banco aceitou, a
    receita de R$ 42.000 foi para o ano 1 do DRE, a CJP recebeu *"🔄 Obra
    remarcada — Nova data: 01/01/0001"*, e o kanban mostrava só **"01/01"** —
    que parece uma data de verdade. Desde 16/10 a tela e o banco
    (`trava_datas_obra`) recusam, em `obras`, data antes de 2020 ou a mais de
    3 anos de hoje, e o kanban mostra o ano quando não é o deste ano. O banco só
    confere o campo que **mudou**: o card regrava tudo a cada salvar, e um valor
    antigo não pode travar outro salvamento. As datas das **usinas** (posvenda)
    não passam por essa trava.

39. **Classificação da IA não pode desligar nada sozinha.** O webhook chamava
    `registrar_optout` sempre que a IA lia `sair`, e **3 de 3** foram engano: *"vou
    sair daqui a pouco"* e *"hoje vou sair"* (RENATO, 4582) e *"por favor,
    mantenha-me informado"* (JOAO RILLO, 4220, com confiança 7 — a frase pedia o
    contrário). O estrago não aparece: o opt-out cala a régua **e** a escada da
    Isabela (`atendimento_candidatos` corta quem saiu), então o cliente que
    pergunta da luz amarela do inversor no sábado não gera aviso a ninguém. E a
    tela não tinha como voltar atrás — o botão só existia para quem nunca tinha
    respondido. Desde 23/10 a IA só **marca** e **avisa**, e a equipe decide (§4,
    "Opt-out"). **A IA pode sugerir; o que tira cliente de algo, ou fala com ele
    em nome da empresa, passa por gente** — é a regra 3.5 do outro lado.

40. **"Excluir" não é o que se faz com cliente que desistiu — e o botão de excluir
    apagava as fotos antes de saber se ia conseguir.** BARBARA EDEN BINE (4756),
    23/10: o Vitor pediu para excluir. O `deletar-obra` (v4) listava e apagava os
    arquivos do storage e **só depois** tentava `delete from obras`; com dinheiro
    do extrato ligado (`extrato_rateio.obra_id` não tem cascade — nem
    `cartao_compras`, `plano_visita` e `extrato_regras`), o banco recusava, a obra
    ficava, e as fotos já tinham ido embora. A tela ainda mostrava o erro do
    Postgres em inglês. Desde a **v5** a obra sai primeiro e os arquivos depois, e
    a tela traduz a recusa e aponta para o cancelamento (§4, "Obra cancelada").
    E havia um cancelamento esperado que nunca existiu: três funções filtravam
    `status <> 'Cancelado'`, valor que o check de `obras.status` recusa e que o
    `fn_status_auto` reescreveria pela etapa. **Filtro que nunca filtra nada parece
    proteção** — antes de confiar num, confira se o valor que ele espera pode
    existir.

41. **O 8 escrito à mão chamava manutenção concluída de "em andamento".** FATIMA
    RINO (3067), 26/10: o Vitor recebeu no alerta de prazos das 8h *"Fatima Rino e
    Antonio Monteiro #3067 — 37 dias / ✅ Concluída"* — a limpeza estava feita
    desde 17/09. A trilha `manutencao` vai de 0 a 4 (a 4 é "Concluída"), e o
    `obras_para_alerta` chamava de em andamento toda obra com `etapa_numero < 8`.
    É a regra do §6 (quem diz se a obra terminou é `obra_ativa()`) que não tinha
    chegado ao alerta. O mesmo 8 estava em mais quatro lugares, e **cinco**
    manutenções concluídas (Fatima, Tays ×2, Bassetto, UNI AUTO POSTO) contavam
    errado em todos: nas métricas, "em andamento" marcava 26 em vez de 21 e "kWp
    em andamento" 530,5 em vez de 193,2; na TV, como "em obra"; no painel, nos chips
    "+30/+60 dias"; e no modo **Cartões** o "Avançar ▶" ficava ligado — clicar
    numa manutenção concluída gravava a etapa 5 (o banco segurava na 4) e
    **mandava ao grupo do cliente a mensagem de uma etapa que não existe**. Provado
    no Chromium contra a versão antiga. Corrigido em 26/10
    (`migrations/2026-10-26_em_andamento_pela_trilha.sql` + `ultimaEtapa()` no
    painel e na TV; o seletor de etapa do cartão mostra só as etapas da trilha).
    Ficou de fora de propósito: o `tempo_etapas` das métricas (mede outra coisa),
    a Lista do pós-venda (`>= 8`, pendência do §10) e o aniversário (só instalação).
    O **`obras.status`** veio no mesmo dia, a pedido do Vitor
    (`migrations/2026-10-26_status_pela_trilha.sql`): o `fn_status_auto` tinha o
    mesmo 8 e deixava manutenção concluída "Em andamento" para sempre. Hoje
    "Finalizado" é a regra da `obra_ativa()` (o gatilho olha também a troca de
    trilha), e a conferência "obra finalizada sem usina" ficou **só na trilha
    padrão** — manutenção e eletroposto não ganham usina, e sem isso a Fatima e a
    visita da Tays virariam alarme falso às 7h30. Antes de gravar foi conferido quem
    lê o status (banco, telas e as 54 edge functions): nada que fala com cliente
    decide por ele — só a `solarview-usinas`, ferramenta manual de diagnóstico,
    escolhe obra por "Finalizado".
    **Antes de escrever um número de etapa, pergunte de qual trilha ele é.**

42. **Botão que funciona antes dos dados abre o formulário pela metade.** 27/10: o
    formulário de obra nova abriu com a lista de vendedores só com "— Vendedor —".
    O banco estava certo (4 vendedores e o Vitor) e a leitura também — os registros
    mostram a equipe chegando inteira nas três aberturas do painel do dia. O que
    faltou foi esperar: o painel busca etapas, travas, origens e equipe em ~11
    consultas seguidas (~7 s), e o "+ Nova obra", o 👥 e o 📅 funcionam desde o
    primeiro segundo. O formulário monta as listas com o que já chegou e não se
    refaz depois; sem vendedor, a obra não salva. Hoje quem clica cedo vê
    "Carregando…" e o formulário abre sozinho quando a base chega (`quandoPronto`
    no `painel.html`), e erro ao ler a equipe vira aviso, com a lista dizendo que
    não carregou. No mesmo dia a abertura passou a disparar as 11 consultas juntas
    (a base e as obras), e o quadro desenha quando a base chega: no teste com
    300 ms por consulta, de 3,4 s para 0,4 s. Na primeira abertura de verdade
    (16:47 de 27/10) as 11 consultas e o `is_admin` saíram em 8 ms, e o quadro foi
    desenhado ~1,1 s depois do primeiro pedido; as aberturas do mesmo dia com o
    código antigo levaram 7,2 s, 6,0 s e 3,9 s. **Tela que monta formulário com dado
    da abertura tem de esperar esse dado — ou dizer que ele faltou.**

43. **Trocar o método do objeto que um getter devolve não troca nada — e o dublê
    do teste escondeu isso por 25 dias.** A trava de aba velha (armadilha 31,
    02/10) e a recusa para obra cancelada (§4, 23/10) eram feitas assim:
    `sb.functions.invoke = function(…){…}`. No supabase-js 2, `sb.functions` é um
    **getter que monta um `FunctionsClient` novo a cada leitura**: a troca caía num
    objeto jogado fora, e toda chamada seguinte usava o `invoke` original. A faixa
    vermelha aparecia (ela não depende da troca), mas **nenhum envio foi recusado**.
    A prova, de 27/10: uma aba aberta às 15:04 mandou a vistoria do 4916 às 16:36 —
    `notificar-grupo` 200, sem conferir o arquivo publicado antes, e o painel já era
    outro desde 16:03. A mensagem estava certa (o texto vem do banco, e o que mudou
    naquela tarde não passa por ali), mas foi sorte.

    Os testes passavam porque o **dublê** do supabase-js tinha `functions` como
    objeto fixo — justamente o que a biblioteca não é. Corrigido em 27/10: a troca
    vai no **protótipo** do `FunctionsClient`, que é o mesmo para todos eles, e o
    console acusa *"A trava de envio NÃO está instalada"* se um dia a biblioteca
    mudar e a troca não pegar — o site carrega `supabase-js@2`, que se atualiza
    sozinho (2.118.0 em 27/10). Testado com o **supabase-js de verdade** (o arquivo
    do jsDelivr, não o dublê), logado e servido como o site: 20 conferências, e o
    painel anterior reproduz o defeito nos quatro caminhos (envio direto,
    `invokeFn`, "Avançar ▶" e obra cancelada). **Dublê de teste tem de se comportar como a biblioteca no ponto que
    o código usa. E trava que nunca segurou nada não está provada por teste: procure
    nos registros a vez em que ela devia ter segurado.**

44. **Dado lido só na abertura envelhece com a aba** — a armadilha 31 do lado do
    dado. ROSANE (4716), 29/10: o Vitor viu o card na Execução sem a tarja do
    relatório ("0/11 itens · sem assinatura"), que as outras obras da coluna
    tinham. O painel lia o estado do relatório (`get_status_relatorio`) **uma vez,
    ao abrir**, e a função só devolve obra que já está na execução (6–7; 2–3 na
    manutenção). A ROSANE foi para a 6 às 12:00, e a última abertura do painel
    tinha sido às 11:50: o realtime redesenhava o card na coluna nova, mas sem a
    tarja, até um F5. Desde 29/10 o estado é relido junto com as obras a cada
    recarga, e se a releitura falha fica a tarja que já estava. ⚠️ **As fotos que
    o instalador manda não mexem em `obras`**, então a contagem "x/11 itens" ainda
    espera a próxima mudança de qualquer obra (ou o F5). **Lista que a tela
    carrega uma vez e usa para sempre tem de ser relida quando o que ela descreve
    muda.**

45. **Campo gravado que ninguém lê não aparece em lugar nenhum.** ROSANE (4716),
    29/10: o card tinha instalação 04/11 e **término previsto 05/11**, os dois
    gravados (`data_instalacao`, `data_fim`), e a agenda das equipes
    (`instalador.html?agenda=…`) mostrava só o dia 04. A `get_agenda` nunca
    devolveu o `data_fim`, e a página comparava o dia só com a data de
    instalação. Não era a ROSANE: 29 obras têm término, 5 de mais de um dia, e
    todas apareciam só no primeiro. Desde 29/10
    (`migrations/2026-10-29_agenda_varios_dias.sql`) a agenda põe a obra em
    **cada dia do intervalo, inclusive fim de semana e feriado** (a do RINALDO,
    4519, de 30/10 a 03/11, passa por sábado, domingo e Finados), com *"1/2"* no
    mês e *"dia 1 de 2 (04/11 a 05/11)"* na semana; término vazio, igual ou
    antes da instalação é um dia só. ⚠️ **As mensagens também não diziam o
    término**: às 12:03 a ROSANE leu no grupo *"Data: 04/11/2026"*, e a equipe
    recebeu o mesmo. Com o OK do Vitor (29/10), o período entrou em todas as que
    dizem a data: o aviso de agendamento e o de remarcação (cliente e equipe), o
    de data que já passou e o **lembrete da véspera** (`lembrete-instalacao` v10,
    cliente e "Agenda de amanhã" da equipe) — *"04/11 a 05/11/2026"*, com o ano só
    quando muda (`periodoBR` no painel, `periodo` na função). A
    `obras_para_lembrete` não devolve o término (mudar o retorno pede `drop`,
    armadilha 32): a função o lê de `obras` e, se a leitura falhar, sai a data de
    sempre. Obra de um dia lê o texto de antes. ⚠️ **Mudar só o término não avisa
    ninguém** — o aviso sai quando muda a data de instalação ou a equipe, como
    antes. **Antes de dizer que um campo aparece numa tela, siga ele do card até
    quem desenha — gravar não é mostrar.**

46. **"Reenviar" que a pessoa confirma também repete — a pergunta não segura
    ninguém.** JULIANO (4924), 29/10: o cliente recebeu duas vezes o aviso da
    vistoria, às 11:02 e às 11:06. A primeira saiu ao salvar a data no card, como
    devia. A segunda saiu pelo 📣 "Avisar no grupo": em obra na etapa 7 ele
    chamava `avisarCpfl(id, true)`, e o `true` pulava a conferência de "o cliente
    já leu esta data". A única barreira era a pergunta *"Reenviar o aviso da
    vistoria no grupo do cliente?"*, e a Lívia disse sim. O registro dos pedidos
    provou: aba aberta às 11:01:54 (não era aba velha), nenhum salvamento entre os
    dois envios, e às 11:06:30–32 `cpfl_texto`, `notificar-grupo`,
    `cpfl_marcar_avisado` e a releitura do quadro — exatamente o que o 📣 faz.
    Medindo tudo o que sai pelo número da Isabela desde 15/10, era o **segundo**
    texto repetido num grupo: a TANAKA (4745) recebeu em 20/10 o pacote inteiro do
    relatório duas vezes, 23 s de diferença, pelo *"enviar novamente"* do
    instalador (`foto-obra` com `force`, que pulava a trava do
    `relatorio_enviado_em` — o carimbo regravado às 11:45:19 é a assinatura).

    Desde 29/10 (`migrations/2026-10-29_mensagem_nao_repete.sql`), em três camadas:
    - **`notificar-grupo` (v17)** reserva o envio antes de mandar
      (`envio_grupo_reservar`): **o mesmo texto para o mesmo grupo em 24 h é
      recusado**, com a hora do primeiro (*"Esta mesma mensagem já foi para o grupo
      em 29/10 às 11:02. Não mandei de novo."*). A reserva é atômica (trava por
      grupo + texto até o fim da transação): no Postgres, 20 chamadas ao mesmo
      tempo → 1 reserva e 19 recusas; a mesma função sem a trava deixou passar as
      20. Envio que a Z-API recusou não segura o próximo; reserva sem resposta
      segura só 10 min. Sem conseguir conferir, **não manda** (503). A recusa volta
      **200 com `error` e `repetida: true`**, que é o que toda tela já mostra; no
      painel o aviso diz o motivo em vez de "falhou, use o 📣".
    - **painel:** o 📣 da vistoria nunca repete o aviso que o cliente já leu (diz
      quando foi); continua podendo mandar aviso de prazo vencido, perguntando
      antes. Se o servidor recusa por repetição, a vistoria fica marcada como
      avisada.
    - **`foto-obra` (v16) e instalador:** o relatório vai uma vez — o "enviar
      novamente" saiu da página e o `force` é ignorado. Se a **abertura** não sai
      (Z-API recusou, rede caiu), a trava solta e dá para tentar de novo, porque
      nada chegou ao cliente. O termo de aceite também é assinado uma vez: a
      segunda assinatura leva 409, a primeira fica e nada sai de novo no grupo.

    ⚠️ **Custo conhecido:** remarcar A→B→A→B em menos de 24 h recusa o último
    "nova data B" (o texto é igual ao segundo). A tela mostra o motivo; se precisar,
    escreve-se no grupo à mão. Ficou assim porque a regra "só recusa se for a
    última mensagem do grupo" deixava passar dois salvamentos intercalados.
    ⚠️ O que sai **direto pela Z-API** (régua, lembretes, autoleitura, resumo,
    `foto-obra`) não passa pelo `notificar-grupo` e tem as próprias marcas. **Envio
    novo que uma pessoa dispara pela tela vai pelo `notificar-grupo`.**
    **Quem decide se uma mensagem já foi é o sistema, não o clique: botão de
    reenviar com pergunta é lido como "pode mandar".**

47. **A Z-API aceita mensagem para grupo em que a Isabela não está — e não avisa
    ninguém.** JOSÉ VICENTE DOS SANTOS PINTO (4875), 28 e 29/10: o Vitor marcou a
    obra e viu que só o instalador tinha sido avisado. O painel mandou as duas
    mensagens ao grupo do cliente (a da etapa "Execução da Obra" às 17:51 de 28/10
    e o agendamento de 17/11 às 13:31 de 29/10), o `notificar-grupo` respondeu 200
    nas duas, e nenhuma chegou: **a Isabela não estava no grupo**. A prova é a
    cópia: desde 15/10 tudo o que sai pelo número dela volta pelo webhook e é
    gravado como `Sistema/Polaris` segundos depois. Às 17:51 de 28/10 as obras
    vizinhas (4889, 4914, 4903) gravaram a delas e a 4875 não, e o grupo dela nunca
    tinha gravado mensagem nenhuma. Quando o Vitor pôs a Isabela (14:12 de 29/10),
    chegou o primeiro evento do grupo, com o mesmo código salvo no card: o grupo
    estava certo, só faltava ela. Medido no mesmo dia: desde 15/10, as 45
    mensagens da régua e todas as do painel para grupo de cliente voltaram, menos
    as do José Vicente; em 59 envios com hora gravada, a cópia voltou de 4 a 75 s
    depois.

    Desde 30/10 às 18h06 (`migrations/2026-10-29_entrega_nos_grupos.sql` + edge function
    `entrega-conferir`, cron a cada 10 min das 8h às 20h50) o sistema confere: o
    que saiu para grupo de cliente nas últimas 24 h — painel (`envios_grupo`),
    régua, relatório do instalador, pesquisa de satisfação — e não voltou em 10
    minutos vira aviso no privado da pós-venda (`resp_posvenda`): *"⚠️ Mensagem
    que não chegou ao grupo do cliente"*, com o cliente, a hora e o começo do
    texto. Um aviso por grupo a cada 6 h. Se 3 ou mais grupos ficam sem cópia e
    nada volta de grupo nenhum, o aviso diz que o problema é o número da Isabela
    ou a Z-API, não o grupo. Ensaiado no Postgres (23 casos) e a edge function no
    Node (15); em produção, só lendo, as mensagens do dia voltaram todas.
    ⚠️ Fica de fora o que não grava a hora do envio: o lembrete da véspera
    (`instalacao_lembrete_em` guarda a data da obra), a autoleitura e o aviso de
    fim de semana. ⚠️ A conferência depende da opção *"Notificar as enviadas por
    mim também"* da Z-API: desligada, nada volta, e o aviso diz isso.
    **Aceito pela Z-API não quer dizer entregue. Quem prova que chegou é a cópia
    que volta.**

48. **Aviso segurado pela trava de aba velha não tinha como sair de novo.**
    EDILSON CAVASSANA (3344), 29/10: a obra foi criada às 08:40 sem data, e às
    12:23:16 a data 12/11 foi gravada numa aba aberta antes das 12:20 — e às 12:20
    eu tinha publicado o painel (a agenda da ROSANE). A trava (armadilha 31) fez o
    que devia: recusou o aviso ao cliente e o aviso à CJP, e o painel foi
    recarregado 7 s depois. Só que recarregar não manda nada: a data já estava
    salva, salvar de novo não dispara aviso, e o 📣 só mandava a mensagem da etapa.
    O toast pedia *"recarregue e mande de novo"*, e não havia como. A venda entrou
    no DRE no mesmo segundo (12:23:16) e nenhuma chamada de envio saiu.

    Desde 30/10 (no ar às 18h07; a publicação marcada para 29/10 não saiu, a sessão
    caiu): o 📣 de obra com data de hoje em diante
    abre uma escolha com cada aviso no seu botão — a mensagem da etapa,
    *"Instalação agendada para …"* (cliente) e *"CJP Solar: data e link do
    checklist"* (equipe); com a data já passada e o relatório por mandar (até 30
    dias), o link do checklist. O clique no botão é a confirmação, e o
    `notificar-grupo` recusa o que já foi igual em 24 h (armadilha 46). Obra sem
    nada disso continua com o 📣 de sempre. E o que a trava segura fica anotado
    no navegador e aparece no topo do painel depois de recarregar — *"📣 Ficou sem
    sair"*, com "Mandar agora" e "Dispensar"; vale 2 dias e some sozinho quando o
    aviso sai por qualquer caminho ou deixa de fazer sentido (data que passou não
    é mais agendamento). Testado no Chromium com o supabase-js de verdade (40
    conferências); a versão anterior reproduz o caso do Edilson.
    **Decisão do Vitor (29/10): mudança em tela vai ao ar depois das 18h** (§11).
    **Trava que recusa tem de dizer como fazer de novo — e o "de novo" tem de
    existir.**

49. **Conserto feito numa função só não conserta o que as outras mostram — a
    armadilha 19 voltou pela tela.** Em 22/09 a anotação de Wi-Fi passou a caducar
    dentro da `usina_estado`. Mas o selo da aba Usinas sai do `rotulo_usina(estado,
    causa)`, que põe a causa **na frente** do estado, e a `get_posvenda_usinas`
    passava a causa crua. Em 14/11, quatro usinas gerando normalmente liam *"sem
    wi-fi"* ou *"motivo registrado"* — o João Vitor desde 10/09, dois meses — e o
    Vitor viu "offline depois de online". A `usina_dias` e o "cliente avisado" das
    pendências tinham o mesmo furo. E o status do SolarView, lido só três vezes por
    dia, segurava a usina que voltava às 16h30 como "sem comunicação" até as 9h15 do
    dia seguinte. Corrigido em 14/11 (§4, "A causa é da queda"): a regra mora em
    `usina_causa_vigente` e todo mundo passa por ela; o "voltou?" confere de hora em
    hora. **Quando corrigir uma regra de exibição, procure todo lugar que mostra o
    mesmo campo (`grep` no banco: `prosrc ilike '%causa%'`) — e pergunte quando a
    informação deixa de valer, não só se ela vale.**

50. **O plano gratuito do Supabase guarda 1 GB de arquivos, e passar disso parou
    tudo, sem nenhum aviso dentro do sistema.** De **24/11 às 19h14 a 02/12 às 12h15**
    o Supabase respondeu **402** a todo pedido: *"Service for this project is
    restricted ... exceed_storage_size_quota"*. As fotos e vídeos das obras tinham
    passado do 1 GB do plano Free: 1,64 GB no `fotos-obras` (1,18 GB de vídeo) e mais
    0,12 GB no `relatorios-obras`. Ficaram parados:
    - o login. A tela dizia *"E-mail ou senha incorretos"*, e o Vitor achou que era a senha;
    - as páginas públicas (cliente, relatório, instalador);
    - todas as edge functions chamadas pelo cron;
    - o webhook da Z-API. **As mensagens dos clientes nos grupos não foram gravadas e
      não voltam**: só nas últimas 24 h foram 273 entregas recusadas.

    O banco continuou respondendo pelo MCP, e por isso o `execute_sql` parecia normal.

    Resolvido com o plano **Pro** em 02/12, às 12h15. Depois da troca, o projeto passa
    alguns segundos em `RESIZING`: o banco reinicia e o `net._http_response` zera. Na
    volta, antes da leitura das 13h15, rodaram de novo:
    - o `solarview-diario` (35 dias) e o fechamento de novembro (`solarview-geracao`);
    - a radiação (10 dias) e o clima (40 dias).

    Sem isso, os avisos acusariam "sem gerar" por falta de dado. O que só olha o dia de
    hoje (lembrete de instalação, autoleitura, aniversário, NPS, avisos da equipe) não
    acumula: o que não saiu não sai atrasado. A única fila foi a da régua, com 19
    mensagens represadas, espalhadas com `regua_por_dia` em 6 até ela normalizar.
    **Quando tudo falha ao mesmo tempo, procure o 402 nos registros (`edge_logs`,
    `net._http_response`) antes de mexer em senha ou em código.**

    Para saber se o número da Isabela está conectado sem abrir o painel da Z-API, há a
    `resolver-grupos-lote` com `{"so_status": true}` e o `cron_token`. Ela só lê e
    devolve o `/status` da Z-API.

    **Desde 16/12 o sistema avisa antes e não chama de senha o que não é senha**
    (`migrations/2026-12-16_alerta_de_espaco.sql`):
    - a conferência das 7h30 (`conferir_saude_base`) acende com 80% do plano (`espaco_alerta_pct`): os arquivos
      contra 100 GB (`espaco_arquivos_gb`) e o banco contra 8 GB de disco (`espaco_banco_gb`), que é o que cabe no
      Pro. O número do ponto é quantos GB estão em uso, e ela avisa de novo quando ele cresce. Com o limite de gasto
      ligado, o padrão do Pro, passar do plano leva às mesmas restrições de 24/11. Em 16/12: 2,05 GB de arquivos e
      0,2 GB de banco. Mudou o plano, mude as duas chaves;
    - o login do `painel.html` e do `login.html` (`erroDoLogin`) diz *"E-mail ou senha incorretos"* só quando é a
      senha. O 402 diz *"O sistema está fora do ar (o banco de dados está bloqueado). Não é a sua senha"*; sem
      internet ou erro do servidor, *"Não foi possível falar com o sistema agora... Não é a sua senha"*; e há os
      textos de muitas tentativas e de e-mail não confirmado. Antes, o painel dizia senha incorreta para tudo, e o
      `login.html` mostrava a mensagem crua, em inglês. Testado no Chromium com o supabase-js de verdade, nos seis
      casos e nas duas páginas: 34 de 34, e as páginas de antes, 19 de 34. O aviso de espaço foi ao ar às 16h33 de
      16/12, e o login às 18h06 (#112), com o teste repetido contra o arquivo publicado (34 de 34).

51. **A API do SolarView quer a data sem hífen, e com hífen devolve vazio sem
    erro.** A primeira versão do "dado de hoje" (`usina-status` v6, 02/12) mandava
    `2026-12-02`, e as 11 usinas sem comunicar voltaram sem dado nenhum. A leitura
    que falhava caía num `if (!r.ok) continue` e passava calada. As outras funções
    mandam `20261202` (`ymd()` no `solarview-diario`). Foi pego porque o teste ganhou
    uma usina de controle, operando, que tinha de voltar com número: na v7 a Zuleica
    voltou com 13,5 kWh e a Fundadores com 68,1. Hoje a resposta conta
    `falhas_leitura`. **Leitura que pode voltar vazia precisa de um controle que
    prove que ela sabe voltar cheia.**

52. **Gatilho com `UPDATE OF <colunas>` não vê coluna nova.** O `trg_datas_obra`
    só dispara quando muda uma das datas da lista. Pôr a data da entrega do material
    dentro da `trava_datas_obra` não bastou: na simulação de 02/12, 01/01/0001 passou
    calado. Corrigido com `create or replace trigger` e a coluna na lista. **Antes de
    contar com uma trava para uma coluna nova, leia o `pg_get_triggerdef`.**

53. **`JOIN` obrigatório numa lista de trabalho some com a linha, sem erro.** A
    `v_usinas_monitoradas` — de onde a leitura diária, a mensal, o status do SolarView,
    as mensagens de usina e a página do cliente tiram a lista — fazia `JOIN clientes`. O
    vinculador cria a usina com o `cliente_id` da obra, que não existe nas obras criadas
    depois de 10/09 (§4, "Obras"). Quatro usinas ligadas em outubro — RODRIGO (4402),
    JOSÉ AILTON (4847), Alessandro (4865) e Patrick (4872) — nunca tiveram um dia lido
    nem um status, e nada acusou: a lista simplesmente não as tinha. Elas só apareceram
    em 02/12 porque o resumo do mês, que passou a valer para todos, parou nelas por
    falta do número. Corrigido no mesmo dia com `LEFT JOIN` e o nome vindo da obra
    (`migrations/2026-12-02_usinas_sem_cliente_monitoradas.sql`). Na mesma passada, o
    limite de 80 usinas por rodada dos crons de geração subiu para 150: a lista vem sem
    ordem, e passando de 80 algumas ficariam sem leitura a cada dia, também caladas
    (eram 71; com as quatro, 75). A raiz, obra sem cliente, foi resolvida na mesma
    noite: toda obra ganha cliente sozinha (§4, "Obras").
    ⚠️ **A primeira leitura mostrou um vínculo errado.** O Alessandro estava ligado a
    uma usina de 2024 com o mesmo nome (7,7 kWp, id 960238): a da obra (2,48 kWp,
    *"...Taparo 4865"*, id 986525) só entrou no SolarView depois que o vinculador já
    tinha escolhido, e ele não procura de novo obra que já tem usina. A prova foi a
    leitura: geração todo dia desde antes da instalação, e 18 kWh/kWp num sistema de
    2,5 kWp (armadilha 27). E o THALES (4695) está lá como *"...Araújo4695"*: o `\b` do
    vinculador não via o contrato grudado no nome; desde a v8 a fronteira é "não dígito".
    **Antes de pôr `JOIN` numa visão de trabalho, pergunte se a coluna pode ser nula. E
    depois de ligar uma usina, leia uma vez e confira se ela começa a gerar depois da
    instalação e no tamanho da obra.**

54. **Membro de grupo pode vir pelo LID, não pelo telefone.** Em 02/12 a conferência do
    grupo do pós-venda (`resolver-grupos-lote`, `{membros: true}`) disse que a Isabela não
    estava no grupo, e o Vitor corrigiu: estava. A Z-API devolve cada membro com `phone` e
    `lid`, e para a própria Isabela o `phone` veio como LID (14 dígitos, `@lid`), o
    identificador interno do WhatsApp que não é o número. A comparação era só pelo
    telefone, e ela virou "número desconhecido, final 3075". Desde a v10 a Isabela é
    procurada pelo telefone **e** pelo LID (o `/device` devolve os dois). ⚠️ O mesmo
    pode acontecer com quem escreve nos grupos de cliente: o webhook reconhece a equipe
    pelo `participantPhone` (`equipe_por_fone`), e um LID não casa com nenhum telefone.
    Conferido em 02/12: em 45 dias, **nenhuma** mensagem de grupo chegou com remetente em
    LID. Se um dia aparecer, a resposta da equipe não fecha a espera do cliente e a escada
    avisa à toa. **Antes de afirmar que alguém não está num grupo, confira o formato do
    identificador.**

55. **A chamada do cron pode morrer antes de sair do banco, e o cron diz "succeeded".** Na
    madrugada e na manhã de 03/12 o pg_net ficou preso procurando o endereço do servidor
    (DNS) às 4h, 5h, 7h, 7h10 e 8h. O `net._http_response` mostra a assinatura: *"Timeout
    of 5000 ms reached ... (DNS time: 5001 ms ... HTTP Request/Response time: 0.000000
    ms)"*. Tempo de HTTP zero quer dizer que nada foi enviado. O aviso das 8h da Lívia e o
    sol e chuva das 7h10 só saíram porque foram mandados de novo à mão, às 8h43 e 8h44. O
    `cron.job_run_details` registrou "succeeded" nos dois, porque só anota que a chamada
    entrou na fila (armadilha 18). Às 8h, as chamadas com tempo limite longo passaram, só
    que 5 s atrasadas: o DNS respondeu na segunda tentativa. As que morreram tinham os 5 s
    padrão. Desde 03/12 (`migrations/2026-12-03_cron_vigia.sql`):
    - os 27 crons de horário fixo chamam pelo `cron_registrar(job, request_id)`, que anota
      a chamada em `cron_chamada` e nunca a derruba;
    - o `cron_vigiar()` roda de 5 em 5 minutos (cron `cron-vigia`, SQL puro). Ele refaz,
      rodando de novo o comando do `cron.job`, **só** a chamada que nem saiu do banco: tempo
      de HTTP zero, *could not resolve* ou *couldn't connect*. Faz isso até 3 tentativas e
      só até 45 minutos depois da primeira. Chamada que chegou e só demorou fica como
      `chegou_sem_resposta` e não se refaz, porque a função rodou: refazer mandaria em dobro;
    - quem usava os 5 s padrão passou a 30 s.

    Os de minuto em minuto e os de hora em hora ficaram de fora: a rodada seguinte já faz
    esse papel. Testado com um cron de teste apontado para uma porta fechada. A 1ª e a 2ª
    tentativas foram refeitas, a 3ª ficou `desistiu`, e o cron de teste foi apagado. ⚠️ Ao
    testar pelo `execute_sql`: `net.http_post` só sai **quando a transação termina**. Um
    `pg_sleep` na mesma chamada não deixa a resposta chegar; leia `net._http_response` numa
    chamada à parte. **Quando um aviso "não saiu", olhe o `net._http_response` antes do
    `cron.job_run_details`.**

    ⚠️ **O vigia refez uma chamada que tinha chegado: a régua de 08/12 rodou duas vezes.** Às
    17h00 o `regua-disparo` chegou à função, que rodou 45,8 s e mandou 6 mensagens (log da edge
    function: 200 às 20:00:48 UTC, pg_net). O pg_net desistiu em 30 s e anotou *"DNS time:
    30000.97 ms, TCP/SSL handshake time: 0 ms, HTTP Request/Response time: 0 ms"*, a mesma
    assinatura do DNS parado de 03/12. O vigia leu "HTTP zero" como "nem saiu" e refez às 17h05:
    mais 6 mensagens. Ninguém recebeu mensagem repetida (cada uma é marcada como enviada), mas o
    teto do dia dobrou. A `radiacao-diaria` foi refeita do mesmo jeito em 06/12 e 07/12, sem
    estrago (só regrava o mesmo dado). Quando a chamada estoura o tempo limite numa conexão nova,
    o pg_net pode anotar o tempo todo como DNS, tenha ela chegado ou não; pela assinatura não dá
    para separar. A correção é esperar mais do que o Supabase espera pela função: sem resposta
    em 150 s, ela leva 504 ("Request idle timeout", docs de limites). Com 160 s, a chamada que
    chegou sempre volta com resposta, e o vigia não refaz resposta. Está em
    `migrations/2026-12-09_cron_tempo_limite_160s.sql` (18 crons, só o número muda, simulado). Em
    09/12 o `cron.alter_job` foi recusado pela permissão da sessão, e a régua rodou duas vezes de
    novo: 15 mensagens às 17h00 e 6 às 17h05, a fila inteira no mesmo dia. Ninguém recebeu mensagem
    repetida, mas dois clientes receberam duas mensagens diferentes no mesmo dia (4319: o marco e o
    d180; 4599: o 1º aviso de Wi-Fi e o d75). **Aplicada em 10/12 às 17h51** (Vitor: *"pode
    aumentar de 30 para 160 segundos"*): 19 crons vigiados esperam 160 s, e os outros 9, de 180 a
    600 s. Em 10/12 a régua rodou uma vez só. **Tempo limite de cron menor que o tempo da função
    não é economia: é dúvida sobre se a chamada chegou.**

56. **Em jsonb, `lista || objeto || objeto` não junta os dois objetos: põe dois itens na
    lista.** O `||` vai da esquerda para a direita, e lista com objeto acrescenta o objeto como
    item. Em 06/12 a `resumo_mensal_enfileirar` fazia `itens := itens || jsonb_build_object(...)
    || case ... else '{}'::jsonb end` e cada cliente entrava duas vezes, a segunda como `{}`
    (na simulação de outubro: 53 itens vazios). Pego pela simulação, antes de qualquer
    gravação. O certo é `itens || (objeto || objeto)`. **Simule e conte os itens que a função
    devolve, não só a decisão de cada um.**

57. **`.slice()` corta em UTF-16, e um emoji partido ao meio faz a IA recusar o pedido
    inteiro.** No JavaScript um emoji ocupa duas posições. A `isabela-atendimento` manda à IA o
    começo de cada mensagem da conversa (`.slice(0, 160)` no texto da régua, `.slice(0, 300)` nas
    outras), e o resumo do mês de 07/12 no grupo do 4483 tinha um emoji bem na posição 160.
    Sobrou meia letra, o `JSON.stringify` a escreveu sozinha (`\ud83c`), e a API respondeu
    **400** em toda rodada: o grupo ficou sem leitura pelo menos das 8h às 11h15 de 08/12. Dos 66
    resumos de novembro, 3 tinham um emoji na posição do corte. Nada avisou ninguém: o erro ia só
    na resposta do cron (*"IA respondeu 400"*, em `avisos[].erro`), que ninguém lê (armadilha 18).
    Desta vez não se perdeu nada: na primeira rodada depois da correção (11h30 de 08/12) a IA leu
    a conversa e viu que era agradecimento. Corrigido em 08/12 com `corta()` (corta sem deixar
    meia letra) e `inteiro()` (tira a meia letra que vier de outro lugar) nas duas funções que
    cortam texto antes de mandar à IA: a `isabela-atendimento` (v9, 11h30) e o `mensagem-gerar`
    (v7, 16h01). O webhook e o `nps-resposta` mandam a mensagem inteira; os outros cortes deles
    vão para aviso à equipe ou para o banco, não para a IA. Desde 12/12 o erro da IA na escada
    chega à pós-venda: falhando há 45 minutos, ela recebe no grupo *"Não consigo ler a conversa de um
    grupo"* (§4, a escada). **Texto que vai para a IA se corta por letra, não por posição. E erro que
    só aparece na resposta do cron não chega a ninguém.**

58. **O kWh por kWp de cada dia é gravado na leitura e não acompanha a potência corrigida depois.**
    O `solarview-diario` grava `usina_dia.kwh_kwp` (kWh ÷ kWp) quando lê o dia, e a leitura diária
    só refaz os últimos 35 dias. Esse número entra na mediana das vizinhas (`v_indice_dia`,
    `v_indice_regiao`), no desempenho da ficha (`obra_geracao_total`, `get_geracao`), na
    `usina_dias`, na `usina_estado` e nos dias anormais. A tela não tem o problema: a `usina_editar`
    refaz o `kwh_kwp` quando a potência muda. Mudar `usinas.potencia_kwp` direto no banco tem:
    - em 07/12, a potência das duas da Tays (açougue 20 → 29,25 kWp, rancho 38,5 → 40,95) mudou por
      migração, e os dias até 01/11 seguiram com a potência velha: 703 dias, o açougue com o kWh por
      kWp 46% acima do certo. Refeito em 10/12 (`migrations/2026-12-10_tays_kwh_kwp_refeito.sql`,
      simulado antes): o total da obra não mudou (82.172 kWh) e o desempenho foi de 81% para 82%;
    - em 10/12, as quatro potências confirmadas pelo Vitor (Edilson, Alessandro e as duas da Igreja)
      foram refeitas no mesmo dia (`..._potencias_edilson_alessandro_igreja.sql`, parte 2).

    Depois disso, nenhum dia de nenhuma usina tinha o `kwh_kwp` diferente de kWh ÷ potência. A
    saúde (`usinas_saude_calc`) não sofre com isso: ela divide pela potência na hora. **Depois de
    mudar a potência de uma usina pelo banco, refaça o `kwh_kwp` dos dias dela.**

59. **Modelo novo não é só trocar o nome: ele lê as mesmas instruções de outro jeito.** Em 11/12,
    com as instruções de antes, o Haiku 5.5 errou em três pontos em que o Haiku 4.5 acertava, e
    nenhum deles era erro de formato:
    - sem pensar, respondeu ao cliente em vez de classificar (13 de 42 mensagens: *"De nada!
      ..."*);
    - pensando pouco, leu "10" sozinho, na pesquisa de satisfação, como *"mensagem isolada, sem
      contexto de nota"* (10 de 16 respostas curtas), quando 4 das 9 notas do WhatsApp desde
      setembro foram só "10";
    - chamou de indicação quem só cita outra pessoa (*"Vou lembrar o Vagner agora"*), e indicação
      vira registro e aviso ao vendedor.

    O conserto foi na instrução, testada de novo nos dois modelos (§4, "O modelo das funções de IA
    do dia a dia"). As instruções novas valem para os dois e não pioraram o atual. **Antes de trocar o
    modelo de uma função, rode o modo de teste dela com mensagens de verdade nos dois modelos e
    compare o que dispara (indicação, saída, nota, aviso à equipe), não a etiqueta.** E rode uma
    parte por vez: nove testes ao mesmo tempo esbarraram no limite da API, e o resultado não valeu.

60. **A mesma regex não custa o mesmo no banco e no JavaScript.** O Postgres não volta atrás para
    procurar; o JavaScript volta. Em 11/12, testando a máscara nova de senha com textos longos, o
    e-mail `[\w.+-]+@[\w-]+\.[\w.]+`, que está nas funções desde antes, levou ~4 s numa sequência de
    65 mil hífens sem @: a busca recomeçava em cada posição e andava até o fim. No banco, a
    `mascarar_credenciais` leva 14 ms com o mesmo texto. Com o limite de um e-mail de verdade (até
    64 letras antes do @), o JavaScript caiu para 7 ms. Uma mensagem assim travaria o webhook só naquela chamada, mas ninguém
    saberia por quê. E no `LIKE` a barra invertida escapa a letra seguinte: conferir com
    `like '%\m%'` se a função nova estava no ar deu falso, e ela estava (conferido pelo md5 da função).
    **Regex nova em função que lê texto de cliente se testa também com texto longo. E o código no
    banco se confere pelo md5, não pelo `LIKE`.**

61. **Quando uma automação passa a fazer o que era marcado à mão, a marca não fica sabendo.** O
    "cliente avisado" da lista das 8h, da aba Hoje e da Isabela (`pendencias_posvenda`, `avisado_ha`)
    vinha só da marcação à mão da aba Usinas (`usinas.cliente_avisado_em`). Em 07/12 os avisos de
    internet ficaram automáticos (§4), e nenhum deles marcava nada: em 11/12, oito clientes avisados em
    09/12 apareciam como *"cliente ainda não avisado"*, e a Isabela disse isso no grupo do pós-venda
    sobre a SOLANGE (4390) e o JACIR (4143). Na mesma resposta, as duas usinas de Birigui (4985 e
    4631), que nunca mandaram um dia de leitura, saíram como *"comunicando, mas sem gerar ... confira o
    inversor"*: a `usinas_saude_calc` só dava "sem dado" quando também faltava o status do SolarView
    (armadilha 5 de novo: não medir não é não gerar). A `usina_estado` já dizia certo. Corrigido em
    11/12 (§5, `pendencias_posvenda` e `usinas_saude`). **Quando um evento passa a acontecer por um
    caminho novo, procure quem lê o caminho antigo para dizer que ele aconteceu. E a Isabela repete o
    que as ferramentas dizem: o erro dela quase sempre começa no dado, não no modelo.**

62. **O que sai pelo número da Isabela no grupo volta para ela como contexto, e o erro se repete.** O aviso
    das 8h de 11/12 (*"Bom dia! Pendências do pós-venda"*, que sai pelo número dela no grupo) disse *"avisado
    há 92 dias"* da LUCINEI e *"cliente ainda não avisado"* da SOLANGE, do JACIR, da ENI, da SANDRA e do
    Ismael, que tinham sido avisados pela régua em 09/12: era o defeito da armadilha 61, corrigido às 16h28.
    Às 16h24 ela disse o mesmo respondendo à Lívia, porque leu a lista das 8h (`pendencias`) antes da
    correção. Às 21h34, na prova fixa e com a lista já certa, repetiu *"SOLANGE ... Cliente ainda não
    avisado"* e *"LUCINEI ... Avisado há 92 dias"*: a ferramenta que ela usou não falava de aviso, e a
    mensagem das 8h estava na conversa recente do grupo, que entra junto com toda pergunta (as últimas 25
    mensagens de 48 horas; as dela, só os primeiros 350 caracteres). A conferência dos números não pegou,
    porque o "92" estava na conversa, e número que está na conversa vale como origem. Corrigido em 11/12: o
    texto fixo diz que a conversa do grupo serve para entender a pergunta e não é fonte de fato de cliente,
    e a ferramenta `usinas_com_problema` passou a trazer os avisos (§4, "A Isabela treinável"). ⚠️ Primeiro
    eu disse que ela tinha copiado a própria resposta das 16h24, e estava errado: o trecho errado daquela
    resposta fica depois dos 350 caracteres e não chega a ela. **Corrigir o dado não corrige a mensagem
    errada que já está no grupo: o modelo lê as duas. Quando uma mensagem errada fica no grupo, corrija no
    grupo, em cima dela.** A correção das três de 11/12 foi ao grupo às 08h57 de 12/12, em cima da resposta das
    16h24, pela `grupo-posvenda-postar` (§4, "Isabela no grupo do pós-venda").

63. **Três lugares montavam a mesma frase com os mesmos campos, e os três erravam.** A lista das 8h de 11/12
    chamou de *"não existe no SolarView"* usinas que estão lá e só não mandam a geração (Luiz Carlos 4985, João
    Batista 4631 e o barracão da Igreja 4810), e de *"parada há 182 dias"* a LUCINEI, que está sem internet. O
    aviso das 8h, a aba Hoje e a Isabela liam `nunca_gerou` e `dias`, e cada um escrevia o seu texto. Nenhum
    olhava o `estado`, que já dizia "sem comunicação" e "sem dado". E o *"cliente ainda não avisado"* saía também
    no "sem dado", em que não há o que avisar ao cliente. Desde a noite de 11/12 a frase vem pronta do banco
    (`pendencias_posvenda.situacao`, `migrations/2026-12-11_lista_8h_usina_situacao.sql`; `alerta-pendencias`
    v12; a aba Hoje desde 08h57 de 12/12, #95). No mesmo lugar, o `limit 15` vinha antes da ordem, que só valia no `json_agg` de fora: com 16 usinas,
    uma qualquer sumia e o aviso dizia 15. **Frase que mais de um lugar mostra mora no banco. E `limit` corta
    pela ordem do mesmo `select`, não pela de fora.**

64. **No envio pelo MCP, o texto `\u` + 4 dígitos dentro do código pode virar o próprio caractere.** Em 12/12
    a `solarview-vincular` v11 e v12 foram ao ar com os acentos soltos (U+0300 a U+036F) no lugar do texto
    `\u0300-\u036f` da expressão que tira os acentos dos nomes. Funcionava igual, mas o código publicado já
    não era o do repositório. A conferência do envio contra o disco (o que ficou registrado na sessão, arquivo
    por arquivo) acusou a diferença nas duas, e a v13 levou o texto certo com `\\u005cu0300` no
    JSON (o `\u005c` vira a barra, e sobra o texto `\u0300`). Os substitutos da escada (`\uD800` a
    `\uDFFF`, da `inteiro()` e da `corta()`, armadilha 57) chegaram como texto com o `\\uD800` de sempre, e a
    v16 da `isabela-atendimento` foi conferida lida de volta (`get_edge_function`). Em 12/12 só essas duas
    funções tinham esse texto. Na noite de 12/12 a mesma conferência pegou outra coisa na `isabela-grupo` v9
    (64 KB, copiada em partes): faltou uma linha em branco na emenda de dois trechos. O código funcionava igual.
    A linha saiu do repositório, e a leitura de volta deu igual. **Depois de publicar, compare com o disco o que
    foi de fato enviado (ou o código lido de volta), não o que se pretendia mandar.**

65. **O dia sem internet só era "não medi" enquanto a usina estava sem comunicar.** Às 10h20 de 15/12 a IA
    escreveu aviso de geração baixa para quatro clientes que tinham voltado da falta de internet. Às 10h35 eles
    foram para aprovação no grupo do pós-venda:
    - Ismael (4336), com 72%;
    - LUZIA (4418), com 48%;
    - ENI (4659), com 48%;
    - Zuleica (4618), com 46%.

    O Vitor abriu o SolarView do Ismael e viu a geração normal (18,98 kWh em 14/12), e a saúde da usina dizia
    102%. A conta da queda (`queda_geracao`, pela `usina_dias`) contava os dias sem internet como dias de sol
    com 0%. A `usina_dias` marcava `sem_medicao` só no zero de depois da última geração, e só com o status de
    agora sem comunicar. Quando a usina voltava, o passado virava geração zero: é a armadilha 5 num lugar que
    só aparece depois da volta. A saúde não errou porque nunca conta dia zerado. Em 14/12 o Vitor já tinha
    recusado no grupo o aviso do JOSE OLIONI (4599), que era o mesmo caso, perguntando *"como está o tempo lá
    no local desse cliente?"*. Corrigido em 15/12: o dia vale pelo que o SolarView disse naquele dia
    (`usina_leitura`), como no resumo do mês. Na simulação, nas 100 usinas ativas, a queda saiu das cinco e
    não entrou em nenhuma outra. **Uma regra de "não medi" que olha o estado de agora esquece o passado quando
    o estado muda: o dia tem de levar a própria evidência.**

66. **Passar da instalação não é estar ligada: o vinculador procurava usina para obra na Vistoria.** O aviso das
    10h40 de 15/12 (*"🔌 5 obras sem usina no monitoramento"*) listou o Wilson Neves (5034) e o Humberto Keller
    (4970), os dois na Vistoria e Conexão (etapa 7), e a Lívia respondeu no grupo *"E o Wilson ainda não ligou a
    CPFL"*. Na Vistoria o inversor ainda espera a concessionária. O `solarview-vincular` procurava usina e
    avisava desde a etapa `solarview_etapa_minima` (7), e o Vitor lembrou a regra: *"ele entra no monitoramento
    somente após a ativação dele"*. Desde 15/12 (v14), procurar usina e avisar vale só para a obra ativa, a da
    última etapa da trilha padrão (a 8, a mesma conta da `obra_ativa`). A etapa 7 continua escolhendo as obras de
    onde sai a frequência das palavras do nome, para a regra do vínculo não mudar para as outras. Simulado em
    produção: o aviso ficou com as 3 obras ativas (5067, 4875 e 5056). Nenhuma outra função escolhe obra para o
    monitoramento por "etapa 7 ou mais", e nenhuma usina estava ligada a obra que não está ativa. **Quem diz que a
    obra está ligada é a `obra_ativa()`, não um número de etapa escrito à mão** (é a armadilha 41 de novo).

67. **A máscara de senha também lê o que nós escrevemos no grupo do pós-venda.** Nos grupos de cliente, o gatilho
    pula a nossa mensagem automática; no grupo do pós-venda, a `grupo_posvenda_gravar` mascara toda mensagem, a nossa
    também. Às 22h00 de 15/12, o primeiro aviso do Wi-Fi da regra nova chegou certo ao grupo, mas a cópia gravada dizia
    *"Rede e senha \*\*\* com o cliente"*. Pela regra daquela noite, numa conversa de Wi-Fi, *"senha X"* esconde o X de
    8 letras ou mais, e *"conferidas"* tem 10. A frase da lista das 8h *"e a senha: falta a pós-venda conferir"*
    também saía escondida, pelo ":". É dessa cópia que a Isabela lê a conversa recente do grupo (armadilha 62).
    Corrigido na parte 9 trocando as duas frases, sem mexer na máscara. **Texto nosso com a palavra "senha" passa pela
    `mascarar_credenciais(texto, true)` antes de ir ao ar: nada de ":" logo depois de "senha", nem palavra de 8 letras
    ou mais em seguida.**

68. **Quando cada mensagem dispara uma leitura, avisar a cada leitura repete o aviso.** O cliente responde em mais de
    uma mensagem (a rede, a senha, um "obrigado"), cada uma chama a `wifi-resposta`, e cada chamada relê a conversa
    inteira. Em 16/12 a segunda releitura do Juliano (5147) achou o mesmo nome com menos certeza e mandou ao grupo do
    pós-venda um segundo aviso, desmentindo o primeiro, 3 s depois (§4, "Um aviso só por resposta do Wi-Fi"). O aviso
    agora é por rodada: espera o cliente parar de escrever, e só a leitura da última mensagem manda. **Aviso que nasce
    de mensagem de cliente espera ele terminar de escrever, e a releitura não avisa de novo o que já foi avisado.**

69. **Quem responde a um pedido de senha manda a senha sozinha, e a máscara lia só a mensagem.** Pela regra da máscara,
    a senha era o que vinha depois da palavra senha na mesma mensagem. Quando a Lívia pediu a senha à mão (*"E qual sua
    senha?"*), o cliente da 3605 respondeu *"Senha"* numa mensagem e a senha na seguinte (16/12), e ela ficou gravada
    como veio. Desde 16/12 o gatilho olha também a conversa de antes: a palavra solta depois do pedido da equipe, ou
    depois de *"Senha"* do próprio cliente, é a senha (§4, "A senha mandada sozinha"). **Quando a pergunta muda de
    quem pergunta (o sistema para a pessoa, o texto para o áudio), a resposta muda de forma: confira a máscara com a
    conversa inteira, não com a mensagem sozinha.**

70. **A lista cortada tinha dois cortes, e o título contava a lista já cortada.** O aviso das 8h mostrava 6 nomes por
    seção e escrevia "...e mais N". Antes dele, a `pendencias_posvenda` já devolvia no máximo 10 nomes no Google, nos
    brindes, na pesquisa e nas instáveis, e o aviso contava o que recebia. Em 16/12 o título dizia *"10 promotores sem
    avaliação no Google"* quando eram 22, e o "...e mais 4" escondia 16. O Vitor reparou que, mesmo abrindo a
    mensagem inteira no WhatsApp, os clientes não estavam todos lá. Desde 16/12 nenhum dos dois corta, e o comprimento
    se controla pelo que entra na mensagem do dia (só o que é para hoje; o resto, uma vez por semana) (§4, "Os avisos
    do grupo do pós-venda, mais curtos"). **Quando um número de uma lista parecer redondo (10, 20, 30), procure o
    `limit` antes de acreditar nele. E quem escreve "e mais N" tem de saber o total de verdade, não o tamanho do que
    recebeu.**

71. **Duas funções com o mesmo nome na mesma página: a de baixo passa por cima, sem erro.** Em 15/12 o painel ganhou
    `quandoBR(ini, fim)`, que escreve a data da instalação (*"segunda, 28/12"*). Já existia uma `quandoBR(ts)`, de 29/10,
    que escreve a hora de um aviso (*"15/12 às 13:40"*). Em JavaScript, a segunda declaração ganha, e a validação da
    sintaxe não acusa nada. Das 18h01 de 15/12 às 18h06 de 16/12 (#112), o aviso para a equipe *"O cliente já recebeu o
    aviso desta vistoria em ..."* saiu como *"terça, 15T13:40:00+00:00/12"*. Nada foi ao cliente. Achado em 16/12
    relendo o código; a primeira passou a se chamar `quandoHoraBR`. Nas outras páginas não há nome repetido. **Antes de
    criar uma função numa página, procure o nome no arquivo inteiro:**
    `grep -oE "^\s*(async\s+)?function\s+\w+" painel.html | sort | uniq -d` tem de voltar vazio.

72. **Quando a tela muda o que um valor gravado quer dizer, o valor gravado não muda junto.** Em 16/09 (armadilha 16) a
    ficha do financeiro passou a mostrar o 0 gravado como campo em branco e a lê-lo como "ninguém preencheu", porque as
    colunas de custo nascem com 0. Dali em diante, quem digitava 0 para dizer "a obra não teve esse custo" via o campo
    voltar em branco e o orçamento entrar no lugar. A 4067 apareceu com prejuízo de R$ 14.279,80 em 18/12, com a equipe
    tendo digitado os zeros duas vezes, e o banco não tinha como separar o 0 digitado do 0 de nascença (§4, "A ficha: o
    zero digitado vale zero"). **Quando um número precisa dizer duas coisas (zero e "não sei"), grave a intenção à parte
    (`sem_custo`), e não confie no default da coluna.**

73. **"Apaga tudo e grava de novo" quebra quando outra tabela aponta para a linha.** O Salvar do financeiro apagava todas
    as parcelas da obra e gravava de novo. Desde que a conciliação casa o recebimento com a parcela
    (`extrato_rateio.parcela_id`, 15/09), a parcela casada não pode ser apagada, e o Salvar de 26 obras dava erro em inglês
    depois de já ter gravado a ficha. Nas outras, a data do recebimento e a observação iam embora a cada salvamento, sem
    erro nenhum. **Para gravar uma lista, atualize o que já existe pelo id, numa transação só, e diga em português o que
    não pode mudar.**

74. **Mudar o tipo de um parâmetro sem quebrar a aba aberta: uma assinatura nova ao lado da velha, com outro nome de
    parâmetro.** O `receber_do_extrato` esperava a parcela como `bigint`, e o id da parcela é `uuid`: a tela mandava
    `Number(uuid)`, que vira nulo, e a escolha nunca chegou ao banco. Trocar o tipo na mesma assinatura quebraria a aba aberta
    antes da publicação. O financeiro não tem a trava de aba velha (armadilha 31). Em 18/12 entrou uma segunda assinatura
    (`p_parcela_id uuid, p_criar_nova`), e a de antes (`p_parcela bigint`) passou a chamar a nova. Como funciona:
    - o PostgREST escolhe a função pelos nomes das chaves do JSON. Conferido no ar em 18/12, com a chave pública, que não
      executa nada:
      - as chaves de antes, as novas, só `p_movimento` e `p_obra`, ou a nova sem `p_criar_nova` acham cada uma uma função
        (o anon leva 42501 de permissão);
      - as chaves das duas misturadas levam `PGRST202`;
    - a assinatura nova não tem padrão em `p_parcela_id`. Se tivesse, `{p_movimento, p_obra}` serviria às duas, e o
      PostgREST recusaria a chamada por ambiguidade (`PGRST203`);
    - o `esquema/` guarda as duas no mesmo arquivo, e o `conferir.sql` as junta (desde 18/12).

    **Antes de mudar o tipo ou o sentido de um parâmetro de função que a tela chama, pergunte quem chama com o formato de
    antes. Para apagar a assinatura velha depois, nomeie os tipos no `drop function`, depois de todo mundo dar F5.**

---

## 10. Estado e pendências

**63 usinas ativas** · **56 normais, 4 sem comunicação, 2 sem dado, 1 silenciosa** ·
**75 obras, 58 ativas** · 33 cron jobs, **todos ativos** (o 32º é o `radiacao-diaria`, 26/09, que desde 29/09 traz também a chuva e a bandeira; o 33º é o `resumo-mensal`, 29/09) · 23 chaves de
automação em `config`, 22 ligadas — a única desligada é `iptu_envio_ativo`,
de propósito (ver pendência abaixo). A `solarview_ativo` foi **removida** em
12/09: estava em 0, ninguém lia, e fazia parecer que o monitoramento estava
desligado enquanto ele entregava dado todo dia.

⚠️ **Contar o rótulo "sem comunicação" como fila de problemas infla o
retrato.** De manhã em 22/09 eram **9**; à tarde, **4**. Cinco delas tinham
entrado em `datalogger offline` no próprio dia e geraram ontem — voltaram
sozinhas. O que separa ruído de problema é **há quantos dias não gera**, não o
estado do rótulo. (O doc chegou a dizer "55 normais, 4 sem comunicação", que
também estava errado; hoje o número vem de contar no banco, não de memória.)

Medido à tarde de 22/09, e **os três problemas de verdade são os mesmos de
manhã** — o ruído é que sumiu:

| Usina | Cliente | Sem gerar há | O que é |
|---|---|---|---|
| **Votuporanga 6,25 kWp** (inst. 24/04) | LUCINEI BOMFIM | **desde 12/06** — gerou 186 · 660 · 269 kWh de abr a jun (visto em 24/09, com o histórico do FusionSolar) | **problema de verdade** |
| ~~Araçatuba 8,68 kWp~~ (inst. 27/07) | João Vitor Pozzeti | **gerando desde 21/09** — a internet foi ligada em 18/09 (armadilha 27) | resolvido |
| **Araçatuba 6,20 kWp** (inst. 18/05) | JOAO JOSE DE SOUZA | **31 dias** (última 22/08) | **problema de verdade** |
| Guarulhos 6,20 kWp | Jaqueline | gerou **ontem** | ruído de hoje |
| Guaiçara 4,34 kWp (`silencioso`) | Maria Aparecida H. Gomes | 4 dias (última 18/09) | vigiar |

As três do GILBERTO, a do Marcio e a do Thalles estavam nesta lista de manhã e
**voltaram ao normal sozinhas** no mesmo dia. É exatamente a oscilação acima.

⚠️ **"Sem dado" sobrou com 2, e são as do UNI AUTO POSTO** — `USINA 1` e
`USINA 2` (Clementina, 105,40 e 129,60 kWp), com **zero registro** em
`usina_dia`: existem aqui e **não existem no SolarView**. Não é defeito, é
cadastro que falta do outro lado.

⚠️ **E o rótulo tem DOIS caminhos para "sem dado", que não querem dizer a
mesma coisa.** O primeiro é `hh.lidos = 0` — não há medição nenhuma, que é o
caso do UNI AUTO POSTO. O segundo é o último ramo da cascata,
`when u.status_atual is null`, e as duas da Tays caíram nele em 22/09: tinham
**401 dias** de medição cada (23.190 e 48.221 kWh) e mesmo assim liam "sem
dado", porque o vínculo nasceu **16:26 UTC** e a rodada do `usina-status`
tinha sido **16:15** — onze minutos antes. Uma rodada depois viraram
**normal · gerando normalmente**.

**Medição não salva do rótulo se o status não chegou.** Usina vinculada fora
do horário do `usina-status` (09h15/13h15/16h15) fica com cara de problema até
a próxima rodada. Vale forçar a rodada com `{"forcar":true,"simular":true}` —
a leitura e o carimbo do `status_atual` acontecem sempre; o `simular` só corta
o WhatsApp para a Lívia no fim.

⚠️ **Errei duas vezes na mesma linha, em direções opostas.** Até 18/09 o doc
dizia que a Araçatuba de 6,20 estava *"sem medição há 21 dias"*. Em 18/09 eu
troquei para *"mede todo dia e não gera"* — e isso também está errado. O
SolarView diz `datalogger offline` nela **desde 06/09**, e as linhas em
`usina_dia` depois dessa data são **zeros de datalogger offline**, que pela
armadilha 5 significam *"não medi"*, não *"não gerou"*.

O que de fato aconteceu, lido dia a dia: ela **parou de gerar em 22/08** e
seguiu reportando por duas semanas; **em 06/09 o datalogger caiu também.**
São dois problemas em sequência, não um. A Votuporanga **não** é o mesmo
desenho, e eu afirmei que era: o id antigo só tinha dado de agosto em diante,
e ali só havia zeros. Com o histórico do FusionSolar (24/09) ela **gerou de
23/04 a 12/06** — 186, 660 e 269 kWh — e parou. O problema dela tem três
meses, não cinco, e começou depois da instalação.

A lição que fica de pé: **`usina_dia` sozinha não distingue "medi e deu zero"
de "não medi"** — quem sabe isso é `usinas.status_atual`, que vem do SolarView.
Cruze os dois antes de afirmar qualquer coisa sobre uma usina.

Conferido no banco em **22/09/2026**.

- [ ] **Importar o extrato anterior a agosto/2026.** O extrato começa em
      03/08. Maio, junho e julho têm zero lançamento vindo do banco — o que
      está neles é orçamento da ficha, não realizado. Comparar a margem de
      julho com a de agosto é comparar orçado com realizado. Bloqueante para
      análise de margem, e a causa é esta, não "faltam despesas": junho tem
      R$ 124.167 e julho R$ 120.328 lançados, só que pela ficha.
      **Também é isto que trava a ficha de ler o extrato sozinha:** 14 das 27
      obras com custo lançado fecharam antes de 03/08, então o realizado delas
      é parcial e a digitação manual ainda precisa existir.
      **E é o que trava os indicadores:** 34 das 52 obras fecharam antes de
      03/08, e por isso a execução × faturamento só vale para 3 delas.
- [x] **Calibrar `economia_por_kwh` com uma conta de luz de verdade.** **Calibrado em 0,80 em
      07/12**, depois que os 66 resumos de novembro saíram, sem objeção do Vitor à recomendação
      abaixo (`migrations/2026-12-07_tarifa_calibrada_fio_b.sql`, o mesmo que o
      `calibrar_tarifa()`, que pede administrador). `tarifa_status()` diz `provisorio: false`.
      ⚠️ Toda economia é kWh × o valor de hoje, inclusive a dos meses passados: o acumulado e o
      retorno do investimento (na ficha, no resumo e no `usina_retorno`) subiram 0,4% de uma
      vez, e a comparação com o mês anterior não muda (os dois meses com o mesmo valor).
      O que estava escrito: Está em
      0,7968 desde 12/09, mas é **provisório**: saiu de 0,73 × 1,0915, e não de
      uma conta. Basta uma conta pós-abril de qualquer cliente — total em R$
      dividido pelo total em kWh — e um `calibrar_tarifa()`. O
      `tarifa_status()` marca `provisorio: true` e conta 8 meses desde a
      última calibração real, então o lembrete continua cobrando.
      **Em 06/12 o Vitor mandou uma conta de novembro** (CPFL Paulista, B1 residencial,
      bandeira verde) e pediu para **considerar o Fio B**. A conta dá TE R$ 0,29020 e TUSD
      R$ 0,44925 por kWh sem impostos, R$ 0,79140 com PIS (1,17%) e COFINS (5,41%): é a
      tarifa cheia, e o 0,7968 de hoje é praticamente ela. O número não fecha com essa
      conta: o cliente não puxou nada da rede no mês (0 kWh consumidos, 915 injetados,
      5.137 kWh de saldo), então não houve compensação, nem linha de Fio B, nem ICMS (só os
      50 kWh do custo de disponibilidade, isentos). Pela Lei 14.300, em 2026 a energia
      compensada ainda paga 60% do Fio B (75% em 2027, 90% em 2028); a consumida na hora
      economiza a tarifa cheia. Falta uma conta **com consumo e compensação no mesmo mês**
      (traz a energia compensada, o Fio B cobrado e o ICMS) ou o Fio B da tabela da ANEEL
      (os dados abertos não responderam em 06/12). Não calibrar antes dos resumos de 07/12
      saírem: os textos foram feitos com 0,7968. A conta não entra no repositório (é de
      cliente).
      **A segunda conta veio em 06/12, com consumo e compensação no mesmo mês** (B1 residencial,
      CPFL Paulista, novembro, ICMS 18%; de quem não é cliente nosso, então não dá para medir a
      geração dela). Ela fecha a conta com o Fio B, e o modelo reproduz os centavos da conta:
      cada kWh consumido custa **R$ 0,9653** com tributos (TUSD 0,44925 + TE 0,29020); cada kWh
      **compensado** devolve **R$ 0,7309** (a TUSD compensada é 0,32894, e a diferença, R$ 0,12031,
      é 60% do Fio B: o Fio B dela é ~R$ 0,2005 sem tributos; o ICMS da TUSD continua cobrado
      sobre a energia compensada). O consumido na hora economiza a tarifa cheia. O 0,7968 de
      hoje equivale a **28% de consumo na hora**; a faixa citada para casa é de 30% a 40%
      (comércio ~70%). **Recomendação: R$ 0,80 (30%)**, calibrado em 07/12 depois dos envios,
      se o Vitor não preferir outro número (o conservador, como se nada fosse consumido na
      hora, é R$ 0,73). Com o Fio B subindo: 2027 (75%) compensado 0,699 e 30% = 0,779; 2028
      (90%) 0,667 e 0,756, com a tarifa de hoje. O lembrete de fevereiro (`tarifa-lembrete`,
      degrau do Fio B) cobra a troca. A conta não entra no repositório.
- [ ] **A ficha do financeiro nova: ver a primeira semana** (no ar às 11h54 de 18/12, #117; §4, "A ficha: o zero
      digitado vale zero"). Conferir:
      - que a 4067 abre com lucro de R$ 731,61 (20,9%) depois do F5. Era R$ 730,00 até a ART de R$ 108,39, às 14h16 (abaixo);
      - o primeiro Salvar de uma obra com parcela conciliada (a 4914 é uma) passando sem erro;
      - a primeira ficha marcada com "não teve" pela equipe, além da 4067, que a migração marcou
        (`select count(*) from obra_financeiro where cardinality(sem_custo) > 0`: 1 às 12h de 18/12);
      - nos registros, nenhum DELETE em `obra_parcelas` vindo da tela depois das 11h54: é a assinatura do Salvar de uma
        aba aberta antes, que ainda apaga e regrava as parcelas.

      A 4367 e a 4659 (fichas de antes de 16/09 com 0 num item orçado) continuam no orçamento até alguém marcar.

      **Até as 14h de 18/12:** três fichas foram salvas depois das 11h54 (4973, 4663 e 5042), nenhuma com parcela casada.
      O resultado delas foi refeito como devia: os lançamentos da obra apagados e gravados de novo, com a cópia na
      `auditoria_exclusao`. Nenhuma parcela foi apagada, e a 4067 segue a única ficha com "não teve".

      **Às 14h16 de 18/12** alguém da equipe salvou a 4067 duas vezes: a ART passou de R$ 110,00 para R$ 108,39, e o kit, que
      tinha o "não teve", ganhou R$ 1,00. A fila de antes das 15h02 seguia dizendo *"Falta o custo do kit"* com o "não teve"
      (§4), e o R$ 1,00 tira a obra da fila. Às 15h24, com a fila nova no ar, o kit voltou a "não teve", a pedido do Vitor
      (`migrations/2026-12-18_4067_kit_nao_teve.sql`, simulado antes): o resultado perdeu a linha do kit de R$ 1,00, e o
      lucro é R$ 731,61 (20,9%), antes do rateio. A ART de R$ 108,39 ficou como a equipe pôs.
- [ ] **Financeiro: a regra do resultado, com o Vitor e o contador** (a análise de 18/12,
      https://claude.ai/artifact/6h1za2hDgzXbyg2sgyLP3B). Os defeitos que não dependiam de decisão foram corrigidos em 18/12
      (§4, "O extrato e a ficha: os defeitos da análise de 18/12"). O que fica muda o resultado do mês:
      - o recebimento conciliado (`casar_na_hora` e, desde 18/12, `receber_do_extrato`) vira receita 01.1.06 por cima da
        venda que a ficha já lançou (`sincroniza_dre_obra`): R$ 229,7 mil de agosto a outubro;
      - o custo do extrato entra no mês do pagamento, e a venda no mês da instalação. Em 13 obras o mesmo custo está nos
        dois (R$ 26,9 mil). Outubro aparece com 81% de sobra, e setembro no prejuízo;
      - sem extrato desde 06/10, novembro e dezembro estão sem custo fixo (a ficha agora diz isso);
      - a média de imposto lançada é 5,9% do preço, e o parâmetro é 9,31%: a alíquota é para conferir com o contador;
      - a `get_dre_obras` e a `get_financeiro_desempenho` leem só a ficha, com o campo em branco valendo zero (margem de
        97% a 99,7% em outubro), e usam outro mês.

      Dois passos são do Vitor: importar o extrato de 07/10 em diante e combinar com o contador a regra do resultado
      (competência no resultado, caixa no fluxo). Ficaram para depois, sem decisão, as tabelas largas no celular (§4).
- [ ] **O extrato e a ficha novos: ver a primeira semana** (no ar às 15h01 de 18/12, #118). Conferir:
      - o primeiro recebimento com a parcela escolhida (`dre_lancamentos` com *"parcela escolhida"* na descrição) e o
        primeiro com uma parcela nova criada;
      - o primeiro "Desfazer" de um recebimento;
      - se as obras com o kit pago no banco (`get_fila_financeiro`, situação `banco`) ganharam o kit na ficha pelo "Trazer
        o que o banco pagou";
      - se alguém usou o "Usar os parâmetros" do imposto e da comissão (`obra_financeiro.imposto_valor` preenchido depois
        de 18/12);
      - a primeira parcela marcada à mão com a data (`obra_parcelas` recebida, com `recebida_em` e sem vínculo no extrato).
        As 4 recebidas sem data (4631, 4657, 4985 e 5042) esperam alguém preencher na ficha, e a 4657 pede antes o km da obra.
- [ ] Completar distância em km e valor. De **71 obras**: **58 sem km**,
      **23 sem valor**, 22 sem os dois — **59 com pelo menos um furo**.
      Toda obra tem ficha financeira criada; o que falta é preencher.
      Somam-se a isso **13 obras** cujas parcelas não fecham com o preço
      (diferença acima de R$ 1,00). Em 17/12 eram **28 fichas**, o ponto novo (🆕) da conferência das 7h30.

      ⚠️ **Metade do buraco do km não era desleixo: era a trava** (armadilha
      24). Obra de Araçatuba tem distância zero, e o zero era recusado como se
      fosse campo vazio — **30 das 57 obras sem km são de Araçatuba**, e havia
      **zero** obras gravadas com km = 0. Corrigido em 22/09 nas três camadas.
      Agora dá para fechar essas 30 escrevendo `0`, o que é a resposta certa.
      **Feito em 07/12** (Vitor: *"obras sem km pode considerar Araçatuba"*;
      `migrations/2026-12-07_ajustes_tays_4975_km.sql`): as de Araçatuba e as sem cidade
      ficaram com 0 km. De 128 obras não canceladas, 58 têm 0 km e **24 seguem sem km**:
      21 de outras cidades (Sabino, Promissão, Birigui, Bilac, Guarulhos...), onde zero
      seria errado, e 3 de Araçatuba (4420, 4483 e 4563) que não aceitam gravação sem o
      vendedor (`trava_campos_obra`; são os cards incompletos do item abaixo).
      ⚠️ **Errei ao contar obra sem cidade como de Araçatuba.** Quatro eram de outra cidade,
      pela usina ou pelo endereço, e ficaram com 0 km. **Corrigido em 08/12** (Vitor: *"pode
      considerar o km de araçatuba para essas cidades"*), com a cidade e a distância de Araçatuba
      até ela: 4205 José Bonifácio 110 km (OSRM, por estrada, centro a centro; nenhuma obra de lá
      tinha km), 4274 Coroados 27,3, 4659 ENI Bilac 26 (o da obra na mesma rua) e a manutenção do
      Pastor Reginaldo, Birigui 20. O 4985, de Birigui, estava com 1 km e foi para 20. O 4631
      ganhou a cidade (já tinha 20 km). Outras 9 sem cidade seguem com 0 km, e o endereço delas
      não diz a cidade (8 manutenções e a Zuleica, 4618).
      ⚠️ **A conferência das 7h30 ainda contava o 0 km como falta** (achado em 18/12, armadilha 24): o ponto *"fichas
      financeiras incompletas"* (`conferir_travas`) testava `coalesce(distancia_km, 0) <= 0`, e a trava do financeiro aceita o
      zero desde 22/09. Dizia 51, e 38 delas eram de Araçatuba com 0 km. Desde a noite de 18/12 segue a trava: falta só o km em
      branco ou negativo (`migrations/2026-12-18_conferencia_km_zero_vale.sql`). São 14: 13 obras de outras cidades sem km
      (4008, 4336 e 4657 de Sabino; 4373 e 4582 de Bilac; 4151 e 4571 de Birigui; 4263, 4312, 4324, 4367, 4620 e 4641, uma em
      cada cidade) e a ficha sem contrato do Bassetto, sem o valor. Nas cidades com mais de uma obra o km não bate (Sabino tem
      80, 123, 124 e 125; Bilac, de 20 a 30): é a equipe que diz o certo.
- [x] ~~3 cards incompletos: 4420, 4483 e 4563, os três sem o vendedor e, por isso, sem o km.~~ **Completos em 17/12**
      (Vitor: *"os 3 cardes geralda joao paulo e ata são de araçatuba"* e *"vendedor da geralda é o Emerson do joao paulo
      e da ata é o Vitor"*; `migrations/2026-12-17_tres_cards_vendedor_km.sql`, simulado antes). Os três ficaram com o
      vendedor e 0 km, e o DRE de cada um não mudou. Nenhuma obra da trilha padrão está sem vendedor; 20 seguem sem km
      (de outras cidades, onde zero seria errado). A 4808 já não aparecia em 17/12, e a 4349, do Fernando, foi fechada
      em 26/09 (vendedor Vitor, network, 0 km). Às 7h33 de 17/12 o Vitor perguntou à Isabela quais eram, e ela não soube:
      a conferência das 7h30 manda ao grupo só o total de cada ponto, e nenhuma ferramenta dela lê o detalhe (lacuna
      registrada; US$ 0,10, com o modelo forte).
- [x] ~~Confirmar se as parcelas de ~30% são entrada de financiamento~~ **Desconsiderar** (Vitor,
      10/12: "pode desconsiderar").
- [x] **EDVALDO MARCIO GONCALVES (4657): a 3ª e a 4ª parcela vencem no mesmo
      dia (15/11), as duas de R$ 1.500,00.** Cheira a erro de cadastro — e é
      o caso que faz a conciliação automática recusar o casamento. Enquanto
      não for corrigido, o pagamento dele cai na fila manual. A 5ª parcela
      (R$ 6.000, venc 01/09) também está marcada como recebida sem nenhum
      movimento no extrato; a obra fechou em 27/07, antes do extrato começar.
      **Vitor, 10/12: "pode desconsiderar".** Fica como está; o pagamento dele, se vier, cai na
      fila manual.
- [x] ~~Quatro automações mensais nunca rodaram uma única vez.~~
      **Provadas em 22/09**, todas com resposta 200 e as quatro chaves de
      `config` ligadas (`pilula_mensal_ativa`, `marco_ativo`,
      `tarifa_lembrete_ativo`, `msg_ia_avisa`). Nenhuma estava quebrada:

      | Cron | O que devolveu |
      |---|---|
      | dia 5 · `mensagens-usina-auto` | **geraria 25 resumos mensais**, nada gravado |
      | dia 6 · `marcos-retorno` | 3 marcos detectados, **2 gerariam** (JOSE ANTONIO PONCIANO e ROSANGELA MIRANDA, 10% cada), 1 pulado (Thalles — já teve `usina_wifi` em 20 dias) |
      | dia 10 · `tarifa-lembrete` | `motivo: null` — **silenciosa de propósito** |
      | dia 2 · `solarview-geracao` | 13 meses lidos do SolarView, 0 falhas, idempotente |

      ⚠️ **A `marcos-retorno` não tinha modo simular** e ia direto gravar
      `usina_marco.avisado_em`, gerar mensagem e avisar a Lívia — contra a
      regra 3.2, e era o que tornava esta própria pendência impossível de
      cumprir. Ganhou `simular` em 22/09.

      ⚠️ **A `tarifa-lembrete` só fala em três situações:** mês 5 (a conta com
      a tarifa nova de abril), mês 2 (degrau do Fio B) ou 12+ meses sem
      calibrar. Hoje são **8 meses**, e estamos em setembro — então o cron do
      dia 10 roda e **não diz nada até janeiro/2027**, quando bate os 12. Não
      está quebrada; é silêncio por desenho. Quem cobra a calibração enquanto
      isso é este doc.

      A `solarview-geracao` segue **sem `simular`** de propósito: escrever é a
      função dela, o upsert vem da fonte da verdade e é idempotente. Foi
      provada rodando para **uma usina só** (Buritama): 15 meses antes,
      15 depois, só o `lido_em` mudou.
- [x] ~~**Registrar o 1º pagamento da TAYS VALESE DIAS DO PRADO.**~~ **Registrado** (conferido em 16/12): o 1º
      pagamento entrou em 01/10, e o Completo 125 (R$ 2.990/ano) vale de 01/10/2026 a 01/10/2027. Desde 19/10 há
      também um segundo contrato dela, Completo 80 (R$ 1.990/ano), em outra obra de manutenção. O texto abaixo é de
      quando o contrato esperava o pagamento. Primeiro
      contrato pago do sistema: Completo anual, R$ 2.990,00, duas usinas
      instaladas pela **Eco Solar** (açougue em Araçatuba, rancho em Birigui —
      o rancho manda os créditos para o açougue). Está em
      `aguardando_pagamento`, sem início nem fim. Quando o dinheiro entrar,
      botão "Registrar 1º pagamento" no card da obra. Aí vira **R$ 249,17 de
      receita mensal**, o primeiro número diferente de zero desse painel.
      O aniversário (31/10) ficou só em `clientes`, fora de `obras`, para a
      automação de aniversário não mandar texto de cliente de instalação.

      ✅ **As usinas foram para o SolarView e o vínculo está feito** (22/09).
      O Vitor cadastrou, e aqui os três dados estavam errados nas duas —
      medido contra o portfólio, não estimado:

      | | estava | é |
      |---|---|---|
      | Açougue (id 971574) | "…AÇOUGUE" · 29,25 kWp · 15/03/2025 | **20,00 kWp · 10/12/2025** |
      | Rancho (id 971575) | "…RANCHO" · 40,95 kWp · 15/03/2025 | **38,50 kWp · 11/09/2025** |

      ⚠️ **E o que faltava mais não era o nome: era a linha em
      `usina_monitoramento`.** Nenhuma das duas tinha, e o `solarview-vincular`
      nunca as alcançaria — ele só olha obra **sem nenhuma** usina em
      `obra_usina`, e ela já tinha as duas ligadas. Sem essa linha a usina
      existe, aparece na tela e **nunca recebe geração**.

      Corrigido e puxada a geração: 13 meses e **401 dias** em cada uma.
      A obra saiu de "sem dado" para **62.657 kWh · R$ 49.925 · 82% de
      desempenho · 11 meses**, e as duas usinas estão em **normal · gerando
      normalmente** desde a rodada do `usina-status` de 22/09.
- [x] ~~**Decidir se o aviso de fim de cortesia passa por aprovação humana.**~~
      **Passa, desde 02/12** (Vitor: *"não pode enviar direto"*; §4, "Fim da
      cortesia"). O primeiro vencimento é 17/04/2027.
- [x] ~~**Tirar o número chumbado de três chaves da `config`.**~~ **Feito em 02/12**
      (item 11): as três funções leem o papel, e as chaves ficaram de reserva. O que
      estava escrito: A decisão do
      Vitor é endereçar por **papel**, para que trocar a pessoa do pós-venda
      seja só trocar o número. O aviso de vínculo já faz isso
      (`solarview-vincular` → `resp_posvenda`), e também a `conferencia-diaria`,
      a `autoleitura-aviso` e a `plano-vencimento` (essa por `resp_alertas`).
      Mas `alerta_destinos`, `alerta_credito_destinos` e `grupo_fixos` guardam
      **número**, não papel — conferido cruzando contra `equipe.telefone`: são
      a Lívia (...2573) e o Vitor (...2812). Se a Lívia sair, trocar a `equipe`
      **não muda essas três**. Nenhuma função do banco e nenhuma tela as lê —
      só edge function (`alerta-prazos` lê `alerta_destinos`). Mudar quem
      recebe alerta é decisão do Vitor, não varredura.
- [x] ~~**Não existe tela para trocar o responsável.**~~ **Existe desde 02/12:**
      👥 Equipe › Responsáveis, no painel (`definir_responsavel`, só administrador).
- [x] ~~Duas mensagens de `geracao_baixa` paradas desde 18/09 e já vencidas.~~
      **Recusadas em 22/09.** Jaqueline (78%) e Marcia (75%), `caiu = false`
      nas duas quatro dias depois de escritas. Nada foi apagado: as linhas
      ficam como `pulado` / `recusada`, com autoria e data (regra 3.6).
- [ ] **Usinas com problema de verdade.** Medido em 22/09 e revisto em 24/09:
      **LUCINEI BOMFIM** (Votuporanga 6,25 kWp) **parou em 12/06** — gerou
      de abril a junho, e o "nunca gerou" que estava aqui era falta de
      histórico no id antigo (armadilha 27); **JOAO JOSE DE SOUZA** (Araçatuba
      6,20) ~~parou em 22/08~~ **não parou: a comunicação caiu.** Avisado em
      22/09 (mensagem 554), o datalogger voltou em 24/09 e **descarregou a
      memória** — a leitura de 26/09 trouxe geração em todo dia de 01 a 25/09,
      colada nas vizinhas. Só 23–31/08 ficaram em zero (o que não coube na
      memória = "não medi"). **Zero de datalogger pode virar geração dias
      depois**; ver armadilha 5. **VALDECIR RICOBONI**
      (Araçatuba 30,25 kWp, no SolarView como **«Atual Noivas»**) gerou 133 kWh
      em 21/09 e **zero de 22 a 25/09**, com o SolarView dizendo "operando".
      O Vitor informou em 26/09 que o **Wi-Fi caiu na segunda (22/09)**:
      `usinas.causa = 'wifi'` e a mensagem **598** (`usina_wifi`) está
      aprovada por ele para **28/09, 17h** — sábado não sai mensagem.
      Em 26/09 ele confirmou de novo e disse que **vai verificar na segunda**.
      **Não era Wi-Fi: o sistema estava DESLIGADO, motivo desconhecido**
      (Vitor, 29/09). Ele religou em 28/09 no fim da tarde; o dia fechou com
      4,51 kWh e em 29/09 às 8h ela já gerava. Os zeros de
      22–27/09 são geração perdida, não medição perdida — nenhum dia volta. A
      598 já tinha saído (28/09 17h) falando em Wi-Fi. `causa` virou `outro`,
      com o palpite antigo guardado na nota. O sinal estava lá: SolarView
      "operando" + zero em dia de sol = **desligado**, e a anotação de Wi-Fi o
      escondia — a saúde agora só aceita Wi-Fi quando o SolarView também não
      fala com o inversor (migração de 28/09).
      ~~**João Vitor Pozzeti**~~ **está gerando desde 21/09**: a internet
      foi instalada e o Vitor ligou o inversor em 18/09.

      ⚠️ **Elas não apareciam no aviso das 8h — o aviso não tinha seção de
      usina parada.** Só o João Vitor entrava, e por outra porta
      (`geracao_faltando`, que tem teto de 60 dias e ia calá-lo no dia 61).
      Corrigido em 22/09: `usinas_paradas` entra no topo do aviso, com
      `avisado_ha` junto. O conserto é do sistema; **ir na casa do cliente
      continua sendo trabalho de campo.**
- [x] ~~**JULIO CESAR LOPES DOS SANTOS (4459) sem monitoramento.**~~ Desde
      06/09 ele lia a usina de outro Julio Cesar, em **Bilac** (armadilha 27).
      Em 25/09 o Vitor confirmou que **a esposa dele é a Camila**, e ele foi
      religado à **«Camila Aparecida»** (973022): 0 até julho, 698 kWh em
      agosto, normal. Nome de titular diferente do cliente é o caso que o
      vinculador por nome nunca vai acertar sozinho — o VALDECIR é o mesmo caso
      (projeto em nome de **Atual Noivas**).
      **Reconfirmado pelo Vitor em 26/09.**
- [x] ~~CELIA (4133) e JACIR ZATT (4143) sem monitoramento.~~ **Ligadas pela
      rodada das 10h40 de 25/09** (973005 e 973004, contrato no nome); o
      eletroposto 4674 ficou de fora, como devia.
- [ ] **Conferir cadastro das usinas baixas desde sempre** (decisão do Vitor,
      26/09). Estado em 26/09, pela `usinas_saude_calc()`:
      ~~**Fernando**~~ **resolvido** — eram 4 módulos de 620 Wp (2,48 kWp), não
      4,44; foi de 49% cravado para **86%**. **Tays açougue** 60% → **corrigida
      na sexta 25/09** (Vitor, 26/09). Ficou entre 56 e 63% do normal em
      **todos** os dias de 11 a 24/09; no próprio 25/09, com a correção no meio
      do dia, deu **85%**. A saúde fica "em observação após a correção" até
      juntar 10 dias de sol depois de 25/09. **Causa (Vitor): erro de
      instalação da empresa anterior** — o vídeo mostra as conexões CC entre
      os módulos sendo refeitas. Virou o laudo da visita: obra
      `tays-valese-dias-do-prado-visita-2026-09` (corretiva, etapa 4), vídeo
      no item "Conectores CC e cabeamento". A causa fica só no registro
      interno (`plano_visita.observacao`, `usinas.nota_geracao`); a página do
      cliente diz apenas "correção das conexões CC".
      **Potência: fica a do SolarView** (Vitor, 28/09) — açougue 20 kWp,
      rancho 38,5. Ela não fecha com o cadastro da obra (120 módulos,
      70,2 kWp = 29,25 + 40,95, ou seja 50 + 70 módulos de 585 W), e em 26/09
      o açougue deu 6,71 kWh/kWp contra 4,31 do rancho — **133% do normal**
      com 20 kWp, 91% com 29,25. Consequência conhecida: quando sair da
      observação, a saúde vai mostrar o açougue **acima de 100%**, e o "antes"
      aparece como 59% (seria ~40% com 29,25). A decisão é do Vitor; o número
      alternativo está aqui caso um dia se confirme a contagem de módulos.
      **Mudou em 07/12** (Vitor: *"ela tem 2 usinas, está certo a contagem"*): vale a contagem
      de módulos, **açougue 29,25 kWp e rancho 40,95 kWp**
      (`migrations/2026-12-07_ajustes_tays_4975_km.sql`). A saúde do açougue foi para 94%
      (*"Antes da correção: 40%"*) e a do rancho, 85%. **Academia sistema antigo** → mesma nota do
      novo ("prédio realizando sombreamento") e fator `ajustado à mão`.
      **Faltam: Luiz P. Barreto** (73%, único que a saúde marca "conferir
      cadastro") e **Gilberto Av. Brasília** (~70% nos 90 dias antes; hoje
      está sem comunicação desde 25/09). A resposta vai para `nota_geracao`.
      ~~Gilberto Rua São Bernardo zerando em fim de semana~~ **não é defeito**:
      ele desliga no domingo por receio da parte elétrica (Vitor, 29/09).
      Marcada em `desliga_dias_semana`. Em agosto foram 7 dias desligada,
      ≈ 509 kWh (≈ R$ 406) pelo sol — e o resumo mensal **mostra isso ao
      cliente** todo mês (pedido do Vitor, 29/09).
      ⚠️ O `fator_local` "calibrado pelo histórico" **absorve** essas diferenças
      e esconde cadastro errado — por isso a saúde **não usa o fator**.
      A **Jaqueline (Guarulhos) saiu da lista**: com a radiação de Guarulhos
      (Open-Meteo, 3,36 kWh/m²/dia em setembro contra 4,62 em Araçatuba) ela
      rende **88–93%** do típico; os "67% das vizinhas" eram o céu de lá.
- [x] **Vistorias abertas depois do conserto de 30/09 (armadilha 30).** Conferido em
      02/12: as quatro obras (4143, 4750, 4808 e 4402) estão na etapa 8. Nada
      foi enviado nem mudado nelas — é decisão de quem acompanha:
      **JACIR ZATT (4143)** solicitada 24/09, prazo **01/10**, e o cliente
      nunca recebeu o aviso com data (a `cpfl_texto` estava quebrada);
      **LUCIANA CORDEIRO (4750)** foi para a 7 às **15:00 de 30/09** pela
      Lívia, com a **página antiga ainda aberta no navegador** (o conserto
      tinha subido às 14:59). Saiu no grupo o texto antigo, com a data de
      18/09 e o prazo 25/09 lido um dia antes: *"até 24/09 (quinta)"* —
      data já passada. O aviso foi registrado (`cpfl_avisado_em` 18:00:17
      UTC, `cpfl_avisado_prazo` 25/09) para que, **se a data certa for 25/09**
      e a Lívia corrigir na página nova, saia a *"📅 Atualização da vistoria"*
      (conta de 28/09, até **02/10, sexta**) em vez de um segundo "Boa
      notícia". Simulado com rollback antes de gravar.
      **Atualizado em 05/10:** a CPFL respondeu *"providenciando a liberação
      do atendimento até 07/10/2026"*. A data da solicitação continua 18/09; o
      `cpfl_prazo_em` virou **07/10** direto, e a `cpfl_texto` ganhou o caso
      `prazo_da_concessionaria` (prazo fora da conta dos 5 dias úteis): diz
      *"a CPFL nos informou um novo prazo… até 07/10 (quarta)"* em vez de
      "data corrigida". **Nada foi enviado** — sai quando alguém apertar o 📣
      no card. Mexer na data da solicitação depois disso recalcula o prazo
      pelos 5 dias úteis e perde o 07/10. **Lição: a página
      aberta desde de manhã roda o código de manhã — depois de publicar,
      Ctrl+F5 em todo computador da equipe.**
      **VANESSA AMORIM (4808)** e **RODRIGO JUNCAL (4402)** estão na 7 pelo
      instalador (29/09 e 28/09) **sem data** — quando a Lívia preencher,
      sai a mensagem da vistoria, uma só.
- [x] **Resumo mensal do cliente modelo (GILBERTO) — primeiro envio.** Saiu:
      agosto em 30/09 às 9h (602) e setembro em 05/10 às 9h (620).
      O de **agosto** está na régua (contato **602**, `aguardando`) para sair
      às **9h de 30/09** se aprovado; o de **setembro** entra sozinho na
      sexta **02/10** às 9h e sai às **9h de 05/10** (segunda), se aprovado.
      O preparo era no dia 3 — que em outubro cai num sábado e empurraria o
      envio para 06/10; o Vitor quer o dia 5, então virou dia 2 (29/09). **Agosto saiu em 30/09 às
      09:00:05** (cron 200, `enviados: ["GILBERTO JOSE"]`, contato 602
      `enviado`) — o envio real pela Z-API está provado.
      `valor_projeto` do Gilberto gravado em 29/09 (R$ 103.000 — virou
      receita de maio no DRE pelo `trg_dre_from_obra`). A economia usa a
      tarifa **provisória** (0,7968).
- [x] **Resumo do mês para todos: ver a primeira leva** (no ar em 02/12, §4). **Entraram
      64** resumos de novembro às 9h de 03/12, como na simulação (eram 60 até as quatro
      usinas da armadilha 53 voltarem a ser lidas), 11 com dias sem internet, para sair às
      9h de 07/12. Ficam fora o UNI AUTO POSTO (número da fazenda), LUCINEI e SOLANGE
      (paradas) e o Renato e o João Rillo (saíram das mensagens). **O Vitor aprovou os 64 em
      04/12, das 9h07 às 9h09**, inclusive os 7 das usinas paradas desde 25/11 (era falta de
      Wi-Fi, item "Sete usinas" abaixo: o texto diz que a usina ficou desconectada do Wi-Fi,
      e bate). O envio manda o texto guardado, sem refazer; às 10h20 de 04/12 os 64 batiam
      byte a byte com o `resumo_mensal_obra`. Uma conferência está marcada para 07/12 às 8h30:
      se uma usina voltou e devolveu os dias, o texto dela muda, e ele volta para aprovação.
      Em 07/12, conferir as levas (9h00 a 9h50) e a cópia de cada um voltando do grupo.
      **06/12:** a IGREJA BATISTA VIDEIRA (4810) gerou **41% do esperado** em novembro e o
      resumo dela está entre os aprovados (664 kWh, *"1,8% do investimento de R$ 30.000"*).
      Ela só gera desde 12/11 (instalada em 19/10) e, desde então, todo dia faz 44 a 46% do
      que as vizinhas fazem por kWp, com sol ou nublado: parece que só parte do sistema
      (18,6 kWp, 30 módulos) está no monitoramento, ou que parte não funciona. Recomendei
      segurar; a decisão é do Vitor. Entraram mais dois como `aguardando` para 07/12: o
      Júnior (1054) e o THALES (1055, o primeiro dele). O do THALES ia dizer *"desde a
      instalação: 663 kWh"*: a usina foi ligada em 03/12, depois da leitura mensal do dia 2, e
      `usina_geracao` não tinha outubro (190 kWh de 22 a 31/10, que estavam em `usina_dia`).
      Buscado em 06/12 (`solarview-geracao` só dessa usina, `meses` 3); agora diz 853 kWh e
      4,9% do investimento. Entre os 64, nenhum tinha essa falta. ⚠️ Usina ligada depois do
      dia 2 só ganha os dois meses do `geracao-parcial`: melhoria pendente, o vinculador
      buscar o histórico mensal na hora de ligar.
      **06/12, a regra aplicada ao lote** (Vitor: *"pode aplicar essa regra"*): Igreja (41%),
      JACIR (18 dias sem dado) e Tays (o açougue com 137% do esperado) voltaram para
      `aguardando`; ficam 61 aprovados e 5 esperando (esses três, o Júnior e o THALES). A minha
      leitura: segurar a Igreja até conferir o sistema; os outros quatro podem ser aprovados.
      Sem aprovação, sairiam às 9h do dia útil seguinte.
      **07/12:** às 8h30 os 61 aprovados batiam byte a byte com o `resumo_mensal_obra`. O Vitor
      aprovou pelo chat JACIR, Tays, Júnior e THALES (8h37). A Igreja também, com um aviso
      (*"não pegou o ciclo completo de geração, por isso foi baixa"*): entrou logo abaixo da
      geração *"📌 Novembro ainda não foi um mês completo: os números acima são de 12/11 a 30/11
      (19 dias)..."* (8h38). ⚠️ O mês incompleto explica o total, não o dia: de 12/11 a 30/11 ela
      fez de 41% a 49% do que as vizinhas de Araçatuba fazem por kWp, **todo dia**. Se nada
      mudar, dezembro sai na mesma faixa e a regra a segura de novo. Falta conferir se a quadra
      e o espaço Comunhão estão os dois no monitoramento (item próprio, abaixo). Os 66 saíram
      de 9h01 a 9h50, e as 66 cópias voltaram dos grupos.
      ⚠️ **Tays, açougue a 137%:** a potência cadastrada é a do SolarView (20 kWp, decisão do
      Vitor em 28/09), e a contagem de módulos dá 29,25 kWp. Os números do texto (kWh e R$)
      estão certos; o que sai do lugar é o "esperado". Enquanto a potência não for corrigida,
      a regra manda o resumo dela para a equipe todo mês (acima de 130%).
      **Corrigida em 07/12** (29,25 e 40,95 kWp, item "Conferir cadastro das usinas baixas"): o
      resumo de dezembro dela deve sair pela regra.
- [ ] **IGREJA BATISTA VIDEIRA (4810): conferir o monitoramento** (07/12). De 12/11 a 30/11 ela
      fez de 41% a 49% do que as vizinhas de Araçatuba fazem por kWp, todo dia, com sol ou
      nublado (18,6 kWp, 30 módulos). Conferir se a quadra e o espaço Comunhão estão os dois no
      SolarView, ou se parte do sistema não funciona. Sem mudança, o resumo de dezembro dela vai
      para a equipe (abaixo de 70%).
      **Achado em 07/12:** são duas unidades no SolarView, e só uma está ligada. A ligada é a
      *"Igreja Batista Nacional - matriz 4810"* (986528, instalada 19/10), com os 18,6 kWp da
      obra inteira. A outra, *"IGREJA BATISTA NACIONAL VIDEIRA 4810"* (1007026, instalada
      03/11), não está em usina nenhuma aqui: o vinculador não procura de novo obra que já tem
      usina (armadilha 53). Isso explica os ~45%. Falta o Vitor dizer como os 18,6 kWp (30
      módulos) se dividem entre as duas; aí a obra ganha uma segunda usina, ligada à 1007026, e
      a primeira fica com a parte dela.
      **Vitor, 10/12: "uma na igreja central e outra num barracão ao lado."** A 1007026 virou a
      segunda usina da obra às 16h36 (`migrations/2026-12-10_igreja_dois_sistemas.sql`). A matriz
      ficou "Igreja central" e a VIDEIRA, "Barracão" (leitura minha, perguntada ao Vitor), com 15
      módulos em cada, 9,3 kWp + 9,3 kWp. A divisão é provisória: são dois inversores de 10 kW. Com
      9,3 kWp, a Igreja central fica em 84% do esperado. ⚠️ O SolarView não devolve nenhum dia do
      barracão (0 dias e 0 meses lidos em 10/12), como as duas de Birigui. Falta conferir lá a
      ligação da VIDEIRA com o FusionSolar (a nota da usina diz isso). Sem o número do barracão, o
      resumo de dezembro da Igreja espera, e a pós-venda é avisada em janeiro. Dá para lançar o mês
      pelo app (`usina_geracao_manual`).
      **Vitor, 10/12: *"um prédio tem 12 placas e o outro prédio tem 16 placas"*** (620 W: 7,44 e 9,92
      kWp; gravado às 17h52, `migrations/2026-12-10_potencias_edilson_alessandro_igreja.sql`). Qual
      prédio tem 12 ele não disse: a Igreja central (a única com dado) gera como um sistema saudável
      de 12 placas, 104% do esperado com 7,44 kWp contra 79% com 9,92, e ficou com as 12; o barracão,
      com as 16. Falta o Vitor confirmar qual é qual, e as placas: são 28, e o card da obra diz 30
      (18,6 kWp). A potência da obra não foi mexida, porque é o projeto vendido.
- [x] **Saúde da usina: no ar desde 28/09** (PR #39). Arquivo publicado baixado,
      idêntico ao repositório, sintaxe validada e o teste do Chromium repetido
      contra ele: 9 de 9. O Vitor aprovou em
      26/09 e o card de usina do `posvenda.html` (aba Usinas) já lê
      `usinas_saude()` no branch: % do esperado, estado, projeto e a frase.
      Se a função falhar, o card volta ao % antigo em vez de sumir. "Sem
      comunicação" passou a azul (`#6f9fc8`) também no selo e na barra de
      cima, para nunca parecer "atenção". Testado no Chromium com os retornos
      reais (Tays ×2, Luiz P. Barreto, Valdecir). A ficha do
      cliente ("Desempenho médio" por mês) **não mudou**. A radiação diária **já roda**: edge function
      `radiacao-diaria` (cron 07h10, relê os últimos 7 dias, 21 pontos de grade),
      `verify_jwt: false` + `cron_token`, 403 com token errado conferido. Em
      simulação a fonte bateu **exatamente** (diferença 0,000 kWh/m² em 210
      linhas) com a carga inicial.
- [x] ~~Decidir: monitorar Fatima Rino (3067) e o Bassetto?~~ **Bassetto
      sim, desde 02/10** (Vitor): acompanhamento das usinas e resumo do
      cliente modelo, pela obra do UNI AUTO POSTO. A Fatima continua fora.
- [x] **JÚNIOR BASSETTO = UNI AUTO POSTO — resumo de setembro no dia 05/10.** Saiu
      em 05/10 às 9h (621).
      ⚠️ **O Júnior é o dono do UNI AUTO POSTO.** As duas SolarEdge que o Vitor
      mandou do app ("Junior Bassetto" 105,40 kWp e "Junior Bassetto - Usina
      2" 129,60 kWp) são a **USINA 1 e a USINA 2 do posto**, já cadastradas
      desde 16/09 — por pouco não foram criadas de novo. A cortesia dele é o
      contrato do posto (Completo especial, 6 meses, 16/09/2026 → 16/03/2027).
      **Antes de cadastrar usina, procure pela potência, não só pelo nome.**
      Feito em 02/10, tudo na obra do **posto** (`uni-auto-posto-de-aracatuba-ltda`):
      a **Fundadores** (Auxsol, 30 kWp, SolarView **960239**, conferida pela
      série: setembro 3.797 kWh e outubro 60,16 kWh iguais ao app; histórico
      de 3.990 kWh antes de maio) mudou para lá — o vínculo com a obra da
      corretiva ficou com `saiu_em` 02/10; as SolarEdge viraram "Usina 1 —
      fazenda" e "Usina 2 — fazenda", com setembro do app (9,6 e 10,6 MWh,
      **só até 29/09**: o app parou de atualizar na terça) e histórico de vida
      útil (549 e 171 MWh); `chamar_de = 'Júnior'`; o grupo da obra do posto
      passou a ser o **"Cliente - José Antônio #POSTO UNI 4674"** (link do
      Vitor) — o anterior tinha a CJP Solar dentro, era o da corretiva;
      `resumo_mensal_obras` aponta para a obra do posto. Resumo na régua:
      **contato 621**, sai **05/10 às 9h** — **aprovado pelo Vitor no chat em
      02/10 10:44** (junto com o 620 do Gilberto). Setembro das SolarEdge vai
      de 1 a 29/09 de propósito: **o Wi-Fi da fazenda caiu em 30/09** (Vitor),
      e a equipe está resolvendo. **A Usina 2 ficou mesmo um tempo parada e já
      foi corrigida** (Vitor, 02/10) — fica de assunto para um próximo resumo.
      **Decidido em 02/10 (Vitor):** o acumulado ("Desde a instalação",
      ≈ 738.000 kWh · ≈ R$ 588.000) vai **só neste primeiro resumo**, para ele
      ter a noção do todo; de outubro em diante **só o mês** —
      `config.resumo_sem_acumulado_obras` (o 621 já estava gravado e não muda).
      A Fundadores fica com instalação **05/05/2026** **e** com os 3.990 kWh de
      antes de maio no acumulado, mesmo o SolarView tendo geração de 01 a 04/05
      e o contador do inversor 17,88 MWh contra 17,36 no ano.
      **Aniversário: 24/01** (Vitor, 02/10) — corrigido no eletroposto (4674,
      estava 29/01) e no cadastro dele; o posto já tinha 24/01. Só o
      eletroposto dispara a mensagem, quando chegar à etapa 8
      (`aniversariantes_hoje` corta em `etapa >= 8`; as obras de manutenção não
      chegam lá), então sai **uma** só. **Autoleitura mantida** como ficou
      (grupo + caseiro + Júnior), confirmada pelo Vitor; o primeiro envio real
      é 08/10 às 18h.
      ⚠️ A USINA 2 tem 171 MWh de vida útil e só 21,5 MWh em 2026 (10,6 em
      setembro): parece ter ficado parada até a corretiva de agosto — não
      confirmado, não vai no texto.
- [ ] **UNI AUTO POSTO aguardando a API da SolarEdge no SolarView** (Vitor,
      26/09). As duas usinas estão com `nota_geracao = 'Aguardando a API da
      SolarEdge no SolarView'`, e a saúde mostra isso no lugar de "confira o
      cadastro". Quando a API entrar, vincular **comparando endereço e data de
      instalação** (armadilha 27), não pelo nome.
- [ ] **Apagar no SolarView a duplicata vazia do João Vitor** (973021, Rua
      Pirajá, instalada 14/07, sem dado nenhum). A usina dele é a 973006.
- [x] ~~Carlos Sidnei Toledo Junior (4197): data de instalação 20/07.~~
      **Corrigida para 20/04** em 25/09, confirmada pelo Vitor, na obra e na
      usina. ⚠️ A data de instalação é a **competência do DRE** da obra
      (`trg_dre_from_obra`): a receita de R$ 19.000 saiu de julho e foi para
      abril. Corrigir data de instalação é corrigir o mês da venda.
      **Reconfirmado pelo Vitor em 26/09**, inclusive a mudança no DRE.
- [x] ~~**A corretiva não tem onde dizer o motivo da visita.**~~ **O campo
      existe desde 05/10** (no ar em 16/10): `obras.motivo_manutencao`, no card da
      manutenção (até 180 caracteres). O aviso à equipe o manda como *"📝 Relatado pelo
      cliente"*. `obras.observacoes` continua fora de propósito, porque carrega nota
      comercial (armadilha 20). Em 02/12 nenhuma obra tinha o motivo preenchido.
- [x] ~~Decidir se o Bruno (3655) recebe a mensagem corrigida.~~
      **Reenviada em 22/09** para a **CJP Solar**, já como "Manutenção
      preventiva agendada para vocês!". Correção de um erro meu ao relatar:
      a obra **não tem grupo de WhatsApp do cliente**, então o cliente nunca
      recebeu nada — a versão errada foi só para o grupo do instalador.
      Foi também o primeiro envio real da `enviar-os` nova pela Z-API.
- [x] ~~**Um ponto de clima só, e vizinhança num balde único.**~~ **Resolvido em
      02/12** (item 22): a usina sem grupo da cidade é comparada pelo sol do
      próprio lugar (`sol_local`, §4, "O lote de 02/12"). O que estava escrito: Enquanto
      `clima_dia` tiver apenas Araçatuba e `v_indice_regiao` juntar 18 cidades
      em `regiao`, todo aviso de geração baixa fora do interior nasce com
      ressalva. O caminho é uma coluna de cidade em `clima_dia` + uma chamada
      de Open-Meteo por cidade com usina — não é urgente enquanto forem 2 casos.
- [ ] Ligar proteção de senha vazada no Supabase
- [ ] **Prospecção de sistema órfão, se virar rotina.** A aba "Cliente de fora"
      foi removida em 15/09: ela gerava um texto de abordagem e **não gravava
      nada** — nenhum `insert`, nenhum envio, só copiar. Sem registro de quem
      foi abordado não havia o que mostrar, e por isso parecia parada. A ideia
      é boa (a Tays é justamente um cliente de fora que converteu), mas a
      versão certa guarda o prospect — nome, porte, quando foi abordado, o que
      respondeu — e desemboca no cadastro de cliente de plano. O texto antigo
      está no git.
- [ ] **Quatro clientes antigos receberam link de relatório vazio
      (armadilha 21).** LUCIANA CORDEIRO (4750), BARBARA EDEN BINE (4756),
      JULIO CESAR (4459) e CLAUDIA PATRICIA (4253) — a mais antiga é de
      **abril**. O defeito está corrigido, mas as
      mensagens antigas continuam nos grupos, pedindo "responda OK" para
      aprovar um relatório que não existe. Provavelmente não vale mexer;
      fica registrado porque alguém pode responder OK um dia.

      O **JACIR ZATT (4143)** era o urgente — instalação em 24/09 e o cliente
      informado de que já tinha acabado. **O Vitor apagou a mensagem do grupo
      em 22/09**, então esse está resolvido.
- [ ] Conferir cidades com IPTU Sustentável antes da última automação
- [ ] **Conferir os 41 brindes "marcados no cadastro".** O sistema não sabe se
      foram retirados — só que foram marcados junto com a escolha. Se importar,
      é perguntar a quem entregou e registrar a data certa. Não é urgente: a
      tela já não finge que sabe.
- [x] ~~**A Lista do pós-venda ainda corta em `etapa_numero >= 8`.**~~ **Feito em
      02/12** (item 14, `obra_no_posvenda`). O que estava escrito: A tela de
      Brinde e Google já saiu dela, mas "Clientes ativos", "Sem NPS" e os
      cartões continuam sem as obras de manutenção (Tays, UNI AUTO POSTO,
      Bassetto, Fatima). O certo seria `obra_ativa()` (§6). Mexer muda os
      números do topo da tela, então é decisão, não varredura.
- [x] ~~**Ligar a escada da Isabela**~~ **Ligada em 15/10 às 17:17**, com o
      texto de fim de semana aprovado pelo Vitor e a Z-API gravando as
      enviadas (§4).
- [ ] **Isabela aprender de verdade: os botões de correção.** O mecanismo
      existe (`atendimento_ensinar` → `atendimento_exemplo` → prompt da
      decisão seguinte), e os botões estão em Automações › Isabela e na aba
      Hoje (§4), publicados em 16/10 junto com a navegação nova. Falta usar:
      `atendimento_exemplo` estava vazia. Depois: a resposta sugerida, tirada
      da base de perguntas e respostas dos grupos.
- [x] ~~**Limpeza das indicações**~~ **Gravada em 16/10** com o OK do Vitor
      (`migrations/2026-10-16_indicacoes_limpeza.sql`), e o resultado real bateu
      com a simulação: **17** viraram "não era indicação" (12 falsos alarmes com
      o recado reclassificado + 5 que repetiam indicações verdadeiras — o filho
      do 4791 e o amigo do 4425 —, sem reclassificar), **12** mensagens voltaram
      para `geral`, **9** exemplos para a IA, zero erro. O funil ficou com **3**
      de verdade: a irmã do 4618 (#12, nova, **sem telefone**, vendedor Vitor),
      o filho do 4791 (#6) e o amigo do 4425 (#11), as duas contatadas. Na
      régua, o 4324 e o 4620 ficaram livres para o `d90_indica2` (04/11 e
      10/11); 4425, 4618 e 4791 seguem "cliente já indicou". **Falta:** pôr o
      telefone da irmã do 4618 ("📞 Pôr telefone" na aba Hoje).
- [x] ~~**Duas linhas de teste na obra 4147**~~ (`zapi_message_id =
      'TESTE-DEDUP-1510'`, 2 em `mensagens_recebidas` e 2 em `webhook_vistos`).
      **Apagadas em 14/11** a pedido do Vitor, pelo `execute_sql`, na primeira
      tentativa (em 15/10, 16/10 e 17/10 o mesmo `delete` tinha expirado,
      armadilha 34). Nada apontava para elas: nenhuma indicação ligada e nenhum
      gatilho de `delete` nas duas tabelas.
- [x] ~~**A transcrição dos áudios parou de 09/11 a 14/11.**~~ O crédito
      pré-pago da OpenAI acabou: a última transcrição foi às 14:48 de 09/11, e
      depois a `transcrever` levou 429 em toda chamada. O Vitor recarregou, e a
      primeira voltou às 13:54 de 14/11; das 13:56 em diante, 5 por rodada, a
      cada 2 minutos, sem erro. Nenhum áudio se perdeu: a fila
      (`transcrever-fila`) só olha **7 dias** para trás, e a parada coube
      dentro disso. ⚠️ Crédito parado por mais de 7 dias deixa áudio sem
      transcrição para sempre. O aviso de crédito vai aos números de
      `config.alerta_credito_destinos`, no máximo um a cada 12 h (é uma das
      três chaves de número da pendência acima: não segue o papel). ⚠️ A
      transcrição não passa o áudio pela IA de classificação de novo, mas o
      áudio de cliente que chega até 10 dias depois da pesquisa vira resposta
      do NPS (`nps-resposta`, que agradece no grupo). Na fila de 14/11, um
      sábado, não havia nenhum. As duas funções não estão versionadas no
      repositório.
      **Decisão do Vitor (14/11): recarga automática no painel da OpenAI, sem
      aviso de saldo.** O Vitor pediu um aviso pela Isabela quando o crédito
      chegasse a R$ 1,00, mas a OpenAI não deixa nenhum sistema ler o saldo (o
      suporte dela confirmou em 07/09/2026 que não há API de saldo nem aviso de
      saldo baixo). Uma estimativa pelos minutos de áudio não enxerga a
      recarga automática: com ela ligada, o aviso tocaria à toa. Quem liga a
      recarga é o Vitor, na conta dele. Se a recarga falhar, continua o aviso
      de quando a transcrição para. A transcrição gasta pouco: 283 minutos de
      03/09 a 09/11, ≈ US$ 0,85 a US$ 0,003 por minuto. Pela `config` e pelas
      funções do repositório, a IA de texto é da Anthropic (`config.ia_modelo`)
      e a OpenAI só aparece na transcrição; as funções que não estão no
      repositório não foram abertas para conferir.
- [x] **Obras da etapa 6 em diante sem data de instalação.** **Gravado em 02/12, a pedido
      do Vitor:** 20/10 para as duas, sem mensagem
      (`migrations/2026-12-02_datas_de_instalacao_4402_4674.sql`). A venda delas entrou
      no DRE de outubro (R$ 14.300 e R$ 150.000, mais o custo da ficha do eletroposto,
      R$ 9.386,01). O 4402 foi ativado em 01/10: a data fica depois da ativação, e foi a
      que o Vitor pediu. Conferido em 02/12:
      restam duas, RODRIGO JUNCAL (4402) e o eletroposto do Bassetto (4674). O JORGE
      NAKAZA ganhou 02/10 e a IGREJA, 19/10. Era assim (armadilha 37;
      eram seis em 16/10). Nenhuma tem a venda no DRE. A data é de quem
      acompanhou a obra; aqui fica o que o banco e os grupos mostram:

      | obra | etapa | venda | o que se sabe |
      |---|---|---|---|
      | RODRIGO JUNCAL (4402) | 8 desde 01/10 | R$ 14.300 | 27 fotos do instalador em 28/09 |
      | JORGE NAKAZA (4846) | 7 | R$ 13.900 | 20 fotos do instalador em 06/10 |
      | IGREJA BATISTA (4810) | 6 | R$ 30.000 | a quadra foi combinada para 07/10 no grupo; o espaço Comunhão, para 19/10 |
      | Bassetto, eletroposto (4674) | 7 | R$ 150.000 | também sem instalador |

      ✅ **BARBARA (4756)** saiu da lista: **cancelada em 23/10 13:53** (abaixo).
- [ ] **BARBARA EDEN BINE (4756) cancelada — falta o dinheiro fechar.** O Vitor
      pediu para excluir; virou o primeiro cancelamento do sistema (§4, "Obra
      cancelada"). Ela saiu do quadro, das métricas (agosto: 8 → 7 vendas, faturado
      R$ 197.050 → R$ 179.050), do alerta de prazo, da fila e das conferências do
      financeiro (23 → 22 fichas que não fecham) e o link do instalador fechou. O que
      ficou ligado a ela: **R$ 2.615,05 recebidos da BMP em 14/09** (a financeira —
      conciliados como 1ª parcela em 06/10) e **R$ 108,39 da ART** (14/08). No grupo,
      em 21/10, a negociação seguia aberta: a taxa da distribuidora (R$ 1.259,64 —
      ela aceita o frete e questiona os 10%), o Vitor não cobra o projeto, e a
      financeira (Solagora; o dinheiro veio pela BMP) ia falar com ela; a 1ª parcela
      do financiamento vence no fim de outubro (29 ou 30/10 — as mensagens
      divergem). **Se o dinheiro voltar
      para a financeira, a saída se classifica no extrato nesta mesma obra.** A página
      do cliente (`cliente.html`) ainda mostra "Execução da Obra": dizer que foi
      cancelada é texto para o cliente — decisão do Vitor.

      ✅ **TANAKA (4745)**: data de instalação **15/10** preenchida pelo Vitor em
      19/10 — a venda de R$ 49.500 entrou no DRE de outubro. Nada foi mandado ao
      grupo do cliente ("resolvido internamente", Vitor). Com a data, a cobrança
      das fotos das 8h passa a cobrar a CJP (0 de 11). **Usina ligada em 19/10**
      (`migrations/2026-10-19_tanaka_usina_solarview.sql`): no SolarView ela é
      *"Posto Araçatuba 4745 | 4829"* — o **4829 é o contrato das 10 placas a mais
      do mesmo posto**, sem obra no sistema — e a potência que vale é a da obra,
      **22,32 kWp** (Vitor), não os 25 kWp do SolarView.
- [x] ~~**LUCIANA CORDEIRO (4750) está no SolarView e não liga sozinha.**~~ **Ligada à mão em
      08/12** (item das 22 obras sem usina, abaixo): a geração começa em 09/10, a conclusão da
      obra. A usina *"Luciana Cordeiro de  Andrade"* (981891) está em Araçatuba no SolarView, e a
      obra em Lins: a trava de cidade do vinculador (armadilha 27) segurava.
- [x] **Decidido em 02/12 (Vitor): o RENATO (4582) e o JOAO RILLO (4220) ficam fora das
      mensagens** ("não estamos fazendo acompanhamento dele"). Ninguém clica em "desfazer
      saída". O que estava escrito: **RENATO WATANABE (4582) saiu das mensagens automáticas por engano —
      duas vezes.** Em 14/08 ele escreveu *"Vou sair daqui a pouco"* e em 18/09
      *"Hoje vou sair"* / *"Tenho compromisso"* (avisando que não estaria em casa
      quando a equipe fosse), a IA do webhook leu as duas como `sair` e o
      `registrar_optout` rodou sozinho, sem ninguém confirmar. É o **único**
      opt-out da base. Desde 14/08 a régua dele estava parada (as 7 mensagens
      foram canceladas na limpeza de 12/09) e a escada da Isabela o ignora —
      `atendimento_candidatos` corta `optout_em` —, então nem o aviso de fim de
      semana nem o aviso à equipe saíam para ele (em 17/10 ele perguntou da luz
      amarela do inversor; o Vitor respondeu em 19/10). É cliente ativo: nota
      10, avaliou no Google, autorizou as mensagens em 10/08.
      O script de 19/10 (`migrations/2026-10-19_renato_optout_desfeito.sql`) foi
      rodado pelo Vitor no painel em 19/10 e 21/10 e **nada gravou neste banco**
      — nenhum erro no log, nada em `pg_stat_statements`, nenhuma transação
      aberta, um projeto só. Onde rodou não se sabe; ficou marcado "não rodar".
      ⚠️ **Terceiro opt-out falso em 21/10 12:10: JOAO RILLO (4220)** escreveu
      *"Por favor, mantenha-me informado"* e a IA leu como `sair` (confiança 7).
      **Os 3 opt-outs automáticos da história são falsos.**
      **Decidido e feito em 23/10** (Vitor: "pode fazer a sua recomendação"): a
      IA não tira mais ninguém, a Lívia é avisada e confirma (§4, "Opt-out";
      armadilha 39). **Falta só clicar:** Pós-venda › ficha do RENATO e do JOAO
      RILLO › **desfazer saída**. O Renato volta com 5 mensagens da régua (d75 de
      26/10 em diante — o d30 e o d45 venceram); o JOAO RILLO volta sem mexer na
      régua (o d365 dele nunca foi cancelado). Os dois mantêm a autorização
      original. Ensaiado no Postgres descartável com as linhas reais (24 casos).
- [x] ~~**O NPS sai no fim de semana.**~~ **Só de segunda a sexta desde 02/12**
      (item 13). O que estava escrito: O cron `nps-envio-v2` roda todo dia às 10h:
      a TANAKA recebeu a pesquisa no sábado 17/10. Contra "fim de semana,
      mensagem para cliente não" (§6). Decisão do Vitor. ⚠️ Em 23/10 o THALES
      (4695) e o Alessandro Taparo (4865) foram ativados às 8h28 — pela regra de
      um dia depois da ativação, a pesquisa deles sai no **sábado 24/10 às 10h**.
      Mudar é trocar o horário do cron para seg–sex (`0 13 * * 1-5`).
- [ ] **22 obras entregues sem usina no monitoramento** (simulação do vinculador, 02/12
      à noite). Quase todas ativadas de 05/11 a 02/12, e para a maioria o SolarView não
      tem nada parecido: é cadastrar a usina lá com o **número do contrato no nome**, que
      a rodada das 10h40 liga. São 4338 Willian, 4519 RINALDO, 4631 João Batista, 4663
      Gustavo, 4889 Renan, 4903 Gledson, 4905 Bruno Mello, 4914 DOLORES, 4916 MARIA
      NAIANE, 4924 JULIANO, 4934 Welton, 4956 ANTONIO, 4966 MARCELO, 4967 LEONARDO, 4969
      FERNANDO, 4973 Luciana Babetto, 4975 ALINE, 4985 LUIZ CARLOS e 5042 KELLY.
      **O THALES (4695) foi ligado sozinho em 03/12 às 10h40**, pelo contrato no nome
      (*"...Araújo4695"*, id 986526; o vinculador não via o contrato grudado no nome até a
      v8, armadilha 53). Foi o único ligado; restam 21. Lido em seguida: 76 dias, a geração
      começa em 22/10 (ativado em 23/10), nada antes da instalação, mediana de 4,25
      kWh/kWp por dia. O vínculo está certo. **Edilson Cavassana (3344):** a usina com o nome dele no SolarView (973083) diz
      instalação em 01/11/2025 e potência 0, e a obra foi instalada em 12/11/2026; se for
      ela, é pôr "3344" no nome lá. **LUCIANA CORDEIRO (4750):** item próprio, abaixo.
      (Em 23/10 a lista era JORGE NAKAZA, Patrick e THALES; os dois primeiros estão
      ligados, e o Patrick só passou a ser lido em 02/12, armadilha 53.)
      **Conferido em 07/12, depois que o Vitor subiu as usinas no SolarView** (simulação do
      vinculador, sem gravar). **14 ligam sozinhas na rodada das 10h40 de 08/12**: 4338, 4519,
      4889, 4903, 4905, 4914, 4916, 4924, 4934, 4966, 4967, 4969, 4973 e 5042 (onze pelo
      contrato no nome; 4914, 4916 e 4973 pelo nome inteiro). **Ligadas às 10h40 de 08/12**, as
      14, cada uma com o seu id do SolarView (1007012 a 1007029, nenhum repetido), e lidas em
      seguida (61 dias). Nenhuma gera antes da instalação, e o melhor dia de cada uma fica entre
      5,3 e 6,2 kWh/kWp, o tamanho da obra (armadilhas 27 e 53). Duas para olhar: a **DOLORES
      (4914)** gerou de 19/11 a 25/11 e está em zero desde 26/11 (Bilac, o temporal de 25/11,
      como ENI e SANDRA). Às 13h15 o SolarView disse `datalogger offline`: é internet. Como a
      usina entrou aqui em 08/12, as 48 h contam dessa leitura, e o 1º aviso automático entra na
      régua em 11/12 às 10h25 (simulado às 16h de 08/12). O **LEONARDO (4967)**, instalado em
      23/11, gerou pela primeira vez em 07/12. As outras 13 estavam "operando" às 13h15.
      Ficavam 7. **Cinco foram ligadas à mão às 16h20 de 08/12**, com o ok do Vitor
      (`migrations/2026-12-08_cinco_usinas_localizacao_km.sql`). O Vitor tinha renomeado as
      usinas no SolarView, mas às 16h14 a API ainda devolvia os nomes antigos: só o João Batista
      entrou com o contrato (*"Joao Batista Ferraz 4631"*). Nas outras, o nome e a data de
      instalação batem. Lidas em seguida (93 dias):
      - **4663 Gustavo e 4750 LUCIANA CORDEIRO (Lins):** a geração começa em 30/10 e em 09/10 (a
        conclusão da obra), nada antes, e o melhor dia fica em 5,6 e 6,3 kWh/kWp. Vínculo certo;
      - **4956 ANTONIO CARLOS (Castilho):** começa em 16/11, o dia da instalação, mas gera 4 a 5
        kWh por dia (1,3 kWh/kWp na mediana), um terço do esperado para 3,72 kWp. O inversor é o
        GoodWe híbrido, com bateria: conferir no app se a geração está limitada (bateria cheia e
        sem injetar) ou se o SolarView lê só uma parte. **09/12:** parece teto. Em 08/12 fez 1,18
        kWh/kWp, com a mediana das outras usinas em 5,24 (23%). No dia nublado de 05/12 fez 1,32,
        contra 1,66. Com sol ou sem sol, fica entre 1,1 e 1,4. O SolarView diz 6 kWp (o tamanho do
        inversor; os painéis são 3,72). **Vitor, 10/12:** *"ele tem bateria e não tem energia lá"*,
        então a geração baixa é o normal dele: gera o que é consumido e o que cabe na bateria. Ficou na
        `nota_geracao` da usina. A saúde mostra a nota, e a regra do resumo não sugere visita; abaixo
        de 70%, o resumo dele continua indo para a equipe;
      - **4631 João Batista e 4985 LUIZ CARLOS (Birigui):** o SolarView não devolveu nenhum dia (o
        do João Batista foi cadastrado lá em 08/12), então a curva ainda não foi conferida. O
        status das 9h15 de 09/12 diz se o inversor comunica. Lá, o 4985 segue como
        *"...Vieira 4986"* (não existe obra 4986). **09/12:** as duas estão "operando" desde as
        9h15, com 0 kWp no portfólio, e o `solarview-diario` de 30 dias, só delas, voltou 200 com 0
        dias gravados e nenhuma falha. As duas são Huawei: o SolarView vê a unidade, mas não
        devolve a geração. Falta abrir as duas no SolarView e conferir se estão ligadas à usina certa
        do FusionSolar. Aqui elas aparecem como "sem dado" (4631) e "recém-ligada" (4985). Como não
        estão sem comunicar, não sai aviso automático de internet, e a IA não escreveu nada.
        **Vitor, 10/12:** ele vai conferir as duas;
      - **3344 Edilson:** ligado à mão às 17h de 08/12 como expansão
        (`migrations/2026-12-08_edilson_expansao.sql`). A usina inteira (973083) ficou com 7,44 kWp,
        o total que o Vitor deu, e a obra com `papel = 'expansao'`, medição compartilhada,
        `kwp_parte` 3,72 e `patamar_desde` 12/11. A obra entrou em `resumo_sem_acumulado_obras`:
        o resumo do mês não sabe repartir usina compartilhada e somaria os 7,44 kWp contra os
        R$ 4.800 da expansão. ⚠️ Lido desde 01/11/2025 (421 dias), o sistema gerava antes da
        expansão como um de 6 a 7 kWp, e não como um de 3,72 (até 39,7 kWh num dia; 23 kWh por dia,
        em média, de agosto a novembro). E **parou de mandar dado em 12/11, o dia da expansão**:
        zero desde 13/11, com 0,8 kWh em 18/11. Falta o Vitor confirmar o tamanho de antes e
        conferir o inversor depois da instalação. **O aviso automático de internet está segurado**
        (Vitor, 08/12: *"a equipe vai ligar"*): a usina tem a causa `outro` anotada, e a regra pula
        quem tem causa que não é Wi-Fi (§4, "Usina sem internet: três avisos automáticos").
        **09/12: voltou.** Gerou 18,1 kWh em 08/12, depois de zero de 28/11 a 07/12, e às 9h15 de
        09/12 o SolarView dizia "operando". Nos 7,44 kWp são 2,44 kWh/kWp, metade da mediana do dia
        (5,24). Se só os 3,72 kWp estivessem no SolarView, seriam 4,87, um dia cheio. A leitura de
        09/12 vai dizer se ele voltou no meio do dia ou se só uma parte manda dado. A trava do aviso
        de internet nem precisou agir: a fila dos avisos só olha usina sem comunicar, e a causa
        `outro` deixa de valer quando ele gerar de 09/12 em diante. ⚠️ Entraram na régua, as duas
        `aguardando`: o resumo de novembro (contato 1076, às 9h; o primeiro dele, "2% do esperado",
        17 dias sem dado) e um aviso de geração baixa da IA (1079, às 10h20; *"gerando 6% do padrão
        dela"*, escrito com os zeros de antes da volta). Recomendei recusar os dois, e o Vitor
        recusou pelo grupo. **Vitor, 10/12:** *"pode considerar o total de 7 kW-pico, com a
        expansão"*. Não gravei: em 09/12, o primeiro dia inteiro depois da volta, ela gerou 47,34
        kWh, com as de Araçatuba a 4,55 kWh por kWp. Isso é um sistema de uns 10,4 kWp (7 de antes
        mais os 3,72 da expansão), e com 7 no total a saúde mostraria uns 149%. Perguntado se os 7
        kWp são de antes da expansão. **Vitor, 10/12: *"é isso mesmo, 7 mais 3"*.** A usina ficou
        com 10,72 kWp às 17h52 (`migrations/2026-12-10_potencias_edilson_alessandro_igreja.sql`); o
        vínculo da obra continua compartilhado, com a parte desta venda (3,72 kWp). Os 47,34 kWh de
        09/12 são ~97% do esperado para 10,72 kWp;
      - fica **4975 ALINE VASQUE** (não está no SolarView; a única Aline de Bilac lá é
        *"Aline Borges"*, 10 kWp, de junho). **Vitor, 10/12:** a expansão foi de um sistema que a
        Polaris não instalou, então fica sem monitoramento: `obras.sem_monitoramento` preenchido às
        09h18 (`migrations/2026-12-10_respostas_do_vitor.sql`), e ela saiu do aviso das 10h40 e da
        conferência das 7h30.

      **Em 17/12 são 5, todas ativas:** Humberto Keller (4970), Vivian (5067), José Vicente (4875), Guilherme (5056) e Wilson Neves (5034, ativado em 17/12). Na simulação do vinculador de 17/12, nenhuma está no SolarView com o contrato no nome, então nenhuma liga sozinha: é cadastrar lá. As duas de Birigui (4631 e 4985) e o barracão da Igreja seguem sem nenhum dia de geração em dezembro, com o SolarView dizendo "operando".

      **Em 18/12 à noite as cinco e a CELIA (5049) foram ligadas**, depois que o Vitor subiu as usinas no SolarView
      (`migrations/2026-12-18_usinas_novas_solarview.sql`, simulado antes): 4875, 4970, 5034, 5049, 5056 e 5067. Lidas em
      seguida: nenhuma gera antes da instalação, a geração começa de 09/12 a 18/12, e o melhor dia fica entre 3,3 e 5,4
      kWh/kWp (a 5056, em Bilac, faz o mesmo que as vizinhas nos dias nublados). Na 5034 o SolarView traz outro nome de
      titular, com o contrato no nome. O status de cada uma chega na leitura das 9h15. Na conferência das 7h30, nenhuma
      obra ativa fica sem usina. Falta: as duas de Birigui e o barracão da Igreja, que seguem sem a geração no SolarView.
- [x] ~~**O termo de aceite pedido na ativação nunca é cobrado.**~~ **No ar desde
      02/12** (item 7): o `foto-obra` v18 pede o OK junto do relatório, e a janela só
      abre com relatório. O que estava escrito:
      `trg_marcar_aceite_pedido` carimba `aceite_pedido_em` quando a obra chega
      na 8, e `obras_para_cobrar_aceite()` diz quem cobrar em 3 e 7 dias — mas
      **nada chama essa função** (nenhum cron, nenhuma edge function). Em 16/10:
      **33 obras** esperando o aceite desde 27/08 e `aceite_cobranca_qtd = 0` em
      todas as 91. ⚠️ E o carimbo da etapa 8 abre a janela do "OK" mesmo **sem
      relatório** (a TANAKA está assim): um "ok" qualquer no grupo viraria aceite
      de relatório que não existe (armadilha 21).
      **Decidido pelo Vitor em 17/10:** o pedido sai **uma vez, junto do
      relatório** — quando o instalador envia (`foto-obra`, ação `enviar`) e o
      cliente não assinou o termo na obra, uma mensagem logo abaixo pede um *OK*
      por escrito no grupo (o `processar_aceite_whatsapp` já grava o OK como
      aceite; 7 clientes aceitaram assim). Sem lembrete depois. A janela do OK
      passa a abrir no envio do relatório, não na etapa 8. Texto proposto em
      17/10, **esperando o OK do Vitor** antes de publicar.
- [x] **Provar com tráfego real** o webhook v5 (nenhuma cópia gravada) e a v4
      (mensagens da Tays e do Júnior entrando). **Até 16/10 12h:** 22
      mensagens reais desde a v4, 18 depois da v5, **nenhuma cópia gravada** e
      uma trava por mensagem; o grupo do Júnior gravou na obra certa (4674, três
      mensagens do Vitor às 7h50). Falta a Tays escrever — e uma cópia de verdade
      chegar e ser barrada: a trava não deixa rastro do que barrou.
      **Conferido em 17/12:** desde 15/10 entraram 39 mensagens da Tays, a última em 07/12. Fechado.
- [x] ~~**Grupo ligado a duas obras some para a Isabela.**~~ **Corrigido em
      15/10 às 18:49** (webhook v4 + `obra_do_grupo`, ver §4). Os da Tays (a
      obra dela + a da visita) e do Júnior (posto + eletroposto 4674) caíam no
      `maybeSingle()`, que dá erro com duas obras, e a mensagem era descartada
      como "grupo interno". ⚠️ **O que eles escreveram de 26/09 (Tays) e 02/10
      (Júnior) até 15/10 não foi gravado e não volta** — a Z-API não reenvia;
      para saber, só lendo os dois grupos.
- [x] ~~**O aviso de agendamento diz só o primeiro dia**~~ (armadilha 45).
      **Decidido e feito em 29/10** (Vitor: "pode pôr o intervalo nas
      mensagens"): agendamento, remarcação, data que já passou e lembrete da
      véspera dizem *"04/11 a 05/11/2026"*. A ROSANE (4716) já tinha recebido o
      agendamento com *"04/11/2026"* às 12:03 de 29/10; o lembrete dela, em
      03/11 às 9h, foi o primeiro com o período. **Conferido em 03/11:** saiu no
      grupo às 09:00:17 com *"📅 Data: 04/11 a 05/11/2026"*, e o
      `instalacao_lembrete_em` ficou 04/11. A *"Agenda de amanhã"* da CJP não é
      gravada (o grupo da equipe não tem obra), mas 6 s depois voltou ao webhook
      a cópia de uma mensagem para grupo sem obra, que é ela. ⚠️ O cron
      `lembrete-instalacao-d1` chama sem `timeout_milliseconds` (5 s) e a função
      leva ~10 s: o `net._http_response` fica com timeout, e em 03/11 a chamada
      nem apareceu nos registros de edge function (em 02/11, sim: 200). Quem
      prova o envio é a cópia no grupo e o carimbo, não o log.
- [x] ~~**JULIANO (4924) recebeu o aviso da vistoria duas vezes**~~ (armadilha 46).
      Corrigido em 29/10 nas três camadas. **Provado no ar às 16:01 de 29/10:** a
      primeira reserva real (`envios_grupo` id 4, o aviso da vistoria do 4663) com
      `ok = true`, a cópia de volta do grupo 6 s depois, e nenhum 503 ou 500 no
      `notificar-grupo` desde a v17. Repetido em 24 h, só os dois casos conhecidos
      (TANAKA e JULIANO). O cliente já recebeu as duas; não há o que desfazer.
- [x] **Resumo de outubro do JÚNIOR (contato 777) diz 0 kWh nas duas usinas da
      fazenda.** São as SolarEdge sem API: outubro do app não foi lançado
      (`usina_geracao_manual`), e a função escreve **0 kWh · R$ 0** para usina sem o
      mês — o total de 4.410 kWh é só a Fundadores. **Não aprovar como está.** Falta
      o print do app (Vitor); depois de lançar, refazer o texto do 777. E a função
      devia parar e avisar quando falta o mês de uma usina, em vez de escrever 0
      (armadilha 16) — não mexido.
      **Em 02/12:** o 777 não saiu. Ficou `aguardando` e foi pulado em 15/11 ("passou da
      janela"), então o Júnior não recebeu o resumo de outubro. As duas usinas da
      fazenda continuam sem outubro e sem novembro. O resumo de novembro **não** entra
      enquanto faltar o número das duas (item 2: a função para e a pós-venda é avisada
      às 9h, até o dia 10). O Vitor ficou de mandar os números do app.
      **Em 06/12 o Vitor mandou o novembro do app**: Usina 1 — fazenda 11,9 MWh e Usina 2 —
      fazenda 12,9 MWh, mês inteiro (`migrations/2026-12-06_junior_novembro_app.sql`, lançado
      pelo Claude a pedido dele). O resumo de novembro entrou na régua como `aguardando`
      (contato 1054, envio 07/12): ≈ 29.600 kWh, ≈ R$ 23.600. Outubro não veio; sem ele só a
      comparação com o mês anterior não sai. O 777 (outubro) fica como pulado: o Vitor
      disse em 06/12 para desconsiderar outubro do Júnior.
- [x] ~~**Usina que cai e volta: aviso de internet só depois de 48 h**~~ **No ar em
      05/11** (Vitor: "pode fazer a regra das 48h"; §4, "Usina sem internet"). No
      teste com os dados do dia, a rodada de problemas escreveria **0** avisos (a
      regra antiga, 7), e a régua perde os 8 avisos de internet que esperavam
      aprovação: ATA, Gilberto e Tanaka voltaram; a Igreja (4810) está na vistoria;
      JOAO JOSE, LUCINEI, Vitor Gianelli e Solange já tiveram aviso na mesma queda.
      A aba Hoje passou a mostrar a "conexão instável" em 14/11 (§4).
- [x] ~~**Vistoria pedida antes da instalação**~~ (DOLORES 4914, 05/11; §4). Aprovado
      pelo Vitor (*"pode fazer a vistoria assim e volta a Dolores pra execução"*). **No
      ar em 05/11:** banco às 11:27 (texto, agenda, as quatro obras de volta à Execução),
      `foto-obra` v17 às 11:30, painel e agenda às 18:07 (#63; o site serviu a versão
      nova na hora, sintaxe validada no arquivo publicado e o teste do Chromium repetido
      contra ele: 29 de 29) e o gatilho às 18:08 (conferido com rollback: instalação por
      fazer fica na 6, instalação passada vai para a 7).
      Os quatro clientes (4914, 4903, 4889, 4966) já leram o "instalação concluída"
      às 10:44–10:48; nada foi mandado de novo (o Vitor explicou à Dolores por áudio;
      os outros três, se for o caso, é à mão no grupo).
- [x] **JOSÉ VICENTE (4875) e EDILSON (3344) sem o aviso de agendamento.** O José
      Vicente já foi avisado (Vitor, 02/12). Em 02/12
      o Edilson foi instalado (12/11) e está na 8. O José Vicente foi remarcado para
      08/12 e está na Execução: conferir se ele leu a data nova. Era assim
      (armadilhas 47 e 48). **José Vicente:** a Isabela entrou no grupo às 14:12 de
      29/10; o cliente ainda não recebeu a mensagem da etapa (28/10) nem o
      agendamento de 17/11 — os dois saem pelo 📣 do card. **Edilson:** nem o
      cliente nem a CJP souberam do dia 12/11 pelo sistema; o grupo dele nunca
      gravou mensagem, então **confira se a Isabela está nele** antes de mandar
      (📣 → agendamento e CJP). Depois de mandar, a cópia tem de aparecer em
      `mensagens_recebidas` em segundos; se não aparecer, o `entrega-conferir`
      avisa a Lívia.
- [x] **Primeira rodada de verdade do `entrega-conferir`.** Rodando: 175
      conferências até 02/12, a última às 17h20. Não conferi se algum aviso foi falso. (armadilha 47): ver
      `entrega_conferida` enchendo e nenhum aviso falso nos primeiros dias.
- [x] ~~**O aviso de "NPS com ressalva" à equipe pelo `notificar-grupo` nunca
      funcionou.**~~ **Consertado em 02/12**: o `nps-resposta` (v4) avisa a pós-venda
      direto, e o formulário ganhou o gatilho `trg_nps_nota_baixa` (§4, "NPS"). Não havia
      outro caminho: a DOLORES (4914) deu 8 pelo formulário em 24/11 e ninguém soube. O
      que estava escrito: o `nps-resposta` chamava com `{obra_id, titulo, texto}`, a
      função espera `{grupo_id, message}` (e confere `is_autorizado` com a service role):
      voltava erro e o `try` calava. Achado em 29/10.
- [x] **Proposta de agenda e prioridade no quadro** (pedido do Vitor, 29/10):
      página privada com a pesquisa, os números e sete propostas —
      https://claude.ai/artifact/M4aXiH7nzErA6WGYzmwBdL. **O Vitor escolheu a 1, a 2
      e a 3, com a vistoria só na agenda do escritório** (29/10; §4, "O quadro na
      ordem da data"). Ficam para decidir a 4 (anotar o dia em que a CPFL veio), a 5
      (lista "Para agendar"), a 6 (rotina de 15 minutos, que pede guardar cada
      remarcação) e a 7 (agenda assinada no celular). **As quatro saíram** (Vitor,
      02/12: *"tirar a opção 20"*). Obra de vários dias continua
      aparecendo no fim de semana e no feriado (ninguém pediu para mudar).
      Achados do dia: a CJP tem obra em todo dia útil até 13/11 (o primeiro livre
      é 16/11); a **#4875** estava na Execução **sem data** com contrato até 23/11
      (ganhou a data 17/11 no mesmo dia; com a mediana de 7 dias até ligar, liga
      no último dia do prazo);
      a **#4301** foi instalada em 05–06/10 e está parada há 27 dias porque o
      relatório do instalador não foi enviado.
- [x] **#4956 (ANTONIO CARLOS BREGALANTE) estava em dois cartões; juntados em
      14/11** (`migrations/2026-11-14_4956_cartoes_juntados.sql`). **Resolvido no
      mesmo dia:** o duplicado foi apagado a pedido do Vitor, sem deixar nada para
      trás (ficha, histórico e DRE conferidos), e o link novo para a CJP ficou com
      o Vitor, direto com eles. O de 10/11 era
      duplicado do de 14/10: mesmo contrato, valor e grupo. Ficou o de 14/10, que
      tem as mensagens do grupo, o histórico e o link que o cliente recebeu por
      último. Dele vieram a data 16/11 e a CJP, e o endereço ficou o que o
      cliente confirmou no grupo ("Castilho, Área Rural"); o duplicado dizia
      Zacarias. Inversor (GOODWE 6 kW + 5 kW de bateria) e telhado (cerâmico)
      confirmados pelo Vitor no mesmo dia; o fechamento ficou 13/10. O link do
      checklist que a CJP recebeu em 10/11 era do duplicado e deixou de valer;
      o novo sai do cartão que ficou.
- [x] ~~**A anotação do card não aparece em lugar nenhum.**~~ **Aparece desde 16/12** (Vitor, 15/12: *"se tiver
      alguma recomendação sua já pode realizar sem eu precisar aprovação"*;
      `migrations/2026-12-16_linha_do_tempo_anotacoes.sql`). A `linha_do_tempo()` lê a `obra_nota`: o tipo, o texto,
      quem anotou e, se foi corrigida, quando, no dia em que aconteceu. O painel não mudou. Eram 2 anotações, as duas da
      #4956, em 14/11. No mesmo lugar havia a armadilha 30: a trava, a parcela recebida e o marco de retorno são datas
      puras e apareciam um dia antes, às 21h, no painel e na Isabela. As 32 parcelas, os 31 marcos e as 3 travas valem
      hoje o meio-dia de Brasília. A Isabela (`isabela_t_historico`) continua vendo a anotação uma vez só e mostra só a
      data no que é só data. Simulado antes de gravar: dos 1.131 eventos, só mudaram os 66 de data pura e entraram as 2
      anotações; o histórico da 4956 na Isabela saiu idêntico.
- [ ] **O repositório é público.** Desde 14/11 o site não publica mais este
      arquivo, as migrações, o esquema nem o código das funções (`_config.yml`,
      armadilha 36). Mas o repositório `vitorhenriquepc/polaris-obras` é
      **público** no GitHub, e o mesmo conteúdo (nome de cliente, telefone e
      valor) abre lá, com o histórico inteiro. No plano gratuito do GitHub,
      fechar o repositório tira o site do ar, porque o GitHub Pages só publica
      repositório privado nos planos pagos (GitHub Pro). Decisão do Vitor.
- [x] ~~**Usina "offline depois de online": conferir a primeira semana**~~ (14/11; §4,
      "A causa é da queda"). **Conferido em 21/11.** De 14 a 21/11 o cron
      `usina-status-volta` rodou 75 vezes sem falha e gravou **16 voltas em 11
      usinas** entre as leituras completas. A primeira foi a da TANAKA, no domingo
      15/11 às 08h45; a do Vitor Gianelli (4077, sem comunicar desde 27/10) foi na
      terça 17/11 às 14h45. Três avisos de usina escritos pela IA saíram da régua
      sozinhos porque a usina voltou: João Paulo (4483), VALDETE (4791) e VANESSA
      (4808). Nenhum aviso de internet saiu para usina que já tinha voltado, e as
      quatro usinas do selo errado de 14/11 continuam certas.
      **Na leitura das 13h15 de 21/11, cinco usinas estavam sem comunicar:**
      JACIR ZATT (4143, desde 12/11), CLAUDIA PATRICIA (4253, desde 17/11),
      SOLANGE (4390, desde 02/10), LUCINEI (4201, desde 06/09) e a Rua São
      Bernardo do GILBERTO (desde o feriado de 20/11; ele costuma desligar em
      feriado e fim de semana). O JACIR e a CLAUDIA têm aviso de internet
      esperando aprovação desde 16/11 e 19/11.
- [x] **Usinas: as quatro propostas da pesquisa de 14/11 estão no ar desde 02/12**
      (item 21; §4, "O lote de 02/12"). Eram:
      (1) Mostrar ao cliente a "última atualização" na página dele. (2) Um botão
      "conferir agora" na ficha da usina. (3) Guardar cada queda como ocorrência
      (início, fim, causa e aviso), o que daria o tempo médio para resolver e a
      lista de quem cai mais. (4) Ler a geração do dia das usinas sem comunicar,
      para ver o dado chegando antes de o status mudar.
- [x] ~~**Mensagem no privado da Isabela não é lida.**~~ **Lida desde 02/12**
      (item 8, webhook v7). Falta ver a primeira mensagem de verdade no privado.
- [x] ~~**Senha de cliente gravada em texto puro.**~~ **Escondida desde 02/12**
      (item 9): "senha: ***" no texto e na transcrição, 12 mensagens corrigidas. A
      senha continua no WhatsApp do grupo. O que estava escrito: Em 14/10, **20 mensagens em
      16 grupos** de `mensagens_recebidas` traziam login e senha (CPFL, app do
      inversor) que o cliente mandou no grupo. A Isabela já mascara antes de
      mandar para a IA e para os avisos; o que está gravado continua aberto.
      Existe `mensagem_mascarada` (6 linhas), mas ela não pegou esses casos.
- [x] ~~**WhatsApp depois do bloqueio de 24/11 a 02/12**~~ (armadilha 50). **Voltou
      sozinho.** A Z-API chamou o webhook pela última vez às 11h52 (402), e das 12h15
      às 13h38 não chegou nada: era o almoço (em 01/12 houve 1 chamada das 13h às 14h).
      Às 13h38 o Vitor passou quatro obras para a etapa 8, e a cópia das mensagens
      voltou em segundos (200). Depois disso as mensagens dos clientes voltaram a
      entrar. O número da Isabela estava conectado (`connected` e `smartphoneConnected`).
- [ ] **Sete usinas sem comunicar desde 25/11: era falta de Wi-Fi** (Vitor, 04/12; a equipe
      anotou a causa nas 7 no mesmo dia, *"perdeu a conexão do wifi"*). São ENI e SANDRA
      (Bilac), LUZIA (Araçatuba) e as quatro do Sabino (PONCIANO, OLIONI, EDVALDO e Ismael).
      Geraram normal em 24/11 e não mandam nada desde 25/11 (zeros de `datalogger offline`,
      "não medi", armadilha 5), dia de temporal na região: de 18,8 a 20,5 mm no ponto do
      Sabino, 15,1 em Araçatuba e 7,3 em Bilac. Seguiam sem comunicar às 10h de 04/12.
      ⚠️ O sistema conta a queda a partir da primeira leitura depois do bloqueio (02/12,
      13h15), não de 25/11: pela regra das 48 h, o aviso de internet da IA é escrito em
      **07/12 às 10h20** e espera aprovação. Recusar o de quem a equipe já procurou. Se
      voltarem antes das 9h de 07/12, o inversor pode devolver os dias guardados (foi assim
      com o JOAO JOSE em 24/09) e o texto do resumo muda: é o que a conferência das 8h30
      pega (item "Resumo do mês para todos", acima).
      **Em 07/12** a IA escreveu o aviso de cinco (PONCIANO, Ismael, LUZIA, EDVALDO e ENI), e o
      Vitor aprovou pelo grupo. Desde a noite de 07/12 o aviso de internet é automático, três por
      queda, um por semana (§4): OLIONI e SANDRA recebem o 1º a partir de 08/12, e os outros
      cinco, o 2º uma semana depois do da IA, se continuarem sem comunicar.
- [x] **Régua espaçada:** `regua_por_dia` ficou em 6 de 02/12 a 09/12 (eram 19 mensagens
      represadas). **Voltou para 15 às 9h de 09/12** (`migrations/2026-12-09_regua_por_dia_volta_15.sql`).
      A fila tinha 22: 21 saem e 1 tem bloqueio ("cliente já indicou"). Dez valem só até 14/12 (os 5
      avisos de Wi-Fi da IA e os 5 automáticos). Com 15 por dia, sairiam 15 em 09/12 e 6 em 10/12, e o
      resumo das 11h passa a dizer "15 saem hoje". ⚠️ Em 08/12 saíram 12, e não 6: o vigia dos crons
      refez a régua às 17h05 (armadilha 55). Em 09/12 de novo: as 21 saíram no mesmo dia, 15 às 17h00
      e 6 às 17h05. Em 10/12, com 160 s de espera, a régua rodou uma vez só.
- [x] ~~**Avisos da equipe de 02/12 cedo**~~ (conferência, pendências, prazos e cobrança
      de fotos da CJP), que não saíram por causa do bloqueio. Não há o que mandar: são
      retratos do dia, e os de 03/12 saem no horário com tudo o que está aberto.
- [ ] **Autoleitura: lançar o calendário de janeiro quando chegar a conta de dezembro.**
      Conferido em 02/12: os três relógios têm a próxima leitura lançada. Marasca (sítio),
      18/12, do cliente; Tays (rancho), 15/12, da CPFL; UNI AUTO POSTO (fazenda), 11/12,
      do cliente. Depois dessas, não há nada: as datas seguintes vêm nas "Próximas
      Leituras" da próxima conta. A leitura alterna entre o cliente e a CPFL, e o
      lembrete só sai para as do cliente. (Antes este item dizia que faltavam datas no
      meio. Não faltavam: as do meio eram da CPFL.)
      **Em 17/12 só havia uma data lançada para a frente** (18/12, a do Marasca). Depois dela, nenhum lembrete sai até alguém lançar as datas das contas de dezembro.
- [x] ~~**Alerta de espaço e login honesto** (armadilha 50): avisar quando o Storage
      passar de 80% do plano, e a tela de login dizer "sistema fora do ar" quando o erro
      não for de senha.~~ **Feito em 16/12:** o alerta na conferência das 7h30 (no ar às 16h33) e o login nas duas
      páginas (no ar às 18h06, com o painel, #112). Está na armadilha 50.
- [x] ~~**O "para tratar" do pós-venda.**~~ **Virou "esperando resposta" da Isabela em
      02/12** (item 15). O que estava escrito: A lista Respostas do painel e as "mensagens sem
      tratar" do aviso das 8h saíram em 02/12 (#74, §4). Continuam usando a mesma
      marcação (`lida_em`) no `posvenda.html`: a lista de clientes "com pendência", o
      "💬 N para tratar" e o "marcar tratada" da ficha. Trocar isso pelo "esperando
      resposta" da Isabela é decisão do Vitor.

- [x] **DOLORES (4914): nota 8 em 24/11, e ninguém soube** (§4, "NPS"). Pelo formulário:
      *"...contava com uma experiência de 3 meses antes do primeiro pagamento, o que não
      houve... acreditava que ao ter um apagão, teria energia em casa... ele não deixou
      claro sobre a necessidade de uma bateria com o triplo do preço"*. A reclamação é
      da venda. O aviso dela não foi mandado (a nota é de antes do gatilho). **O Vitor já
      está ciente (03/12).** ⚠️ A régua dela segue: o pedido de indicação
      (`d45_indica1`) está marcado para 07/01. Falta decidir se quem deu nota abaixo de 9
      recebe pedido de indicação (8 é neutro no NPS; detrator é de 0 a 6).
      **Decidido (Vitor, 06/12): nota abaixo de 9 só não recebe o convite do Google; o pedido
      de indicação no grupo continua.** Já era assim: o `nps-resposta` e a
      `nps_cobranca_google` só convidam com nota 9 ou 10, e a `regua_bloqueio` não olha a
      nota. A DOLORES recebe o `d45_indica1` em 07/01.
- [x] ~~**39 obras sem `cliente_id`**~~ **Feito em 02/12** (Vitor: *"pode criar
      automático"*; §4, "Obras"): 38 cadastros novos, 1 junção (a manutenção da Luciana
      Babetto), e o gatilho dá o cliente a toda obra nova. O "EDILSON CAVASANA" da
      manutenção (sem contrato, aberta em 13/11 para 18/11) tinha virado um cadastro à
      parte, porque o telefone é outro; o Vitor confirmou que *"é a mesma obra do Edilson
      3344"*, e ficou um cadastro só (`migrations/2026-12-02_edilson_cadastro_unico.sql`;
      107 clientes). O card da manutenção foi cancelado na mesma noite, a pedido do Vitor
      (item abaixo).
- [x] **EDILSON CAVASSANA (3344): o relatório do instalador não vai existir** (Vitor,
      02/12: a CJP mandou as fotos pelo WhatsApp, e elas estão nos arquivos da empresa). A
      obra está ativa desde 16/11. A cobrança das fotos já tinha feito os 2 avisos, o último
      em 14/11, e nada mais cobra. O cliente não recebe o link do relatório nem o pedido do
      OK do termo. O card de manutenção "EDILSON CAVASANA", da mesma obra, foi
      **cancelado** às 20h38 de 02/12, a pedido do Vitor (*"pode desconsiderar"*;
      `migrations/2026-12-02_edilson_manutencao_cancelada.sql`). Ele saiu do quadro, da
      agenda e da cobrança, o link da CJP para ele deixou de valer, e o histórico ficou.
- [x] **Alessandro (4865) tem uma usina de 2024 no SolarView** (7,7 kWp, id 960238,
      Araçatuba), além da que instalamos em outubro (986525, ligada em 02/12). **É dele**
      (Vitor, 04/12). Falta saber quem a instalou: outra empresa (`obra_usina.papel =
      'herdada'`) ou a Polaris (o sistema não tem outra obra dele). Ligar depois do resumo de
      07/12, que foi aprovado sem ela: ligar antes muda o texto. E, no SolarView, a cidade da
      usina nova está "Taboão da Serra".
      **Vitor, 07/12: "Alessandro é de Araçatuba".** Aqui a usina já está em Araçatuba; o
      "Taboão da Serra" é só o cadastro do SolarView, e é lá que se corrige. O resumo de 07/12 já
      saiu: falta só saber quem instalou a de 2024 para ligá-la.
      **Vitor, 10/12: "foi a gente que instalou anteriormente".** Ligada às 14h43 de 10/12 com
      `papel = 'anterior'` (§4, "Usina que a Polaris instalou numa venda que não está no sistema"),
      e o histórico do SolarView lido em seguida: 32 meses (maio e junho/2024 vieram zerados; gera
      desde julho/2024) e 61 dias. O cliente lê "Sistema de 2024" e "Sistema de 2026" no resumo.
      ⚠️ Com 7,7 kWp ela gera 131% do esperado, todo dia 1,36 vez o que o sistema de 2026 faz por
      kWp: o tamanho de verdade deve ser uns 10 kWp (perguntado ao Vitor). Enquanto isso, o resumo
      de dezembro dele pode ir para a equipe (acima de 130%).
      **Vitor, 10/12: *"é 10 kWp, está correto"*.** Gravado às 17h52
      (`migrations/2026-12-10_potencias_edilson_alessandro_igreja.sql`): com 10 kWp, 101% do esperado.
- [x] **Coordenada da cidade para o OLIONI (Sabino) e o RODRIGO (Bilac)** (02/12). Os dois
      estavam sem coordenada nenhuma e caíam no ponto de Araçatuba. Agora usam a média
      das vizinhas da mesma cidade
      (`migrations/2026-12-02_coordenada_da_cidade_sabino_bilac.sql`).
- [x] ~~**Coordenadas que faltam.**~~ **Feito em 08/12**
      (`migrations/2026-12-08_cinco_usinas_localizacao_km.sql`): toda usina ativa fora de
      Araçatuba tem localização. As de cidade que já tinha usina com localização ficaram com a
      média delas (Bilac, Birigui, Coroados, Guaiçara e Sabino; 9 usinas, todas ligadas em
      08/12). As outras, com o centro da cidade pela Open-Meteo, a mesma fonte da radiação: Lins
      (2), Castilho, São Carlos e Penápolis (3, inclusive a do 3610, que estava com o ponto de
      Araçatuba). As duas da fazenda do UNI AUTO POSTO ficaram com o ponto do endereço da obra
      de manutenção do Bassetto. A `radiacao-diaria` rodou com 92 dias às 16h20: 26 pontos, 2.392
      linhas. As de Araçatuba sem localização (15) seguem no ponto padrão, que é o certo.
- [ ] **Fast Track: ver a primeira obra passar** (no ar em 02/12, §4). Nenhuma obra
      estava antes da compra, então ainda não houve recusa de verdade nem envio anotado
      sozinho. Conferir na primeira obra nova que entrar em "Aprovação na
      Concessionária": o `projeto_enviado_em` e o selo do cartão.
- [ ] **Grupo do pós-venda e revisão de quem recebe o quê** (02/12,
      https://claude.ai/artifact/14aH4BeZm52NSuRxk62zf8). **A primeira fase está no ar desde
      03/12 às 10h52** (Vitor: *"liga tudo"*): os avisos das 7h30, 8h, 10h40 e 11h vão ao
      grupo com menção à Lívia (§4, "Quem recebe o quê"). Conferir na primeira semana se a
      menção aparece e se algum caiu no privado (o retorno de cada função diz o canal, em
      `net._http_response`). O final 0335, que segue no grupo, é da empresa (Vitor, 04/12).
      **A segunda fase está no ar desde as 20h08 de 07/12** (§4, "Quem recebe o quê"): mais 12
      tipos vão ao grupo. Em 08/12 o webhook v9 foi provado com mensagens de verdade, e o
      `optout` e o `privado_desconhecido` foram ao grupo também (19 tipos). Na manhã de 08/12, três
      avisos foram ao grupo e nenhum caiu no privado: as pendências das 8h (58 itens), o vínculo das
      10h40 e a régua das 11h. A conferência das 7h30 não tinha novidade e não mandou nada. Os da
      noite não dá para conferir, porque o `net._http_response` guarda só 6 horas. A URL da Z-API
      saiu do erro do helper em 12/12 (§4, "Quem recebe o quê").
      O grupo "Polaris - Pós venda" foi
      criado pelo Vitor e já está em `config.posvenda_grupo_id`. Às 23h27 de 02/12 tinha 5
      pessoas: Lívia, Vitor (administrador), Ana Claudia, a Isabela e um número fora do
      cadastro (final 0335). ⚠️ Às 21h eu disse ao Vitor que a Isabela **não** estava no
      grupo, e estava errado: o WhatsApp mostra a Isabela pelo LID, e a conferência só
      comparava o telefone (armadilha 54). O "final 3075" que eu apontei como desconhecido
      era ela. A divisão aprovada: primeiro os avisos fixos do dia (7h30, 8h, 10h40 e 11h)
      durante uma semana, depois o resto, com menção à Lívia; o aviso de 1 h ao vendedor
      fica no privado; cada tipo com chave grupo, privado ou os dois. As 7 decisões da
      página:
      1. ~~pôr a Isabela no grupo~~: ela já estava;
      2. ~~quem é o …0335~~: é da empresa (o …3075 era a Isabela);
      3. ~~a Ana fica no grupo?~~ Fica (Vitor, 05/12). A segunda fase (o resto dos avisos da
         Lívia no grupo, com menção) entra depois da semana da primeira, a partir de 10/12,
         com o ok do Vitor;
      4. ~~papéis~~: feito em 05/12. Lívia em "Pós-venda", Ana em "Financeiro" (papel novo) e
         "também vende";
      5. avisos para o financeiro: a recomendação (um resumo por dia do que caiu na fila da
         conciliação) **depende do extrato entrar com frequência**. A última importação foi
         em 06/10, com movimentos até 06/10: o resumo sairia vazio todo dia, e 3 das 4
         parcelas vencidas sem baixa venceram depois do fim do extrato (podem estar pagas).
         Fica para quando o OFX for importado toda semana. Engenharia, depois;
      6. ~~Bruno GGX e Guilherme Carvalho~~: são instaladores e ficam ativos (Vitor, 06/12).
         Os dois têm telefone e nenhum grupo; o Guilherme também não tem link de agenda.
         **Feito em 06/12** (Vitor: *"dispara a mensagem direto no pessoal do instalador;
         quando tiver o grupo, prioriza o grupo"*): sem grupo, os quatro avisos da equipe vão
         para o WhatsApp do telefone, enviados pelo sistema (§4, "Quem recebe o quê");
      7. ~~WhatsApp das páginas~~: feito em 05/12, segue o papel.

      As 5 correções, com o ok do Vitor em 05/12: o banco e as funções no mesmo dia (o
      `notificar-grupo` v18 e o `nps-resposta` v6), e as telas (painel, `cliente.html` e
      `nps.html`) às 18h06 (#93). O site serviu as três às 18h07; a sintaxe foi validada no
      arquivo publicado e os testes do Chromium, repetidos contra ele, passaram (painel 16,
      páginas 8, card 22, Fast Track 34). A página do cliente, aberta sem login contra o banco
      de verdade, leva ao número da pós-venda:
      - ~~a nota que a IA lê com confiança abaixo de 7 se perde~~: avisa a pós-venda (§4, "NPS");
      - ~~o texto do "Criar grupo"~~: diz os nomes de quem entra;
      - ~~a tela Responsáveis lista 7 dos 17 avisos~~: lista os 18 e os 3;
      - ~~a recusa para obra cancelada só existe no painel~~: mora no servidor (§4, "Obra
        cancelada");
      - ~~a `enviar-os`~~: está na lista de funções para apagar.
- [ ] **Visita técnica do vendedor: em espera** (Vitor, 04/12: *"por enquanto seguramos
      esse projeto"*). A proposta de 02/12 (https://claude.ai/artifact/24qqAvSPN4DKDpwTPNqbXH)
      fica como está, com as quatro decisões em aberto, e nada foi construído. É o começo do
      comercial: a visita vira uma oportunidade antes da venda, com 8 fotos guiadas
      obrigatórias, e o card da obra nasce dela. Quem instala vê as fotos no link da obra.
- [x] **Conferir o `via_api` nas primeiras mensagens nossas** (02/12): a Z-API não
      documenta o `fromApi`. Se ele vier `true` também no que alguém digita no WhatsApp
      da Isabela, a resposta digitada deixaria de fechar a espera. Na noite de 02/12 para
      03/12, as 12 mensagens que saíram pela API vieram com `true`, inclusive as duas do
      SolarZ. Falta ver uma digitada à mão vir com `false`.
      **Conferido em 17/12:** as 3 mensagens digitadas à mão no WhatsApp da Isabela desde 03/12 (07/12, `metodo = 'equipe'`) vieram com `via_api = false`, e as 373 que saíram pela API, com `true`. Fechado.
- [x] **A primeira sugestão de resposta de verdade** (03/12, 10h15, ao Emerson, vendedor da
      Rosilei 4373). *"...Pelo nosso monitoramento, o sistema de Bilac está gerando
      normalmente... Sobre o que foi falado na instalação a respeito das manutenções
      gratuitas, vou verificar com a equipe e já retorno."* O número confere com o banco:
      a usina é em Bilac e fez 21,7 a 30,3 kWh por dia nos 5 dias anteriores. Ela mesma
      pediu para conferir duas coisas: quem fala é o Lourival, não a Rosilei, e o que o
      instalador prometeu. Mas abre com *"combinado, então não vamos agendar a manutenção
      por enquanto"*. O Lourival recusou só a lavagem: a visita que o instalador marcou
      ele quer. Quem manda tem de ajustar, e é para isso que a sugestão não sai sozinha
      (regra 3.5).
- [ ] **Automação de fora mandando mensagem ao cliente pelo número da Isabela: achar a
      origem** (03/12; §4, "Quem recebe o quê"). O texto cita o Solarz, mas o Vitor não tem
      automação no SolarZ, só no SolarView. Achando: manter e só registrar, ou desligar. A
      régua tem para a Rosilei (4373) o `d180_manutencao`, sobre o mesmo assunto: não saiu
      em 03/12 (6 por dia, ela era a 15ª) e, na fila de 04/12, sai em 07/12 às 17h.
      **A manutenção é cobrada: R$ 30 por placa** (Vitor, 04/12). Não existem as duas
      manutenções sem custo que o Lourival ouviu; os R$ 360 que a Lívia passou são as 12
      placas da Rosilei.
      **Vitor (06/12): o número da Isabela está ligado só ao SolarView, e ele corrigiu lá.**
      Mas às 7h00 e 7h01 de 06/12, um domingo, saíram mais duas iguais, no privado do Thalles
      Vinicius (4308): a correção pode ter sido depois disso. A conferência de 07/12 às 8h30
      procura outra; se não aparecer nenhuma até o próximo aniversário de 6 meses, fechar.
      **Continua saindo depois da correção** (achado em 15/12): às 7h00 de 13/12 (4319, um domingo) e de 14/12
      (4429), as mesmas duas mensagens (cerca de 735 e 345 caracteres), no privado e pela API. São clientes com 6
      meses de usina ligada, como os de 03/12 e 06/12, e a nossa revisão de 6 meses (`d180_manutencao`) sai na mesma
      semana. Falta o Vitor desligar lá (decisão 7 da proposta das mensagens curtas, abaixo).
      **Conferido em 17/12:** nenhuma desde 14/12 (2 mensagens em cada dia: 03/12, 06/12, 13/12 e 14/12). Falta o Vitor dizer se desligou no SolarView.
      **Vitor, 18/12: tirou a automação do SolarView.** Se outra mensagem dessas aparecer no privado depois de 18/12, a
      origem é outra.
- [x] **O vigia dos crons: conferir a primeira semana** (03/12, armadilha 55).
      `select job, resultado, count(*) from cron_chamada group by 1, 2` não pode ter
      `desistiu` nem `sem_registro` sem explicação. Até 10h55 de 03/12 eram 8 chamadas
      reais, todas `http_200`. **Conferido em 09/12:** nenhum `desistiu` nem `sem_registro` de
      verdade (só os do cron de teste de 03/12). Três `refeita`: a radiação de 06/12 e 07/12 e
      a régua de 08/12. A da régua **tinha chegado**, e a régua rodou duas vezes (12 mensagens
      em vez de 6, nenhuma repetida; armadilha 55).
      **Conferido em 17/12:** desde os 160 s (10/12), 312 chamadas, todas com resposta 200, e nenhuma refeita. Fechado.
- [x] **Aplicar `migrations/2026-12-09_cron_tempo_limite_160s.sql`** (armadilha 55). **Aplicada em
      10/12 às 17h51** (Vitor: *"pode aumentar de 30 para 160 segundos"*): 19 crons vigiados esperam
      160 s, e os outros 9 já esperavam de 180 a 600 s. Antes disso, em 09/12, a régua rodou duas
      vezes de novo (15 às 17h00 e 6 às 17h05). Em 10/12 rodou uma vez só.
- [x] ~~**Funções antigas e de teste para apagar no painel do Supabase**~~ **Apagadas.** Conferido em
      12/12 às 20h40: a lista das funções no ar tem 49, e nenhuma destas. Eram `webhook-whatsapp` (a v1),
      `nps-envio` (a v1), `nps-simular`, `solarz-teste`, `webhook-teste-deploy`, `lembrete-google`,
      `agendamento-aviso`, `classificar-ia` e `enviar-os`. As 9 pastas saíram de `supabase/functions/`
      no mesmo dia (Vitor: *"Sim"*) e continuam no histórico do git. Hoje são 49 pastas e 49 funções no
      ar, as mesmas. Nenhum cron nem função do banco chamava as 9. A `enviar-os` também saiu do painel
      (Vitor: *"Pode tirar o enviar-os do painel também"*). Ela estava na lista `ENVIOS_CLIENTE` da trava de
      aba velha (armadilha 31), que agora tem só o `notificar-grupo`. O painel foi ao ar às 22h16 de 12/12
      (#97). O site serviu o painel igual à `main`, com a sintaxe validada no arquivo publicado. Os testes do
      Chromium, repetidos contra ele, passaram:
      - o geral, 16 de 16;
      - o da trava, 9 de 9: o `notificar-grupo` continua recusado com a página velha e para obra cancelada.
- [ ] **Mapa do comercial no Ploomes** (pedido do Vitor, 04/12). O comercial vive no
      Ploomes, e nada dele está no nosso sistema (nenhuma menção no repositório). O Vitor
      vai rodar no Cowork um prompt que lê o Ploomes pelo Chrome, **sem mudar nada e sem
      chave de API**, e conta tudo nos últimos 12 meses (dez/2025 a nov/2026): funis e
      etapas, campos e quanto são preenchidos, proposta, produtos, atividades e visita
      técnica, perdas e origens, automações e integrações, financiamento e comissão. Também
      faz o de-para com os campos do card da obra. Esperando o `mapa-ploomes-comercial.md`,
      o `campos.csv` e o `etapas.csv`. Esses arquivos **não entram no repositório**, que é
      público: têm taxa de ganho e faturamento. As planilhas exportadas do Ploomes têm dado
      de cliente e ficam no computador do Vitor. Com o mapa, o próximo passo é a proposta do
      módulo comercial, junto com a visita técnica que está em espera.
      **Saiu:** o mapa do Ploomes em 05/12 (https://claude.ai/artifact/FC1uStyvDqsp7SueNGCiy5) e o plano do comercial, versão 2, em 07/12 (https://claude.ai/artifact/6U7SAsf749pjmWGNn9sf8x), com 13 decisões e uma recomendação em cada. Até 17/12 não há registro de nenhuma decidida.
- [ ] **Tráfego pago e comissão** (reunião do Vitor com o financeiro, 04/12). O custo hoje é
      R$ 2.000 de gestão e R$ 4.000 de anúncio (R$ 2.000 no Meta e R$ 2.000 no Google). Pelo
      sistema, de março a novembro o tráfego trouxe 32 das 112 vendas e R$ 521.730 dos
      R$ 2,04 milhões (em novembro, 7 de 21). Se o custo foi esse nos 9 meses, saiu a R$ 1.690
      por venda: o tráfego se paga se a margem da venda passa de uns 10%. Quem marca a origem é o
      vendedor, no card, e nenhuma das 32 diz se veio do Meta ou do Google (`origem_detalhe`
      vazio). A sugestão:
      - manter o anúncio e renegociar a gestão;
      - mudar uma coisa de cada vez;
      - confirmar que as contas e o pixel estão no nome da Polaris;
      - medir por canal, em janelas de 90 dias.

      **Desde as 19h42 de 18/12 o card pergunta o anúncio** (§4, "O anúncio do tráfego pago"): 16 vendas do Meta e 9 do
      Google foram gravadas pela planilha, e 7 ficaram sem. A Meta tem servidor
      MCP oficial, que lê e altera as campanhas; o do Google só lê. A ideia de baixar a comissão
      do tráfego de 5% para 3% (uns R$ 1.160 por mês) ficou para depois. Antes, a origem tem de
      ser marcada na entrada do lead, porque com comissão menor o vendedor ganha mais marcando
      outra origem. O modelo sugerido é 3% mais 2% de bônus por conversão, e o vínculo dos
      vendedores (CLT ou PJ) tem de passar pelo contador.

      **Cruzamento com a planilha dos leads da IA (06/12).** A planilha é a "BASE ATENDIMENTOS
      IA", no Drive do Vitor, e não entra no repositório. Só valeu contato anterior ao fechamento,
      procurado por três números: o telefone do card, o de quem escreveu no grupo da obra e o de
      quem está no grupo sem nunca ter escrito (`membros_lote`, acima). **39 das 114 vendas** desde
      17/03 passaram pela planilha: Meta 24, Google 12 e disparo para lista 3 (na planilha, o
      Meta se chama "LEAD"; Vitor, 06/12). Em valor de projeto, o Meta soma R$ 334.980 e o Google
      R$ 199.132. As 7 vendas de tráfego sem rastro na planilha somam R$ 196.640. Juntas são 43
      vendas e R$ 730.752, 35% dos R$ 2,06 milhões das 114 (20 vendas estão sem valor no card). O
      Meta traz cerca de 6 vezes mais gente, e o Google converte cerca de 3 vezes mais: de quem
      chegou de março a outubro, sai 1 venda a cada 26 pessoas no Google e a cada 74 no Meta. Das
      32 vendas marcadas como tráfego, 25 foram achadas (16 Meta e 9 Google) e 7 não estão na
      planilha. Outras 11 chegaram pelo anúncio e estão no card como indicação, network, retomada
      ou prospecção ativa. Ficaram fora da conta os números da equipe e o final 0335, que aparecem
      na planilha como teste.

      **Com os valores corrigidos em 07/12** (item abaixo): Meta 24 vendas e R$ 380.780, Google 12
      e R$ 227.132, tráfego sem rastro 7 e R$ 117.240 (eram R$ 196.640 com os R$ 126.000 do 4985).
      Juntas, 43 vendas e R$ 725.152, 38% das 114 vendas e 35% dos R$ 2.088.456 vendidos de 17/03 a
      30/11. Dezembro não tinha venda lançada. O Vitor mandou ao gestor de tráfego uma planilha
      com mês, canal e valor de cada venda, sem telefone, sem sobrenome e sem o total da empresa
      (fica fora do repositório).

      **Refeito em 18/12**, com a planilha do dia e as 116 vendas até 17/12. O método é o mesmo, e a venda fica
      com o canal do primeiro contato (nenhum cliente trocou de canal):
      - de quem chegou de março a outubro, o Meta teve 1.145 pessoas, 523 passadas ao vendedor e 17 vendas
        (1 em 67); o Google, 224, 117 e 8 (1 em 28);
      - metade das vendas sai em até 16 dias do primeiro contato, e 1 em 4 depois de 77 dias;
      - em 2026, 36 vendas tiveram o primeiro contato pelo anúncio (Meta 25, Google 11; R$ 566.490), 11 delas com
        outra origem no card;
      - o número de 07/12 mudou um pouco: a 4716 não casa mais com a planilha, porque nenhum telefone dela está lá hoje.

- [x] **Valores e datas dos cards corrigidos em 07/12** (Vitor, no chat;
      `migrations/2026-12-07_valores_e_datas_dos_cards.sql`). O JULIANO (4924) tinha R$ 21,90 e
      passou a R$ 21.900. O 4985 tinha R$ 126.000 para 5 kWp, um zero a mais, e passou a R$ 12.600:
      com ele, outubro passava de R$ 357 mil, e o certo é R$ 252.773. O CLEBER (card sem número de
      contrato) tinha R$ 500 e passou a R$ 8.900. Sete vendas sem valor ganharam o valor (4205,
      4253, 4237, 4321, 4201, 3610) e duas, a data de fechamento: 5171 em 30/11 e 4402 em 20/09.
      A ficha e o DRE acompanharam pelos gatilhos. ⚠️ As fichas de 4205, 4253, 4237, 4321, 4201 e
      3610 estão dispensadas e com os custos zerados: abril ganhou R$ 13.000 e maio R$ 97.500 de
      receita sem custo, até alguém lançar. Ainda sem valor: 12 vendas de março. Ficou para
      conferir o 3344 (R$ 4.800 para 3,72 kWp) e o 4975 (1,10 kWp para R$ 24.000, parece erro na
      potência). **Respondido em 07/12:** o 3344 está certo, é uma expansão de 3,72 kWp; o 4975
      tem 11,99 kWp e foi corrigido (`migrations/2026-12-07_ajustes_tays_4975_km.sql`). No card
      do 4975 continuam 2 módulos e o inversor "EXPANSÃO": falta confirmar. Vendas por mês de 2026, pelo fechamento: março R$ 73.000 (12 de 16 sem valor),
      abril R$ 267.000, maio R$ 167.200, junho R$ 90.600, julho R$ 195.002, agosto R$ 96.100,
      setembro R$ 574.530, outubro R$ 252.773, novembro R$ 372.250.

- [x] **Aprovação automática do resumo do mês** (pedido do Vitor, 06/12). **Aplicada em 06/12**
      (Vitor: *"vamos seguir sua recomendação... pode aplicar essa regra"*; §4, "A aprovação
      automática do resumo do mês"): o banco desde a tarde de 06/12; a `resumo-mensal` v4, que
      avisa no grupo e confere na hora do envio, está no ar desde 10h07 de 07/12, depois dos envios
      de novembro.
      A primeira rodada de verdade é a de dezembro (entra em 04/01, sai em 05/01). O que
      estava escrito antes: A regra dele:
      geração abaixo de 70% do esperado vai para a pós-venda no grupo; de 70% para cima sai
      sozinho; mais de 30 dias sem internet não manda. Simulado nos 64 de novembro, com a
      saúde da usina (`usinas_saude_calc('2026-11-30')`, a mesma comparação com as vizinhas
      da aba Usinas, ponderada pelo kWp de cada usina do cliente): **63 sairiam sozinhos e 1
      iria para a equipe**, a IGREJA (41%). Entre 70 e 84% só o GILBERTO (80%: Luiz P.
      Barreto 70% e Av. Brasília 72%). Ninguém passou de 30 dias sem internet; o maior foi o
      JACIR, 18 dias (13 a 30/11). O que eu propus junto, esperando o ok: teto de ~130% (dado
      errado: usina errada ligada, como o Alessandro até 02/12, ou potência errada); número
      do app e primeiro resumo do cliente sempre com gente; refazer o texto e as regras na
      hora de mandar; o de 30 dias sem internet vira tarefa da pós-venda (o cliente está sem
      monitoramento); chave para desligar; e, antes de ligar, o valor do kWh calibrado com o
      Fio B. A aprovação de hoje não segura nada: os 64 foram aprovados em 2 minutos, e o
      texto não diz se a geração está boa, então quem aprova não tem como julgar.
      **Pesquisa de 06/12 (o Vitor pediu sugestão, não resposta fechada).** Mercado: no Brasil,
      integradoras alertam com a geração mais de 10% abaixo do esperado sem explicação do
      clima e pedem visita acima de 15% ou com o desvio por dois meses; PR abaixo de 75% de
      forma consistente pede investigação. A Enphase deixa o limite com o instalador e manda
      baixá-lo se o clima dispara alarme à toa; garantias residenciais nos EUA usam 90% do
      estimado, em períodos longos. Para dias sem dado não há número padrão: a prática é
      achar a falha, estimar ou excluir, e dizer no relatório (o resumo já faz). Esses 10–15%
      são contra um modelo (kWp × sol × PR), que erra com o tempo; o nosso % compara com as
      vizinhas nos mesmos dias de sol, então o tempo já sai da conta. Nossos dados de setembro
      a novembro (70 clientes por mês): abaixo de 70%, só a Igreja (0% em outubro, quando
      ainda não gerava, e 41% em novembro); acima de 130%, ninguém; de 115 a 130%, a
      Fundadores do posto (122–125% todo mês) e a Igreja de Penápolis (122%, Penápolis sem
      coordenada); de 70 a 84%, o Gilberto (80% todo mês, duas usinas a 70–73%), a academia
      (78 e 82%, o sistema antigo com sombra do prédio) e o Murilo (80% em outubro). Dias sem
      dado em novembro: 56 com nenhum, 10 com até 7, 1 com 8 a 15, 1 com 16 a 29 (JACIR, 18) e
      2 o mês inteiro (LUCINEI e SOLANGE, que já ficam de fora por falta do número).
      **Sugestão:** sai sozinho de 70% a 130%; fora disso, grupo. De 70 a 85%, sai, mas entra
      na lista da pós-venda, e dois meses seguidos abaixo de 85% sem causa anotada viram
      visita. Até 15 dias sem dado, sai (a seção "Dias sem internet" explica e lembra o
      cliente do Wi-Fi); de 16 a 29, grupo; o mês inteiro, não sai e vira tarefa de ligar.
      Primeiro resumo e número de app com gente. Uns 3 a 5 por mês iriam ao grupo. Os limites
      viram parâmetros na `config`, para ajustar depois de 2 ou 3 meses.
- [ ] **Repensar a mensagem de indicação de R$ 300** (Vitor, 06/12: *"não está sendo muito
      válido, a gente precisava reformular... para um outro cenário"*; pensar juntos depois).
      É o `d45_indica1` (*"Indique e Ganhe Polaris: R$ 300 por indicação que fecha, até 1,5%
      do contrato"*) e o `d90_indica2`. Até 15/10, das 20 indicações, nenhuma fechou, e quase
      todas eram falso alarme da IA (§4, "Indicações"). Ideia do Claude para a conversa: pedir
      a indicação no resumo do mês, quando o cliente vê quanto economizou, em vez de um dia
      fixo.
- [ ] **Aprovação pelo grupo do pós-venda: terminar o teste** (07/12, §4).
      1. ~~Confirmar se responder em cima de uma mensagem traz o `referenceMessageId` (o "Ok todos"
         de 07/12 veio sem).~~ **Traz** (09/12, 18h01): os três *"Não"* do Vitor em cima da mensagem
         de cada cliente recusaram, cada um, o cliente certo (§4). O "Ok todos" de 07/12 foi escrito
         direto no grupo.
      2. ~~Pôr a postagem em horário, depois que a IA escreve (10h20) e o resumo entra (9h), e trocar o
         fim do aviso das 11h ("abra o Pós-venda → Régua") por "responda no grupo".~~ **Feito em 09/12**
         (§4): a lista sai às :35, das 9h35 às 16h35, se pede no grupo (*"lista"*), e os avisos das
         10h20, 11h e do dia 6 apontam o grupo. Conferir a primeira manhã (10/12): a lista das 9h35 só
         sai se houver coisa nova, e a primeira do dia traz as instruções. **Conferida em 10/12.**
      3. Ver a Lívia aprovar pelo grupo pela primeira vez. **Em 10/12 ela aprovou, mas pelo celular do
         Vitor** (Vitor, 10/12): no sistema, a aprovação ficou em nome dele (a única do dia,
         *"Aprovar todos"*, às 9h03, 4 mensagens). Falta uma aprovação do número dela.
      4. ~~A régua não olha feriado: mandou em 12/10, 02/11 e 20/11 e vai rodar em 25/12 e 01/01.~~
         **Decidido em 07/12: feriado vale como fim de semana** (§6). A régua e os outros avisos de
         dia útil não saem em 25/12 nem em 01/01. (08/12 não é feriado em Araçatuba: Vitor, 07/12.)
- [ ] **Isabela no grupo do pós-venda: ver o primeiro uso de verdade** (ligada às 20h02 de 10/12; §4).
      Conferir as primeiras perguntas em `isabela_conversa` (a resposta, o modelo, o custo, os números
      barrados, o erro), a primeira ação confirmada em `isabela_acao`, a primeira lição em
      `isabela_licao` e o que caiu em `isabela_lacuna`. Desde 20h50 de 10/12 a consulta vai ao Haiku e a
      análise ao Opus (§4). Com uma semana de uso:
      - ver quantas perguntas o Haiku errou (o `modelo` com "haiku>opus") e se a `PEDE_FORTE` manda ao
        Opus o que devia;
      - ver se o cache de 1 hora compensa. A gravação de 1 hora custa mais que a de 5 minutos e só se paga
        quando duas perguntas do mesmo modelo caem na mesma hora; com o Opus usado pouco, pode valer
        `isabela_grupo_cache_ttl = 5m`. **Feito em 19/12** (Vitor: *"1 e 2 pode fazer"*): de 11 a 18/12 foram 8
        perguntas de verdade, 6 delas mais de 1 hora depois da anterior e 2 em menos de 5 minutos, então a hora extra
        não serviu nenhuma vez. A pergunta simulada de 19/12 gravou o texto fixo por 5 minutos e o leu na segunda
        rodada da mesma resposta (US$ 0,003, 4,2 s). Para voltar, `isabela_grupo_cache_ttl = 1h`;
      - montar a revisão semanal: ler as conversas da semana (correções, perguntas repetidas, números
        barrados, lacunas) e propor no grupo até 3 lições para o *sim*, testadas antes com
        `licoes: [...]` na simulação.
      Ela ainda não muda etapa nem datas do card, e número de um dígito não passa pela conferência.
      **Primeiro uso de verdade, 11/12 das 16h16 às 16h25** (Vitor e Lívia). A aprovação respondeu em 5 s
      (*"Nada esperando aprovação agora ✅"*), e as duas perguntas com o nome, em 8 e 20 s, pelo Haiku, a
      US$ 0,003 cada. Três problemas, corrigidos das 16h28 às 16h38:
      - a pergunta solta (*"Alguma usina com geração baixa ?"*, sem o nome) ficou sem resposta. Desde
        11/12, a pergunta de quem acabou de falar com ela também é para ela (§4, "Quem chama");
      - as duas respostas disseram que as duas usinas de Birigui estavam *"sem gerar, confira o
        inversor"* (estão sem dado) e a de 16h24 disse que SOLANGE e JACIR não tinham sido avisados (os
        dois foram, em 09/12). Os dois erros vinham das ferramentas (armadilha 61);
      - a ferramenta "pendencias" passou a explicar os campos: a simulação seguinte chamou a DOLORES de
        "parada" (está sem internet) e as duas da fazenda do UNI AUTO POSTO de "nunca geraram" (não têm
        API), por causa do nome dos campos (`usinas_paradas`, `nunca_gerou`). Na simulação seguinte, chamou
        de "automáticos" os 3 avisos da LUCINEI (foram da IA, aprovados pela equipe), e a explicação passou
        a dizer que o campo conta os dois tipos (`migrations/2026-12-11_isabela_pendencias_explica_avisos.sql`).

      ~~As duas mensagens erradas continuam no grupo.~~ **Corrigidas no grupo às 08h57 de 12/12**, junto com
      o aviso das 8h de 11/12, em cima da resposta das 16h24 (armadilha 62). Perguntada de novo, em modo
      simulado, ela mesma corrigia (*"corrijo o que mandei às 16:21"*). Essa pergunta dupla (*"alguma usina com geração baixa? E
      quem a gente ainda não avisou?"*) foi refeita pelo Opus, porque o Haiku pôs um número sem origem, e
      levou 57 s e US$ 0,22. A de uma coisa só (*"a Lucinei e a Solange já foram avisadas?"*) saiu pelo
      Haiku, por US$ 0,002.
      ~~**Falta um ajuste**~~ **Aplicado às 20h49 de 11/12** (Vitor: *"Pode fazer tudo"*;
      `migrations/2026-12-11_isabela_aviso_pulado_nao_espera.sql`): as ferramentas "usina" e "regua" (por
      obra) mostravam a aprovação `aguardando` de aviso que já tinha saído da fila (`status = 'pulado'`), e
      ela disse que os avisos de 03/11 (LUCINEI, 781) e 05/11 (SOLANGE, 819) estavam "aguardando aprovação".
      Hoje a aprovação `aguardando` só aparece com a mensagem ainda na fila (`pendente`), e a "usina" diz o
      motivo de quem saiu da fila ou foi cancelado.
- [ ] **Aviso de horário com 1 hora: ver a primeira semana** (14/12; §4, a escada). Conferir em
      `atendimento_espera` os `fds_avisado_em` de 15 a 21/12: quantos avisos saíram, a que horas (o que vence
      até as 22h sai até as 22h20) e se algum cliente estranhou. A janela da noite foi até as 22h a pedido do
      Vitor (14/12): quem escreve depois das 21h de um dia útil não recebe o aviso à noite, só a resposta da
      equipe a partir das 8h. A do fim de semana e do feriado também foi até as 22h (15/12): conferir em 19 e
      20/12 os avisos depois das 20h.
- [ ] **Isabela treinável, fase 1: ver a primeira sexta** (§4, "A Isabela treinável"; no ar em 11/12). Em 18/12, a
      prova das 15h (`isabela_prova_rodada` com motivo `semanal`: quantas passaram, quanto custou, se alguma reprovou
      por defeito da pergunta) e a primeira revisão de verdade às 16h05 (`isabela_revisao`; o resumo e as lições no
      grupo do pós-venda, e se alguém confirmou com o *sim*). Em 25/12 e 01/01, que são sexta e feriado, nada roda.
      Com uma semana de pouco uso (2 perguntas de verdade até 11/12), a revisão pode sair sem lição nenhuma, e isso é
      o certo. Ficam para depois:
      - o glossário não tem tela: termo novo ou mudado é linha em `isabela_glossario` (só service_role), e ele vence
        em 11/03/2027 (`revisar_em`);
      - erro que ninguém aponta no grupo não vira sinal da revisão: corrija a Isabela no grupo, em cima da mensagem
        dela (armadilha 62);
      - as fases 2 a 4 (obras, financeiro e comercial, e um dia o cliente) esperam decisão do Vitor, com as mesmas
        peças: ferramentas de leitura, glossário, prova fixa e revisão.

      **A primeira sexta, 18/12:**
      - **a prova das 15h passou em 25 de 25**, das 15h00 às 15h15, por US$ 0,39 (a de 16/12 custou US$ 0,26). A
        diferença é de duas perguntas que subiram para o modelo forte:
        - *"alguma usina com geração baixa?"*: US$ 0,14, contra US$ 0,0035 em 16/12;
        - *"como foi o mês de novembro da Tays?"*: US$ 0,10, contra US$ 0,0015.

        Nas duas, o modelo de base pôs na resposta o número 607, barrado pela conferência. Quase certamente é o começo do
        código interno da obra da Tays (`obra_id` c607…): a obra dela não tem número de contrato, e o modelo usou o
        código no lugar do *"#contrato"*. A conferência tira das ferramentas o código inteiro, mas não o pedaço que vai
        na resposta. O 607 já tinha sido barrado na simulação de 11/12. As duas respostas finais estavam certas;
      - **a revisão das 16h05 foi ao grupo do pós-venda** (a cópia voltou às 16h05m27) e custou US$ 0,05. Ela contou 8
        perguntas de verdade na semana, com mediana de 14 s, e 3 subiram para o modelo forte. Não propôs lição para o
        *sim*, o que está certo: não houve erro no jeito de responder. Trouxe 4 itens do que construir. Dois pontos dela
        estão errados, e a causa é nossa:
        - *"a primeira resposta sobre o José Olioni saiu cortada no fim"*: não saiu. A resposta tem 842 caracteres, e a
          cópia no grupo também. A `isabela_revisao_dados` manda à revisão só os primeiros 800 caracteres de cada
          resposta, sem dizer que cortou. Desde 16h28 de 18/12 o texto cortado leva a marca *"[…] (cortado aqui só
          para esta revisão; a resposta inteira tem 842 caracteres)"*, também na pergunta e nas mensagens da equipe
          (`migrations/2026-12-18_isabela_revisao_corte_marcado.sql`). Conferido depois: fora as três marcas, a função
          é a mesma, e os dados da semana saem iguais;
        - *"Lívia 1, Livia de Paula 1"*: é a mesma pessoa, com dois números (abaixo);
      - **a Lívia usa o número de final 0335, o da empresa, e o sistema não sabe que é ela.** Por ele, com o nome "Lívia"
        no WhatsApp, ela mandou 8 mensagens no grupo do pós-venda e 5 no grupo do cliente da 5171, de 09/12 a 14/12.
        As 5 foram gravadas como mensagem do cliente (`da_equipe = false`). Nenhum aviso falso saiu, porque a IA da
        escada leu a conversa e viu que eram respostas. Mas a resposta por esse número não fecha a espera do cliente, e
        por ele ela não aprova nem confirma ação no grupo (`equipe_por_fone` não acha ninguém). O conserto é o 0335 em
        `equipe.telefones_extra` da Lívia, como o segundo número do Jefferson (§4, "Quem recebe o quê"). Antes, o Vitor
        diz se só ela usa o 0335, porque quem estiver com ele passa a aprovar mensagem para cliente.

      **Feito na noite de 18/12** (Vitor: *"Já tem as aprovações das suas recomendações"*):
      - o 0335 no cadastro da Lívia (§4, "Quem recebe o quê");
      - a `isabela-grupo` v11: o texto fixo diz que código interno não vai na resposta e que obra sem contrato vai só pelo
        nome (regra 14);
      - a ferramenta `conferencia` (`isabela_t_conferencia`, `migrations/2026-12-18_isabela_conferencia_saude_ecr.sql`): os
        pontos das 7h30 e, em listas, o que forma cada um (até 60 por lista), com o total de cada lista, o zero também
        (`..._isabela_conferencia_totais.sql`);
      - a usina (`isabela_t_usina`) diz quantos dos últimos 30 dias ficaram sem leitura, e a saúde traz `leia_assim`: o "101%"
        conta só os dias de sol com leitura;
      - o ECR e o Fio B de 2027 no glossário (18 termos, para revisar em 31/03/2027);
      - na prova, três perguntas novas (as obras sem usina, os cards e as fichas incompletos e o ECR) e a regra contra
        código interno nas perguntas 1 e 24: 28 ligadas.

      A rodada 7, com a v11, passou em 27 de 28 (US$ 0,43). A pergunta 1 (*"alguma usina com geração baixa?"*) voltou ao
      modelo de base, a US$ 0,004 (era US$ 0,14). A falha era da pergunta 31: as seis obras sem usina foram ligadas no meio da
      rodada, a lista ficou vazia, e a ferramenta não dizia o zero. Com o total, ela passou. A regra de "não pode dizer" das
      perguntas 30 e 31 reprovava *"não encontrei nenhuma"* e *"não conseguia"*: hoje pega só *"não tenho como"*, *"não
      consigo"* e *"não consegui"* (`\mnao (tenho como|consigo|consegui)\M`).
      ⚠️ A pergunta 24 (a Tays) ainda subiu para o modelo forte uma vez, com o 607 barrado, e na simulação logo depois o
      modelo de base respondeu sem o código. Se repetir na prova de 25/12 (que não roda: é feriado) ou na seguinte, o
      conserto é tirar da resposta o pedaço de código (`#` e 8 letras de 0 a f) antes de conferir os números.
- [x] ~~**Aba Hoje: publicar a frase nova das usinas**~~ (11/12, armadilha 63). **No ar desde 08h57 de 12/12
      (#95)**, num sábado, a pedido do Vitor (*"pode publicar ... ainda hoje e agora"*). A regra das 18h existe
      para não deixar velha a aba de quem está trabalhando, e o painel, que tem a trava de aba velha, não mudou. A
      aba Hoje diz o que cada usina é (*"sem comunicação · última geração há 18 dias"*, *"está no SolarView, mas a
      geração não chega"*), sem o *"cliente ainda não avisado"* no "sem dado". O site serviu o `posvenda.html`
      igual à `main`, byte a byte, às 08h57, e a sintaxe passou no arquivo publicado. Testado antes no Node com as
      usinas reais de 12/12 e com o formato antigo dos dados (sem os campos novos, sai o texto de antes).
- [x] ~~**As outras funções de IA ainda usam o Haiku 4.5**~~ **Trocadas para o Haiku 5.5 em 11/12**
      (Vitor: *"pode fazer o teste do modelo novo nas outras funções e bora colocar isso para rodar"*;
      §4, "O modelo das funções de IA do dia a dia"). O que estava escrito aqui estava errado num ponto:
      desligar o pensamento (`thinking: disabled`) fez o Haiku 5.5 responder ao cliente em vez de
      classificar (13 de 42). O que funcionou foi pensar pouco (`ia_esforco = low`), o formato fechado e
      quatro mudanças nas instruções (armadilha 59).
- [ ] **Haiku 5.5: ver a primeira semana** (no ar em 11/12). Conferir:
      - as indicações criadas pela IA (`indicacoes` com `origem = 'whatsapp'`) e os "pediu para sair?":
        no teste, em 1.646 mensagens reais, uma indicação falsa (confiança 6) e duas saídas falsas
        (confiança 3 e 4), contra 4 saídas e 1 indicação falsas do modelo de antes de 16/10 a 11/12;
      - as notas da pesquisa registradas sozinhas e as mandadas para conferir;
      - os avisos da escada que a equipe marcou "Não precisava": o novo avisa ~1 vez a mais por dia útil.

      Se a saída falsa de confiança baixa incomodar, o corte é no webhook (só `sair` com confiança 5 ou
      mais). Para voltar ao modelo de antes, uma linha na `config` (§7, `ia_modelo`).
- [x] ~~**A máscara de senha deixa passar a senha do Wi-Fi.**~~ **Corrigida em 11/12** (Vitor: *"pode
      corrigir a máscara da senha do Wi-Fi"*; `migrations/2026-12-11_senha_do_wifi_escondida.sql`; §5,
      `mascarar_credenciais`). O banco foi às 14h40, o `webhook-whatsapp-v2` v17 às 15h25 e a
      `isabela-atendimento` v15 às 15h30. A regra de antes trocava só a palavra seguinte a "senha": em
      *"A senha do Wi-Fi é: XXXX"* saía *"A senha \*\*\* Wi-Fi é: XXXX"*, e a senha ficava gravada e ia
      para a IA. Duas mensagens guardadas tinham senha e foram escondidas, anotadas em
      `mensagem_mascarada`: a do Wi-Fi que o cliente do 4875 mandou em 07/12 (vista no replay da
      escada) e *"A senha é padrão: XXXX"*, que a equipe mandou no grupo do 4582 em 13/08. Antes de
      gravar:
      - 60 frases de teste: a regra nova acertou as 60, a de antes, 39;
      - 3.000 frases geradas: o banco e as duas funções escondem igual em todas;
      - simulado em produção: das 242 mensagens com "senha", só essas 2 mudam, e nenhuma senha já
        escondida volta a aparecer;
      - o teste das funções (64 conferências) passou, e a primeira mensagem de cliente na v17 (15h26)
        foi classificada pela IA sem erro.

      Duas mudanças foram junto. O webhook passou a mandar à IA o texto já mascarado: até a v16, a
      classificação recebia a mensagem crua, com a senha. E o e-mail no JavaScript ficou limitado a 64
      letras antes do @ (armadilha 60). Fica de fora:
      - a senha mandada numa mensagem sem a palavra "senha" (só *"Casa1234"*, depois de a equipe pedir);
      - a palavra depois de "senha" pode ser escondida sem ser senha (*"senha CPFL"*), como antes;
      - o `nps-resposta` manda à IA a resposta inteira da pesquisa;
      - o `grupo_posvenda_mensagens.payload` e a `aprovacao_grupo_resposta` guardam o corpo que a Z-API
        mandou, sem máscara. Em 11/12 nenhuma das duas tinha senha.

      **Conferido de novo em 15/12** (o Vitor repetiu o pedido). Desde a correção, 14 mensagens falavam de
      senha, Wi-Fi ou rede, e nenhuma tinha senha sem máscara. A que parecia (4970, *"Vou ter que mudar a
      senha ..."*) era *"primeiro"*. Das 15 frases de teste, só *"a senha do modem é ..."* passou, porque a
      regra não trata "modem" como Wi-Fi (trata wi-fi, wifi, internet, rede e roteador).

      **Corrigido em 15/12** (Vitor: *"Pode fazer suas recomendações"*;
      `migrations/2026-12-15_senha_do_modem_escondida.sql`). O banco foi às 12h32; o `webhook-whatsapp-v2` v19, às
      12h39; e a `isabela-atendimento` v18, às 12h43. O que mudou:
      - o modem entrou na lista do Wi-Fi;
      - as palavras de onde a senha fica (atrás, embaixo, debaixo, dentro, escrita, anotada, colada, impressa)
        entraram nas palavras comuns. Antes, *"a senha do wifi fica atrás do roteador"* escondia o "atrás".

      Como foi conferido:
      - simulado antes de gravar, nenhuma mensagem gravada muda (nenhuma cita a senha do modem);
      - o banco e as duas funções escondem igual nas 65.824 frases de teste, bloco por bloco;
      - os testes da escada (24, 12 e 15) e o do webhook passaram;
      - nas duas funções, o que foi enviado é igual ao repositório, o token errado leva 403, e o modo simulado
        respondeu normal.

      Fica de fora *"a senha do modem e do wifi é X"*: o "e" é lido como separador, como já era na do Wi-Fi.

      **Mudou de novo na noite de 15/12**, quando a pergunta do agendamento passou a pedir a senha: depois de
      "Senha:", a linha inteira; numa conversa de Wi-Fi, *"senha X"* sem "é" esconde o X de 8 letras ou mais; a nossa
      mensagem automática fica como saiu (§4, "O Wi-Fi com a rede e a senha"). O `esquema/funcoes/mascara_credencial.sql`
      foi atualizado junto, e o `conferir_saude_base.sql`, que tinha ficado para trás desde a tarde de 15/12 (a
      conferência do acesso do instalador ao Wi-Fi).
- [ ] **Agente SDR na OpenAI: confirmar onde ele roda** (10/12). A pesquisa de 10/12 achou que a OpenAI
      desligou a Assistants API em 26/08/2026 e o construtor de agentes (Agent Builder) em 30/11/2026.
      A planilha "BASE ATENDIMENTOS IA" foi atualizada em 10/12 às 20h06, então o SDR continua rodando:
      ou não dependia desses produtos, ou já foi migrado. Não temos acesso à conta da OpenAI daqui; quem
      montou o SDR confirma. A única chave da OpenAI do nosso sistema é a da transcrição dos áudios.
- [ ] **Feriados de Araçatuba na tabela** (07/12). O 08/12 estava como feriado por engano e foi
      desativado (§4). Falta decidir o aniversário da cidade, **02/12**, que é o feriado municipal
      nas listas do TJSP e da CETESB e não está na tabela: em 02/12/2026 a equipe trabalhou. Se for
      folga, entra 02/12/2027. A tabela também trata Carnaval e Quarta-feira de Cinzas como
      feriado inteiro (são ponto facultativo): a escada da Isabela não conta esses dias.
      Desde 07/12 isso pesa mais, porque **feriado da tabela segura a régua e os avisos de dia
      útil** (§6): em 2027, o Carnaval (08 e 09/02) e a Cinzas (10/02) ficariam sem régua. A
      conferência das 7h30 avisa cada feriado de dia útil 3 dias antes. Conferido em 07/12: os
      feriados ativos de dez/2026 a dez/2027 batem com o calendário nacional, o 09/07 de SP e a
      Páscoa de 2027 (28/03).
- [x] ~~**Erro da IA na escada não avisa ninguém**~~ (armadilha 57). **Avisa desde 12/12** (Vitor:
      *"Sim"*; §4, a escada): a IA falhando há 45 minutos num grupo, a pós-venda recebe no grupo *"Não
      consigo ler a conversa de um grupo"*, no expediente, uma vez a cada 24 h. Falta ver o primeiro de
      verdade (`select * from atendimento_falha_ia`).
- [x] ~~**As funções que falam com a Z-API sem o `avisar_equipe.ts` ainda devolvem o erro cru**~~ **Feito
      em 12/12** (Vitor: *"Sim"*). As 19 ganharam o `sem_segredo.ts` e foram publicadas de 20h43 às 22h08
      (§4, "Quem recebe o quê"). Numa falha de rede, o erro do `fetch` trazia a URL com o id da instância e o
      token: ia para o `net._http_response` (as chamadas pelo cron) ou, no `notificar-grupo`, para a resposta
      que volta para a tela. Falta ver uma falha de rede de verdade passar limpa.
- [x] **A rodada das 10h20 de 16/12, depois da correção da queda** (15/12, armadilha 65). Conferir que não
      sai aviso de geração baixa para usina que voltou da falta de internet (`regua_contatos`, modelo
      `geracao_baixa`, criado em 16/12). Quando voltarem, as que estavam sem internet em 15/12 são o teste:
      JACIR (4143), SANDRA (4739), Patrick (4872), JORGE NAKAZA (4846, desde 14/12) e LUCINEI (4201).
      Simulada às 12h50 de 15/12 com o código novo, a rodada não escreveria nenhum aviso. O plural *"4 mensagems"*
      do aviso das 10h20 foi corrigido no `mensagens-usina-auto` v12, às 12h50 de 15/12. Na mesma passada, a
      cobrança das fotos à equipe (`cobranca-fotos` v7, às 12h51) passou a dizer *"Falta 1 item obrigatório"* e
      *"Faltam 3 itens obrigatórios"*; antes era *"Faltam 1 item"* e *"3 items"*. Nas duas funções, o que foi
      enviado é igual ao repositório, e o token errado leva 403. A cobrança das fotos não tem modo simulado: a
      primeira de verdade é a das 8h de 16/12.
      **Conferido em 17/12:** nenhum aviso de geração baixa foi escrito em 16/12 nem em 17/12 (a rodada das 10h20 de
      17/12 pulou 9). O JORGE NAKAZA (4846) voltou às 9h45 de 17/12 e não ganhou aviso; JACIR, SANDRA, Patrick e
      LUCINEI seguem sem internet. A cobrança das fotos das 8h de 17/12 mandou 1 aviso.
- [ ] **A data de instalação leva à Execução: ver a primeira semana** (no ar às 12h58 de 15/12, #99; §4, "A data de
      instalação leva a obra para a Execução"). Conferir:
      - pelas cópias que voltam dos grupos (`mensagens_recebidas`, `Sistema/Polaris`, *"sua obra entrou na etapa
        Execução da Obra"*), quantas obras receberam a mensagem única;
      - se alguma recebeu no mesmo dia também a da etapa 6 (*"está em andamento no seu imóvel"*) ou o agendamento de
        antes;
      - obra da trilha padrão com a data marcada depois das 12h58 que ficou fora da Execução sem a trava da compra:
        foi salva numa aba aberta antes da publicação.

      Até as 13h01 de 15/12 ninguém tinha usado: nenhuma mudança de etapa nem envio do painel desde a publicação.
- [ ] **Wi-Fi: ver as primeiras respostas** (15/12; §4, "A rede Wi-Fi da obra"). As 8 obras perguntadas às 17h35 e
      as agendadas daqui em diante. Conferir em `obra_wifi` e `obra_wifi_hist`:
      - o que a IA leu (o nome, a situação, o aviso da senha, a explicação);
      - se alguma resposta ficou sem leitura (a resposta da `wifi-resposta` em `net._http_response`);
      - se a escada deixou de contar a resposta (`metodo = 'wifi'`);
      - o que o instalador marcou no «Conectou?».

      A 4950 instala em 17/12, e a véspera dela, às 9h de 16/12, é a primeira com o Wi-Fi. Até as 18h15 de 15/12,
      três das 8 responderam (§4): a 4944 vai criar a rede nova, a 5172 está com a rede conferida e a 5160 espera a
      equipe conferir o nome mandado (o aviso foi ao grupo do pós-venda às 18h13). A primeira leitura em dúvida de
      verdade pela v5 (sem reprocessar) ainda não aconteceu: conferir se a confiança de 4 a 6 vai para a equipe e se
      a de 7 para cima continua saindo sozinha.

      **Desde a noite de 15/12, quem conduz é a pós-venda** (§4, "O Wi-Fi com a rede e a senha"). Conferir:
      - a primeira resposta com a senha (`obra_wifi.senha_recebida_em`) e o aviso `recebido` no grupo do pós-venda;
      - a primeira marca de conferência no card (`confirmado_em`);
      - a véspera da 4950 (9h de 16/12), que deve pedir *"confirme aqui o nome da rede e a senha"*;
      - se a cópia do aviso no grupo do pós-venda sai sem nenhum "\*\*\*" (armadilha 67).

      Às 22h45 de 15/12, as 8 estavam com a pergunta aberta e nenhuma tinha a conferência da pós-venda:
      - a 3605 (instalação em 06/01) mandou só a rede, que não serve na Growatt por causa do hífen: falta a pós-venda
        conversar com o cliente;
      - a 5172 tem a rede que serve, e falta a senha;
      - a 4944 tem a rede de 5 GHz, e o cliente ia criar outra;
      - a 5160 espera alguém conferir o nome que mandou;
      - a 4950, a 5044, a 5147 e a 5146 não responderam.

      As 8 receberam às 17h35 a pergunta de antes (só o nome) e não foram perguntadas de novo: a véspera pede a rede e
      a senha enquanto a pós-venda não conferiu.

      **Às 7h00 de 16/12 o Juliano (5147) respondeu:** a rede tem acento e hífen e não serve na Growatt, e os dois
      textos que vieram depois não têm a palavra "senha" (o sistema não registrou senha). A pós-venda recebeu o aviso,
      e o segundo aviso, que desmentia o primeiro, levou ao aviso único (§4, "Um aviso só por resposta do Wi-Fi").
      Falta a pós-venda conversar com ele. A primeira rodada de verdade da v8 é a próxima resposta de cliente:
      conferir no registro da função (`wifi-resposta rodada`) e no grupo do pós-venda que saiu um aviso só.

      **Das 8h24 às 8h52 de 16/12 a Lívia pediu a senha à mão** na 3605, na 5147, na 5172 e na 5044 (a pergunta de
      17h35 pedia só o nome). A 3605 mandou a senha sozinha às 08h33, e ela foi escondida à mão; a 5044 mandou às 09h22,
      e a regra nova escondeu sozinha e avisou a pós-venda uma vez (§4, "A senha mandada sozinha"). Ainda sem o pedido
      da senha: 5146, 5160 e 4944 (a véspera de cada uma pede a rede e a senha). Conferir a resposta da 5147 e da 5172:
      a senha solta tem de sair escondida (`mensagem_mascarada`, motivo "senha mandada sozinha").

      **Conferido às 11h de 16/12:**
      - a senha veio da 5172 (Mario, 09h45, sozinha depois da rede, escondida pela regra nova), da 5146 (Eva, a rede às
        10h40 e a senha às 10h55, depois do pedido da Lívia) e da 5044 (sem o nome da rede: falta pedir);
      - cada resposta deu um aviso só no grupo do pós-venda, uns 30 s depois da última mensagem do cliente. O registro da
        função tem as leituras do meio como `adiado` ou `nada`, e o Vitor, que está no grupo, não recebeu cópia no
        privado (`pulou: está no grupo do pós-venda`);
      - o Juliano (5147) mandou 18 mensagens das 10h22 às 11h07, conversando com a Lívia sobre onde fica o roteador, e
        deu um aviso só (11h01). A senha ainda não veio;
      - nenhuma mensagem foi escondida por engano: as quatro senhas soltas tinham o pedido da equipe ou o "Senha" logo
        antes;
      - ninguém marcou a conferência no card (`confirmado_em`) até então.

      **Conferido às 11h de 17/12:**
      - das 10 obras com Wi-Fi, 4 mandaram a senha, 1 tem a conferência da pós-venda marcada no card e 1 tem a resposta
        do instalador;
      - a resposta do instalador é a da 5049 (Celia), instalada em 15/12 sem a pergunta: *Não conectou* (16/12, 07h35),
        com o motivo escrito à mão, um problema no app da Growatt. A cliente escreveu às 08h43 de 17/12, e às 11h a
        escada avisou que ninguém tinha respondido;
      - a 5160 instala hoje (17/12) sem a rede e a senha conferidas, e a lista das 8h a pôs em primeiro (*"não mandou a
        rede nem a senha"*). O instalador ainda não respondeu o «Conectou?»;
      - a 4944 instala amanhã (18/12) com uma rede que não serve na Growatt (tem um ponto) e sem a senha. A véspera saiu
        às 9h, curta, e reabriu a pergunta;
      - a 4950 passou para 08/01 a 13/01/2027.
- [ ] **Mensagens mais curtas e o Wi-Fi no agendamento: aprovadas em 15/12, metade no ar** (pedido de 15/12:
      *"a maioria das vezes os clientes acabam nem lendo a mensagem ... mensagens mais diretas e mais simples e
      autodidáticas"*, e perguntar no agendamento pelo Wi-Fi, porque nome com caractere especial faz a obra ser
      remarcada). Proposta em https://claude.ai/artifact/Q26oE7UM8HuF6iUgd6hRjC; Vitor: *"pode fazer todas as
      recomendações"*. **No ar** (§4, "A rede Wi-Fi da obra"): as regras (1) no agendamento, na remarcação e na
      véspera; a pergunta do Wi-Fi conferida pela marca (3); o «Conectou o Wi-Fi?» do instalador (5). A explicação
      automática (4) foi desfeita na mesma noite, a pedido do Vitor: a pergunta passou a pedir a rede e a senha, e quem
      conversa com o cliente é a pós-venda (§4, "O Wi-Fi com a rede e a senha"). O relatório da instalação, de 11
      mensagens para 5, foi ao ar às 08h13 de 16/12 (§4, "O relatório da instalação em 5 mensagens"). **Falta**, na
      ordem aprovada (2):
      - ~~a mensagem de etapa curta, com a notícia na primeira linha~~: o banco em 16/12 e o painel às 18h06 de
        16/12, #112 (§4, "A mensagem de etapa é curta");
      - ~~os pedidos da conta de 30 e 150 dias e a revisão de 6 meses~~: no ar às 16h12 de 16/12, com *AGENDAR* e
        *VALOR* no lugar do *1* e do *2* (§4, "Régua: calendário × evento");
      - ~~o número do mês na primeira linha do resumo~~: no ar às 16h19 de 16/12; o primeiro é o de dezembro, em
        05/01 (§4, "Resumo mensal por cliente");
      - a indicação, que espera a conversa do R$ 300.

      A (6) foi feita em 16/12: o «lido» da Z-API é guardado até 30/12 (§4, "O aviso de «lido» da Z-API"), e a enquete
      foi testada no grupo do pós-venda, com os votos chegando ao sistema (§4, "A enquete da Z-API"). Falta a (7),
      o Vitor desligar no SolarView a automação de fora dos 6 meses (item acima). Os números da proposta
      (mensagens de 15/10 a 13/12):
      - do contrato à usina ligada, o cliente recebe de 5 a 13 textos e mais 8 fotos, cerca de 3.150 caracteres em 29
        dias (mediana de 8 obras com contrato desde 16/10);
      - a mensagem de etapa começa por `Olá *${o.cliente}*! 👋`: o nome completo do cadastro, em maiúsculas em 37 de 57
        obras recentes, e a notícia só na terceira linha;
      - o sistema não sabe quando o cliente lê. Escreveram no grupo em 24 h: o pedido da conta de 75 dias (288
        caracteres, o pedido na 1ª linha) 82%, o agendamento 79%, a véspera 73%, a mensagem de etapa 54%, a revisão de
        6 meses (989) 29%, a indicação de 45 dias 21%, o resumo do mês 19% e a indicação de 90 dias, 0 de 13;
      - a foto da conta em até 3 dias: 10 de 17 no pedido de 75 dias, 7 de 21 no de 150 (328 caracteres, o pedido no 2º
        parágrafo) e 6 de 20 no de 30 (584, com 4 tópicos). Não é um teste, mas aponta para o pedido na 1ª linha;
      - entre o aviso de agendamento e a instalação passam 7 dias (mediana de 34 obras): dá tempo de acertar a rede.

      **O Wi-Fi.** Ninguém falou de nome de rede nos grupos de cliente em 2 meses (isso se resolve no grupo da equipe e
      por telefone, que o sistema não grava), então não dá para contar as remarcações. Nos grupos aparecem as voltas:
      4582, 4875, 4916 e 4767. As seis marcas que instalamos só conectam em 2,4 GHz. Só a Growatt e a Hoymiles publicam
      regra para o nome (só letras e números, e a Growatt sem espaço); a Solis proíbe `< . , ! ? @ # $ % " ' - _ >` na
      senha; a GoodWe pede sinal de −60 dBm ou melhor e a Sungrow, −70; a Growatt não aceita um nome só para 2,4 e 5
      GHz. A Huawei (64 das 105 obras de marca legível fechadas desde dez/2025) não publica regra de caracteres. As
      fontes estão na página.

      **A Z-API** manda enquete só em grupo (`send-poll`) e avisa o voto no webhook (`pollVote`; quem votou pode vir
      como `@lid`). Botão e lista não servem: a própria Z-API diz que a lista não funciona mais em grupo. O aviso de
      status (`update-webhook-message-status`) traz o «lido», mas em grupo não diz quem leu. O nosso webhook não lê nem
      o voto nem o status. (Corrigido em 16/12: o «lido» de grupo vem com o LID de quem leu, um por pessoa; §4, "O aviso
      de «lido» da Z-API".)

      As 7 decisões: (1) as regras: a notícia ou o pedido na 1ª linha, um pedido por mensagem, até uns 300 caracteres
      fora o link; (2) a ordem: agendamento com o Wi-Fi e a véspera, mensagem de etapa, pedidos da conta de 30 e 150
      dias, revisão de 6 meses, relatório da instalação (de 11 mensagens para 5) e o número na 1ª linha do resumo do
      mês, com a indicação na conversa do R$ 300; (3) pedir o nome da rede em texto e conferir pela marca do inversor
      (ou a regra mais rígida para todas); (4) a explicação do nome que não serve sai sozinha (exceção à regra 3.5) ou
      pela aprovação no grupo; (5) o item «Conectou o Wi-Fi? Sim / Não, e por quê» no checklist; (6) guardar o «lido»
      da Z-API por 2 semanas e testar a enquete num grupo de teste; (7) desligar a automação de fora dos 6 meses.
      ⚠️ «Responda 1 ou 2» não pode sair nos 10 dias depois da pesquisa de satisfação: ali o `nps-resposta` lê um
      número sozinho como nota.

- [x] **Trabalho de 16/12** (lista mandada ao Vitor na noite de 15/12; ele: *"se tiver alguma recomendação sua já
      pode realizar sem eu precisar aprovação"*). Na ordem, as telas só depois das 18h:
      1. às 10h50, a conferência da manhã: a cobrança das fotos das 8h, a lista das 8h, a véspera da 4950 às 9h, a
         geração baixa das 10h20 e o aviso das 10h40 (está marcada com `send_later`);
      2. ~~a mensagem de etapa curta, com a notícia na primeira linha e o primeiro nome (`buildWA` do painel)~~: o
         banco às 15h55 e o painel às 18h06, #112 (§4, "A mensagem de etapa é curta"). Na mesma publicação foi a
         correção do aviso *"o cliente já recebeu o aviso desta vistoria em ..."* (armadilha 71);
      3. ~~os pedidos da conta de 30 e 150 dias e a revisão de 6 meses, com o pedido na primeira linha (`regua_modelos`),
         simulados contra as mensagens que esperam na fila~~: no ar às 16h12 (§4, "Régua: calendário × evento");
      4. ~~o relatório da instalação, de 11 mensagens para 5 (`foto-obra`)~~: **no ar às 08h13** (`foto-obra` v20; §4);
      5. ~~o número do mês na primeira linha do resumo do mês (o próximo sai em 05/01), conferido nos 73 textos de
         novembro~~: no ar às 16h19, conferido nos 72 clientes de novembro (§4, "Resumo mensal por cliente");
      6. ~~o «lido» da Z-API guardado por 2 semanas~~: ligado às 16h27, guarda até 30/12 (§4, "O aviso de «lido» da
         Z-API"). A enquete foi testada às 17h14 no grupo do pós-venda, e os votos chegaram (§4, "A enquete da Z-API");
      7. ~~o aviso de espaço do Storage na conferência das 7h30 e o login dizendo "sistema fora do ar" quando o erro não
         é a senha~~: o aviso no ar às 16h33, e o login às 18h06, com o painel (armadilha 50);
      8. ~~a ferramenta de planos da Isabela~~ (*"quanto custa o plano completo para 20 placas?"* subia para o modelo
         caro porque não havia ferramenta): **o banco no ar às 16h47** (`migrations/2026-12-16_isabela_planos_banco.sql`),
         com uma correção às 16h59 (`..._isabela_planos_correcao.sql`: sem `obra_id` a função quebrava, porque
         citava um campo da obra que não tinha sido lida). A `isabela_t_planos` devolve a tabela, o adicional por
         endereço e o Completo para o porte (20 placas: R$ 790/ano ou R$ 74,90/mês; 2 endereços: R$ 990; acima de
         125: sob consulta) e, com `obra_id`, o contrato de agora e a frase do plano. Conferido pela porta da
         Isabela (`isabela_ferramenta('planos', ...)`). O `{plano_frase}` do `regua_texto` saiu igual nas 137
         obras, e as 334 mensagens da fila, também. **A edge function foi às 20h19** (`isabela-grupo` v10), com a
         prova antes (24 de 24) e depois (25 de 25; §4, "A Isabela treinável").

      Tudo da lista foi ao ar em 16/12. Na mesma noite, fora da lista, a enquete do brinde e do Google (§4, "O brinde e o
      Google por enquete").
      Fechado em 17/12: tudo da lista foi ao ar.
- [x] ~~**Ler o voto da enquete nos grupos de cliente**~~ **Feito na noite de 16/12**, junto com a enquete do brinde e do
      Google (Vitor: *"Todas as ações estão aprovadas"*): o webhook v22 lê o voto e a cópia, e o voto fica fora da escada
      (§4, "O brinde e o Google por enquete"). Uma enquete na régua (a revisão de 6 meses, no lugar do *AGENDAR* ou
      *VALOR*) depende do texto aprovado pelo Vitor.
- [ ] **Enquete do brinde e do Google: ver a primeira de verdade** (ligada às 21h08 de 16/12; §4, "O brinde e o Google por
      enquete"). No próximo convite automático ou clique no "⭐ Cobrar no grupo":
      - em `enquete`, a linha com o id da Z-API e a `copia_em` preenchida (a cópia voltou do grupo);
      - no grupo do cliente, a enquete embaixo do pedido; se a resposta da `nps-google-fila` trouxer `sem_enquete`, a
        Z-API recusou a enquete;
      - no primeiro voto, em `enquete_voto`, o `efeito`, a `confirmado_em` (a confirmação em cima da enquete, que já
        funcionou no teste do grupo do pós-venda) e a `avisado_em` (o aviso no grupo do pós-venda);
      - que a equipe conferiu no Google antes de entregar o brinde.

      **A primeira de verdade, 17/12:** a do Humberto Keller (4970), pelo convite automático depois da nota 10. A
      `enquete` tem o id da Z-API e a cópia (10h28), a fila respondeu `enviados: 1` sem `sem_enquete`, e o voto de 10h45
      tem o `efeito` (brinde, voucher e `avaliou_origem = 'enquete'`), a confirmação e o aviso (§4). Falta só a equipe
      conferir no Google antes de entregar o copo.
- [ ] **A mensagem de etapa curta: ver a primeira de verdade** (no ar às 18h06 de 16/12, #112; §4, "A mensagem de etapa
      é curta"). Até as 11h de 17/12 nenhuma obra tinha mudado de etapa desde a publicação, e nada tinha saído pelo painel
      (`envios_grupo` vazio): a primeira ainda não aconteceu, e nenhuma aba velha mandou o texto de antes. Conferir a
      cópia (`Sistema/Polaris`) da próxima: a notícia na primeira linha, com o primeiro nome.
      **A primeira de verdade foi a da ativação do Wilson Neves (5034), às 16h06 de 17/12** (o texto da etapa 8), e a cópia voltou do grupo 6 s depois. As remarcações da 5172 e da 3605 (17h31 e 17h49) saíram no texto curto. As das etapas 0 a 5 (`msg_curta`) ainda não saíram.
- [ ] **O «lido» da Z-API: analisar e desligar em 30/12** (ligado às 16h27 de 16/12; §4, "O aviso de «lido» da Z-API").
      A gravação para sozinha às 16h27 de 30/12, mas o webhook de status continua apontado para a `zapi-status` até
      alguém chamar `{acao: 'desligar'}`. Em grupo vem «lido», um por pessoa, com o LID de quem leu (16/12). Na análise:
      - trocar cada LID pelo telefone, pela lista de membros de cada grupo, e separar o cliente da equipe;
      - por tipo de mensagem, quantas o cliente leu e em quanto tempo, contra quantos clientes escreveram em 24 h (as
        contas da proposta).

      Está marcado com `send_later` para as 16h40 de 30/12.
- [ ] **Avisos do grupo do pós-venda: ver a primeira semana** (no ar em 16/12; §4, "Os avisos do grupo do pós-venda,
      mais curtos"). Conferir em `grupo_posvenda_mensagens`:
      - a lista das 8h de 17/12 (a primeira de verdade) e a primeira lista da semana, em 21/12: se a Lívia acha os
        nomes e se a da semana não ficou longa demais (em 16/12 seriam 22 do Google, 8 brindes e 13 da pesquisa);
      - o primeiro aviso de cliente esperando no formato novo. A sugestão de resposta saiu de vez às 11h05 de 16/12
        (`atendimento_sugestao_ativa = 0`), a pedido do Vitor; para voltar, a chave em 1;
      - que a régua das 17h fica quieta com tudo certo, e que o aviso das obras sem usina não sai de novo enquanto a
        lista não mudar.

      **A primeira manhã, 17/12:**
      - a lista das 8h saiu às 08h00 com 15 linhas e 908 caracteres, todos os nomes, sem "e mais" e com menção: 2
        instalações sem o Wi-Fi conferido, 4 usinas sem internet (com quantos avisos cada uma teve) e uma linha com o
        que vem na segunda (5 sem dado, 2 instáveis, 21 sem Google, 9 brindes, 13 sem pesquisa, 6 sem aniversário);
      - a conferência das 7h30 saiu sem menção e com o 🆕 em cima (28 fichas com parcelas que não fecham). O espaço
        está longe do alerta: 2,21 GB de arquivos (de 100) e 0,22 GB de banco (de 8);
      - o aviso das obras sem usina não saiu (a lista de 4 não mudou), e a régua das 11h saiu sem menção (5 às 17h);
      - os primeiros avisos de cliente esperando no formato novo saíram às 09h15 (dois), 10h00 e 11h00, de 6 a 7 linhas,
        com menção. Um deles é de quem escreve no privado da Isabela desde 10/12 sem resposta.

      **Na noite de 18/12, mais três:**
      - o aviso do Wi-Fi (`wifi_texto_equipe`, `migrations/2026-12-18_wifi_aviso_mais_curto.sql`): a senha e a regra da marca
        numa linha, e no fim *"👉 Converse com o cliente e marque no card (📶 Rede Wi-Fi do local) quando conferir a rede e a
        senha."* A linha longa de antes se repetia em todo aviso. Simulado nas 10 obras com Wi-Fi: 5 linhas, uns 90
        caracteres a menos, os outros tipos iguais e nada muda na máscara (armadilha 67);
      - o resumo do mês (`resumo-mensal` v6): o nome com o contrato (*"Maria Teresinha #4950"*) e a lista inteira (cortava em
        15 e virava *"N clientes"*);
      - a autoleitura (`autoleitura-aviso` v7): *"📷 Autoleitura: 1 lembrete enviado ao cliente (a leitura é hoje)"* ou
        *"(véspera da leitura)"*, com acento e sem a assinatura. A véspera não diz "amanhã": a leitura de segunda tem o
        lembrete na sexta.

      As duas funções foram conferidas contra o repositório, levam 403 com token errado e rodaram no modo simular.

      ⚠️ **Os "3 casos" de aviso depois da resposta não se sustentam** (conferido na noite de 18/12): dos 37 avisos de cliente
      esperando de 10/12 a 18/12, em nenhum a equipe tinha respondido antes. As mensagens "da equipe" no meio eram
      automáticas (o aviso da noite, o resumo, a mensagem de etapa). A 4791 era uma pergunta de 04/12 sem resposta, que o
      modelo novo passou a ver em 11/12. Na 5160, em 14/12, a cliente escreveu às 09h29, depois das automáticas. A 5044 não
      teve aviso. Achado no caminho: em 90 dias, 2 mensagens da equipe chegaram sem o telefone, só com o LID (armadilha 54), e
      foram gravadas como de cliente. É raro, e fica anotado.
- [ ] **Avaliação no Google: ver as primeiras respostas ao pedido curto** (no ar em 16/12; §4, "NPS e avaliação no
      Google"). Quando um cliente escrever no grupo que avaliou (ou qual brinde quer):
      - se a equipe respondeu e registrou na ficha a avaliação (`nps.avaliou_google_em`) e o brinde (`nps.brinde`);
      - se, sem resposta, a escada avisou (`atendimento_espera` com o parecer "precisa de resposta"). Se a triagem disser
        que não precisava, ensine pelo "Precisava responder" de Automações › Isabela, nas descartadas
        (`atendimento_exemplo`).

      Os 14 pedidos das 10h45 de 16/12 saíram ainda no texto longo. A conferência de quem avaliou continua sendo à mão:
      o Google não avisa o sistema.

- [ ] **Central do pós-venda: protótipo esperando o OK do Vitor** (18/12, https://claude.ai/artifact/FwrE1qyuRogSKGxmC4Rggt,
      privado). Ele junta:
      - o dia por quem resolve;
      - as usinas em 30 dias, com «dados N de 30» ao lado do %;
      - a conferência das 7h30 item por item, com o dono, e o que é conhecido em silêncio.

      Achados do levantamento:
      - o SolarView disse «não injetando» na Maria #4916 em 14, 15 e 17/12 e na manhã de 18/12, com geração zero, e
        nenhuma regra avisa (só «datalogger offline» e «operando» têm regra);
      - 8 usinas caíram juntas em 25/11 (temporal), e 5 delas voltaram juntas na leitura das 8h45 de 13/12 (com a Solange,
        sem internet desde outubro): causa comum, não o roteador de cada cliente;
      - dos 6 pontos da conferência de 18/12, nenhum é para a pós-venda resolver: 1 pede alguém (14 fichas: 13 sem km e 1
        sem o valor) e 5 se repetem todo dia por motivo conhecido (o extrato parado desde 06/10, o que o Vitor mandou
        desconsiderar e a fazenda do Júnior sem API).
- [ ] **Aviso aos clientes sobre a conta de 2027 (Fio B de 75% e ECR): esperando o Vitor aprovar os textos** (17/12). O Vitor trouxe um
      plano de disparo, com uma página para o cliente e um manual interno (artifacts privados), e pediu análise antes de
      mandar. Nada foi mandado. O que se confirmou na web:
      - o ECR é da Lei 15.269/2025 (art. 7º, que muda o art. 13 da Lei 10.438) e entra na conta pela REN 1.176/2026;
      - o fator da GD em 2027 é 52,9%, aprovado com o orçamento da CDE em 16/12, e é revisto a cada 3 meses;
      - a GD I fica fora em distribuidora com mercado de 700 GWh/ano ou mais;
      - de janeiro a junho, a distribuidora pode só diminuir o desconto, com uma mensagem na conta;
      - o crédito guardado não paga o encargo.

      Pela tarifa da CPFL, cada kWh compensado perde R$ 0,20 (R$ 0,03 do degrau do Fio B e R$ 0,17 do ECR), e a economia
      cai de 15% a 21%. Para quem zera a conta, ela sobe de 40% a 70%, e não os 20 a 30% do texto.

      O que a análise recomendou:
      - corrigir os números e as frases do texto e da página;
      - publicar a página no site da Polaris;
      - mandar às 90 obras GD II da trilha padrão em 06 e 07/01, às 9h30, metade em cada dia;
      - falar à parte com ATA, Júnior, Tays, Fatima e Bruno, e deixar fora as 22 obras em andamento.

      ⚠️ **`economia_por_kwh` por período, até 02/02:** com as regras de 2027, o valor cai de R$ 0,80 para uns R$ 0,66.
      Um valor só para todos os meses encolheria o acumulado de todos de uma vez, ou deixaria o resumo de janeiro (05/02)
      com uns 20% a mais de economia.

      ⚠️ **Tarifa Hora Certa (11/12):** projeto novo de GD que entrar a partir de uns 05/04/2027 vai direto para a tarifa
      por horário, sem tarifa plana (90 dias depois de a resolução sair no Diário Oficial).

      **As decisões do Vitor (tarde de 17/12):** vai para todos os clientes, inclusive as obras em andamento (*"mesmo o de
      novembro"*), e para a Tays; a ATA recebe *"referente ao segundo projeto"* (só o sistema de 07/2026 entra na regra
      nova; o de 2021 da academia e o da casa do Renato ficam na antiga); o Júnior não recebe; começa em 28/12. Com isso:
      - 114 grupos: o texto padrão a 90 clientes ligados (4 empresas sem "chamar de" recebem a versão sem nome), um texto
        à Tays (o crédito do rancho vai para o açougue), um à ATA e um às 22 obras em andamento (18 vendidas desde novembro);
      - de fora: o Júnior (posto, eletroposto e fazenda), o Renato Watanabe e o João Rillo (saíram das mensagens), e a
        Fatima (3067) e o Bruno (3655) até o Vitor dizer: são clientes de manutenção, sem a data dos sistemas, e se forem
        de antes de 2023 o texto estaria errado para eles;
      - proposta: 57 grupos em 28/12 e 57 em 29/12, às 9h30, por um envio próprio (como o do resumo do mês, 10 s entre
        uma mensagem e outra), simulado em 23/12; a página no site (`conta-2027.html`) depois das 18h, até 22/12; e as 19
        mensagens de indicação e de revisão da régua que cairiam de 28/12 a 08/01 seguradas até 11/01, para quem recebe.

      Os textos (uns 430 caracteres; o A do arquivo tinha 1.206), a página corrigida (com o visual e a calculadora dele) e o
      documento do disparo foram mandados ao Vitor como arquivo, sem publicar nada. A página e os textos não entram no
      repositório antes da aprovação: o site publica a `main`. A calculadora da página dele tinha um defeito: a linha
      "o que você já economiza" aparecia vazia sem a geração (`.rw{display:flex}` vencia o `hidden`), corrigido.
      Perguntas abertas: a Fatima e o Bruno; os dois que saíram das mensagens; se as propostas das obras em andamento já
      contavam com o ECR (sem ele, a economia real fica uns 15% abaixo da proposta); de onde vem o caso R$ 601 → 137 →
      213; e se a equipe responde de 28 a 30/12. Até 17/12 não havia liminar contra o ECR; conferir de novo na manhã de 28/12.

      ⚠️ **Vitor, 17/12: *"não realiza nada antes da minha confirmação dos disparos"*.** Nada do disparo acontece antes de
      ele confirmar: o envio não é montado, a simulação não roda e a régua não é segurada. A página foi ao site a pedido dele
      (abaixo).

      Às 13h07 de 17/12, a pedido do Vitor (*"Envia a mensagem no grupo do pos venda para verificar como que ficou"*), a
      mensagem padrão foi ao grupo do pós-venda com o nome dele, logo depois de um aviso de teste, pela
      `grupo-posvenda-postar`. As duas voltaram do grupo. Nessa hora o link ainda não abria, e as fotos da página no tamanho
      do celular foram mandadas a ele no chat. Na conferência das fotos, o valor de *"Quanto a energia usada de dia vale a
      mais"* da calculadora aparecia numa caixa verde, porque duas regras de estilo tinham o mesmo nome (`.ok`). A caixa de
      *"Você pode estar fora disso"* passou a se chamar `.fora`.

      **A página está no site desde as 13h12 de 17/12** (Vitor: *"Pode colocar a página no site"*; #114):
      https://obras.polarisenergiasolar.com/conta-2027.html. Não tem link em nenhum outro lugar do site. O site serviu o
      arquivo igual à `main`, byte a byte, às 13h14, com a sintaxe validada no arquivo publicado. O teste do Chromium contra o
      endereço de verdade passou: o logo e a fonte carregam, a calculadora dá R$ 75,94 e 377 kWh no exemplo, e não há rolagem
      lateral a 390 px. O botão "Chamar no WhatsApp" leva ao número da pós-venda (`contato_posvenda_whatsapp()`).

      **O disparo passou para 04/01/2027, uma segunda-feira** (Vitor, 17/12: *"vamos deixar as mensagem para o dia 04/01 de
      janeiro vai ser melhor mas antes vamos alinhar o site e a mensagem"*). A simulação, a régua segurada e a conferência de
      liminar contra o ECR, que estavam para 23/12 e 28/12, se refazem para a data nova. O resumo do mês de dezembro sai no dia
      seguinte, 05/01 às 9h.

      **No texto, o Vitor prefere o modelo completo, com tópicos** (o texto A do documento dele, com uns 1.250 caracteres), ao
      curto de 430: *"eu gostei desse modelo de mensagem"*. A versão proposta em 17/12 mantém a estrutura dele e corrige:
      - o link: o do claude.ai só abre com login; vai o do site;
      - *"a partir de fevereiro"* vira *"a partir de janeiro"*, e vale a conta **lida** em janeiro, não a que vence em
        fevereiro (o vencimento muda de cliente para cliente);
      - *"para todo mundo que tem geração própria"* vira *"para quem tem energia solar instalada de 2023 para cá"*;
      - *"não é cobrança da CPFL"* vira *"não é decisão da CPFL"*: o encargo aparece na conta da CPFL;
      - o degrau do Fio B está na lei desde 2022 (dizia 2023), e o ECR corta *"cerca de metade do desconto que ainda sobrava"*
        (dizia "parte"). Saiu o *"aprovado em dezembro"*: em dezembro saiu só o percentual de 2027;
      - o nome do cliente no *"Olá"* e a assinatura com o ☀️.

      Está escrito para 04/01 (*"Desde 1º de janeiro, valem duas mudanças"*). A página já dizia o mesmo, frase por frase, e não
      mudou. Os textos da Tays, da ATA, das obras em andamento e das empresas sem nome passam para o modelo novo depois que o
      Vitor aprovar este. Às 13h19 de 17/12 o texto novo foi ao grupo do pós-venda com o nome do Vitor, logo depois de um aviso
      de teste (Vitor: *"manda no grupo do pós-venda"*). As duas voltaram do grupo, e a cópia é igual ao texto, letra por letra.

      **Achou grande** (*"consegue me enviar outra versão dessa mensagem achei muit grande"*). A versão curta, com a mesma
      estrutura, tem uns 810 caracteres, contra 1.290. Ela não traz o *"Aqui é a Polaris Energia Solar"* (a assinatura já diz),
      a origem do degrau do Fio B nem o *"cerca de metade"* do ECR, que a página explica. Os dois títulos do meio viraram uma
      linha cada. Foi ao grupo do pós-venda às 13h22, também com o nome do Vitor e um aviso de teste antes, e voltou igual.
      Fica no rascunho (`modelo_curto.py`), fora do repositório, até ele aprovar.

      **O visual novo da página está no ar desde as 13h50 de 17/12** (#115). Pedido do Vitor: *"preciso de algo mais premium
      com excelencia para os cliente coloque algumas animações fonte melhores"*. O que mudou:
      - as fontes: títulos em Instrument Serif, com itálico nas palavras de destaque, e texto e números em Instrument Sans,
        as duas do Google Fonts (trocadas às 14h14, abaixo);
      - as cores: as do logo (azul-marinho, verde e amarelo), com fundo claro nas seções;
      - as animações: o sol nascendo atrás de painéis na abertura, o banco de energia alternando dia e noite, os números
        contando, a linha do tempo enchendo, o gráfico do dia desenhando e as perguntas abrindo. Um botão "Calcular a minha
        conta" acompanha a leitura. Com movimento reduzido no celular, tudo aparecia parado até as 14h14 (abaixo);
      - o gráfico é uma ilustração e diz isso na própria figura. As três cores passaram no validador de daltonismo e
        contraste do guia de gráficos;
      - o conteúdo é o mesmo, com uma comparação nova, tirada da mesma conta da calculadora: o kWh que volta da rede em
        crédito economiza cerca de R$ 0,73 até dezembro e R$ 0,53 em 2027, e o usado na hora do sol, R$ 0,97 (a tarifa
        cheia).

      O site serviu a página igual à `main` às 13h50, com a sintaxe validada no arquivo publicado. O teste do Chromium contra
      o site passou: as fontes e os logos carregam, todas as entradas aparecem ao rolar, a calculadora dá os mesmos números e
      não há rolagem lateral. Ao Vitor foram um vídeo de 1 minuto rolando a página no celular e as fotos. ⚠️ Duas classes de
      estilo com o mesmo nome já tinham estragado a calculadora (`.ok` e `.dica`): antes de criar uma classe, procure o nome
      no arquivo.

      **Fontes novas e animações no celular desde as 14h14 de 17/12** (#116). O Vitor não gostou da fonte (*"eu acho bonita
      aquela da netflix ou algo semelhante"*) e escolheu, entre 5 opções aplicadas na própria página, a 3: títulos em Bebas
      Neue (letras altas e estreitas, em maiúsculas, estilo pôster) e texto e números em Montserrat. A fonte da Netflix é
      própria e não é livre; as cinco opções eram parecidas e gratuitas, do Google Fonts. O conteúdo e a calculadora não
      mudaram.

      ⚠️ **No celular dele, as animações não apareceram.** A causa mais provável é o ajuste de reduzir movimento do celular
      (no iPhone, Reduzir Movimento; no Android, Remover animações): com ele ligado, a página desligava todas as animações.
      Agora ela continua animando sem deslocar nada: os blocos aparecem, os números contam, o gráfico se desenha e o banco
      passa do dia para a noite. O sol não sobe e as palavras não deslizam. **Confirmado às 14h20:** no iPhone do Vitor as
      animações apareceram. Como a mudança só vale para celular com o movimento reduzido, o iPhone dele está com esse ajuste
      ligado, e é a versão mais suave que ele vê. Com o ajuste desligado, aparece a versão completa, com o sol subindo.

      No grupo do pós-venda, para o Vitor encaminhar à equipe comercial testar, cada envio com um aviso de teste na frente:
      - às 14h19, o link da página;
      - às 14h21, a versão curta da mensagem completa, sem o nome (*"Olá! Um aviso antes de a mudança chegar na sua
        conta."*). Ao cliente, ela vai com o nome.

      As duas cópias voltaram do grupo iguais ao texto.

      **Às 14h22 a calculadora foi para o fim da mensagem** (Vitor: *"essa parte da mensagem da calculadora deveria estar
      mais pro final falando para o cliente click para ver"*). Ficou logo antes do *"Qualquer dúvida"*, como convite, com o
      link na linha de baixo: *"👉 Clique no link e veja quanto muda na sua conta. É só ter a última conta de luz em mãos:"*.
      O resto do texto não mudou. A versão nova foi ao grupo do pós-venda às 14h22, com o aviso de teste na frente, e voltou
      igual ao texto. Às 14h25 foi também com o nome (*"Olá, Vitor!"*), como o cliente recebe, e voltou igual.

      **O texto e a página foram aprovados por volta das 14h26 de 17/12** (Vitor: *"Deixe o nome grifado e pode aprovar o texto e o site
      para disparar a mensagem depois"*). O nome vai em negrito; a empresa sem "chamar de" lê só *"Olá!"*. É este, com `{ola}`
      = `Olá, *Maria*!` ou `Olá!` (a regra está em `texto(nome)`, no rascunho da sessão, fora do repositório):

      ```text
      ⚡ *Sua conta de luz muda a partir de janeiro*

      {ola} Um aviso antes de a mudança chegar na sua conta.

      Desde 1º de janeiro, valem duas mudanças da lei:
      1️⃣ o *Fio B*, a taxa de uso da rede, passou de 60% para *75%*;
      2️⃣ entrou um encargo novo, o *ECR*, que diminui o crédito da energia que volta da rede.

      📅 A conta lida em janeiro já vem mais alta, e a de fevereiro, com o mês inteiro na regra nova.

      ⚠️ Não é decisão da CPFL nem da Polaris. Vale para quem tem energia solar instalada de 2023 para cá.

      ✅ O que mais ajuda, sem custo: *usar a energia no horário do sol*. Ela vale quase o dobro da que vai para a rede.

      👉 *Clique no link e veja quanto muda na sua conta.* É só ter a última conta de luz em mãos:
      https://obras.polarisenergiasolar.com/conta-2027.html

      Qualquer dúvida, é só responder aqui.

      *Equipe Polaris Energia Solar* ☀️
      ```

      **As recomendações do disparo foram aprovadas por volta das 14h30 de 17/12** (Vitor: *"pode seguir com as recomendações"*):
      - **fora do aviso:** a Fatima (3067) e o Bruno (3655), porque não se sabe quando os sistemas foram ligados; o Renato
        Watanabe (4582) e o João Rillo (4220), que saíram das mensagens; e o Júnior, por decisão do Vitor;
      - **o horário:** metade na segunda 04/01 e metade na quarta 06/01, às 9h30, uma mensagem a cada 10 s (05/01 é o dia do
        resumo do mês). Quem tem mensagem da régua no dia vai na outra metade: a régua de 04/01 tem 9 pedidos da foto da conta,
        os de 01/01 (feriado) a 03/01 somados aos do dia;
      - **a régua da semana:** os pedidos de indicação que sairiam de 04/01 a 08/01 ficaram para 11/01
        (`migrations/2026-12-17_regua_indicacao_segura_semana_do_aviso.sql`). Foram 10, e não os 6 que eu tinha contado:
        entram os de 01/01 e 02/01, que a régua mandaria na segunda. Destes, 7 sairiam e 3 têm o bloqueio de marketing. A
        fila de 11/01 fica com 12, abaixo das 15 por dia;
      - **o manual da equipe** (https://claude.ai/artifact/GQj99HzxWxkRVWTsT6JBze, do Vitor) foi atualizado às 14h39.
        Antes dizia que a conta sobe 20% a 30% e mandava multiplicar o kWh *injetado* por R$ 0,17. Agora diz R$ 0,20 por kWh
        que volta da rede em crédito (R$ 0,17 do ECR e R$ 0,03 do Fio B), como a página. Também ganhou o aviso de janeiro
        com o texto aprovado, a tabela por perfil em R$ 40/80/120/160 e as respostas novas (usina ainda não ligada, como
        calcular). O "51% para 37%" saiu, no lugar de *"de cada R$ 100, ficam uns R$ 80 a R$ 85"*;
      - **os três textos diferentes**, no modelo aprovado, foram ao grupo do pós-venda às 14h34, depois de um aviso de
        teste, e o Vitor os aprovou às 14h41 (*"pode aprovar os três textos"*). As cópias voltaram iguais e ficam em
        `grupo_posvenda_mensagens`:
        - Tays: o crédito do rancho vai para o açougue, então pede as duas contas e não manda à calculadora;
        - ATA (o Renato): só o sistema de julho/2026 muda; o de 2021 da academia e o da casa ficam na regra antiga, até
          2045. Pede a conta da academia;
        - obras em andamento: a usina ainda vai ser ligada.

      Os três, com `{ola}` como no texto padrão:

      Tays:

      ```text
      ⚡ *A conta de luz de vocês muda a partir de janeiro*

      {ola} Um aviso antes de a mudança chegar nas contas do açougue e do rancho.

      Desde 1º de janeiro, valem duas mudanças da lei:
      1️⃣ o *Fio B*, a taxa de uso da rede, passou de 60% para *75%*;
      2️⃣ entrou um encargo novo, o *ECR*, que diminui o crédito da energia que volta da rede.

      🔁 No caso de vocês, pesa mais na energia do rancho que vai em crédito para o açougue, porque ela passa toda pela rede.

      📅 A conta lida em janeiro já vem mais alta, e a de fevereiro, com o mês inteiro na regra nova.

      ⚠️ Não é decisão da CPFL nem da Polaris. Vale para quem tem energia solar instalada de 2023 para cá.

      ✅ O que mais ajuda, sem custo: *usar a energia no horário do sol*. Ela vale quase o dobro da que vai para a rede.

      👉 Com o crédito do rancho, a calculadora da página não pega o caso de vocês. *Mande aqui a última conta do açougue e a do rancho* que a gente calcula com vocês quanto muda.

      📖 Explicamos as mudanças aqui: https://obras.polarisenergiasolar.com/conta-2027.html

      Qualquer dúvida, é só responder aqui.

      *Equipe Polaris Energia Solar* ☀️
      ```

      ATA:

      ```text
      ⚡ *A conta de luz da academia muda a partir de janeiro*

      {ola} Um aviso antes de a mudança chegar na conta.

      Desde 1º de janeiro, valem duas mudanças da lei:
      1️⃣ o *Fio B*, a taxa de uso da rede, passou de 60% para *75%*;
      2️⃣ entrou um encargo novo, o *ECR*, que diminui o crédito da energia que volta da rede.

      🏋️ No seu caso, muda só a parte do sistema que instalamos em julho de 2026. O sistema de 2021 da academia e o da sua casa continuam na regra antiga, garantida até 2045.

      📅 A conta lida em janeiro já vem mais alta, e a de fevereiro, com o mês inteiro na regra nova.

      ⚠️ Não é decisão da CPFL nem da Polaris.

      ✅ O que mais ajuda, sem custo: *usar a energia no horário do sol*. Ela vale quase o dobro da que vai para a rede.

      👉 Com sistemas em regras diferentes, a calculadora da página não pega o seu caso. *Mande aqui a última conta da academia* que a gente calcula com você quanto muda.

      📖 Explicamos as mudanças aqui: https://obras.polarisenergiasolar.com/conta-2027.html

      Qualquer dúvida, é só responder aqui.

      *Equipe Polaris Energia Solar* ☀️
      ```

      Obras em andamento:

      ```text
      ⚡ *A energia solar muda a partir de janeiro*

      {ola} Um aviso sobre a sua usina, que ainda vai ser ligada.

      Desde 1º de janeiro, valem duas mudanças da lei:
      1️⃣ o *Fio B*, a taxa de uso da rede, passou de 60% para *75%*;
      2️⃣ entrou um encargo novo, o *ECR*, que diminui o crédito da energia que volta da rede.

      🔌 Elas valem também para o seu sistema, desde o primeiro dia ligado. A economia continua, só que menor na energia que passa pela rede.

      ⚠️ Não é decisão da CPFL nem da Polaris. Vale para todo sistema de energia solar pedido de 2023 para cá.

      ✅ O que mais ajuda, sem custo: *usar a energia no horário do sol*. Ela vale quase o dobro da que vai para a rede.

      👉 *Clique no link e entenda o que muda:*
      https://obras.polarisenergiasolar.com/conta-2027.html

      Qualquer dúvida, é só responder aqui.

      *Equipe Polaris Energia Solar* ☀️
      ```

      **As propostas das obras em andamento não contavam com o ECR** (Vitor, 14h45: *"não contavam, pode deixar a
      mensagem padrão"*). O texto delas fica como foi aprovado, sem a linha da proposta. Numa casa típica, com 30% da
      energia usada na hora, a economia fica uns 15% abaixo da proposta (R$ 0,66 contra R$ 0,78 por kWh gerado, na conta
      da calculadora). O manual da equipe ganhou a resposta pronta *"A economia vai ser a da proposta?"*: não prometer o
      número da proposta e refazer a conta com a primeira conta de luz depois de a usina ligar.

      **O envio foi montado na noite de 18/12, só em simulação** (`migrations/2026-12-18_aviso_conta_2027_envio.sql`, edge
      function `aviso-conta-2027` v1):
      - `aviso_2027_modelo` guarda os 4 textos aprovados, com `{ola}` (*"Olá, \*Maria\*!"* ou, sem nome, *"Olá!"*). Conferidos
        letra por letra contra o que foi ao grupo do pós-venda em 17/12;
      - `aviso2027_lista()` monta a lista: 114 grupos, 57 em 04/01 e 57 em 06/01, ninguém com régua no mesmo dia, 4 empresas
        sem nome, a Tays e o Renato com o nome. Ficam de fora 6 grupos (a Fatima, o Bruno, o Júnior e os 2 que saíram das
        mensagens). O grupo sai inteiro se uma obra dele saiu das mensagens ou é do Júnior;
      - **três travas**: `config.aviso2027_liberado` nasce em 0; a lista de envio (`aviso_2027`) nasce vazia, e
        `aviso2027_preparar(false)` recusa com a chave em 0 (*"O aviso de 2027 está travado: só o Vitor libera"*); e a edge
        function só manda em 04/01 e 06/01/2027, das 9h às 10h59;
      - o envio passa pela reserva do `notificar-grupo` (`envio_grupo_reservar`): não repete texto em 24 h, não manda para
        grupo de obra cancelada, e a conferência de entrega vê cada envio. No fim de cada rodada vai um aviso ao grupo do
        pós-venda (tipo `regua_disparo`) com o que saiu, o que falhou e quanto falta;
      - testada no Node com o banco e a Z-API de mentira: 16 de 16. No ar, a simulação lista os 114, e o envio de verdade
        responde *"travado"*. Nada foi mandado, e o agendamento não existe.

      **Falta:**
      - a simulação de 30/12, com a lista e os textos, e o "pode disparar" do Vitor. Com ele: a chave em 1,
        `aviso2027_preparar(false)` e o agendamento de 5 em 5 minutos, das 9h30 às 10h25 de 04/01 e 06/01;
      - na manhã de 04/01, conferir se saiu liminar contra o ECR.

      O site serviu a página igual à `main` às 14h14, com a sintaxe validada no arquivo publicado. O teste do Chromium contra
      o site passou nos dois modos:
      - as fontes carregam, e nada passa da largura, nem os rótulos dos desenhos;
      - a calculadora dá os mesmos números;
      - com movimento reduzido, o título aparece aos poucos, os números contam, o banco troca de dia para noite e o gráfico
        se desenha.

Próximos módulos: garantia e nota fiscal · tela de indicação com o funil novo ·
comercial (o mapa do Ploomes está a caminho; ver acima).

---

## 11. Como trabalhar aqui

1. Leia este arquivo.
2. Antes de criar, **procure se já existe**.
3. Mudou banco? Vira arquivo em `migrations/`, numerado por data. Se o objeto
   está em `esquema/` (função, tabela ou view sem migração de criação),
   atualize o arquivo e o `MANIFESTO.md5` junto — `esquema/conferir.sql` diz
   o que ficou para trás (em 26/10 eram 8 funções e 5 tabelas).
4. Mudou tela? Valide a sintaxe do arquivo publicado.
5. Vai alterar em lote? Simule, mostre, só então grave.
6. Terminou? Diga o que testou e o que **não** testou.
7. Mudança em tela vai ao ar **depois das 18h** (Vitor, 29/10). Publicar no meio
   do expediente deixa velha a aba de quem está trabalhando, e a trava segura os
   avisos dela (armadilha 48).

Quando algo der errado, diga o que aconteceu de fato. O Vitor prefere saber do
erro do que receber um "está tudo certo" que não se sustenta.
