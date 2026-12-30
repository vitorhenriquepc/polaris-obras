# CLAUDE.md — SaaS Polaris Energia Solar

Leia este arquivo antes de qualquer tarefa. Ele é curto de propósito: o detalhe de cada parte está em `docs/claude/`,
e a seção 4 diz qual arquivo ler antes de mexer em cada uma. Na divisão de 19/12 nada foi apagado: o texto de cada
parte foi para o arquivo dela, sem mudar.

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

## 4. Onde está o detalhe

Antes de mexer numa parte, leia o arquivo dela. A tarefa que toca várias partes pede os vários arquivos.

| Arquivo em `docs/claude/` | O que tem | Leia antes de mexer em |
|---|---|---|
| `obras.md` | o card e as etapas, as mensagens de etapa, o cadastro rápido de manutenção, a data de instalação, o quadro e a agenda, a vistoria, o Fast Track, o relatório da instalação, a origem do tráfego e a obra cancelada | `painel.html`, `cliente.html`, `instalador.html`, `foto-obra`, `notificar-grupo`, etapas, vistoria, agenda |
| `wifi.md` | a pergunta da rede e da senha no agendamento, a leitura da resposta, o aviso à pós-venda e a máscara da senha | `wifi-resposta`, `obra_wifi`, `mascarar_credenciais`, a véspera da instalação |
| `financeiro.md` | a ficha, as parcelas, o extrato e a conciliação, o DRE, os indicadores e a busca do Obra a obra | `financeiro.html`, `obra_financeiro`, `obra_parcelas`, `extrato_*`, `dre_*` |
| `usinas.md` | a geração por usina, `obra_usina`, a chuva e a geração baixa, a usina sem internet (48 horas e os três avisos), a causa da queda e o "voltou?" | SolarView, `usina-status`, saúde da usina, aba Usinas, avisos de usina |
| `mensagens.md` | o opt-out, a régua, a pesquisa de satisfação e o Google, a enquete do brinde, o «lido» e a enquete da Z-API, o resumo do mês e a aprovação automática, as indicações | régua, `regua-disparo`, `nps-*`, `resumo-mensal`, indicações |
| `planos.md` | os planos e os contratos, o laudo de manutenção, as visitas do plano, o fim da cortesia e a autoleitura | aba Planos, `plano_*`, `autoleitura-aviso` |
| `equipe-e-avisos.md` | quem recebe cada aviso, o grupo do pós-venda, os avisos curtos, a aprovação pelo grupo e a tela do Pós-venda | `avisar_equipe.ts`, `config.avisos_destino`, `aprovacao-grupo`, `posvenda.html` |
| `isabela.md` | a escada de atendimento, a Isabela no grupo do pós-venda, o treino (glossário, prova e revisão) e o modelo das funções de IA | `isabela-atendimento`, `isabela-grupo`, `webhook-whatsapp-v2`, `config.ia_modelo` |
| `funcoes.md` | as funções principais do banco, com o que cada uma faz | qualquer função do banco |
| `automacoes.md` | o horário de cada automação e os parâmetros da `config` | agendamentos (cron), chaves da `config` |
| `armadilhas.md` | as 74 armadilhas, com o caso e a lição | a que tiver a ver com a tarefa (a lista está na seção 7) |
| `pendencias.md` | o que está em aberto | pedido sobre o que está em aberto, e ao abrir ou fechar uma pendência (um `grep` pelo nome acha o item) |
| `historico.md` | as pendências resolvidas, o lote de 02/12 e o retrato de 22/09 | quando precisar saber como algo foi decidido |

O CLAUDE.md antigo citava as seções por número, e o texto movido continua citando assim. O §4 (Modelo de dados) foi
dividido entre `obras`, `wifi`, `financeiro`, `usinas`, `mensagens`, `planos`, `equipe-e-avisos` e `isabela`; o §5
está em `funcoes`; o §6 e o §7, em `automacoes`; o §9, em `armadilhas`; o §10, em `pendencias` e `historico`. O nome
entre aspas que vem junto da citação (§4, "Opt-out") é o título da parte, e um `grep` acha o arquivo.

Arquivo novo de detalhe vai em `docs/claude/`. O `_config.yml` deixa a pasta fora do site.

---

## 5. O que vale para tudo: dados e mensagens

