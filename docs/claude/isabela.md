# Isabela

A escada de atendimento nos grupos, a Isabela no grupo do pós-venda, o treino (glossário, prova fixa e revisão da
semana) e o modelo das funções de IA do dia a dia.

Veio do CLAUDE.md em 19/12, sem mudar o texto. Origem: parte do §4, Modelo de dados.

As citações do tipo "§4" e "armadilha N" são do CLAUDE.md antigo. A seção 4 do CLAUDE.md da raiz diz onde cada
parte está hoje.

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
