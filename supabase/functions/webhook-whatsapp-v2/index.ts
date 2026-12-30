import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { avisarEquipe, semSegredo } from './avisar_equipe.ts';
import { fetchT } from './fetch_seguro.ts';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
// 12/12: a resposta passa pela semSegredo (avisar_equipe.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
}

const TRIVIAIS = ['ok', 'okay', 'blz', 'beleza', 'obrigado', 'obrigada', 'obg', 'vlw', 'valeu',
  'bom dia', 'boa tarde', 'boa noite', 'oi', 'ola', 'ta bom', 'tá bom',
  'perfeito', 'show', 'top', 'joia', 'jóia', '👍', '🙏', '❤️', '😊'];
const ASSINATURA = 'equipe polaris energia solar';

function achaUrl(o: any): string | null {
  if (!o || typeof o !== 'object') return null;
  const chaves = ['audioUrl', 'imageUrl', 'documentUrl', 'videoUrl', 'stickerUrl', 'url', 'fileUrl', 'link'];
  for (const k of chaves) {
    const v = o[k];
    if (typeof v === 'string' && v.startsWith('http')) return v;
  }
  return null;
}
function achaNum(o: any, chaves: string[]): number | null {
  if (!o) return null;
  for (const k of chaves) {
    const v = o[k];
    if (typeof v === 'number' && isFinite(v)) return Math.round(v);
    if (typeof v === 'string' && v.trim() !== '' && isFinite(Number(v))) return Math.round(Number(v));
  }
  return null;
}
function com55(tel?: string | null) {
  const d = String(tel || '').replace(/\D/g, '');
  if (d.length < 10) return '';
  return d.length <= 11 && !d.startsWith('55') ? '55' + d : d;
}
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

// 15/12 (noite): o texto do cliente que vai para a IA. Com a palavra senha, passa pela regra do banco
// com a obra (mascarar_credenciais_obra): com a pergunta do Wi-Fi aberta, "a senha é joaozinho" também
// esconde, mesmo sem a palavra Wi-Fi. Se o banco não responder, vale a regra daqui (sem a obra).
// 16/12 (v21): a palavra solta, do tamanho de uma senha (8 a 63 caracteres), também passa pelo banco: logo
// depois de a equipe pedir a senha ("E qual a senha?") ou de o cliente escrever só "Senha", ela é a senha
// (senha_solta_pedida) e vai à IA como "Senha: ***". A regra daqui não sabe das mensagens anteriores.
async function textoParaIA(admin: any, texto: string, obraId: string | null): Promise<string> {
  if (obraId && (/(senha|password|passw|\bpwd\b|\bpin\b|\bpass\b)/i.test(texto) || /^\S{8,63}$/.test(texto.trim()))) {
    try {
      const { data, error } = await admin.rpc('mascarar_credenciais_obra', { p_texto: texto, p_obra: obraId });
      if (!error && typeof data === 'string') return mascara(data);   // o e-mail sai pela mascara()
    } catch (_) { /* cai na regra daqui */ }
  }
  return mascara(texto);
}

// ===== A enquete (v22, 16/12) =====
// os nomes das opções de uma enquete ou de um voto ({options: [{name}]})
function opcoesDe(o: any): string[] {
  return (Array.isArray(o?.options) ? o.options : []).map((x: any) => String(x?.name ?? '').trim()).filter(Boolean);
}

// Depois da espera: a confirmação ao cliente, em cima da enquete, e o aviso à pós-venda. Quem decide se manda e o
// texto é o banco (enquete_voto_confirmar): só o voto mais novo de cada pessoa, e a mesma escolha não é confirmada
// duas vezes. Sem nada enviado, o voto fica sem a marca de confirmado.
async function confirmarVoto(admin: any, votoId: number, esperaSeg: number, cfg: (k: string, d: string) => Promise<string>) {
  if (esperaSeg > 0) await new Promise((res) => setTimeout(res, esperaSeg * 1000));
  const { data: c, error } = await admin.rpc('enquete_voto_confirmar', { p_voto: votoId });
  if (error || !c?.mandar) return { mandou: false, motivo: error?.message || c?.motivo || null };
  const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
  const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
  const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
  let msgId: string | null = null;
  if (ZI && ZT && ZC && c.grupo_id && c.texto_cliente) {
    const manda = async (corpo: Record<string, unknown>): Promise<string | null> => {
      try {
        const r = await fetchT(`https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`, {
          method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC }, body: JSON.stringify(corpo),
        });
        const j = await r.json().catch(() => ({}));
        return r.ok ? (j?.messageId || j?.id || null) : null;
      } catch (_) {
        return null;
      }
    };
    msgId = await manda({ phone: c.grupo_id, message: c.texto_cliente, ...(c.citar ? { messageId: c.citar } : {}) });
    // se responder em cima da enquete não for aceito, vai sem a citação
    if (!msgId && c.citar) msgId = await manda({ phone: c.grupo_id, message: c.texto_cliente });
  }
  let avisou = false;
  if (c.texto_equipe) {
    try {
      const { data: pv } = await admin.from('equipe').select('telefone')
        .eq('resp_posvenda', true).eq('ativo', true).not('telefone', 'is', null).limit(1).maybeSingle();
      const C = { avisos_destino: await cfg('avisos_destino', ''), posvenda_grupo_id: await cfg('posvenda_grupo_id', '') };
      const envio = await avisarEquipe({ C, tipo: 'brinde', texto: c.texto_equipe, privado: com55(pv?.telefone) });
      avisou = envio.ok;
    } catch (_) { /* o voto já está gravado; o brinde a entregar aparece na lista das 8h */ }
  }
  if (msgId || avisou) await admin.rpc('enquete_voto_confirmado', { p_voto: votoId, p_msg: msgId, p_avisou: avisou });
  return { mandou: !!msgId, avisou };
}

// ===== A IA que classifica (v12, 11/12) =====
// O modelo sai da config (ia_modelo), não do código. Os modelos da geração 5 (o Haiku 5.5
// entre eles) pensam, e o pensamento conta dentro do max_tokens: o teto sobe para caber. O
// esforço sai de ia_esforco (baixo, se nenhum foi dado). Sem pensar ("sem_pensar") o Haiku 5.5
// às vezes responde ao cliente em vez de classificar ("De nada! ...", "Não consigo...": 13
// de 42 no teste de 11/12); pensando pouco (esforço baixo), nenhuma. A documentação da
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

