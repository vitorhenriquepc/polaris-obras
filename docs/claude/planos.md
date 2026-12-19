# Planos, laudo, visitas e autoleitura

Os planos e os contratos, o laudo de manutenção, as visitas do plano, o fim da cortesia e a autoleitura.

Veio do CLAUDE.md em 19/12, sem mudar o texto. Origem: parte do §4, Modelo de dados.

As citações do tipo "§4" e "armadilha N" são do CLAUDE.md antigo. A seção 4 do CLAUDE.md da raiz diz onde cada
parte está hoje.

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
