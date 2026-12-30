import { createClient } from '@supabase/supabase-js';
import { avisarEquipe, semSegredo } from './avisar_equipe.ts';
import { fetchT } from './fetch_seguro.ts';

// Isabela — escada de atendimento nos grupos de cliente (Vitor, 14/10).
//
// Cliente escreve no grupo e ninguém da equipe responde:
//   1 h útil → aviso no privado do VENDEDOR da obra (sem vendedor, vai ao pós-venda)
//   2 h úteis → aviso ao pós-venda (equipe.resp_posvenda)
//   (atendimento_vendedor_min e atendimento_posvenda_min; eram 2 h e 4 h até 15/10)
//   mensagem mandada no sábado, domingo ou feriado: passada 1 h (atendimento_fds_min),
//   a Isabela diz NO GRUPO que o atendimento é de segunda a sexta e que alguém retoma o
//   contato, das 8h às 20h.
//   10/12: também a mensagem mandada depois das 18h num dia útil (Vitor: "se ninguém
//   responder ele em 2 horas, pode lançar essa mensagem no grupo"): passada 1 h
//   (atendimento_noite_min) e até as 21h (atendimento_noite_hora_fim), a Isabela diz que
//   alguém retoma no próximo dia útil, a partir das 8h (atendimento_noite_ativo,
//   atendimento_noite_texto). A de sexta (ou de véspera de feriado) que passa das 21h sem
//   resposta ganha o aviso de fim de semana no dia seguinte, a partir das 8h. Um aviso de
//   horário por folga em cada grupo: a folga vai do fim de um expediente (18h) ao começo do
//   seguinte (8h do próximo dia útil), e só conta a mensagem mandada dentro dela. Mensagem de
//   horário de expediente continua com a escada (Vitor, 14/10: avisar depois expõe que
//   ninguém respondeu).
//   14/12 (v17; Vitor: "depois do horário de funcionamento depois de 1 hora sem mensagem
//   dispara"): a espera dos dois avisos de horário passou de 2 h para 1 h (só a config). E a
//   janela vale para o VENCIMENTO do aviso, não para a hora da rodada: a Isabela confere de 15
//   em 15 minutos, e o aviso que vencia nos últimos 15 minutos da janela caía na rodada das
//   21h (ou das 20h no fim de semana), já fora dela, e não saía. O Wilson (5034) escreveu às
//   18h55 de 14/12, o aviso de 2 h venceu às 20h55, e nada foi. Hoje o aviso que vence dentro
//   da janela sai na rodada seguinte, até atendimento_aviso_tolerancia_min (20) minutos depois
//   do vencimento.
// Antes de avisar, a IA lê a conversa e decide se a mensagem precisa mesmo de
// resposta e se alguma mensagem nossa — inclusive automática — já respondeu.
// O que sai pelo número da Isabela não fica em mensagens_recebidas; por isso
// o contexto inclui os envios automáticos conhecidos (vistoria, relatório,
// régua) como linhas da Polaris.
//
// Corpo: { token } — rodada normal (só age com atendimento_ativo = 1)
//        { token, simular: true } — decide tudo, não grava nem envia
//        { token, replay: { de, ate, passo_min, hora_ini, hora_fim } } — refaz o
//          passado em pontos de tempo, sempre simulado (para medir antes de ligar)
//        11/12, só no simulado e no replay: { modelo, esforco } troca o modelo da triagem;
//          { sem_sugestao: true } não pede a sugestão (o maior modelo); e
//          replay.comparar: [{ modelo, esforco }] faz a mesma pergunta, com a mesma
//          conversa, a até 3 outros modelos e devolve as respostas lado a lado
//          (comparacoes). Quem decide o caminho do replay é sempre o modelo da triagem.
//        11/12: o pedido diz que o aviso automático de horário não responde nada (no replay de 03 a 10/12
//          o documento que a cliente do 4312 mandou no sábado ficou sem resposta até quarta, e a
//          triagem achava que o aviso de fim de semana tinha respondido) e que "quando chegar eu mando"
//          ou o documento assinado a pedido da Polaris não pedem resposta.
//        11/12 (v15): a máscara de senha é a regra do banco (mascarar_credenciais). A de antes
//          escondia só a palavra seguinte a "senha": em "A senha do Wi-Fi é: X" escondia o "do", e
//          a senha ia para a IA (visto no replay, 4875).
//        12/12 (v16; Vitor: "Sim"): a leitura que falha (a IA recusa, a API cai, a conversa não
//          carrega) vira um episódio em atendimento_falha_ia. Falhando por mais de
//          atendimento_falha_ia_min (45) minutos, a pós-venda recebe no grupo, no expediente, uma
//          vez por episódio a cada 24 h, "Não consigo ler a conversa de um grupo" (armadilha 57: em
//          08/12 o grupo do 4483 ficou sem leitura das 8h às 11h15, e ninguém soube). O episódio
//          fecha quando a IA volta a ler o grupo ou quando a obra sai da lista (a equipe respondeu).
//          No simulado nada grava e nada sai: a resposta traz falhas_ia, com o texto que iria.
//          Só no simulado: { simular_falha_ia: [contratos], falha_min } força a falha nesses
//          contratos e troca os 45 minutos, para ver o aviso antes de ele acontecer.
//          E a resposta passa pela semSegredo (avisar_equipe.ts), como nas outras 17 funções.
//        15/12 (v18): o modem conta como Wi-Fi na máscara de senha. 15/12 à noite (v19): a máscara
//          nova, igual à do banco: depois de "Senha:", a linha inteira; numa conversa de Wi-Fi, "senha
//          é X" e "senha X" também (a pergunta do agendamento passou a pedir rede e senha).
//        16/12 (v20; Vitor: "otimizar ao máximo as mensagens ... no grupo, para não ficar um grupo cheio
//          de mensagens sem entender nada"): o aviso à equipe ficou com 4 a 6 linhas (quem, desde quando,
//          o que mandou, o que a IA leu, o que conferir e quem já foi avisado), sem o "Pode responder lá
//          no grupo?" e sem a assinatura. E a sugestão de resposta não vai mais como mensagem solta logo
//          depois do aviso: das 33 mandadas de 20/11 a 15/12, a equipe usou 1 (nas outras 25 a resposta
//          ao cliente foi outra, e em 7 foi por áudio ou telefone). Ela continua sendo escrita e fica na
//          aba Hoje, com o "📋 Copiar"; o "🔎 o que conferir" dela vai no aviso. Para voltar a mandar:
//          config.atendimento_sugestao_enviar = 1.
//          Às 11h05 de 16/12 a sugestão saiu de vez (Vitor: "Não precisa sugerir nada não ... Acaba
//          gastando até muito token"): config.atendimento_sugestao_ativa = 0, e ela nem é escrita.
//        16/12 (v21): o pedido de avaliação no Google passou a terminar com "depois de avaliar, avise
//          aqui no grupo que a gente separa seu brinde". O "pronto, avaliei" ou "quero o fone" do
//          cliente é confirmação de algo que a Polaris pediu, e a triagem lia como "não precisa de
//          resposta"; agora precisa: a equipe confere a avaliação e separa o brinde.
// Aprendizado: os casos corrigidos pela equipe (atendimento_exemplo) entram no
// prompt como exemplo — o mesmo desenho do classificacoes_exemplo do webhook.
//
// 02/12: o cliente que escreve no PRIVADO da Isabela também entra (webhook v7). A
// espera continua uma por obra; a resposta de gente fecha a da mesma conversa, e se a
// equipe respondeu na outra (grupo × privado) a IA relê e decide. O aviso de horário
// vai para onde o cliente escreveu por último (c.grupo é o grupo ou o telefone).
//
// 02/12: junto do aviso à equipe vai uma SUGESTÃO de resposta, numa mensagem
// separada para copiar (atendimento_sugestao_ativa). Ela só pode citar os fatos da
// obra (atendimento_fatos) e o que está na conversa; número que não está em nenhum
// dos dois derruba a sugestão. O tom vem de respostas que a equipe já deu a perguntas
// parecidas em outros grupos (atendimento_respostas_parecidas). Quem manda ao cliente
// é a pessoa (regra 3.5).

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
// 12/12: a resposta passa pela semSegredo (avisar_equipe.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
}

