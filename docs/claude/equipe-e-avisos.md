# Equipe e avisos: quem recebe o quê e a aprovação pelo grupo

Quem recebe cada aviso, o grupo do pós-venda, os avisos curtos, a aprovação pelo grupo e a tela do Pós-venda.

Veio do CLAUDE.md em 19/12, sem mudar o texto. Origem: parte do §4, Modelo de dados.

As citações do tipo "§4" e "armadilha N" são do CLAUDE.md antigo. A seção 4 do CLAUDE.md da raiz diz onde cada
parte está hoje.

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

---

### Equipe unificada: papéis múltiplos e gestão de acesso (22/12/2026)

A tela de equipe (👥 no painel) foi unificada com a gestão de usuários (`usuarios.html`), tudo no
mesmo overlay.

**Banco:**
- Coluna `equipe.papeis text[]` com trigger bidirecional `trg_equipe_papeis_sync`:
  - Atualizar `papeis` → deriva `papel` (primeiro elemento) e `vende` ('Vendedor' no array)
  - Atualizar `papel` ou `vende` (código antigo) → deriva `papeis` a partir deles
  - No INSERT: se `papeis` não está vazio, deriva `papel`+`vende`; senão o contrário
- Migração: `migrations/2026-12-22_equipe_papeis_array.sql`, já aplicada em produção
- Todo código existente que lê `equipe.papel` ou `equipe.vende` continua funcionando

**Tela (`painel.html`):**
- CSS: classes `.eq-badge-*` (badges por papel), `.eq-access-*` (nível de acesso), `.eq-filters`/`.eq-chip`
  (filtros), `.eq-roles`/`.eq-role` (chips de função no formulário), `.eq-login` (seção de acesso),
  com suporte a tema claro e mobile
- `loadEquipe()`: carrega `equipe` e `usuarios_autorizados` em paralelo (`Promise.all`)
- `openEquipe()`: título "Equipe e Acesso", chips de filtro (Todos + um por papel), cards com badges
  de função múltiplos e badge de acesso (admin/financeiro/sem acesso)
- `editEquipe()`: chips de função clicáveis (substitui o dropdown), seção de login com criar/revogar
  acesso, nível de acesso com dropdown e descrição
- Funções novas: `eqBadgeCls`, `eqCardHtml`, `eqRenderList`, `eqFiltrar`, `eqToggleRole`,
  `eqPreviewNivel`, `eqAddLogin`, `eqRemoveLogin`
- `blocoResponsaveis()`, `definirResp()`, `toggleAtivo()`, `delEquipe()`: inalterados

**Testado:** migração aplicada e dados verificados, sintaxe JS validada (Node.js), 8 funções
confirmadas no Chromium, estrutura visual do overlay e formulário de edição renderizada.
**Não testado:** integração visual com dados reais do Supabase (limitação do teste local).
