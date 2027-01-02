# Histórico: pendências resolvidas, o lote de 02/12 e o retrato de 22/09

As pendências resolvidas, o lote de 02/12 e o retrato do sistema de 22/09. Serve para saber como algo foi decidido.

Veio do CLAUDE.md em 19/12, sem mudar o texto. Origem: o §10 (os itens resolvidos e o retrato de 22/09) e o "lote de 02/12" do §4.

As citações do tipo "§4" e "armadilha N" são do CLAUDE.md antigo. A seção 4 do CLAUDE.md da raiz diz onde cada
parte está hoje.

## O retrato de 22/09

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

## Pendências resolvidas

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
- [x] ~~**A Lista do pós-venda ainda corta em `etapa_numero >= 8`.**~~ **Feito em
      02/12** (item 14, `obra_no_posvenda`). O que estava escrito: A tela de
      Brinde e Google já saiu dela, mas "Clientes ativos", "Sem NPS" e os
      cartões continuam sem as obras de manutenção (Tays, UNI AUTO POSTO,
      Bassetto, Fatima). O certo seria `obra_ativa()` (§6). Mexer muda os
      números do topo da tela, então é decisão, não varredura.
- [x] ~~**Ligar a escada da Isabela**~~ **Ligada em 15/10 às 17:17**, com o
      texto de fim de semana aprovado pelo Vitor e a Z-API gravando as
      enviadas (§4).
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
## O lote de 02/12 (era do §4)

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
- [x] **Brinde escolhido na página não avisa ninguém** (21/12, resolvido em 21/12). A `salvar_brinde` do `nps.html`
      só gravava o brinde e o código: nada ia ao grupo do cliente nem ao do pós-venda. Agora a `salvar_brinde` marca
      `brinde_confirmar_em`, e a `nps-google-fila` v6 (cron `*/2`) pega a fila com `confirmarBrindes()`: manda ao
      grupo do cliente (texto fixo com o código e a assinatura), avisa a pós-venda (tipo `brinde`, com menção) e grava
      o resumo. A confirmação da enquete também passou a mostrar o código. Testado no Node (23 de 23) e no ar (Celia
      #5049 confirmada às 18h26, entrega comprovada). Não testado: a página nps.html em si e mais de um pendente ao
      mesmo tempo. `migrations/2026-12-21_brinde_pagina_confirma.sql`, `nps-google-fila` v6, `avisar_equipe.ts`.
- [x] **Zeros do SolarView antes da instalação disparavam alerta falso de geração baixa** (21/12, resolvido em 21/12).
      O SolarView importa histórico zerado com status "operando" para usinas recém-cadastradas (até 71 dias de zeros).
      A `usina_dias` tratava esses como geração 0%, e a `queda_geracao` disparava alerta falso. Trinta usinas tinham
      zeros antes da instalação; três geraram alerta na régua (Celia 5049/Penápolis, Humberto 4970/Guarapes, Wilson
      5034/Araçatuba). Correção: `or m.d_dia < (select data_instalacao from u)` na condição `sem_med` da CTE `linha`.
      Alertas recusados na `regua_contatos` (ids 1149-1151). A `usinas_saude_calc` já estava protegida (usa `kwh > 0`
      e tem carência de 15 dias). Verificação: Penápolis sem alerta falso (80%); Guarapes e Araçatuba com queda real
      de comissionamento (esperado), saúde mostra "recém-ligada".
      `migrations/2026-12-21_usina_dias_zeros_antes_instalacao.sql`.
- [x] Texto da vistoria antes da instalação encurtado (21/12, resolvido em 21/12). O `v_antes` de `cpfl_texto` tinha
      7 parágrafos; Vitor pediu versão curta com "você liga seu sistema" em vez de "ligamos". Função de 8260 para 6523
      caracteres. ACL conferida: authenticated, postgres, service_role.
      `migrations/2026-12-21_cpfl_texto_antes_curto.sql`.
- [x] **Reenvio de mensagens perdidas na desconexão da Z-API** (28-29/12, resolvido em 30/12). A instância
      PÓS-VENDA desconectou em 28/12 às 08:03. 8 mensagens aceitas pela Z-API (HTTP 200) não chegaram ao WhatsApp.
      Edge function `reenvio-desconexao` criada com modo simular e modo envio; função SQL
      `reenvio_desconexao_lista()` retorna a lista. Migração aplicada, edge function publicada (v4). Em 30/12 o
      Vitor reconectou a Z-API e autorizou o disparo. Envio real às 09:44 Brasília: 26.5s, HTTP 200, 3 relatórios
      (abertura + fotos + link) + 5 mensagens de etapa. `net.http_post` deu timeout na resposta (normal para >26s),
      mas a edge function completou. Commit `e04c1a6`.
- [x] **Aviso da conta de 2027: preparação e liberação** (17-30/12, pronto em 30/12). 114 mensagens preparadas
      (57 em 04/01, 57 em 06/01). 4 modelos de texto (padrão, andamento, ata, tays). 6 indicações da semana adiadas
      para 11/01. Cron `aviso-2027-disparo` (`*/5 12-13 4,6 1 *`) disparará automaticamente. ECR confirmado (sem
      liminar). `config.aviso2027_liberado = '1'`.
- [x] **Auditoria completa do sistema** (30/12). Três auditorias paralelas: segurança, automação e pesquisa GitHub.
      **Segurança (aplicado):** policy `ua_admin_del` corrigida (initplan `auth.jwt()` → `(select auth.jwt())`);
      `SET search_path TO 'public'` em 13 funções (1 SECURITY DEFINER: `reenvio_desconexao_lista`; 12 INVOKER);
      10 índices criados em FKs sem índice (top por tamanho); 8 índices sem uso removidos; `publicar-github` 401→403;
      `esc()` com `&quot;` em metricas.html e tv.html; `sem_segredo.ts` adicionado em `mensagem-gerar` e `deletar-obra`.
      Migração: `2026-12-30_seguranca_e_indices.sql`. Commits: `6a65432`, `abcdf4b`, `03e6810`.
      **Diagnóstico:** 100% tabelas com RLS, 150+ policies. 53 edge functions, todas validam auth. 41/53 usam
      sem_segredo (agora 43/53). 12 páginas HTML, 243 innerHTML com esc(). 43 crons, 19.381 execuções em 7 dias,
      zero falhas. sem_segredo.ts (21→23 cópias) e avisar_equipe.ts (21 cópias) md5 idêntico.
      **Automação:** recomenda Healthchecks para monitorar crons, timeout no fetch das edge functions,
      circuit breaker na Z-API, retry com `@std/async` do Deno.
      **Pesquisa GitHub:** 25+ repos em 6 categorias. Quick wins: (1) pgrls para lint de RLS em CI,
      (2) pgmq para fila de mensagens, (3) Apexcharts para dashboards. Referência UI: SOLECTRUS, emoncms.
- [x] **Timeout e retry em todas as edge functions** (30/12). Utilitário `fetch_seguro.ts` criado (44 cópias,
      md5 `579c07a8645ba49501cfb1610bf0e871`), no mesmo padrão do `sem_segredo.ts`. Duas funções:
      `fetchT` (só timeout, 30s padrão) para envios Z-API e chamadas Anthropic/OpenAI (sem retry para não duplicar);
      `fetchR` (timeout + retry com backoff exponencial, 3 tentativas) para leituras idempotentes.
      Todas as edge functions cobertas: 9 com `fetchR` (SolarView ×6, Open-Meteo ×2, GitHub ×1); as demais com
      `fetchT` (Z-API, Anthropic, OpenAI Whisper). Chamadas Anthropic/OpenAI usam timeout de 60s. Chamadas internas
      Supabase→Supabase ficaram como `fetch` nativo. Verificação final: zero `fetch(` raw para APIs externas em
      todos os 46 index.ts. `isabela-grupo` já tinha retry pelo SDK Anthropic (`maxRetries: 2, timeout: 120000`),
      Z-API dela ganhou `fetchT`. `resolver-grupos-lote` linha 72 tinha `AbortSignal.timeout(12000)`, migrado
      para `fetchT(url, opts, 12000)`. `wifi-resposta` tinha `AbortSignal.timeout(8000)` redundante com `fetchT`,
      corrigido para `fetchT(url, opts, 8000)`. `transcrever` ganhou `fetchT` para download de áudio e
      OpenAI Whisper (60s). Commits `d6737e3`, `54a7d53`.
      **Deploy em produção (30/12):** 44 edge functions deploiadas via MCP em 4 lotes paralelos, incluindo
      `deletar-obra` v6 (separado). 6 funções ficaram fora do primeiro lote (lembrete-instalacao, autoleitura-aviso,
      isabela-atendimento, mensagens-usina-auto, aviso-conta-2027, zapi-status) e foram deploiadas num segundo passe.
      Todas as 43 funções com `fetchT`/`fetchR` no ar com `verify_jwt: false` (exceto as 4 que usam `true`:
      notificar-grupo, criar-grupo, resolver-grupo, deletar-obra).
- [x] **Análise do «lido» da Z-API** (30/12). 14 dias de dados (16–30/12), 1998 eventos de status, 80 obras
      monitoradas. Mensagens automáticas: **100% lidas, 10,2 min médio**. 61% em < 5 min. Cada mensagem vista por
      4,1 pessoas no grupo. Das 146 automáticas: 145 lidas (99,3%), mas só **26% geraram resposta em 24 h** — o
      gargalo está na resposta, não na leitura. Webhook desligado (`zapi_status_guardar = 0`), tarefa agendada
      apagada. Dados em `zapi_status` para consulta futura. Resultado registrado em `mensagens.md`.
- [x] **Deploy das 6 funções restantes** (31/12–02/01). As 6 edge functions que ficaram fora do lote de 30/12 foram
      deploiadas: `lembrete-instalacao` v13, `autoleitura-aviso` v8, `zapi-status` v3, `aviso-conta-2027` v3 (31/12),
      `isabela-atendimento` v22 e `mensagens-usina-auto` v15 (02/01). Todas com `verify_jwt: false`. As 53 edge
      functions do sistema estão agora publicadas com `fetchT`/`fetchR` e `avisar_equipe.ts` atualizados.
      **Não testado:** execução real de cada cron que chama as funções — o código é o mesmo que estava no disco, o
      deploy só garante que o Supabase está servindo a versão mais recente.

---