// Brasília: UTC-3, sem horário de verão desde 2019
const H3 = 3 * 3600000;
const brt = (d: Date) => new Date(d.getTime() - H3);
const ymd = (d: Date) => brt(d).toISOString().slice(0, 10);
const hh = (d: Date) => brt(d).getUTCHours();
const p2 = (n: number) => String(n).padStart(2, '0');
const hhmm = (d: Date) => `${p2(brt(d).getUTCHours())}:${p2(brt(d).getUTCMinutes())}`;
const ddmm = (d: Date) => `${p2(brt(d).getUTCDate())}/${p2(brt(d).getUTCMonth() + 1)}`;
const DIAS = ['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'];
const CURTO = ['dom', 'seg', 'ter', 'qua', 'qui', 'sex', 'sáb'];

function quando(d: Date, agora: Date) {
  const dd = Math.round((Date.parse(ymd(agora)) - Date.parse(ymd(d))) / 86400000);
  if (dd === 0) return `hoje às ${hhmm(d)}`;
  if (dd === 1) return `ontem às ${hhmm(d)}`;
  return `${CURTO[brt(d).getUTCDay()]} ${ddmm(d)} às ${hhmm(d)}`;
}
function com55(tel?: string | null) {
  const d = String(tel || '').replace(/\D/g, '');
  if (d.length < 10) return '';
  return d.length <= 11 && !d.startsWith('55') ? '55' + d : d;
}
const cap = (w: string) => w.charAt(0).toUpperCase() + w.slice(1).toLowerCase();
// número como chave de comparação (o mesmo critério do mensagem-gerar): "1.500,00" e
// "1500" são o mesmo número
function chaveNumero(s: string) {
  let t = String(s).replace(/[^\d,.]/g, '');
  t = t.replace(/\.(?=\d{3}\b)/g, '');
  t = t.replace(/,(\d{1,2})$/, '.$1');
  const n = parseFloat(t);
  return isFinite(n) ? String(Math.round(n)) : '';
}
const numeros = (s: string) => (String(s || '').match(/\d[\d.,]*/g) || []).map(chaveNumero).filter(Boolean);
const primeiroNome = (s: string) => cap(String(s || '').trim().split(/\s+/)[0] || '');
const nomeCliente = (s: string) => String(s || '').trim().split(/\s+/).slice(0, 2).map(cap).join(' ');
// senha (e o login que vem junto) e e-mail não vão para a IA nem para o aviso. A regra da
// senha é a mesma da mascarar_credenciais do banco: mudou lá, mude aqui (e na outra função,
// webhook-whatsapp-v2 e isabela-atendimento têm esta mesma cópia). 11/12: a de antes
// escondia só a palavra seguinte a "senha", e em "A senha do Wi-Fi é: X" escondia o "do".
// 15/12: o modem conta como Wi-Fi ("a senha do modem é X"), e "fica atrás dele" não é senha.
// 15/12 (noite): depois de "Senha:", a linha inteira (até outro rótulo, como "Rede:"); numa conversa
// de Wi-Fi (ou com wifi = true, a pergunta do Wi-Fi aberta na obra), "senha é X" e "senha X" (8 letras
// ou mais) escondem o X; "Senha:" vazio com "Rede:" ou a nossa assinatura embaixo não esconde nada.
const RE_SENHA = new RegExp(
  '(senha|password|passw\\w*|\\bpwd\\b|\\bpin\\b|\\bpass\\b)'
  + '((?:\\s+(?:d[oa]s?|de|pra|para|pro|no|na)\\s+(?:wi\\s*-?\\s*fi|[^\\s:=]+)'
  + '|\\s+(?:wi\\s*-?\\s*fi|wifi|internet|rede|roteador|modem|app|aplicativo|cpfl|portal|site|conta'
  + '|dele|dela|nova|novo|atual|antiga|antigo|correta|certa|padr[aã]o|provis[oó]ri[ao]'
  + '|tempor[aá]ri[ao]|inicial|vivo|claro|tim|net|oi)(?=[\\s:=]|$)){0,4})'
  + '((?:\\s*(?:(?:é|eh|e|era|seria|fica|[ao]\\s+seguinte|seguinte|padr[aã]o|abaixo)(?=[\\s:=])'
  + '|[:=–-]))+\\s*|\\s+)'
  + '(\\S+)', 'gi');
const SENHA_COMUM = new RegExp('^(a|o|as|os|um|uma|mesma|mesmo|nova|novo|outra|outro|diferente|essa|esse|esta|este'
  + '|isso|isto|aquela|aquele|igual|errada|errado|certa|certo|correta|correto|minha|meu'
  + '|sua|seu|dele|dela|nossa|nosso|antiga|antigo|atual|qual|ainda|tambem|também|so|só'
  + '|muito|muita|grande|pequena|facil|fácil|dificil|difícil|simples|forte|fraca|segura'
  + '|aqui|ali|la|lá|trocada|alterada|nome|numero|número|padrao|padrão|que|de|do|da|no|na'
  + '|para|pra|com|sem|por|pelo|pela|uma|duas|tres|três|ok|isso'
  // onde ela fica (15/12): "a senha do modem fica atrás dele" não esconde o "atrás"
  + '|atras|atrás|embaixo|debaixo|dentro|escrita|escrito|anotada|anotado|colada|colado'
  + '|impressa|impresso'
  // 15/12 (noite): o que vem depois de "senha" sem ":" numa conversa de Wi-Fi ("a senha mudou")
  + '|está|estava|tinha|veio|chegou|mudou|mudei|muda|mudar|mudaram|trocou|troquei|troca|trocar'
  + '|trocaram|funciona|funcionou|funcionando|conecta|conectou|conectar|conectando|ficou|fica'
  + '|continua|continuou|apareceu|aparece|aparecendo|pede|pediu|pedindo|esqueci|esqueceu|lembro'
  + '|mandei|mando|manda|mandar|envio|enviei|enviar|passei|passo|passa|passar|coloquei|coloca'
  + '|colocar|digitei|digita|digitar|certinha|certinho|incorreta|incorreto|invalida|inválida'
  + '|invalido|inválido|bloqueada|bloqueado|numerica|numérica|longa|curta|complicada|complicado'
  + '|pequeno|mais|meio|tipo|assim|sempre|nunca|super|bastante|ontem|hoje|amanha|amanhã|agora'
  + '|depois|antes|logo|cedo|tarde|então|entao|porque|pois|quando|onde|como|caso|obrigado'
  + '|obrigada|valeu|beleza|pronto|deles|delas|desse|dessa|deste|desta|nesse|nessa|neste|nesta'
  + '|precisa|precisam|preciso|esteja|estiver|contém|contem|possui|usava|serve|servir|deve|devo|pode'
  + '|podem|posso|consigo|consegue|lembrar|lembra|sabe|saber|tenho|temos|tava|estão|estao|vamos'
  + '|atualizada|atualizado|cadastrada|cadastrado|configurada|configurado|resetada|resetado|salva|salvo'
  + '|filho|filha|marido|esposa|mulher|mãe|mae|pai|irmão|irmao|irmã|irma|neto|neta|genro|nora|vizinho|vizinha'
  + '|pros|pras|vocês|voces|você|voce|eles|elas|k+|(ha)+|(rs)+)$');
// 15/12 (noite): o fim do valor de "Senha:" na mesma linha é outro rótulo ("..., Rede: X")
const FIM_SENHA = new RegExp('[\\s,;/|]+(?:e\\s+)?(?:(?:a|o)\\s+)?'
  + '(?:nome|rede|wi\\s*-?\\s*fi|wifi|ssid|login|usu[aá]rio|usuario|username|user|e-?mail|cpf|senha|password)'
  + '[^:=]{0,25}[:=]', 'i');