- **"Está ativa" é `obra_ativa(obra)`**: chegou na última etapa da trilha dela. Nunca escreva `etapa_numero >= 8`, porque
  a manutenção vai só até a 4 (armadilha 41). Quem é cliente do pós-venda é `obra_no_posvenda(obra)`.
- **Toda automação que fala com o cliente passa por `obra_ativa()`.** A pesquisa de satisfação e o convite do Google
  saem só depois da ativação, nunca na vistoria, e o cliente de plano (`cliente_externo`) não recebe nenhum dos dois.
- **Fim de semana e feriado: a vigilância roda, mensagem para cliente não.** Os agendamentos de dia útil terminam em
  `where public.hoje_e_dia_util()`, que lê a tabela `feriados`.
- **Obra cancelada se cancela, não se exclui** (`obra_cancelar`). Função nova que lista obra para trabalho, contagem ou
  mensagem pula `cancelada_em`.
- **`cliente_id` nunca é obrigatório** numa trava nem numa lista de trabalho: nada de `JOIN clientes` obrigatório
  (armadilha 53).
- **A etapa muda por três caminhos:** arrastar no quadro, salvar o card e o relatório do instalador (`foto-obra`).
  Efeito novo numa mudança de etapa tem de valer nos três (armadilha 11).
- **Data de coluna `date` não passa por `new Date(texto)`**, que a lê um dia antes. Na tela, `parseDate()` e
  `hojeLocal()` (armadilha 30).
- **A geração é por usina** (`usina_dia`, `usina_geracao`), e a ligação obra ↔ usina é `obra_usina`. O total da obra sai
  só da `obra_geracao_total(obra)`. Zero em dia sem internet é "não medi", não "não gerou" (armadilhas 5 e 65).
- **A economia em R$ vem só de `config.economia_por_kwh`**, e todo número de mensagem ao cliente vem do banco (regra
  3.1).
- **No financeiro, o realizado é o extrato e a ficha é orçamento**: não some os dois. `valor_projeto` e
  `preco_negociado` já se espelham (`trg_sincroniza_valor`).
- **Telefone de cliente é gravado sem o 55**, e a Z-API precisa do DDI.
- **Texto automático novo no grupo do cliente leva a assinatura** *"Equipe Polaris Energia Solar"*. Sem ela, a
  mensagem conta como resposta de gente e fecha a espera do cliente.
- **Envio que uma pessoa dispara pela tela vai pelo `notificar-grupo`.** Ele não repete o mesmo texto no mesmo grupo
  em 24 horas e recusa grupo de obra cancelada (armadilha 46).
- **Aceito pela Z-API não quer dizer entregue**: quem prova a entrega é a cópia que volta pelo webhook (armadilha 47).
- **Texto de régua que pede resposta pede uma palavra** (AGENDAR, VALOR), não um número: o número sozinho vira
  cortesia na escada ou nota da pesquisa.
- **Texto nosso com a palavra "senha" passa pela `mascarar_credenciais(texto, true)`** antes de ir ao ar (armadilha 67).
- **A IA pode sugerir, mas o que tira o cliente de algo ou fala com ele em nome da empresa passa por gente**
  (armadilha 39). As exceções de texto fixo, decididas pelo Vitor, estão em `isabela.md` (o aviso de horário),
  `usinas.md` (os avisos automáticos de internet) e `mensagens.md` (a confirmação da enquete).
- **Os avisos à equipe seguem os papéis** `resp_posvenda` (Lívia) e `resp_alertas` (Vitor), e o destino de cada tipo
  está em `config.avisos_destino`. O código comum, `avisar_equipe.ts`, `sem_segredo.ts` e `fetch_seguro.ts`, está
  copiado em várias pastas: mudou um, copie para as outras.

---

## 6. O que vale para tudo: banco, funções e telas

- **Função nova leva dois revokes** (de `public` e de `anon`) e o grant a `authenticated`. Confira pela ACL, não pelo
  comando ter passado (armadilha 10).
- **Teste que roda junto com o DDL não prova o que ficou gravado**: confira num comando separado (armadilha 2). O
  `net.http_post` só sai quando a transação termina, então leia o `net._http_response` em outra chamada.
