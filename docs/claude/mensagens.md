# Mensagens ao cliente: régua, pesquisa, Google e resumo do mês

O opt-out, a régua (calendário × evento), a pesquisa de satisfação e o Google, a enquete do brinde, o «lido» e a
enquete da Z-API, o resumo do mês e a aprovação automática, e as indicações.

Veio do CLAUDE.md em 19/12, sem mudar o texto. Origem: parte do §4, Modelo de dados.

As citações do tipo "§4" e "armadilha N" são do CLAUDE.md antigo. A seção 4 do CLAUDE.md da raiz diz onde cada
parte está hoje.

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

### Confirmação do brinde escolhido na página
Pedido do Vitor em 21/12 (Celia de Jesus #5049: fone, PLR-8083B). Quando o cliente escolhe o brinde no `nps.html`,
a `salvar_brinde` grava o brinde e agora também marca `brinde_confirmar_em`. A `nps-google-fila` (cron `*/2`) pega
a fila com `confirmarBrindes()`:
- manda no grupo do cliente, com texto fixo e assinatura: *"🎁 Anotado, Celia: fone Bluetooth! Seu código de
  retirada é PLR-8083B. A equipe separa e combina a entrega com você por aqui."*;
- avisa a pós-venda (tipo `brinde`, com menção): *"🎁 Celia de Jesus #5049 escolheu o fone Bluetooth na página
  (código PLR-8083B). A avaliação no Google já está marcada: combine a entrega."*;
- grava o resumo em `nps.brinde_confirmacao`;
- não confirma duas vezes (trava em `brinde_confirmado_em`), não confirma obra cancelada, e um erro na confirmação
  não para a fila do Google.

A confirmação da enquete (`enquete_voto_confirmar`) passou a mostrar o código do brinde também.

Banco: `migrations/2026-12-21_brinde_pagina_confirma.sql` (colunas `brinde_confirmar_em`, `brinde_confirmado_em`,
`brinde_confirmacao`; funções `salvar_brinde` atualizada e `brinde_pagina_confirmar` nova). Edge function
`nps-google-fila` v6 com `confirmarBrindes()` e `avisar_equipe.ts`.

**Testado:** no Node com banco e Z-API de mentira, 23 de 23 (token errado 403, simular sem envio, envio ao grupo e
ao pós-venda com menção, obra cancelada e obra sem grupo, segunda execução sem repetir, erro de rpc deixa pendente,
falha da Z-API gravada sem segredo, exceção na confirmação não para a fila do Google). No ar: deploy v6 conferido
byte a byte, token errado 403, simular ok, e Celia confirmada às 18h26 (grupo e pós-venda com entrega comprovada
em `mensagens_recebidas` e `grupo_posvenda_mensagens`). **Não testado:** a página nps.html em si (a Celia já tinha
escolhido antes da publicação) e o envio com mais de um brinde pendente ao mesmo tempo.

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

**Resultado da análise (30/12/2026, 14 dias de dados):**
- 1998 eventos: 895 READ, 667 RECEIVED, 325 READ_BY_ME, 76 SENT, 35 PLAYED
- 80 obras com grupo monitoradas, 100 chats com atividade
- Mensagens automáticas (assinatura Equipe Polaris): **100% lidas**, 10,2 min médio
- Vistoria e avaliação Google: lidas em **1–2 min** (as mais rápidas)
- Wi-Fi: 85% lidas, 9,4 min; conta de luz: 82% lidas, 9,2 min
- Enquete: 100% lida em 1,2 min
- Manual da equipe: 11% (provável subnotificação por chat já aberto)
- **61% das automáticas são lidas em < 5 min; 81% em < 15 min**
- Cada mensagem de texto é vista em média por **4,1 pessoas** no grupo
- Das 146 automáticas: 145 lidas (99,3%), mas só **38 geraram resposta em 24 h (26%)**
- O gargalo não é a leitura — é a decisão de responder
- LID → telefone não foi mapeado (exigiria tráfego de API em cada grupo); os dados ficam em `zapi_status`
- Webhook de status da Z-API **desligado** em 30/12 (`zapi_status_guardar = 0`), tarefa agendada apagada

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