const mascara = (t: string, wifi = false) => {
  let s = String(t || '');
  if (/(senha|password|passw|\bpwd\b|\bpin\b|\bpass\b)/i.test(s)) {
    let achou = false;
    // a conversa é de Wi-Fi (a mensagem fala da rede, ou a pergunta do Wi-Fi está aberta na obra: wifi):
    // "rede X senha Y" e "a senha é Y" também escondem o Y
    const wifiMsg = wifi || /(wi\s*-?\s*fi|wifi|internet|\brede|roteador|modem|\bnet\b)/i.test(s);
    for (const m of [...s.matchAll(RE_SENHA)]) {
      const v = m[4].replace(/[.,;!?)]+$/, '');
      const n = Array.from(v).length;
      const pre = m[1] + m[2] + m[3];
      const rotulo = /[:=]/.test(m[3]);
      if (n >= 3 && !/^https?:\/\//i.test(v)
          // "Senha:" vazio com "Rede:" embaixo: o valor é outro rótulo
          && !/:$/.test(v)
          // "Senha:" vazio com a nossa assinatura embaixo
          && !(/^[_*~]*equipe$/.test(v.toLowerCase()) && /polaris energia solar/i.test(s))
          && (rotulo
              || (!/^\*+$/.test(v)
                  && ((n >= 4 && (/[0-9]/.test(v) || /[@#$%&*!?_]/.test(v) || /^.+[A-Z]/.test(v)))
                      || ((/(wi\s*-?\s*fi|wifi|internet|rede|roteador|modem|\b(?:net|vivo|claro|tim|oi)\b)/i.test(m[2]) || wifiMsg)
                          && (/(é|eh|era|seria|fica)/i.test(m[3]) || !/\S/.test(m[3]))
                          // só o espaço, sem "é": 8 letras ou mais (o mínimo de uma senha de Wi-Fi)
                          && n >= (/\S/.test(m[3]) ? 4 : 8) && !SENHA_COMUM.test(v.toLowerCase())))))) {
        if (rotulo) {
          // "Senha: Maria 2024": esconde a linha inteira, até outro rótulo ("Rede:")
          const p = s.indexOf(pre + v);
          if (p >= 0) {
            const resto = s.slice(p + pre.length);
            const linha = resto.split('\n')[0];
            const q = linha.search(FIM_SENHA);
            const oculto = q >= 0 ? linha.slice(0, q) : linha;
            s = s.slice(0, p) + pre + '***' + resto.slice(oculto.length);
          }
        } else {
          s = s.split(pre + v).join(pre + '***');
        }
        achou = true;
      }
    }
    // o login que veio junto da senha (palavra inteira: "CPF" de "app da CPFL" não é login)
    if (achou) s = s.replace(/(\b(?:login|usu[aá]rio|usuario|username|user|e-?mail|cpf)\b\s*(?::|=|-|é|eh)?\s*)(\S+)/gi, '$1***');
  }
  // até 64 letras antes do @ (o máximo de um e-mail): sem o limite, um texto longo sem @
  // fazia a busca voltar atrás em cada posição (65 mil letras, ~4 s)
  return s.replace(/[\w.+-]{1,64}@[\w-]+\.[\w.]+/g, '[e-mail]');
};
// 08/12: .slice() corta em UTF-16, e um emoji ocupa duas posições. Cortado no meio, sobra
// meia letra, e a API da IA recusa o pedido inteiro com 400: o resumo do mês de 07/12
// tinha um emoji na posição 160, e o grupo do 4483 ficou sem leitura das 8h em diante.
// corta() não deixa meia letra; inteiro() tira a que vier de outro lugar.
const inteiro = (t: string) => String(t ?? '')
  .replace(/[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/g, '');
const corta = (t: string, n: number) => inteiro(String(t ?? '').slice(0, n));

// 11/12: o modelo da triagem sai da config (ia_modelo). Os modelos da geração 5 (o Haiku 5.5
// entre eles) pensam, e o pensamento conta dentro do max_tokens: o teto sobe para caber. O
// esforço sai de ia_esforco (baixo, se nenhum foi dado). Sem pensar ("sem_pensar") o Haiku 5.5
// às vezes responde à mensagem em vez de devolver o JSON ("De nada! ...": 13 de 42 no teste
// da classificação de 11/12); pensando pouco (esforço baixo), nenhuma. A documentação da
// Anthropic diz o mesmo: para quem vem do Haiku 4.5, baixar o esforço, não desligar o
// pensamento. O Haiku 4.5 segue com o pedido de sempre.
const MODELO_PADRAO = 'claude-haiku-4-5-20251001';
const GERACAO5 = /^claude-(haiku|sonnet|opus|fable|mythos)-5/;
// A resposta sai no formato pedido (saída estruturada, output_config.format): mesmo pensando,
// o Haiku 5.5 respondeu uma vez à pergunta do cliente em vez de classificar ("Não era pra ser
// 6,25?" → "Não consigo..."), e o formato fechado não deixa. Só nos modelos da geração 5.
function pedidoIA(base: Record<string, unknown>, modelo: string, esforco = '', formato?: Record<string, unknown>): Record<string, unknown> {
  const p: Record<string, unknown> = { ...base, model: modelo };
  if (!GERACAO5.test(modelo)) return p;
  const oc: Record<string, unknown> = formato ? { format: { type: 'json_schema', schema: formato } } : {};
  // sem pensar, só se pedido de propósito ("sem_pensar") e só no Haiku 5.5
  if (esforco === 'sem_pensar' && /^claude-haiku-5/.test(modelo)) {
    p.thinking = { type: 'disabled' };
  } else {
    oc.effort = esforco && esforco !== 'sem_pensar' ? esforco : 'low';
    p.max_tokens = Math.max(Number(base.max_tokens) || 0, 4000);
  }
  if (Object.keys(oc).length) p.output_config = oc;
  return p;
}
const ouNulo = (t: string) => ({ anyOf: [{ type: t }, { type: 'null' }] });

// o formato do parecer da triagem (o mesmo JSON que o pedido descreve)
const FORMATO_PARECER = {
  type: 'object',
  properties: {
    precisa_resposta: { type: 'boolean' },
    ja_respondida: { type: 'boolean' },
    a_partir_de: ouNulo('integer'),
    resumo: { type: 'string' },
    urgente: { type: 'boolean' },
    motivo: { type: 'string' },
  },
  required: ['precisa_resposta', 'ja_respondida', 'a_partir_de', 'resumo', 'urgente', 'motivo'],
  additionalProperties: false,
};

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const body = await req.json().catch(() => ({}));
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if (!C.cron_token || (body.token || '') !== C.cron_token) return json({ erro: 'Não autorizado.' }, 403);

    const replay = body.replay || null;
    const simular = body.simular === true || !!replay;
    if (C.atendimento_ativo !== '1' && !simular) return json({ ok: true, desligado: true });
    if (!C.anthropic_key) return json({ erro: 'sem chave da IA' }, 500);

    const num = (k: string, d: number) => { const v = parseInt(C[k] || '', 10); return isFinite(v) ? v : d; };
    const P = {
      vendMin: num('atendimento_vendedor_min', 120),
      posMin: num('atendimento_posvenda_min', 240),
      hIni: num('atendimento_hora_ini', 8),
      hFim: num('atendimento_hora_fim', 18),
      fdsAtivo: C.atendimento_fds_ativo === '1',
      fdsMin: num('atendimento_fds_min', 120),
      fdsIni: num('atendimento_fds_hora_ini', 8),
      fdsFim: num('atendimento_fds_hora_fim', 20),
      fdsTexto: C.atendimento_fds_texto || '',
      noiteAtivo: C.atendimento_noite_ativo === '1',
      noiteMin: num('atendimento_noite_min', 120),
      noiteFim: num('atendimento_noite_hora_fim', 21),
      noiteTexto: C.atendimento_noite_texto || '',
      // 14/12: até quantos minutos depois do vencimento o aviso de horário ainda sai, se ele
      // venceu dentro da janela e a rodada seguinte já caiu fora dela (as rodadas são de 15 min)
      avisoTolerancia: num('atendimento_aviso_tolerancia_min', 20),
      // no simulado e no replay, o corpo pode trocar o modelo (teste de modelo, 11/12)
      modelo: String((simular && body.modelo) || C.ia_modelo || MODELO_PADRAO),
      esforco: String((simular && body.esforco != null) ? body.esforco : (C.ia_esforco || '')),
      desde: C.atendimento_desde ? new Date(C.atendimento_desde) : null,
      sugestao: C.atendimento_sugestao_ativa === '1',
      // 16/12: a sugestão vai como mensagem só com atendimento_sugestao_enviar = 1 (usada 1 vez em 33)
      sugestaoEnviar: C.atendimento_sugestao_enviar === '1',
      // a sugestão pede mais cuidado que a triagem: modelo próprio, se configurado
      modeloSugestao: C.atendimento_sugestao_modelo || C.ia_modelo || MODELO_PADRAO,
      // 12/12: o aviso de "não consigo ler a conversa de um grupo" (atendimento_falha_ia)
      falhaAviso: C.atendimento_falha_ia_aviso !== '0',
    };

    // teste de modelo no replay (11/12): a mesma pergunta, com a mesma conversa, a outros modelos
    const comparar: { modelo: string; esforco?: string }[] = replay && Array.isArray(replay.comparar)
      ? replay.comparar.filter((x: any) => x && typeof x.modelo === 'string' && x.modelo).slice(0, 3) : [];
    const comparacoes: any[] = [];

    const { data: fer } = await admin.from('feriados').select('data').eq('ativo', true);
    const FER = new Set((fer || []).map((f: any) => f.data));
    const diaUtil = (d: Date) => { const w = brt(d).getUTCDay(); return w >= 1 && w <= 5 && !FER.has(ymd(d)); };
    const expediente = (d: Date) => diaUtil(d) && hh(d) >= P.hIni && hh(d) < P.hFim;
    const proximoUtil = (d: Date) => {
      let x = d;
      for (let i = 0; i < 15; i++) { x = new Date(x.getTime() + 86400000); if (diaUtil(x)) break; }
      return x;
    };
    const quandoRetorno = (T: Date) => {
      const x = proximoUtil(T);
      return `na ${DIAS[brt(x).getUTCDay()]}-feira (${ddmm(x)})`;
    };
    // 10/12: o aviso da noite diz "amanhã" quando o próximo dia útil é o dia seguinte
    const quandoNoite = (T: Date) => {
      const x = proximoUtil(T);
      const dia = `${DIAS[brt(x).getUTCDay()]}-feira`;
      return ymd(x) === ymd(new Date(T.getTime() + 86400000)) ? `amanhã (${dia}, ${ddmm(x)})` : `na ${dia} (${ddmm(x)})`;
    };
    // a folga em que T está: começa no fim do último expediente (18h do dia útil mais
    // recente que já fechou); nula em horário de expediente
    const inicioFolga = (T: Date): Date | null => {
      if (expediente(T)) return null;
      if (diaUtil(T) && hh(T) >= P.hFim) return new Date(`${ymd(T)}T${p2(P.hFim)}:00:00-03:00`);
      let x = T;
      for (let i = 0; i < 15; i++) {
        x = new Date(x.getTime() - 86400000);
        if (diaUtil(x)) return new Date(`${ymd(x)}T${p2(P.hFim)}:00:00-03:00`);
      }
      return null;
    };
    // quando o aviso de horário pode sair: dia útil, das 18h às 21h; fim de semana e
    // feriado, das 8h às 20h (como desde 14/10)
    const janelaAviso = (T: Date) => diaUtil(T)
      ? hh(T) >= P.hFim && hh(T) < P.noiteFim
      : hh(T) >= P.fdsIni && hh(T) < P.fdsFim;
    // 14/12: a janela vale para o vencimento do aviso. O que venceu dentro dela sai na rodada
    // seguinte, mesmo que essa rodada já seja depois do fim (21h na noite, 20h no fim de semana),
    // até P.avisoTolerancia minutos depois do vencimento. Sem isso, o que vencia das 20h45 às
    // 21h não saía nunca (o Wilson, 5034, em 14/12). O que vence fora da janela segue como era:
    // na noite do dia útil, não sai; no fim de semana e no feriado, sai às 8h do dia seguinte.
    const tolMs = () => P.avisoTolerancia * 60000;
    const podeAvisar = (T: Date, venceu: Date) => janelaAviso(T)
      || (janelaAviso(venceu) && T.getTime() >= venceu.getTime() && T.getTime() - venceu.getTime() <= tolMs());
    const avisadoNaFolga = (st: { fds_em?: string }, folga: Date | null) =>
      !!(folga && st.fds_em && new Date(st.fds_em) >= folga);

    const { data: eq } = await admin.from('equipe').select('id,nome,telefone,ativo,resp_posvenda');
    const EQ: Record<string, any> = {};
    (eq || []).forEach((e: any) => { EQ[e.id] = e; });
    const posvenda = (eq || []).find((e: any) => e.ativo && e.resp_posvenda && e.telefone) || null;
    const vendedorDe = (c: any) => {
      const v = c.vendedor_id ? EQ[c.vendedor_id] : null;
      return v && v.ativo && v.telefone ? v : null;
    };

    const { data: ex } = await admin.from('atendimento_exemplo')
      .select('trecho,precisa_resposta,observacao').eq('ativo', true)
      .order('criado_em', { ascending: false }).limit(20);
    const exemplos = (ex || []).length
      ? '\n\nExemplos já corrigidos pela equipe (siga o mesmo critério):\n' + (ex || []).map((e: any) =>
        `- "${corta(mascara(String(e.trecho)), 220)}" → ${e.precisa_resposta ? 'PRECISA de resposta' : 'NÃO precisa'}${e.observacao ? ' (' + e.observacao + ')' : ''}`).join('\n')
      : '';

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    const zapi = async (phone: string, message: string) => {
      if (!ZI || !ZT || !ZC || !phone) return false;
      const r = await fetchT(`https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`, {
        method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
        body: JSON.stringify({ phone, message }),
      });
      return r.ok;
    };

    // ---------- a conversa como a IA vai ler ----------
    async function montarContexto(c: any, T: Date) {
      const ini = new Date(new Date(c.desde).getTime() - 2 * 86400000);
      const { data: ms } = await admin.from('mensagens_recebidas')
        .select('recebida_em,da_equipe,remetente_nome,tipo,texto,transcricao,contexto,grupo_id')
        .eq('obra_id', c.obra_id).gte('recebida_em', ini.toISOString()).lte('recebida_em', T.toISOString())
        .order('recebida_em', { ascending: false }).limit(30);
      const { data: o } = await admin.from('obras')
        .select('cpfl_avisado_em,cpfl_solicitado_em,cpfl_prazo_em,relatorio_enviado_em').eq('id', c.obra_id).maybeSingle();
      const { data: rg } = await admin.from('regua_contatos').select('enviado_em,modelo,texto_custom')
        .eq('obra_id', c.obra_id).gte('enviado_em', ini.toISOString()).lte('enviado_em', T.toISOString());

      const itens: { t: Date; txt: string; cliente: boolean; conteudo: string }[] = [];
      (ms || []).forEach((m: any) => {
        // "outro" é evento do WhatsApp que não é mensagem (troca de foto do grupo, etc.)
        if (m.tipo === 'outro') return;
        const conteudo = corta(mascara(String(m.transcricao || m.texto || '').replace(/\s+/g, ' ')), 300);
        // "[imagem]" sem legenda já vem assim do webhook; o prefixo é só para legenda e transcrição
        const midia = m.tipo && m.tipo !== 'texto' && !conteudo.startsWith('[') ? `[${m.tipo}] ` : '';
        const auto = m.contexto === 'automatica' || /sistema/i.test(m.remetente_nome || '');
        const quem = m.da_equipe
          ? (auto ? 'POLARIS (Isabela, automática)' : `POLARIS (${primeiroNome(m.remetente_nome || 'equipe')})`)
          : `CLIENTE (${primeiroNome(m.remetente_nome || 'cliente')})`;
        // 02/12: o que foi no privado da Isabela vem marcado; o resto é do grupo
        const onde = m.grupo_id && !String(m.grupo_id).includes('-group') ? ' (no privado)' : '';
        itens.push({ t: new Date(m.recebida_em), txt: `${quem}${onde}: ${midia}${conteudo}`, cliente: !m.da_equipe, conteudo: midia + conteudo });
      });
      const evento = (iso: string | null | undefined, txt: string) => {
        if (!iso) return;
        const t = new Date(iso);
        if (t >= ini && t <= T) itens.push({ t, txt: `POLARIS (Isabela, automática): ${txt}`, cliente: false, conteudo: txt });
      };
      // o aviso da vistoria responde "quando começa a contar?": as datas têm de estar na linha
      const dm = (s: string | null | undefined) => s ? String(s).split('-').reverse().slice(0, 2).join('/') : '';
      const contaDe = o?.cpfl_solicitado_em ? ddmm(proximoUtil(new Date(`${o.cpfl_solicitado_em}T12:00:00-03:00`))) : '';
      evento(o?.cpfl_avisado_em, '[aviso da vistoria da concessionária'
        + (o?.cpfl_solicitado_em ? `: solicitada em ${dm(o.cpfl_solicitado_em)}; os 5 dias úteis contam a partir de ${contaDe}` : '')
        + (o?.cpfl_prazo_em ? `; inspeção e troca do medidor até ${dm(o.cpfl_prazo_em)}` : '') + ']');
      evento(o?.relatorio_enviado_em, '[relatório da instalação, com fotos]');
      (rg || []).forEach((r: any) => evento(r.enviado_em,
        `[mensagem automática "${r.modelo}"${r.texto_custom ? ': ' + corta(mascara(String(r.texto_custom).replace(/\s+/g, ' ')), 160) : ''}]`));

      itens.sort((a, b) => a.t.getTime() - b.t.getTime());
      const desde = new Date(c.desde);
      const texto = `Agora: ${CURTO[brt(T).getUTCDay()]} ${ddmm(T)} ${hhmm(T)}\n\n` + itens.map((x, i) =>
        `[${i + 1}] ${x.cliente && x.t >= desde ? '→ ' : ''}${CURTO[brt(x.t).getUTCDay()]} ${ddmm(x.t)} ${hhmm(x.t)} ${x.txt}`).join('\n');
      return { texto, itens };
    }

    async function julgar(conversa: string, rotulo = '') {
      const sistema = `Você é a Isabela, assistente da Polaris Energia Solar (instalação de energia solar, interior de São Paulo). Você lê a conversa do grupo de WhatsApp de uma obra, entre o cliente e a equipe da Polaris, e decide se o CLIENTE está esperando uma resposta da Polaris. Linhas marcadas "(no privado)" foram no WhatsApp privado da Isabela, não no grupo: é a mesma conversa com o mesmo cliente.

NÃO precisa de resposta: agradecimento, "ok", "combinado", "beleza", "claro, tranquilo", cumprimento sozinho, figurinha, reação, confirmação de algo que a Polaris pediu (inclusive mandar um dado que a Polaris pediu, como e-mail ou foto do relógio, quando a Polaris não precisa responder nada; o aviso de que avaliou no Google é a exceção, abaixo), recado informativo que não pede nada (inclusive avisar que vai mandar algo depois, "quando chegar eu mando", que vai estar em casa ou quem vai abrir o portão), documento assinado que a Polaris mandou assinar, conversa entre pessoas da família do cliente.
PRECISA de resposta: pergunta, pedido, reclamação, problema na usina, foto ou documento que pede análise (conta de luz, erro no inversor, papel para assinar), áudio com pedido, cobrança de retorno ("alguém?", "?"), o cliente avisando que avaliou a Polaris no Google ou dizendo qual brinde quer ("pronto, avaliei", "feito", "quero o fone"; a equipe confere a avaliação e separa o brinde).
Foto, vídeo ou documento SEM explicação: considere que PRECISA de resposta (pode ser um problema), a não ser que a conversa mostre que foi a Polaris que pediu aquilo.
JÁ RESPONDIDA: quando, depois da mensagem do cliente, veio uma mensagem da Polaris — de uma pessoa ou da Isabela automática, no grupo ou no privado — que responde ao que ele quer. O aviso automático de horário ("Recebemos sua mensagem! Nosso atendimento é de segunda a sexta...") NÃO responde nada: só diz quando alguém vai responder, e a mensagem do cliente continua esperando.
Cada linha tem um número [n]. As marcadas com → são do cliente e vieram depois da última resposta de uma PESSOA da equipe.${exemplos}

Responda APENAS com JSON:
{"precisa_resposta": true|false, "ja_respondida": true|false, "a_partir_de": n ou null, "resumo": "o que o cliente quer, até 15 palavras", "urgente": true|false, "motivo": "até 12 palavras"}
"a_partir_de" é o número da PRIMEIRA mensagem do cliente que ainda espera resposta (null se nenhuma).`;
      const a = await perguntar(sistema, conversa, P.modelo, P.esforco);
      if (comparar.length) {
        const outros = await Promise.all(comparar.map((x) => perguntar(sistema, conversa, x.modelo, x.esforco || '')
          .then((o) => ({ modelo: x.modelo, esforco: x.esforco || '', ...resumoParecer(o) }),
                (e) => ({ modelo: x.modelo, esforco: x.esforco || '', erro: String(e) }))));
        const base = { modelo: P.modelo, esforco: P.esforco, ...resumoParecer(a) };
        const diverge = outros.some((o: any) => o.erro || o.precisa !== base.precisa || o.respondida !== base.respondida
          || (base.precisa && !base.respondida && o.a_partir_de !== base.a_partir_de));
        comparacoes.push({ rotulo, base, outros, ...(diverge ? { conversa } : {}) });
      }
      return a.p;
    }

    // a pergunta a um modelo: a triagem e o teste de modelo usam o mesmo pedido
    async function perguntar(sistema: string, conversa: string, modelo: string, esforco: string) {
      const t0 = Date.now();
      const r = await fetchT('https://api.anthropic.com/v1/messages', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'x-api-key': C.anthropic_key, 'anthropic-version': '2023-06-01' },
        body: JSON.stringify(pedidoIA({ max_tokens: 300, system: inteiro(sistema), messages: [{ role: 'user', content: inteiro(conversa) }] }, modelo, esforco, FORMATO_PARECER)),
      }, 60000);
      if (!r.ok) throw new Error('IA respondeu ' + r.status);
      const d = await r.json();
      const bruto = (d.content || []).filter((x: any) => x.type === 'text').map((x: any) => x.text).join('');
      const m = bruto.match(/\{[\s\S]*\}/);
      return { p: JSON.parse(m ? m[0] : bruto), ms: Date.now() - t0, uso: d.usage || null, fim: d.stop_reason || null };
    }
    const resumoParecer = (o: any) => ({ precisa: !!o.p.precisa_resposta, respondida: !!o.p.ja_respondida,
      a_partir_de: o.p.a_partir_de ?? null, urgente: !!o.p.urgente, resumo: o.p.resumo || '', motivo: o.p.motivo || '',
      ms: o.ms, fim: o.fim, uso: o.uso });

    // ---------- a decisão (a mesma no ao vivo e no replay) ----------
    type Estado = { parecer?: any; avaliado_ate?: string; vend_em?: string; pos_em?: string; fds_em?: string; ia?: number; conversa?: string };
    let chamadasIA = 0;

    async function decidir(c: any, T: Date, st: Estado) {
      const minCorr = (T.getTime() - new Date(c.desde).getTime()) / 60000;
      const folga = inicioFolga(T);
      // a janela da rodada, ou o começo da tolerância depois do fim dela (14/12): quem decide se
      // o aviso sai é o vencimento, lá embaixo, depois de a IA apontar a mensagem que espera
      const naJanela = janelaAviso(T) || janelaAviso(new Date(T.getTime() - tolMs()));
      const devido = (expediente(T) && c.min_uteis >= P.vendMin && (!st.vend_em || !st.pos_em))
        || (!!folga && naJanela && !avisadoNaFolga(st, folga) && new Date(c.ultima) >= folga
            && minCorr >= Math.min(P.fdsMin, P.noiteMin) && T.getTime() - new Date(c.ultima).getTime() < 3 * 86400000);
      if (!devido) return null;

      // relê quando chegou mensagem nova do cliente ou quando alguém da equipe escreveu
      // depois da última leitura — na outra conversa (grupo × privado), já que a da
      // mesma conversa tira a obra da lista (02/12)
      const equipeDepois = !!(c.ult_equipe_em && st.parecer
        && new Date(c.ult_equipe_em) > new Date(st.parecer.avaliado_em || st.avaliado_ate || 0));
      if (!st.parecer || !st.avaliado_ate || new Date(c.ultima) > new Date(st.avaliado_ate) || equipeDepois) {
        const ctx = await montarContexto(c, T);
        const p = await julgar(ctx.texto, `${ddmm(T)} ${hhmm(T)} #${c.contrato}`);
        chamadasIA++;
        p.avaliado_em = T.toISOString();
        st.conversa = ctx.texto;
        const idx = Number(p.a_partir_de);
        const item = isFinite(idx) && idx >= 1 ? ctx.itens[idx - 1] : null;
        p.pendente_desde = item && item.cliente ? item.t.toISOString() : c.desde;
        p.trecho = corta(item && item.cliente ? item.conteudo : mascara(String(c.trecho || '')), 200);
        st.parecer = p;
        st.avaliado_ate = c.ultima;
      }
      const p = st.parecer;
      if (!p.precisa_resposta || p.ja_respondida) return { fechar: p.ja_respondida ? 'respondida_isabela' : 'nao_precisava' };

      // a espera conta da mensagem que a IA apontou, não da primeira do bloco
      const pend = new Date(p.pendente_desde || c.desde);
      const { data: mu } = await admin.rpc('minutos_uteis', { p_ini: pend.toISOString(), p_fim: T.toISOString() });
      const minUteis = Number(mu || 0);
      const vend = vendedorDe(c);
      const out: any = { minUteis, pend };
      if (expediente(T) && minUteis >= P.vendMin && !st.vend_em) out.degrau1 = vend || posvenda;
      if (expediente(T) && minUteis >= P.posMin && !st.pos_em && vend) out.degrau2 = posvenda;
      // o aviso de horário é para quem escreveu FORA do expediente: no fim de semana ou
      // feriado (Vitor, 14/10) ou depois das 18h de um dia útil (Vitor, 10/12). Mensagem
      // mandada no expediente e sem resposta é assunto da escada, não do aviso no grupo.
      // A espera é a do dia em que o cliente escreveu (noite de dia útil ou fim de semana), e
      // o aviso sai na janela da rodada ou, se venceu dentro dela, até a tolerância (14/12)
      const venceu = new Date(pend.getTime() + (diaUtil(pend) ? P.noiteMin : P.fdsMin) * 60000);
      if (folga && pend >= folga && T >= venceu && podeAvisar(T, venceu) && !avisadoNaFolga(st, folga)) out.fds = true;
      return out;
    }

    // ---------- a sugestão de resposta (só para a equipe) ----------
    async function sugerir(c: any, st: Estado, T: Date) {
      const p = st.parecer;
      // simulado (e o replay) sempre sugerem: é como se confere antes de ligar. No teste de
      // modelo (sem_sugestao), não: a sugestão é o maior modelo, e não é ela que se compara
      if (simular && body.sem_sugestao === true) return;
      if ((!P.sugestao && !simular) || !p || p.sugestao || p.sugestao_descartada) return;
      try {
        const conversa = st.conversa || (await montarContexto(c, T)).texto;
        const { data: fatos } = await admin.rpc('atendimento_fatos', { p_obra: c.obra_id });
        const { data: parecidas } = await admin.rpc('atendimento_respostas_parecidas',
          { p_texto: String(p.trecho || c.trecho || ''), p_obra: c.obra_id, p_limite: 4 });
        const fatosTxt = Object.entries(fatos || {})
          .filter(([, v]) => v !== null && v !== '' && !(Array.isArray(v) && !v.length))
          .map(([k, v]) => `- ${k}: ${typeof v === 'object' ? JSON.stringify(v) : v}`).join('\n');
        const exemplosTxt = ((parecidas || []) as any[]).map((x, i) =>
          `${i + 1}. Cliente: "${mascara(x.pergunta)}"\n   Equipe: "${mascara(x.resposta)}"`).join('\n');
        const sistema = `Você é a Isabela, assistente da Polaris Energia Solar (instalação de energia solar no interior de São Paulo). Você NÃO fala com o cliente: você escreve uma SUGESTÃO de resposta para uma pessoa da equipe copiar, conferir e mandar ela mesma no WhatsApp.

Regras:
1. Responda só ao que o cliente está esperando (as linhas com →). Português do Brasil, cordial e direto, no tom das respostas da equipe. Comece pelo primeiro nome do cliente (o fato "cliente"). Não use "bom dia", "boa tarde" nem "boa noite": a pessoa pode mandar em outro horário.
2. Use SOMENTE os fatos da obra e o que está na conversa. Nunca invente data, prazo, valor, horário, protocolo, nome de pessoa ou promessa.
3. Não prometa nada que dependa de outra pessoa: não diga que alguém vai até o cliente, que algo chega "em breve" ou "hoje", que já avisou alguém, nem confirme que algo foi feito, se isso não está nos fatos ou na conversa. Quando a resposta depende de algo que você não sabe (quando alguém vai até lá, valor, diagnóstico de defeito, situação de boleto), diga que vai verificar com a equipe e já retorna, sem dizer quando.
4. Os exemplos de outros grupos servem só para o tom: não copie nomes, datas nem números deles.
5. Até 350 caracteres, sem assinatura, sem frase de enchimento ("ótima pergunta"), no máximo um emoji.
6. Se o cliente mandou só foto, documento ou áudio sem dizer o que quer, agradeça e diga que a equipe vai olhar.

Responda APENAS com JSON:
{"sugestao": "o texto para mandar ao cliente", "precisa_verificar": "o que a pessoa deve conferir antes de mandar, até 12 palavras, ou null"}`;
        const conteudo = `FATOS DA OBRA (os únicos dados que você pode citar):\n${fatosTxt}\n\n`
          + `CONVERSA (o cliente espera resposta a partir das linhas com →):\n${conversa}`
          + (exemplosTxt ? `\n\nRESPOSTAS QUE A EQUIPE JÁ DEU A PERGUNTAS PARECIDAS, EM OUTROS GRUPOS (só para o tom):\n${exemplosTxt}` : '');
        // Modelos da geração 5 pensam antes de responder (não dá para desligar), e o que
        // pensam conta no max_tokens: com 500, a resposta vinha cortada. Esforço baixo,
        // folga no limite e, se a IA recusar, o servidor tenta outro modelo (fallbacks).
        const geracao5 = /^claude-(opus|sonnet|fable|haiku)-5/.test(P.modeloSugestao);
        const pedido: any = { model: P.modeloSugestao, max_tokens: geracao5 ? 16000 : 1000, system: inteiro(sistema),
          messages: [{ role: 'user', content: inteiro(conteudo) }] };
        const cab: Record<string, string> = { 'Content-Type': 'application/json', 'x-api-key': C.anthropic_key, 'anthropic-version': '2023-06-01' };
        if (geracao5) pedido.output_config = { effort: 'low' };
        if (/^claude-(opus|sonnet|fable)-5/.test(P.modeloSugestao)) {
          pedido.fallbacks = 'default';
          cab['anthropic-beta'] = 'server-side-fallback-2026-07-01';
        }
        const r = await fetchT('https://api.anthropic.com/v1/messages', { method: 'POST', headers: cab, body: JSON.stringify(pedido) }, 60000);
        chamadasIA++;
        if (!r.ok) throw new Error('IA respondeu ' + r.status);
        const d = await r.json();
        // resposta cortada ou recusada não vira sugestão pela metade
        if (d.stop_reason === 'max_tokens' || d.stop_reason === 'refusal') {
          p.sugestao_descartada = { motivo: d.stop_reason === 'refusal' ? 'a IA recusou' : 'resposta cortada' };
          return;
        }
        const bruto = (d.content || []).filter((x: any) => x.type === 'text').map((x: any) => x.text).join('');
        const m = bruto.match(/\{[\s\S]*\}/);
        const j = JSON.parse(m ? m[0] : bruto);
        const texto = String(j.sugestao || '').trim();
        if (!texto) { p.sugestao_descartada = { motivo: 'veio vazia' }; return; }
        // regra 3.1: número que não está nos fatos nem na conversa derruba a sugestão
        const permitidos = new Set([...numeros(fatosTxt), ...numeros(conversa), String(brt(T).getUTCFullYear())]);
        const suspeitos = numeros(texto).filter((n) => n.length > 1 && !permitidos.has(n));
        if (suspeitos.length) {
          p.sugestao_descartada = { motivo: 'número que não está nos dados', numeros: suspeitos, texto: corta(texto, 300) };
          return;
        }
        p.sugestao = corta(texto, 600);
        if (j.precisa_verificar) p.sugestao_verificar = corta(String(j.precisa_verificar), 120);
      } catch (err) {
        p.sugestao_descartada = { motivo: 'erro: ' + String(err).slice(0, 120) };
      }
    }

    // 16/12: curto. Quem e desde quando na primeira linha (é o que aparece na notificação), o que o
    // cliente mandou, o que a IA leu, o que conferir e quem já foi avisado. Nada de "pode responder?"
    // nem assinatura: no grupo do pós-venda, quem manda é sempre a Isabela.
    function textoEquipe(c: any, st: Estado, T: Date, tipo: 'vendedor' | 'posvenda' | 'sem_vendedor') {
      const p = st.parecer || {};
      const pend = new Date(p.pendente_desde || c.desde);
      const vend = vendedorDe(c);
      const quem = `${nomeCliente(c.cliente)}${c.contrato ? ' #' + c.contrato : ''}`;
      let m = `⏳ *${quem} ${tipo === 'posvenda' ? 'sem resposta' : 'esperando resposta'}* desde ${quando(pend, T)}`
        + (c.privado ? ' (no privado da Isabela)' : '') + '\n'
        + `_"${p.trecho || mascara(c.trecho || '')}"_\n`;
      if (p.resumo) m += `🧠 ${p.resumo}\n`;
      if (p.sugestao_verificar) m += `🔎 ${p.sugestao_verificar}\n`;
      if (p.sugestao && P.sugestaoEnviar) m += `💬 Sugestão de resposta logo abaixo: copie, ajuste e mande você mesmo.\n`;
      if (tipo === 'posvenda' && vend && st.vend_em) m += `${vend.nome.split(' ')[0]} (vendas) foi avisado ${quando(new Date(st.vend_em), T)}.\n`;
      if (tipo === 'sem_vendedor') m += `A obra não tem vendedor no cadastro: o aviso veio direto para você.\n`;
      if (c.privado) {
        // no privado, quem responde pelo WhatsApp da Isabela fica gravado; pelo próprio
        // WhatsApp, não — aí é o "Falei por fora" da aba Hoje
        const tel = String(c.grupo || '').replace(/\D/g, '');
        m += `Responda pelo WhatsApp da Isabela`
          + (tel ? ` ou pelo seu (wa.me/${tel}) e marque *Falei por fora* na aba Hoje` : '') + '.\n';
      }
      return m.trimEnd();
    }

    async function agir(c: any, T: Date, st: Estado, out: any) {
      const feito: any = {};
      if (out.degrau1 || (out.degrau2 && !st.pos_em)) await sugerir(c, st, T);
      const sug = st.parecer?.sugestao || null;
      // a sugestão vai numa mensagem só dela, para copiar sem levar o resto do aviso; desde 16/12,
      // só com atendimento_sugestao_enviar = 1 (sem a chave, fica na aba Hoje)
      const sugEnviar = P.sugestaoEnviar ? sug : null;
      const mandar = async (fone: string, texto: string) => {
        const ok = await zapi(fone, texto);
        if (ok && sugEnviar) await zapi(fone, sugEnviar);
        return ok;
      };
      // 07/12: o aviso à pós-venda (o degrau das 2 h, e o de 1 h quando a obra não tem
      // vendedor) pode ir para o grupo do pós-venda, com menção (avisar_equipe.ts,
      // avisos_destino `escada`); a sugestão vai atrás pelo mesmo caminho, sem menção, para
      // copiar sem levar o @. Fora da lista, vai no privado, como sempre foi. O aviso ao
      // vendedor continua no privado dele.
      const mandarPosvenda = async (fone: string, texto: string) => {
        const r = await avisarEquipe({ C, tipo: 'escada', texto, privado: fone });
        if (r.ok && sugEnviar) await avisarEquipe({ C, tipo: 'escada', texto: sugEnviar, privado: fone, mencionar: '' });
        return r.ok;
      };
      if (out.degrau1) {
        const semVend = !vendedorDe(c);
        const texto = textoEquipe(c, st, T, semVend ? 'sem_vendedor' : 'vendedor');
        const ok = simular ? true : await (semVend ? mandarPosvenda : mandar)(com55(out.degrau1.telefone), texto);
        feito.aviso1 = { para: out.degrau1.nome, texto, enviado: !simular && ok };
        if (ok) { st.vend_em = T.toISOString(); if (semVend) st.pos_em = st.vend_em; }
      }
      if (out.degrau2 && !st.pos_em) {
        const texto = textoEquipe(c, st, T, 'posvenda');
        const ok = simular ? true : await mandarPosvenda(com55(out.degrau2.telefone), texto);
        feito.aviso2 = { para: out.degrau2.nome, texto, enviado: !simular && ok };
        if (ok) st.pos_em = T.toISOString();
      }
      if (sug) feito.sugestao = sug;
      if (st.parecer?.sugestao_descartada) feito.sugestao_descartada = st.parecer.sugestao_descartada;
      if (out.fds) {
        // 10/12: no dia útil sai o texto da noite ("amanhã, a partir das 8h"); no fim de
        // semana e no feriado, o de sempre. Quem liga é a chave do dia em que o cliente
        // escreveu: depois das 18h de um dia útil, a da noite; fim de semana, a de sempre.
        const noite = diaUtil(T);
        const texto = noite ? P.noiteTexto.replace('{quando}', quandoNoite(T)) : P.fdsTexto.replace('{quando}', quandoRetorno(T));
        const ligado = diaUtil(out.pend) ? P.noiteAtivo : P.fdsAtivo;
        const vai = !simular && ligado && !!texto;
        const ok = vai ? await zapi(c.grupo, texto) : simular;
        feito.grupo = { texto, enviado: vai && ok, ligado, tipo: noite ? 'noite' : 'fds' };
        if (ok) st.fds_em = T.toISOString();
      }
      return feito;
    }

    // ---------- replay: refaz o passado, nunca grava nem envia ----------
    if (replay) {
      const de = new Date(`${replay.de}T00:00:00-03:00`);
      const ate = new Date(`${replay.ate}T23:59:59-03:00`);
      const passo = Math.max(10, parseInt(replay.passo_min || '30', 10)) * 60000;
      const hI = parseInt(replay.hora_ini ?? '7', 10), hF = parseInt(replay.hora_fim ?? '21', 10);
      const estados = new Map<string, Estado & { fechado?: string }>();
      const eventos: any[] = [];
      for (let T = new Date(de.getTime()); T <= ate; T = new Date(T.getTime() + passo)) {
        if (hh(T) < hI || hh(T) >= hF) continue;
        const { data: cands, error } = await admin.rpc('atendimento_candidatos', { p_agora: T.toISOString(), p_desde_min: null });
        if (error) return json({ erro: 'candidatos: ' + error.message }, 500);
        for (const c of (cands || []) as any[]) {
          const chave = `${c.obra_id}|${c.desde}`;
          let st = estados.get(chave) || {};
          if (st.fechado && st.avaliado_ate && new Date(c.ultima) <= new Date(st.avaliado_ate)) continue;
          if (st.fechado) st = { vend_em: st.vend_em, pos_em: st.pos_em, fds_em: st.fds_em };
          let out: any;
          try { out = await decidir(c, T, st); } catch (err) {
            eventos.push({ quando: `${ddmm(T)} ${hhmm(T)}`, contrato: c.contrato, acao: 'erro', motivo: String(err) });
            continue;
          }
          if (out && out.fechar) {
            st.fechado = out.fechar;
            eventos.push({ quando: `${ddmm(T)} ${hhmm(T)}`, contrato: c.contrato, acao: out.fechar,
              resumo: st.parecer?.resumo, motivo: st.parecer?.motivo, trecho: st.parecer?.trecho });
          } else if (out && (out.degrau1 || out.degrau2 || out.fds)) {
            const feito = await agir(c, T, st, out);
            const { data: r } = await admin.from('mensagens_recebidas').select('recebida_em,remetente_nome')
              .eq('obra_id', c.obra_id).eq('da_equipe', true).gt('recebida_em', T.toISOString())
              .order('recebida_em').limit(1).maybeSingle();
            eventos.push({
              quando: `${ddmm(T)} ${hhmm(T)}`, contrato: c.contrato, cliente: nomeCliente(c.cliente),
              acao: [feito.aviso1 && `avisaria ${feito.aviso1.para}`, feito.aviso2 && `avisaria ${feito.aviso2.para}`,
                     feito.grupo && `mandaria o aviso ${feito.grupo.tipo === 'noite' ? 'da noite' : 'de fim de semana'} ${c.privado ? 'no privado' : 'no grupo'}`].filter(Boolean).join(' + '),
              espera_desde: `${ddmm(out.pend)} ${hhmm(out.pend)}`, resumo: st.parecer?.resumo, trecho: st.parecer?.trecho,
              equipe_respondeu: r ? `${ddmm(new Date(r.recebida_em))} ${hhmm(new Date(r.recebida_em))} (${primeiroNome(r.remetente_nome || '')})` : 'sem resposta visível',
              texto: feito.aviso2?.texto || feito.aviso1?.texto || feito.grupo?.texto,
              sugestao: feito.sugestao || null, sugestao_descartada: feito.sugestao_descartada || null,
            });
          }
          estados.set(chave, st);
        }
      }
      return json({ ok: true, replay: true, de: replay.de, ate: replay.ate, modelo: P.modelo, esforco: P.esforco,
        chamadas_ia: chamadasIA, ...(comparar.length ? { comparacoes } : {}),
        avisos: eventos.filter((e) => e.acao && !['nao_precisava', 'respondida_isabela'].includes(e.acao)).length,
        descartados_pela_ia: eventos.filter((e) => ['nao_precisava', 'respondida_isabela'].includes(e.acao)).length,
        eventos });
    }

    // ---------- rodada normal (ou simulada agora) ----------
    const T = new Date();
    const { data: cands, error: e0 } = await admin.rpc('atendimento_candidatos',
      { p_agora: T.toISOString(), p_desde_min: P.desde ? P.desde.toISOString() : null });
    if (e0) return json({ erro: 'candidatos: ' + e0.message }, 500);
    const { data: recentes } = await admin.from('atendimento_espera').select('*')
      .gte('criado_em', new Date(T.getTime() - 8 * 86400000).toISOString()).order('id', { ascending: false });
    const abertos = (recentes || []).filter((e: any) => !e.fechado_em);
    const naLista = new Set(((cands || []) as any[]).map((c) => c.obra_id));
    const resumo: any = { candidatos: (cands || []).length, fechadas: [], avisos: [], descartadas: [] };

    // 12/12: a leitura que falha neste grupo (armadilha 57). O episódio fica em atendimento_falha_ia, e
    // o aviso à pós-venda sai no expediente, quando a falha passa de atendimento_falha_ia_min minutos,
    // uma vez por episódio a cada 24 h. Fecha quando a IA volta a ler o grupo ou a obra sai da lista.
    const { data: fa } = await admin.from('atendimento_falha_ia').select('obra_id').is('voltou_em', null);
    const falhaAberta = new Set(((fa || []) as any[]).map((f) => f.obra_id));
    const saiuDaLista = [...falhaAberta].filter((o) => !naLista.has(o));
    const voltaram: string[] = [];
    const falhas: any[] = [];
    const forcarFalha = simular && Array.isArray(body.simular_falha_ia) ? body.simular_falha_ia.map(String) : [];
    async function falhaIA(c: any, erro: string) {
      const item: any = { contrato: c.contrato, cliente: nomeCliente(c.cliente) };
      const { data: f, error } = await admin.rpc('atendimento_falha_ia_registrar', {
        p_obra: c.obra_id, p_grupo: c.grupo || null, p_erro: erro, p_simular: simular,
        p_min: simular && body.falha_min != null ? Number(body.falha_min) : null,
      });
      if (error) return { ...item, erro_registro: error.message };
      item.desde = f?.desde; item.minutos = f?.minutos; item.vezes = f?.vezes;
      if (!f?.avisar) return item;
      // 16/12: curto, como o resto do grupo do pós-venda (sem linha em branco nem assinatura)
      const texto = `⚠️ *Não consigo ler a conversa de ${nomeCliente(c.cliente)}${c.contrato ? ' #' + c.contrato : ''}*`
        + ` desde ${quando(new Date(f.desde), T)}\n`
        + 'Não sei se tem cliente esperando resposta lá: confiram o grupo à mão. Tento de novo a cada 15 minutos.\n'
        + `_Erro: ${erro.slice(0, 80)}_`;
      // no simulado o texto volta sempre, para ser conferido a qualquer hora
      const ver = simular ? { texto } : {};
      if (!P.falhaAviso) return { ...item, aviso: 'desligado', ...ver };
      if (!expediente(T)) return { ...item, aviso: 'fora do expediente', ...ver };
      if (!posvenda) return { ...item, aviso: 'ninguém na pós-venda', ...ver };
      if (simular) return { ...item, aviso: 'simulado', texto };
      const r = await avisarEquipe({ C, tipo: 'escada', texto, privado: com55(posvenda.telefone) });
      if (r.ok) await admin.rpc('atendimento_falha_ia_avisada', { p_id: f.id });
      return { ...item, aviso: r.ok ? 'enviado' : 'não saiu', canais: r.canais };
    }

    // espera aberta que saiu da lista: alguém da equipe respondeu no grupo
    for (const e of abertos) {
      if (naLista.has(e.obra_id)) continue;
      const { data: r } = await admin.from('mensagens_recebidas').select('recebida_em,remetente_nome')
        .eq('obra_id', e.obra_id).eq('da_equipe', true).gt('recebida_em', e.desde)
        .order('recebida_em').limit(1).maybeSingle();
      resumo.fechadas.push({ id: e.id, por: r?.remetente_nome || null });
      if (!simular) {
        await admin.from('atendimento_espera').update({ fechado_em: T.toISOString(), fechado_como: 'respondida',
          fechado_por: r?.remetente_nome || null, respondido_em: r?.recebida_em || null }).eq('id', e.id).is('fechado_em', null);
      }
    }

    for (const c of (cands || []) as any[]) {
      const daObra = (recentes || []).filter((e: any) => e.obra_id === c.obra_id);
      let aberto = daObra.find((e: any) => !e.fechado_em) || null;
      if (aberto && new Date(aberto.desde).getTime() !== new Date(c.desde).getTime()) {
        // a espera antiga foi respondida no meio e começou outra
        if (!simular) await admin.from('atendimento_espera').update({ fechado_em: T.toISOString(), fechado_como: 'respondida' })
          .eq('id', aberto.id).is('fechado_em', null);
        aberto = null;
      }
      if (!aberto) {
        // já julgada e fechada pela IA, sem mensagem nova do cliente: nada a fazer
        const julgada = daObra.find((e: any) => e.fechado_em && new Date(e.desde).getTime() === new Date(c.desde).getTime());
        if (julgada && julgada.avaliado_ate && new Date(c.ultima) <= new Date(julgada.avaliado_ate)) continue;
      }
      const st: Estado = aberto
        ? { parecer: aberto.parecer, avaliado_ate: aberto.avaliado_ate, vend_em: aberto.vendedor_avisado_em,
            pos_em: aberto.posvenda_avisado_em, fds_em: aberto.fds_avisado_em }
        : {};
      // o aviso de horário sai uma vez só por folga em cada grupo (a noite de um dia útil,
      // ou do fim do expediente de sexta às 8h de segunda); 10/12: era "3 dias"
      const folgaT = inicioFolga(T);
      if (folgaT && !avisadoNaFolga(st, folgaT)) {
        const fds = daObra.find((e: any) => e.fds_avisado_em && new Date(e.fds_avisado_em) >= folgaT);
        if (fds) st.fds_em = fds.fds_avisado_em;
      }
      let out: any;
      const n0 = chamadasIA;
      try {
        if (forcarFalha.includes(String(c.contrato))) throw new Error('teste: falha simulada da leitura');
        out = await decidir(c, T, st);
      } catch (err) {
        const erro = semSegredo(err).slice(0, 200);
        resumo.avisos.push({ contrato: c.contrato, erro });
        // a leitura não chegou ao fim: conta como falha da IA neste grupo (o erro depois de ler é outra coisa)
        if (chamadasIA === n0) falhas.push(await falhaIA(c, erro));
        continue;
      }
      if (chamadasIA > n0 && falhaAberta.has(c.obra_id)) voltaram.push(c.obra_id);
      if (!out) continue;
      const feito = out.fechar ? null : await agir(c, T, st, out);
      const linha: any = {
        obra_id: c.obra_id, grupo_id: c.grupo, desde: c.desde, ultima_msg_em: c.ultima, avaliado_ate: st.avaliado_ate,
        precisa_resposta: !!st.parecer?.precisa_resposta, ja_respondida: !!st.parecer?.ja_respondida,
        resumo: st.parecer?.resumo || null, urgente: !!st.parecer?.urgente, parecer: st.parecer || null,
        vendedor_id: c.vendedor_id || null, vendedor_avisado_em: st.vend_em || null,
        posvenda_avisado_em: st.pos_em || null, fds_avisado_em: st.fds_em || null,
      };
      if (out.fechar) {
        linha.fechado_em = T.toISOString(); linha.fechado_como = out.fechar; linha.fechado_por = 'Isabela';
        resumo.descartadas.push({ contrato: c.contrato, como: out.fechar, motivo: st.parecer?.motivo });
      } else {
        resumo.avisos.push({ contrato: c.contrato, ...feito });
      }
      if (!simular) {
        if (aberto) await admin.from('atendimento_espera').update(linha).eq('id', aberto.id);
        else await admin.from('atendimento_espera').insert(linha);
      }
    }
    if (!simular) {
      if (voltaram.length) await admin.rpc('atendimento_falha_ia_voltou', { p_obras: voltaram, p_como: 'leu' });
      if (saiuDaLista.length) await admin.rpc('atendimento_falha_ia_voltou', { p_obras: saiuDaLista, p_como: 'saiu_da_lista' });
    }
    if (falhas.length) resumo.falhas_ia = falhas;
    if (voltaram.length || saiuDaLista.length) resumo.falhas_ia_fechadas = { leu: voltaram.length, saiu_da_lista: saiuDaLista.length };
    return json({ ok: true, simular, chamadas_ia: chamadasIA, ...resumo });
  } catch (err) {
    return json({ erro: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