- **`drop` e `delete` pelo MCP podem expirar calados.** Não contorne: vira migração para rodar no painel (armadilhas
  32 e 34).
- **Policy permissiva soma, não restringe** (armadilha 8), e policy só de leitura devolve sucesso sem gravar
  (armadilha 9). A `config` tem RLS: a tela lê só quatro chaves e não grava nela.
- **Mexeu num índice único? Procure todo `ON CONFLICT`** que o usa (armadilha 25). Gatilho com `UPDATE OF` não vê
  coluna nova (armadilha 52).
- **Edge function chamada pelo cron usa `verify_jwt: false` e o `cron_token`.** Depois de publicar, token errado tem de
  dar 403, nunca 401 (armadilha 18), e o código publicado tem de ser igual ao do disco (armadilha 64).
- **O cron espera 160 segundos pela resposta** (armadilha 55). O vigia refaz só a chamada que nem saiu do banco.
- **Texto que vai para a IA se corta por letra, não por posição** (armadilha 57).
- **Tela vai ao ar depois das 18h**, e a aba aberta roda o código de quando foi aberta: depois de publicar, F5 em todo
  computador (armadilha 31).
- **O site publica a `main`, e o repositório é público.** Nada de dado de cliente, prévia ou relatório no repositório
  (armadilha 36).
- **Página pública se testa numa aba anônima** (armadilha 26). Antes de criar uma função numa página, procure o nome
  no arquivo (armadilha 71).

---

## 7. Armadilhas: uma linha de cada

O caso e a lição de cada uma estão em `docs/claude/armadilhas.md`. Antes de começar, leia a que tiver a ver com a
tarefa.