// o formato da classificação (o mesmo JSON que o texto do pedido descreve)
const FORMATO_CLASSIFICACAO = {
  type: 'object',
  properties: {
    contexto: { type: 'string', enum: ['indicacao', 'iptu', 'tecnico', 'conta', 'reclamacao', 'elogio', 'sair', 'agendamento', 'geral'] },
    confianca: { type: 'integer' },
    nome_indicado: ouNulo('string'),
    telefone_indicado: ouNulo('string'),
    resumo: { type: 'string' },
  },
  required: ['contexto', 'confianca', 'nome_indicado', 'telefone_indicado', 'resumo'],
  additionalProperties: false,
};

// os exemplos que a equipe corrigiu entram no pedido (os 25 mais novos)
async function exemplosClassificacao(admin: any): Promise<string> {
  const { data: ex } = await admin.from('classificacoes_exemplo')
    .select('texto,contexto').order('criado_em', { ascending: false }).limit(25);
  return (ex || []).length
    ? '\n\nExemplos já corrigidos pela equipe:\n' + (ex || []).map((e: any) => `"${e.texto}" → ${e.contexto}`).join('\n') : '';
}

async function classificarIA(chave: string, texto: string, modelo: string, esforco: string, bloco: string) {
  const sistema = `Você classifica mensagens que clientes de uma empresa de energia solar (Polaris, interior de São Paulo) enviam no grupo de WhatsApp da obra.

Contextos: indicacao, iptu, tecnico, conta, reclamacao, elogio, sair, agendamento, geral.

- indicacao: indica alguém, menciona parente/amigo/vizinho interessado, passa contato de terceiro
- iptu: desconto de IPTU sustentável
- tecnico: problema no sistema, geração baixa, inversor, app, limpeza, infiltração
- conta: dúvida sobre conta de luz, compensação, fatura
- reclamacao: insatisfação, cobrança de retorno, ameaça de cancelamento
- elogio: agradecimento ou elogio relevante
- sair: pedido EXPLÍCITO para parar de receber mensagens ou sair do grupo. Avisar que vai sair de casa ("vou sair daqui a pouco", "hoje vou sair") ou pedir para continuar informado ("mantenha-me informado") NÃO é sair. Cancelar outra coisa (contrato, visita, pedido) ou dizer que vai embora também NÃO é sair
- agendamento: remarcar, confirmar ou perguntar sobre data
- geral: sem ação necessária

No interior indicam de forma indireta ("minha irmã perguntou quanto custou o seu"). Isso é indicacao. Passar o contato da Polaris para alguém ("dei o número de vocês pra minha vizinha") também é.
Mas citar outra pessoa não basta: só é indicacao quando alguém de fora da obra tem interesse em energia solar (orçamento, preço, instalar). Pedir para mandar algo a alguém, lembrar ou avisar alguém, dizer que alguém da casa vai ligar ou que um telefone é de outra pessoa NÃO é indicacao.${bloco}

Responda APENAS com JSON:
{"contexto":"...","confianca":0-10,"nome_indicado":null,"telefone_indicado":null,"resumo":"até 8 palavras"}`;
  const t0 = Date.now();
  const r = await fetchT('https://api.anthropic.com/v1/messages', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'x-api-key': chave, 'anthropic-version': '2023-06-01' },
    body: JSON.stringify(pedidoIA({ max_tokens: 300, system: sistema, messages: [{ role: 'user', content: texto }] }, modelo, esforco, FORMATO_CLASSIFICACAO)),
  }, 60000);
  if (!r.ok) throw new Error('IA respondeu ' + r.status);
  const d = await r.json();
  const bruto = (d.content || []).filter((c: any) => c.type === 'text').map((c: any) => c.text).join('');
  const p = JSON.parse(bruto.replace(/```json|```/g, '').trim());
  return { p, ms: Date.now() - t0, uso: d.usage || null, fim: d.stop_reason || null };
}

