# Pendências em aberto

O que está em aberto. A pendência resolvida vai para `historico.md`, com o texto como estava.

Veio do CLAUDE.md em 19/12, sem mudar o texto. Origem: o §10, só os itens em aberto.

As citações do tipo "§4" e "armadilha N" são do CLAUDE.md antigo. A seção 4 do CLAUDE.md da raiz diz onde cada
parte está hoje.

## 10. Estado e pendências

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
- [ ] **UNI AUTO POSTO aguardando a API da SolarEdge no SolarView** (Vitor,
      26/09). As duas usinas estão com `nota_geracao = 'Aguardando a API da
      SolarEdge no SolarView'`, e a saúde mostra isso no lugar de "confira o
      cadastro". Quando a API entrar, vincular **comparando endereço e data de
      instalação** (armadilha 27), não pelo nome.
- [ ] **Apagar no SolarView a duplicata vazia do João Vitor** (973021, Rua
      Pirajá, instalada 14/07, sem dado nenhum). A usina dele é a 973006.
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
- [ ] **Isabela aprender de verdade: os botões de correção.** O mecanismo
      existe (`atendimento_ensinar` → `atendimento_exemplo` → prompt da
      decisão seguinte), e os botões estão em Automações › Isabela e na aba
      Hoje (§4), publicados em 16/10 junto com a navegação nova. Falta usar:
      `atendimento_exemplo` estava vazia. Depois: a resposta sugerida, tirada
      da base de perguntas e respostas dos grupos.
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
- [ ] **O repositório é público.** Desde 14/11 o site não publica mais este
      arquivo, as migrações, o esquema nem o código das funções (`_config.yml`,
      armadilha 36). Mas o repositório `vitorhenriquepc/polaris-obras` é
      **público** no GitHub, e o mesmo conteúdo (nome de cliente, telefone e
      valor) abre lá, com o histórico inteiro. No plano gratuito do GitHub,
      fechar o repositório tira o site do ar, porque o GitHub Pages só publica
      repositório privado nos planos pagos (GitHub Pro). Decisão do Vitor.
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
- [ ] **Autoleitura: lançar o calendário de janeiro quando chegar a conta de dezembro.**
      Conferido em 02/12: os três relógios têm a próxima leitura lançada. Marasca (sítio),
      18/12, do cliente; Tays (rancho), 15/12, da CPFL; UNI AUTO POSTO (fazenda), 11/12,
      do cliente. Depois dessas, não há nada: as datas seguintes vêm nas "Próximas
      Leituras" da próxima conta. A leitura alterna entre o cliente e a CPFL, e o
      lembrete só sai para as do cliente. (Antes este item dizia que faltavam datas no
      meio. Não faltavam: as do meio eram da CPFL.)
      **Em 17/12 só havia uma data lançada para a frente** (18/12, a do Marasca). Depois dela, nenhum lembrete sai até alguém lançar as datas das contas de dezembro.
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
- [ ] **Haiku 5.5: ver a primeira semana** (no ar em 11/12). Conferir:
      - as indicações criadas pela IA (`indicacoes` com `origem = 'whatsapp'`) e os "pediu para sair?":
        no teste, em 1.646 mensagens reais, uma indicação falsa (confiança 6) e duas saídas falsas
        (confiança 3 e 4), contra 4 saídas e 1 indicação falsas do modelo de antes de 16/10 a 11/12;
      - as notas da pesquisa registradas sozinhas e as mandadas para conferir;
      - os avisos da escada que a equipe marcou "Não precisava": o novo avisa ~1 vez a mais por dia útil.

      Se a saída falsa de confiança baixa incomodar, o corte é no webhook (só `sair` com confiança 5 ou
      mais). Para voltar ao modelo de antes, uma linha na `config` (§7, `ia_modelo`).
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