1. Trigger duplicado
2. `rollback` desfaz DDL
3. Trigger adiado só age no commit
4. CDN do GitHub leva ~3 min
5. Datalogger offline reporta zero
6. Mês corrente nunca entra em comparação de desempenho.
7. `extrato_rateio.lancamento_id` é ON DELETE SET NULL
8. Policy permissiva SOMA, não subtrai.
9. RLS com policy só de leitura devolve sucesso sem gravar.
10. Função nova precisa de DOIS revokes, não de um.
11. Existem TRÊS caminhos para mudar a etapa, não dois.
12. Cadastro parcial que devolve `ok: true` é pior que erro.
13. Select fechado esconde a opção que a pessoa está procurando.
14. Botão que só existe numa tela não existe para quem trabalha na outra.
15. Botão que escreve só no DOM morre no próximo render.
16. Zero gravado não é "custou zero", é "ninguém preencheu".
17. Tirar a aba não tira o código: deixa o botão órfão.
18. Publicar edge function pelo MCP liga o `verify_jwt` de volta.
19. Palpite humano gravado num campo de estado não caduca sozinho.
20. O texto para o instalador também não seguia a trilha.
21. A tela e a tabela `etapas` discordavam sobre o que é a etapa 6.
22. Variável de CSS com nome errado não dá erro: dá a cor errada.
23. Arrastar não rola o quadro: a coluna de destino tem de já estar na tela.
24. Zero digitado virava ausência — a armadilha 16 ao contrário.
25. Trocar um índice único por um PARCIAL quebra todo `ON CONFLICT` que o inferia
26. Página pública testada logado não é teste.
27. Vínculo por nome casa com a pessoa errada — e o id do SolarView pode mudar debaixo de você.
28. Cliente novo gerando e a ficha dizendo que não há geração.
29. Visita que corrige a usina muda a régua dela — o fator tem de saber.
30. Data pura lida como instante sai um dia antes — e o aviso da vistoria estava quebrado havia um mês.
31. Aba aberta roda o código de quando foi aberta.
32. `drop` pelo MCP do Supabase pede confirmação e expira calado.
33. Medir demora de resposta pelos dados exige saber o que é pergunta — e ver o que a Isabela mandou.
34. `delete` pelo MCP do Supabase também espera confirmação
35. O supabase-js só dispara a consulta quando alguém espera por ela.
36. O site publica o repositório inteiro.
37. Sem data de instalação, a obra some de três lugares — e nada acusa.
38. Data impossível passava pelo card e pelo banco.
39. Classificação da IA não pode desligar nada sozinha.
40. "Excluir" não é o que se faz com cliente que desistiu — e o botão de excluir apagava as fotos antes de saber se ia conseguir.
41. O 8 escrito à mão chamava manutenção concluída de "em andamento".
42. Botão que funciona antes dos dados abre o formulário pela metade.
43. Trocar o método do objeto que um getter devolve não troca nada — e o dublê do teste escondeu isso por 25 dias.
44. Dado lido só na abertura envelhece com a aba
45. Campo gravado que ninguém lê não aparece em lugar nenhum.
46. "Reenviar" que a pessoa confirma também repete — a pergunta não segura ninguém.
47. A Z-API aceita mensagem para grupo em que a Isabela não está — e não avisa ninguém.
48. Aviso segurado pela trava de aba velha não tinha como sair de novo.
49. Conserto feito numa função só não conserta o que as outras mostram — a armadilha 19 voltou pela tela.
50. O plano gratuito do Supabase guarda 1 GB de arquivos, e passar disso parou tudo, sem nenhum aviso dentro do sistema.
51. A API do SolarView quer a data sem hífen, e com hífen devolve vazio sem erro.
52. Gatilho com `UPDATE OF <colunas>` não vê coluna nova.
53. `JOIN` obrigatório numa lista de trabalho some com a linha, sem erro.
54. Membro de grupo pode vir pelo LID, não pelo telefone.
55. A chamada do cron pode morrer antes de sair do banco, e o cron diz "succeeded".
56. Em jsonb, `lista || objeto || objeto` não junta os dois objetos: põe dois itens na lista.
57. `.slice()` corta em UTF-16, e um emoji partido ao meio faz a IA recusar o pedido inteiro.
58. O kWh por kWp de cada dia é gravado na leitura e não acompanha a potência corrigida depois.
59. Modelo novo não é só trocar o nome: ele lê as mesmas instruções de outro jeito.
60. A mesma regex não custa o mesmo no banco e no JavaScript.
61. Quando uma automação passa a fazer o que era marcado à mão, a marca não fica sabendo.
62. O que sai pelo número da Isabela no grupo volta para ela como contexto, e o erro se repete.
63. Três lugares montavam a mesma frase com os mesmos campos, e os três erravam.
64. No envio pelo MCP, o texto `\u` + 4 dígitos dentro do código pode virar o próprio caractere.
65. O dia sem internet só era "não medi" enquanto a usina estava sem comunicar.
66. Passar da instalação não é estar ligada: o vinculador procurava usina para obra na Vistoria.
67. A máscara de senha também lê o que nós escrevemos no grupo do pós-venda.
68. Quando cada mensagem dispara uma leitura, avisar a cada leitura repete o aviso.
69. Quem responde a um pedido de senha manda a senha sozinha, e a máscara lia só a mensagem.
70. A lista cortada tinha dois cortes, e o título contava a lista já cortada.
71. Duas funções com o mesmo nome na mesma página: a de baixo passa por cima, sem erro.
72. Quando a tela muda o que um valor gravado quer dizer, o valor gravado não muda junto.
73. "Apaga tudo e grava de novo" quebra quando outra tabela aponta para a linha.
74. Mudar o tipo de um parâmetro sem quebrar a aba aberta: uma assinatura nova ao lado da velha, com outro nome de parâmetro.

---

## 8. Convenções de código

- HTML/JS puro, sem build. ES5-ish (`var`, `function`).
- Um arquivo por tela. CSS no topo, JS no fim.
- Supabase via `sb`, já inicializado.
- Erro vira `toast()` legível em português — nunca "erro ao salvar".
- **Toda gravação confere o erro antes de seguir.** Já houve perda de dados
  porque a tela apagava parcelas antes de confirmar o salvamento.

---

## 9. Como trabalhar aqui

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
8. Antes de mexer numa parte, leia o arquivo dela em `docs/claude/` (a seção 4 diz qual).
9. Terminou? Registre no arquivo do assunto, curto: o que mudou, por quê, o que testou e o que não testou. Pendência
   nova vai em `pendencias.md`, e a resolvida passa para `historico.md`. O CLAUDE.md só muda quando muda uma regra que
   vale para tudo, e fica abaixo de 40 mil caracteres.

Quando algo der errado, diga o que aconteceu de fato. O Vitor prefere saber do
erro do que receber um "está tudo certo" que não se sustenta.