// v7 (02/12): o PRIVADO da Isabela também entra. Telefone de obra → a mensagem vai
// para a obra (grupo_id = o telefone) e segue o caminho de sempre, e a escada passa a
// vê-la; telefone da equipe é ignorado; número desconhecido fica em contato_privado e
// avisa a pós-venda. ?simular=1 devolve a rota sem gravar nem mandar nada.
// v8 (07/12): no grupo do pós-venda, a resposta "ok", "não", "texto:" ou "desfaz" a uma
// mensagem de aprovação decide a mensagem da régua (aprovacao_grupo_responder).
// v9 (07/12): o aviso de número desconhecido no privado e o "pediu para sair?" saem pelo
// avisar_equipe.ts (tipos privado_desconhecido e optout). config.avisos_destino pode
// mandá-los ao grupo do pós-venda, com menção; tipo fora da lista continua no privado.
// v10 (09/12): no grupo do pós-venda, pedir a lista ("lista", "o que tem pra aprovar?") faz a
// aprovacao-grupo mandar o que espera aprovação, e o "ok todos" sem citar manda o que ainda não
// tinha vindo ao grupo. A chamada segue em segundo plano (EdgeRuntime.waitUntil).
// v11 (10/12): o grupo do pós-venda é gravado inteiro (grupo_posvenda_mensagens) e a Isabela responde
// a quem a chama, pela isabela-grupo; o "sim"/"não" a uma proposta dela vai direto, sem IA.
// v12 (11/12): o modelo da classificação sai da config (ia_modelo, ia_esforco), com o pedido certo
// para o Haiku 5.5 (esforço baixo e a resposta no formato fechado), e ?teste_ia=1 compara modelos
// em textos de verdade, sem gravar. v15 (11/12): o pedido diz o que não é indicação (no teste, o
// Haiku 5.5 marcou como indicação "Vou lembrar o Vagner agora" e "Pode mandar para o Pedro Henrique"), e
// que cancelar outra coisa ou ir embora não é sair ("Isso, verifica para cancelar, por gentileza").
// v17 (11/12): a máscara de senha é a regra do banco (mascarar_credenciais): a de antes escondia só
// a palavra seguinte a "senha", e "A senha do Wi-Fi é: X" ia inteira para o aviso. E a IA classifica
// o texto já mascarado: até aqui ela recebia a mensagem crua, com a senha.
// v20 (15/12, noite): a máscara nova, igual à do banco: depois de "Senha:", a linha inteira; numa conversa
// de Wi-Fi, "senha é X" e "senha X" também. A pergunta do agendamento passou a pedir rede e senha. E a IA
// recebe o texto mascarado pela regra do banco com a obra (textoParaIA): com a pergunta do Wi-Fi aberta,
// "a senha é joaozinho" esconde mesmo sem a palavra Wi-Fi.
// v21 (16/12): a senha mandada sozinha, numa mensagem só dela, logo depois de a equipe pedir a senha ou de o
// cliente escrever só "Senha" (3605, 08h33 de 16/12), também não vai à IA: a palavra solta passa pela regra do
// banco com a obra (textoParaIA → mascarar_credenciais_obra → senha_solta_pedida). O que fica gravado, o gatilho
// mascara_credencial já esconde.
// v22 (16/12, noite): o voto numa enquete nossa (o brinde e o Google; Vitor: "a parte do brinde poderíamos fazer por
// enquete fone ou copo"). O voto chega como mensagem do grupo com pollVote {pollMessageId, options}; até a v21 ele era
// gravado sem texto ("[chatLid]") e se perdia. Agora vira texto legível ("🗳️ Votou na enquete: ..."), tipo e metodo
// 'enquete' (fora da IA e da escada), e o banco aplica o voto (enquete_votar). Passados enquete_confirma_seg (20 s) sem
// voto mais novo da mesma pessoa, a confirmação vai ao cliente, em cima da enquete, e o aviso à pós-venda (tipo brinde):
// confirmarVoto. A cópia da nossa enquete (poll) também vira texto e marca a entrega (enquete_copia).
Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  // solta a trava de mensagem repetida se a gravação falhar, para a Z-API poder
  // entregar de novo
  let soltarTrava: (() => Promise<unknown>) | null = null;
  try {
    const url = new URL(req.url);
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    const { data: tk } = await admin.from('config').select('valor').eq('chave', 'webhook_token').maybeSingle();
    if (!tk || url.searchParams.get('t') !== tk.valor) return json({ error: 'Não autorizado.' }, 403);

    const body = await req.json().catch(() => ({}));

    // ?teste_ia=1 (v12, 11/12): classifica uma lista de textos com o modelo pedido, do mesmo
    // jeito que o ao vivo, e não grava nada. É como se compara um modelo novo com o de agora
    // antes de trocar a config (ia_modelo). Corpo: { textos: [...], modelo?, esforco?, paralelo? }.
    if (url.searchParams.get('teste_ia') === '1') {
      const textos: string[] = (Array.isArray(body.textos) ? body.textos : []).slice(0, 200).map((t: any) => String(t ?? ''));
      const { data: cf } = await admin.from('config').select('chave,valor').in('chave', ['anthropic_key', 'ia_modelo', 'ia_esforco']);
      const K: Record<string, string> = {};
      (cf || []).forEach((c: any) => { K[c.chave] = c.valor; });
      if (!K.anthropic_key) return json({ erro: 'sem chave da IA' }, 500);
      const modelo = String(body.modelo || K.ia_modelo || MODELO_PADRAO);
      const esforco = String(body.esforco ?? K.ia_esforco ?? '');
      const bloco = await exemplosClassificacao(admin);
      // poucos pedidos de cada vez, de novo no limite da API (429/529) e nada começa depois de
      // 110 s: o teste não pode disputar com as mensagens de verdade nem passar do tempo da função
      const paralelo = Math.max(1, Math.min(6, parseInt(String(body.paralelo ?? '3'), 10) || 3));
      const ate = Date.now() + 110000;
      const resultados: any[] = new Array(textos.length);
      let prox = 0;
      const trabalhar = async () => {
        while (prox < textos.length && Date.now() < ate) {
          const i = prox++;
          for (let tentativa = 1; ; tentativa++) {
            try {
              const r = await classificarIA(K.anthropic_key, mascara(textos[i]), modelo, esforco, bloco);
              resultados[i] = { i, contexto: r.p.contexto || 'geral', confianca: r.p.confianca ?? 0,
                nome_indicado: r.p.nome_indicado || null, telefone_indicado: r.p.telefone_indicado || null,
                resumo: r.p.resumo || null, ms: r.ms, fim: r.fim, uso: r.uso, tentativas: tentativa };
              break;
            } catch (e) {
              const msg = String((e as Error)?.message || e);
              if (/ (429|529)$/.test(msg) && tentativa < 6 && Date.now() < ate) {
                await new Promise((res) => setTimeout(res, Math.min(15000, 2500 * tentativa)));
                continue;
              }
              resultados[i] = { i, erro: msg.slice(0, 200), tentativas: tentativa };
              break;
            }
          }
        }
      };
      await Promise.all(Array.from({ length: Math.min(paralelo, textos.length) }, trabalhar));
      for (let i = 0; i < textos.length; i++) if (!resultados[i]) resultados[i] = { i, erro: 'não deu tempo' };
      return json({ ok: true, teste_ia: true, modelo, esforco, n: textos.length, resultados });
    }

    // ?simular=1: diz o que faria com a mensagem, sem gravar, sem IA e sem mandar nada
    const simular = url.searchParams.get('simular') === '1';
    const grupo: string = String(body.phone || body.chatId || body.groupId || '');
    if (!grupo) return json({ ok: true, ignorado: 'sem conversa' });
    if (body.isNewsletter === true || body.broadcast === true || grupo.includes('@broadcast') || grupo.includes('@newsletter')) {
      return json({ ok: true, ignorado: 'canal ou lista de transmissão' });
    }
    const ehGrupo = grupo.includes('-group');
    if (!ehGrupo && body.isGroup === true) return json({ ok: true, ignorado: 'grupo sem id' });

    const cfg = async (k: string, d: string) => {
      const { data } = await admin.from('config').select('valor').eq('chave', k).maybeSingle();
      return data?.valor ?? d;
    };
    const fromMe = body.fromMe === true;
    const CAMPOS_OBRA = 'id, cliente, contrato, vendedor_id, iptu_avisado_em, iptu_respondido_em, optin_pedido_em, optin_em, optout_em, aceite_em, aceite_pedido_em, nps_enviado_em';

    // ===== Grupo do pós-venda (v8, 07/12; v11, 10/12) =====
    // v8: aprovar as mensagens da régua pelo grupo. Quem decide é o banco (aprovacao_grupo_responder):
    // quem respondeu, a que mensagem e a mesma regra do regua_decidir; só aprova quem está em
    // config.aprovacao_grupo_pode. Aqui só volta ao grupo a confirmação, respondendo à pessoa.
    // v11: toda mensagem do grupo fica gravada (grupo_posvenda_mensagens, a nossa também), e quem chama
    // a Isabela ("Isabela, ...", "..., Isabela?", @ ou respondendo a ela) recebe a resposta da
    // isabela-grupo, em segundo plano. O "sim"/"não" a uma proposta dela vai direto para a
    // isabela-grupo (confirmar), sem IA; o resto passa primeiro pela aprovação, e só a conversa (o que
    // não é "ok 3", "lista"...) chega à Isabela. O grupo não é de obra: sem isto, a obra_do_grupo o dá
    // como "grupo interno".
    if (ehGrupo) {
      const pvGrupo = String(await cfg('posvenda_grupo_id', '')).trim();
      if (pvGrupo && grupo === pvGrupo) {
        if (simular) return json({ ok: true, simular: true, rota: 'grupo_posvenda', de_nos: fromMe });
        let g: any = null;
        if ((await cfg('isabela_grupo_gravar', '0')) === '1') {
          const { data, error } = await admin.rpc('grupo_posvenda_gravar', { p: body });
          if (!error) g = data;
        }
        if (fromMe) return json({ ok: true, ignorado: 'nossa, no grupo do pós-venda', gravada: !!g });
        if (g?.rota === 'repetida') return json({ ok: true, ignorado: 'repetida' });
        const agenteAtivo = (await cfg('isabela_grupo_ativo', '0')) === '1';
        const msgId: string | null = body.messageId || body.id || null;
        const foneDe: string | null = body.participantPhone || body.senderPhone || null;

        // A postagem (aprovacao-grupo) leva até 2 minutos, com a pausa entre as mensagens, e a Isabela
        // leva de 10 a 60 s: o webhook responde já e elas seguem em segundo plano
        // (EdgeRuntime.waitUntil). Sem ele, espera só o pedido sair; a outra função continua sozinha.
        const tarefas: Promise<unknown>[] = [];
        const chama = (funcao: string, corpo: Record<string, unknown>) => {
          tarefas.push((async () => {
            try {
              const ct = await cfg('cron_token', '');
              await fetch(`${Deno.env.get('SUPABASE_URL')}/functions/v1/${funcao}`, {
                method: 'POST', headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ token: ct, ...corpo }),
              });
            } catch (_) { /* a postagem fica para o horário automático; a pergunta, para ser feita de novo */ }
          })());
        };
        const solta = async () => {
          if (!tarefas.length) return;
          const er = (globalThis as any).EdgeRuntime;
          if (er && typeof er.waitUntil === 'function') {
            er.waitUntil(Promise.allSettled(tarefas));
          } else {
            await Promise.race([Promise.allSettled(tarefas), new Promise((res) => setTimeout(res, 5000))]);
          }
        };

        // o "sim" ou o "não" a uma proposta da Isabela (o banco já viu que é isso)
        if (agenteAtivo && g?.rota === 'acao') {
          chama('isabela-grupo', { confirmar: { proposta_msg_id: g.proposta_msg_id, decisao: g.decisao, fone: foneDe, msg_id: msgId } });
          await solta();
          return json({ ok: true, isabela: 'confirmar' });
        }

        let ap: any = null;
        let confirmou = false;
        if ((await cfg('aprovacao_grupo_ativa', '0')) === '1') {
          const { data, error: eAp } = await admin.rpc('aprovacao_grupo_responder', { p: body });
          if (eAp) return json({ ok: false, erro: 'aprovacao_grupo: ' + eAp.message });
          ap = data;
          if (ap?.responder) {
            const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
            const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
            const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
            if (ZI && ZT && ZC) {
              try {
                const corpo: Record<string, unknown> = { phone: grupo, message: ap.responder };
                if (ap.citar) corpo.messageId = ap.citar;
                const r = await fetchT(`https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`, {
                  method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
                  body: JSON.stringify(corpo),
                });
                const j = await r.json().catch(() => ({}));
                const mid = r.ok ? (j?.messageId || j?.id || null) : null;
                confirmou = !!mid;
                if (mid && Array.isArray(ap.confirmar_ids) && ap.confirmar_ids.length) {
                  await admin.rpc('aprovacao_grupo_registrar', {
                    p_tipo: 'confirmacao', p_message_id: mid, p_regua_ids: ap.confirmar_ids,
                    p_lote: null, p_ordem: null, p_texto: null,
                  });
                }
              } catch (_) { /* a decisão já está gravada; a aba Hoje mostra */ }
            }
          }
          // texto ajustado: a versão nova vai ao grupo para o ok
          if (Array.isArray(ap?.repostar) && ap.repostar.length) chama('aprovacao-grupo', { itens: ap.repostar });
          // v10 (09/12): pediram a lista ("todas") ou o "ok todos" achou o que ainda não veio ao grupo ("novas")
          if (ap?.postar === 'todas' || ap?.postar === 'novas') chama('aprovacao-grupo', { modo: ap.postar });
        }

        // v11: a conversa (o que a aprovação não tratou) chega à Isabela quando ela foi chamada
        let isabela = false;
        if (agenteAtivo && g?.chamou && msgId && (!ap || ap.acao === 'conversa')) {
          chama('isabela-grupo', { msg_id: msgId });
          isabela = true;
        }
        await solta();
        if (!ap && !isabela) return json({ ok: true, ignorado: 'grupo do pós-venda', gravada: !!g });
        return json({ ok: true, aprovacao: ap?.acao ?? null, confirmou, postar: ap?.postar ?? null, isabela });
      }
    }

    // ===== De quem é a conversa =====
    // Grupo: um grupo pode estar em mais de uma obra (a da visita do plano herda o
    // grupo do cliente, e a manutenção nova que "puxa o cadastro" também). Com duas,
    // o maybeSingle() direto em `obras` dava erro e a mensagem era descartada como
    // "grupo interno" — a Tays e o Júnior ficaram invisíveis de 26/09 e 02/10 a
    // 15/10. Quem escolhe a obra dona é o banco (obra_do_grupo).
    // Privado (02/12): a conversa é o telefone. Telefone da equipe é aviso da Isabela
    // ou resposta da equipe a ele (ignorado); telefone de obra entra na obra
    // (obra_por_fone); número desconhecido vira aviso à pós-venda, logo abaixo.
    const privado = !ehGrupo;
    let donaId: string | null = null;
    let desconhecido = false;
    if (ehGrupo) {
      const { data } = await admin.rpc('obra_do_grupo', { p_grupo: grupo });
      donaId = data || null;
      if (!donaId) return json({ ok: true, ignorado: 'grupo interno' });
    } else {
      if ((await cfg('privado_ativo', '0')) !== '1') return json({ ok: true, ignorado: 'não é grupo' });
      const temFone = !grupo.includes('@') && grupo.replace(/\D/g, '').length >= 10;
      if (temFone) {
        const { data: membro } = await admin.rpc('equipe_por_fone', { p_fone: grupo });
        if (membro?.id) return json({ ok: true, ignorado: 'privado da equipe', simular });
        const { data } = await admin.rpc('obra_por_fone', { p_fone: grupo });
        donaId = data || null;
      }
      if (!donaId) {
        // o que a Isabela manda para quem não é cliente nem da equipe não interessa aqui
        if (fromMe) return json({ ok: true, ignorado: 'enviada para quem não é cliente', simular });
        desconhecido = true;
      }
    }
    const { data: obra } = donaId
      ? await admin.from('obras').select(CAMPOS_OBRA).eq('id', donaId).maybeSingle()
      : { data: null };
    if (!obra && !desconhecido) return json({ ok: true, ignorado: 'obra não encontrada' });

    let texto = '';
    let tipo = 'texto';
    let midiaUrl: string | null = null;
    let midiaMime: string | null = null;
    let midiaSeg: number | null = null;

    if (body.sticker) {
      tipo = 'figurinha'; texto = '[figurinha]';
      midiaUrl = achaUrl(body.sticker); midiaMime = body.sticker.mimeType || null;
    } else if (body.reaction) {
      tipo = 'reacao'; texto = '[reação ' + (body.reaction.value || body.reaction.emoji || '') + ']';
    } else if (body.pollVote) {
      // v22: o voto numa enquete (options vazio: a pessoa tirou o voto)
      tipo = 'enquete';
      const marcadas = opcoesDe(body.pollVote);
      texto = marcadas.length ? '🗳️ Votou na enquete: ' + marcadas.join(' · ') : '🗳️ Tirou o voto da enquete';
    } else if (body.poll) {
      // v22: a cópia de uma enquete que saiu pelo número da Isabela
      tipo = 'enquete';
      const ops = opcoesDe(body.poll);
      texto = '📊 Enquete: ' + String(body.poll.question || '').trim() + (ops.length ? '\n' + ops.map((o) => '○ ' + o).join('\n') : '');
    } else if (body.text?.message) texto = body.text.message;
    else if (typeof body.text === 'string') texto = body.text;
    else if (body.message?.text) texto = body.message.text;
    else if (body.image) {
      tipo = 'imagem'; texto = body.image.caption || '[imagem]';
      midiaUrl = achaUrl(body.image); midiaMime = body.image.mimeType || null;
    } else if (body.document) {
      tipo = 'documento'; texto = body.document.caption || '[documento]';
      midiaUrl = achaUrl(body.document); midiaMime = body.document.mimeType || null;
    } else if (body.audio) {
      tipo = 'audio'; texto = '[áudio]';
      midiaUrl = achaUrl(body.audio); midiaMime = body.audio.mimeType || null;
      midiaSeg = achaNum(body.audio, ['seconds', 'duration', 'segundos']);
    } else if (body.video) {
      tipo = 'video'; texto = body.video.caption || '[vídeo]';
      midiaUrl = achaUrl(body.video); midiaMime = body.video.mimeType || null;
      midiaSeg = achaNum(body.video, ['seconds', 'duration']);
    }

    // Qualquer outro formato que a Z-API mande e a gente ainda não trate:
    // guarda o nome do campo em vez de gravar linha vazia.
    if (!texto.trim()) {
      const conhecidos = ['phone', 'chatId', 'groupId', 'messageId', 'id', 'fromMe', 'momment', 'status',
        'senderName', 'senderPhone', 'participantPhone', 'participantName', 'chatName', 'instanceId',
        'connectedPhone', 'type', 'isGroup', 'isNewsletter', 'waitingMessage', 'broadcast', 'referenceMessageId',
        'externalAdReply', 'forwarded', 'fromApi', 'photo', 'senderLid', 'participantLid'];
      const extra = Object.keys(body).filter((k) => !conhecidos.includes(k) && body[k] != null);
      texto = extra.length ? '[' + extra[0] + ']' : '[mensagem sem texto]';
      if (tipo === 'texto' && extra.length) tipo = 'outro';
    }

    const zapiId: string | null = body.messageId || body.id || null;
    const limpo = texto.trim();
    const remetenteFone = privado
      ? (fromMe ? null : grupo)
      : (body.participantPhone || body.senderPhone || null);
    const remetenteNome = body.senderName || body.participantName || body.chatName || null;
    const midia = { midia_url: midiaUrl, midia_mime: midiaMime, midia_segundos: midiaSeg, zapi_message_id: zapiId };

    const semConteudoMsg = tipo === 'figurinha' || tipo === 'reacao' || tipo === 'outro' || tipo === 'enquete';
    if (simular) {
      return json({ ok: true, simular: true, rota: privado ? (desconhecido ? 'privado_desconhecido' : 'privado_cliente') : 'grupo',
        obra: obra?.cliente || null, contrato: obra?.contrato || null, de_nos: fromMe, tipo, texto: limpo.slice(0, 80) });
    }

    // A Z-API entrega de novo o mesmo recado (mesmo messageId, mesmo texto) segundos
    // depois, e o webhook gravava todas as cópias: "vou mandar pra minha nora" virou
    // três indicações. A trava é atômica no banco (webhook_ja_visto). Edição — mesmo
    // messageId com texto novo — continua entrando como antes.
    if (zapiId) {
      const { data: jaVisto, error: eVisto } = await admin.rpc('webhook_ja_visto', { p_id: zapiId, p_texto: limpo });
      if (!eVisto && jaVisto === true) return json({ ok: true, ignorado: 'repetida' });
      // async: o rpc() do supabase-js só tem then(), e o catch() de quem chama precisa de Promise
      if (!eVisto) soltarTrava = async () => { await admin.rpc('webhook_esquecer', { p_id: zapiId, p_texto: limpo }); };
    }

    // ===== Número que não é de obra nem da equipe, no privado (02/12) =====
    // Fica em contato_privado (um por número) e a pós-venda é avisada, no máximo uma
    // vez por número a cada 24 h e privado_aviso_max_dia por dia.
    if (desconhecido) {
      if (semConteudoMsg) return json({ ok: true, ignorado: 'privado sem conteúdo' });
      const digitos = grupo.includes('@') ? '' : grupo.replace(/\D/g, '');
      const chave = digitos ? (digitos.length > 11 && digitos.startsWith('55') ? digitos.slice(2) : digitos) : grupo;
      const { data: reg } = await admin.rpc('contato_privado_registrar', {
        p_chave: chave, p_fone: digitos || null, p_nome: remetenteNome, p_texto: limpo,
        p_intervalo_h: 24, p_max_dia: parseInt(await cfg('privado_aviso_max_dia', '10'), 10),
      });
      let avisou = false;
      if (reg?.avisar && (await cfg('privado_desconhecido_aviso', '0')) === '1') {
        try {
          const { data: pv } = await admin.from('equipe').select('telefone')
            .eq('resp_posvenda', true).eq('ativo', true).not('telefone', 'is', null).limit(1).maybeSingle();
          const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
          const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
          const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
          const fone = com55(pv?.telefone);
          if (fone && ZI && ZT && ZC) {
            const foneBR = digitos.length >= 12
              ? `(${digitos.slice(2, 4)}) ${digitos.slice(4, -4)}-${digitos.slice(-4)}` : (digitos || 'sem número');
            const aviso = `📩 *Mensagem no privado da Isabela*\n\n`
              + `De: *${remetenteNome || 'sem nome'}* · ${foneBR}\n`
              + `_"${mascara(reg?.ultimo_texto || limpo).slice(0, 300)}"_\n\n`
              + `Esse número não é de nenhuma obra nem da equipe. Pode ser cliente com outro número, alguém da família ou alguém interessado.`
              + (digitos ? `\n\nPara responder pelo seu WhatsApp: wa.me/${digitos}` : '')
              + `\n\n— Isabela ☀️`;
            // privado ou grupo do pós-venda: quem decide é config.avisos_destino (07/12)
            const C = { avisos_destino: await cfg('avisos_destino', ''), posvenda_grupo_id: await cfg('posvenda_grupo_id', '') };
            const envio = await avisarEquipe({ C, tipo: 'privado_desconhecido', texto: aviso, privado: fone });
            avisou = envio.ok;
          }
        } catch (_) { /* o contato já está guardado */ }
      }
      return json({ ok: true, privado: true, desconhecido: true, mensagens: reg?.mensagens ?? null, avisou });
    }
    if (!obra) return json({ ok: true, ignorado: 'obra não encontrada' });

    // ===== Voto numa enquete nossa (v22, 16/12) =====
    // Fica gravado como texto legível, fora da IA e da escada (tipo e metodo 'enquete'), e o banco aplica o voto
    // (enquete_votar: o brinde e a avaliação dita pelo cliente; o voto de alguém da equipe não muda nada). A
    // confirmação ao cliente e o aviso à pós-venda saem depois da espera, em segundo plano (confirmarVoto).
    if (body.pollVote && !fromMe) {
      let membroV: any = null;
      if (remetenteFone && !privado) {
        const { data } = await admin.rpc('equipe_por_fone', { p_fone: remetenteFone });
        if (data?.id) membroV = data;
      }
      const { data: mv, error: eMv } = await admin.from('mensagens_recebidas').insert({
        obra_id: obra.id, grupo_id: grupo, remetente_nome: membroV ? membroV.nome : remetenteNome,
        remetente_fone: remetenteFone, texto: limpo.slice(0, 2000), tipo: 'enquete', contexto: 'enquete',
        confianca: 9, metodo: 'enquete', da_equipe: !!membroV, lida_em: new Date().toISOString(),
        nps_checada_em: new Date().toISOString(), ...midia,
      }).select('id').single();
      if (eMv) {
        if (soltarTrava) await soltarTrava().catch(() => {});
        return json({ error: eMv.message }, 500);
      }
      const { data: vt, error: eVt } = await admin.rpc('enquete_votar', { p: {
        poll_message_id: String(body.pollVote.pollMessageId || ''), voto_message_id: zapiId,
        fone: remetenteFone, opcoes: opcoesDe(body.pollVote), mensagem_id: mv.id, da_equipe: !!membroV,
      } });
      if (eVt) return json({ ok: true, enquete: 'erro', erro: eVt.message, obra: obra.cliente });
      if (vt?.confirmar && vt?.voto_id) {
        const espera = Math.max(0, Math.min(60, parseInt(await cfg('enquete_confirma_seg', '20'), 10) || 0));
        const tarefa = confirmarVoto(admin, Number(vt.voto_id), espera, cfg).catch(() => null);
        const er = (globalThis as any).EdgeRuntime;
        if (er && typeof er.waitUntil === 'function') er.waitUntil(tarefa);
        else await tarefa;
      }
      return json({ ok: true, obra: obra.cliente, enquete: !vt?.conhecida ? 'desconhecida'
        : vt?.repetido ? 'repetido' : vt?.da_equipe ? 'equipe' : vt?.removido ? 'tirou' : (vt?.valor ?? 'nada') });
    }

    // ===== Mensagem da nossa equipe? =====
    let daEquipe = false;
    let quemRespondeu: string | null = null;
    if (fromMe) { daEquipe = true; quemRespondeu = 'Sistema/Polaris'; }
    if (!daEquipe && remetenteFone && !privado) {
      const { data: membro } = await admin.rpc('equipe_por_fone', { p_fone: remetenteFone });
      if (membro?.id) { daEquipe = true; quemRespondeu = membro.nome; }
    }

    if (daEquipe) {
      // 02/12: além da assinatura, o que a Z-API diz que saiu pela API (fromApi) é
      // automático — as fotos do relatório, o aniversário e o "obrigado pela nota" não
      // têm assinatura e fechavam a espera do cliente como se alguém tivesse respondido.
      // O campo não é documentado: fica gravado (via_api) para conferir.
      const viaApi = fromMe && typeof body.fromApi === 'boolean' ? body.fromApi : null;
      const automatica = limpo.toLowerCase().includes(ASSINATURA) || viaApi === true;
      await admin.from('mensagens_recebidas').insert({
        obra_id: obra.id, grupo_id: grupo, remetente_nome: quemRespondeu,
        remetente_fone: remetenteFone, texto: limpo.slice(0, 2000), tipo,
        contexto: automatica ? 'automatica' : 'resposta_equipe',
        da_equipe: true, lida_em: new Date().toISOString(), metodo: 'equipe',
        nps_checada_em: new Date().toISOString(), via_api: viaApi, ...midia,
      });
      // v22: a cópia de uma enquete nossa voltou do grupo do cliente (a prova de que chegou)
      if (body.poll && zapiId) await admin.rpc('enquete_copia', { p_msg: zapiId });
      let tratadas = 0;
      if (!automatica) {
        const { data: n } = await admin.rpc('tratar_por_resposta', {
          p_obra: obra.id, p_quem: quemRespondeu, p_ate: new Date().toISOString(),
        });
        tratadas = n || 0;
      }
      return json({ ok: true, da_equipe: true, por: quemRespondeu, tratadas, privado, automatica });
    }

    // ===== Resposta ao pedido de autorização (prioridade) =====
    if (!privado && obra.optin_pedido_em && !obra.optin_em && !obra.optout_em) {
      const { data: res } = await admin.rpc('processar_resposta_optin', { p_obra: obra.id, p_texto: limpo });
      if (res?.acao === 'autorizado' || res?.acao === 'recusado') {
        await admin.from('mensagens_recebidas').insert({
          obra_id: obra.id, grupo_id: grupo, remetente_nome: remetenteNome,
          remetente_fone: remetenteFone, texto: limpo.slice(0, 2000), tipo,
          contexto: res.acao === 'autorizado' ? 'autorizacao' : 'sair',
          confianca: 9, metodo: 'optin', da_equipe: false,
          lida_em: new Date().toISOString(),
          nps_checada_em: new Date().toISOString(), ...midia,
        });
        return json({ ok: true, optin: res.acao });
      }
    }

    // ===== Confirmação do relatório (o "OK" vale como aceite) =====
    if (!privado && obra.aceite_pedido_em && !obra.aceite_em && limpo && tipo === 'texto') {
      const { data: m0, error: e0 } = await admin.from('mensagens_recebidas').insert({
        obra_id: obra.id, grupo_id: grupo, remetente_nome: remetenteNome,
        remetente_fone: remetenteFone, texto: limpo.slice(0, 2000), tipo,
        contexto: 'geral', metodo: 'aceite', da_equipe: false,
        nps_checada_em: new Date().toISOString(), ...midia,
      }).select('id').single();
      if (!e0 && m0) {
        const { data: ac } = await admin.rpc('processar_aceite_whatsapp', { p_msg: m0.id });
        if (ac?.aceite === true) {
          return json({ ok: true, aceite: true, obra: obra.cliente, por: remetenteNome });
        }
        await admin.from('mensagens_recebidas').delete().eq('id', m0.id);
      }
    }

    // ===== Resposta ao pedido de nota (NPS) =====
    let npsNota: number | null = null;
    if (obra.nps_enviado_em && limpo && tipo === 'texto') {
      const janela = parseInt(await cfg('nps_janela_dias', '10'), 10);
      const dias = (Date.now() - new Date(obra.nps_enviado_em).getTime()) / 86400000;
      if (dias >= 0 && dias <= janela && (await cfg('nps_auto_ativo', '0')) === '1') {
        const { data: jaTem } = await admin.from('nps').select('id').eq('obra_id', obra.id).maybeSingle();
        if (!jaTem) {
          try {
            const ct = await cfg('cron_token', '');
            const rn = await fetch(`${Deno.env.get('SUPABASE_URL')}/functions/v1/nps-resposta`, {
              method: 'POST', headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ token: ct, obra_id: obra.id, texto: limpo }),
            });
            const dn = await rn.json();
            if (dn?.ok && dn.nota != null) npsNota = dn.nota;
          } catch (_) { /* segue o fluxo normal */ }
        }
      }
    }
    if (npsNota != null) {
      await admin.from('mensagens_recebidas').insert({
        obra_id: obra.id, grupo_id: grupo, remetente_nome: remetenteNome,
        remetente_fone: remetenteFone, texto: limpo.slice(0, 2000), tipo,
        contexto: 'nps', confianca: 9, metodo: 'nps', resumo: 'nota ' + npsNota,
        da_equipe: false, lida_em: new Date().toISOString(),
        nps_checada_em: new Date().toISOString(), ...midia,
      });
      await admin.from('obras').update({ ultima_resposta_em: new Date().toISOString() }).eq('id', obra.id);
      return json({ ok: true, nps: npsNota, obra: obra.cliente });
    }

    // ===== Classificar =====
    const min = limpo.toLowerCase().replace(/[.!?…]/g, '').trim();
    let contexto = 'geral', metodo = 'trivial', confianca = 0;
    let nomeIndicado: string | null = null, foneIndicado: string | null = null, resumo: string | null = null;

    const minChars = parseInt(await cfg('ia_min_caracteres', '12'), 10);
    const iaAtiva = (await cfg('ia_classificacao_ativa', '0')) === '1';
    // figurinha, reação e afins nunca vão para a IA
    const semConteudo = tipo === 'figurinha' || tipo === 'reacao' || tipo === 'outro';
    const ehTrivial = semConteudo || TRIVIAIS.includes(min) || limpo.length < minChars;

    if (!ehTrivial) {
      if (iaAtiva) {
        try {
          // a chave, o modelo e o esforço numa leitura só da config (v12)
          const { data: cf } = await admin.from('config').select('chave,valor').in('chave', ['anthropic_key', 'ia_modelo', 'ia_esforco']);
          const K: Record<string, string> = {};
          (cf || []).forEach((c: any) => { K[c.chave] = c.valor; });
          if (K.anthropic_key) {
            const bloco = await exemplosClassificacao(admin);
            // a senha e o e-mail não vão para a IA (11/12): ela classifica o texto já mascarado.
            // 15/12 (noite): com a palavra senha, pela regra do banco sabendo da obra (textoParaIA)
            const paraIA = await textoParaIA(admin, limpo, obra.id);
            const { p } = await classificarIA(K.anthropic_key, paraIA, K.ia_modelo || MODELO_PADRAO, K.ia_esforco || '', bloco);
            contexto = p.contexto || 'geral'; confianca = p.confianca ?? 0;
            nomeIndicado = p.nome_indicado || null; foneIndicado = p.telefone_indicado || null;
            resumo = p.resumo || null; metodo = 'ia';
          }
        } catch (_) { /* fallback */ }
      }
      if (metodo !== 'ia') {
        const { data: cls } = await admin.rpc('classificar_mensagem', { p_texto: limpo, p_obra: obra.id });
        contexto = cls?.contexto || 'geral'; confianca = cls?.confianca ?? 0; metodo = 'palavras';
      }
    }

    let deixaPendente = false;
    if (tipo === 'texto') deixaPendente = true;
    if (tipo === 'audio' && midiaUrl) deixaPendente = true;

    const { data: msg, error } = await admin.from('mensagens_recebidas').insert({
      obra_id: obra.id, grupo_id: grupo, remetente_nome: remetenteNome,
      remetente_fone: remetenteFone, texto: limpo.slice(0, 2000), tipo, contexto,
      confianca, metodo, resumo, nome_indicado: nomeIndicado, telefone_indicado: foneIndicado,
      da_equipe: false,
      nps_checada_em: deixaPendente ? null : new Date().toISOString(),
      ...midia,
    }).select('id, texto').single();
    if (error) {
      if (soltarTrava) await soltarTrava().catch(() => {});
      return json({ error: error.message }, 500);
    }

    const upd: Record<string, unknown> = { ultima_resposta_em: new Date().toISOString() };
    if (contexto === 'iptu' && !obra.iptu_respondido_em) upd.iptu_respondido_em = new Date().toISOString();
    await admin.from('obras').update(upd).eq('id', obra.id);

    // A IA leu "quer sair das mensagens". Até 23/10 isso virava opt-out na hora, sem
    // ninguém confirmar — e os 3 casos da história eram falsos ("vou sair daqui a
    // pouco", "hoje vou sair", "por favor, mantenha-me informado"). Agora a IA só
    // marca: a régua espera uns dias (regua_bloqueio) e a pós-venda é avisada no
    // privado para confirmar na ficha. Um aviso por cliente a cada 24 h.
    if (contexto === 'sair') {
      try {
        const desde = new Date(Date.now() - 86400000).toISOString();
        const { data: jaAvisou } = await admin.from('mensagens_recebidas').select('id')
          .eq('obra_id', obra.id).eq('contexto', 'sair').gte('alerta_enviado_em', desde).limit(1);
        const { data: pv } = await admin.from('equipe').select('telefone')
          .eq('resp_posvenda', true).eq('ativo', true).not('telefone', 'is', null).limit(1).maybeSingle();
        const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
        const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
        const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
        const fone = com55(pv?.telefone);
        if (!jaAvisou?.length && fone && ZI && ZT && ZC) {
          const dias = await cfg('optout_ia_segura_dias', '3');
          const aviso = `🚪 *Pediu para sair das mensagens?*\n\n` +
            `*${obra.cliente}*${obra.contrato ? ' (#' + obra.contrato + ')' : ''} escreveu ${privado ? 'no privado da Isabela' : 'no grupo'}:\n` +
            `_"${mascara(msg.texto || limpo).slice(0, 300)}"_\n\n` +
            `A IA entendeu como pedido para parar de receber mensagens. *Nada foi desligado:* ` +
            `a régua dele espera ${dias} dias.\n\n` +
            `• Se for isso: Pós-venda › ficha do cliente › *registrar saída*.\n` +
            `• Se não for: não precisa fazer nada.`;
          // privado ou grupo do pós-venda: quem decide é config.avisos_destino (07/12)
          const C = { avisos_destino: await cfg('avisos_destino', ''), posvenda_grupo_id: await cfg('posvenda_grupo_id', '') };
          const envio = await avisarEquipe({ C, tipo: 'optout', texto: aviso, privado: fone });
          if (envio.ok) await admin.from('mensagens_recebidas').update({ alerta_enviado_em: new Date().toISOString() }).eq('id', msg.id);
        }
      } catch (_) { /* o recado já está gravado, e o aviso das 8h também mostra */ }
    }

    if (contexto === 'indicacao') {
      try {
        const { data: ct } = await admin.from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
        await fetch(`${Deno.env.get('SUPABASE_URL')}/functions/v1/alerta-indicacao`, {
          method: 'POST', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ token: ct?.valor, mensagem_id: msg.id }),
        });
      } catch (_) { /* não bloqueia */ }
    }

    return json({ ok: true, obra: obra.cliente, contexto, tipo, metodo, confianca, privado });
  } catch (err) {
    if (soltarTrava) await soltarTrava().catch(() => {});
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
