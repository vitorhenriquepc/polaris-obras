# Wi-Fi da obra: a rede e a senha

A pergunta da rede e da senha no agendamento, a leitura da resposta, o aviso à pós-venda e a máscara da senha.

Veio do CLAUDE.md em 19/12, sem mudar o texto. Origem: parte do §4, Modelo de dados.

As citações do tipo "§4" e "armadilha N" são do CLAUDE.md antigo. A seção 4 do CLAUDE.md da raiz diz onde cada
parte está hoje.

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