- [x] **~~Brinde escolhido na página não avisa ninguém~~** (21/12, resolvido em 21/12). Movido para `historico.md`.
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

      **19/12: o tempo entrou e o visual foi refeito** (Vitor: *"integrar o tempo junto a previsao e como foi a chuva"*,
      *"melhorar o visual"*). A chuva medida (a mesma do `radiacao_dia`) e a previsão de 8 dias da Open-Meteo, lida uma
      vez pelo `net.http_get` do banco para os 26 pontos com usina, aparecem no topo, na agenda, no Wi-Fi antes da
      instalação, no mapa das usinas e no detalhe de cada uma, com uma estimativa de geração por dia. Nada foi gravado no
      banco: a previsão está dentro do protótipo, e a central de verdade teria de ler e guardar a previsão toda manhã.
      - Testado: as contas, num roteiro em Node que roda o código do protótipo (106 usinas, a frase de chuva de cada uma,
        os filtros, a troca de cidade e o evento de 25/11); e a página no visualizador, no computador (1440) e no celular
        (390), com as abas e o clique numa usina. O visualizador achou três defeitos, já corrigidos: duas classes com o
        mesmo nome (o cartão de hoje desmontava), o acento do título cortado e os números do detalhe pequenos (o texto
        trocado vem dentro de um `span`).
      - Não testado: um iPhone de verdade.
      - Achados novos: em 25/11 choveu de 7 a 21 mm onde estão as 8 usinas que caíram (Sabino de 19 a 21, Bilac e Araçatuba 7), e 5
        delas têm geração de novo a partir de 10/12, o mesmo dia; a instalação da #3605 (23/12) pode mudar, porque o
        cliente vai esperar a CPFL ligar o poste novo; a visita do plano do Posto UNI (16/12) não tem baixa; a #4973
        manda o status 14 do SolarView, que o sistema não traduz; e a usina da #5034 está com a cidade "Guarapes".
      **19/12, à noite: o visual ainda não foi aprovado** (Vitor: *"precisamos otimizar mais com informações mais
      essenciais e a melhorar a parte visual"*). O Vitor vai colher referências no SolarZ e no SolarView pelo Cowork, com
      um roteiro que só olha (não salva, não exporta, não manda nada a cliente), e mandar aqui. Com elas, refazer a central
      só com o essencial. Proposta de corte no tempo, ainda sem resposta: a faixa vira 5 dias (ontem, hoje e os próximos
      3), com ícone e milímetros e uma linha do que isso muda; a previsão fica só nos dias de instalação da agenda; na
      usina, fica a frase "foi o tempo / não foi o tempo" com a chuva no gráfico; saem os três números grandes, a chance
      de chuva em %, a linha de chuva do mapa, a previsão de 8 dias com kWh e a troca de cidade. O item 3 (a central na
      tela do Pós-venda) espera o visual aprovado.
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

- [ ] **Alerta de obra parada na Entrega do Material (20 dias).** Automatizacao nova: se a obra ficar mais de 20 dias
      na etapa "Entrega do Material" sem avancar, dispara um aviso para a responsavel pela logistica (hoje a Ana, do
      financeiro). Uma obra ficou 25 dias na etapa sem ninguem perceber. A automacao roda diariamente e avisa quem
      cuida da logistica (`config.avisos_destino`). Pedido do Vitor em 29/12.

- [ ] **Reenvio de mensagens perdidas na desconexão da Z-API (28-29/12).** A instância PÓS-VENDA da Z-API
      desconectou em 28/12 às 08:03. Desde então, mensagens aceitas pela API (HTTP 200) não chegaram ao WhatsApp
      (armadilha 47). Três situações:
      - **3 relatórios** enviados pelo `foto-obra`: a trava `relatorio_enviado_em` ficou, mas o cliente não recebeu
        nada (abertura + fotos + link). O `foto-obra` envia direto pela Z-API, sem passar pelo `notificar-grupo` e
        sem gravar no `envios_grupo`.
      - **5 mensagens de etapa** via `notificar-grupo`: têm `envios_grupo` com `ok: true`, mas a Z-API não entregou.
        A dedup de 24h bloqueia o reenvio do texto idêntico.
      - **6 obras sem grupo** (link de convite ou `whatsapp_grupo_id` nulo): não há como enviar sem resolver o link
        primeiro, e a resolução também precisa da Z-API conectada.
      **Solução:** edge function `reenvio-desconexao` com modo `simular` e modo envio. Para os relatórios, reenvia
      abertura + fotos + link; para as etapas, reconstrói o texto a partir da tabela `etapas` e dos dados da obra,
      enviando direto pela Z-API (sem dedup). Função SQL `reenvio_desconexao_lista()` retorna a lista dos 8 itens.
      **Pronto e testado em 29/12:** migração aplicada, edge function publicada (v4), simulação conferida.
      Falta reconectar a Z-API e disparar com `simular: false`. Pedido do Vitor em 29/12.

- [ ] **Melhoria futura: foto-obra registrar no envios_grupo.** Hoje o `foto-obra` envia direto pela Z-API, sem
      gravar no `envios_grupo`. Quando a Z-API aceita mas não entrega, não há rastreio. Registrar o envio no
      `envios_grupo` permitiria detectar a perda e reenviar. Identificado em 29/12.

Próximos módulos: garantia e nota fiscal · tela de indicação com o funil novo ·
comercial (o mapa do Ploomes está a caminho; ver acima).

---
