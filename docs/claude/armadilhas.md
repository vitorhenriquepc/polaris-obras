# Armadilhas conhecidas

As 74 armadilhas, cada uma com o caso que a revelou e a lição. O CLAUDE.md da raiz tem uma linha de cada.

Veio do CLAUDE.md em 19/12, sem mudar o texto. Origem: o §9.

As citações do tipo "§4" e "armadilha N" são do CLAUDE.md antigo. A seção 4 do CLAUDE.md da raiz diz onde cada
parte está hoje.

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
