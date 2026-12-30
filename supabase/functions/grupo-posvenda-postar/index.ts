// grupo-posvenda-postar — manda um texto pronto no grupo do pós-venda, pelo número da Isabela.
//
// v1 (12/12/2026; Vitor: "pode fazer isso sim"). Serve para corrigir no grupo, em cima da mensagem errada, o
// que saiu errado pelo número da Isabela (armadilha 62 do CLAUDE.md): quem leu pode agir em cima do erro, e a
// Isabela relê a conversa do grupo (as últimas 25 mensagens de 48 horas) a cada pergunta. A primeira foi a
// correção do aviso das 8h e das respostas das 16h21 e 16h24 de 11/12.
// v2 (12/12): a resposta passa pela semSegredo (sem_segredo.ts), como nas outras funções que falam com a Z-API.
// v3 (16/12): também manda enquete (send-poll), para testar se o voto chega pelo webhook (item 6 da proposta das
// mensagens curtas; Vitor escolheu testar no grupo do pós-venda). O voto volta como mensagem do grupo e fica
// gravado em grupo_posvenda_mensagens, com o corpo que a Z-API mandou.
//
// Corpo: { token, texto, responder_a?, enquete?, simular? }
//   * token: o cron_token da config;
//   * texto: até 3.000 letras, mandado como está, sem IA. Só vai para o grupo do pós-venda, que vem da config
//     (posvenda_grupo_id), nunca do corpo: mensagem para cliente não passa por aqui;
//   * responder_a: o id da Z-API da mensagem citada, que tem de estar gravada em grupo_posvenda_mensagens;
//   * enquete: { opcoes: [2 a 12 textos de até 100 letras], max?: quantas cada pessoa marca, 1 por padrão }. O
//     texto vira a pergunta (até 255 letras), e a enquete não responde a uma mensagem;
//   * simular: true devolve o que mandaria, sem mandar.
// A cópia volta pelo webhook-whatsapp-v2 e fica gravada em grupo_posvenda_mensagens, como toda mensagem nossa
// (o webhook não a manda para a Isabela nem para a aprovação). verify_jwt false, como as funções chamadas por
// cron: quem autoriza é o token.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { semSegredo } from './sem_segredo.ts';
import { fetchT } from './fetch_seguro.ts';

// 12/12: a resposta passa pela semSegredo (sem_segredo.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { 'Content-Type': 'application/json' } });
}

// tira a meia letra de um emoji partido (armadilha 57); a mesma regra da isabela-grupo
const inteiro = (t: string) => String(t ?? '')
  .replace(/[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/g, '');

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') return new Response('ok');
  const body = await req.json().catch(() => ({}));
  const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
  const { data: cfg } = await admin.from('config').select('chave,valor').in('chave', ['cron_token', 'posvenda_grupo_id']);
  const C: Record<string, string> = {};
  (cfg || []).forEach((c: any) => { C[c.chave] = c.valor; });
  if (!C.cron_token || (body.token || '') !== C.cron_token) return json({ erro: 'Não autorizado.' }, 403);

  const grupo = String(C.posvenda_grupo_id || '').trim();
  const texto = inteiro(String(body.texto || '').trim());
  const citar = body.responder_a ? String(body.responder_a).trim() : '';
  if (!grupo) return json({ ok: false, erro: 'sem o grupo do pós-venda na config' }, 500);
  if (!texto) return json({ ok: false, erro: 'sem texto' }, 400);
  if (texto.length > 3000) return json({ ok: false, erro: 'texto longo demais (até 3.000 letras)' }, 400);
  // v3: a enquete. Os limites são os do WhatsApp: pergunta até 255 letras, de 2 a 12 opções de até 100 letras
  let enquete: { opcoes: string[]; max: number } | null = null;
  if (body.enquete != null) {
    const ops: string[] = Array.isArray(body.enquete?.opcoes)
      ? body.enquete.opcoes.map((o: unknown) => inteiro(String(o ?? '').trim())).filter(Boolean) : [];
    const max = body.enquete?.max == null ? 1 : Number(body.enquete.max);
    if (ops.length < 2 || ops.length > 12) return json({ ok: false, erro: 'a enquete leva de 2 a 12 opções' }, 400);
    if (ops.some((o) => o.length > 100)) return json({ ok: false, erro: 'cada opção tem até 100 letras' }, 400);
    if (new Set(ops.map((o) => o.toLowerCase())).size !== ops.length) return json({ ok: false, erro: 'opção repetida' }, 400);
    if (!Number.isInteger(max) || max < 1 || max > ops.length) return json({ ok: false, erro: 'max vai de 1 ao número de opções' }, 400);
    if (texto.length > 255) return json({ ok: false, erro: 'a pergunta da enquete tem até 255 letras' }, 400);
    if (citar) return json({ ok: false, erro: 'a enquete não responde a uma mensagem' }, 400);
    enquete = { opcoes: ops, max };
  }
  if (citar) {
    const { data: m, error } = await admin.from('grupo_posvenda_mensagens')
      .select('id').eq('zapi_message_id', citar).limit(1);
    if (error) return json({ ok: false, erro: error.message }, 500);
    if (!m?.length) return json({ ok: false, erro: 'a mensagem citada não está gravada no grupo do pós-venda' }, 400);
  }
  if (body.simular === true) return json({ ok: true, simular: true, citar: citar || null, letras: texto.length, texto, enquete });

  const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
  const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
  const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
  if (!ZI || !ZT || !ZC) return json({ ok: false, erro: 'sem a Z-API' }, 500);
  try {
    const corpo: Record<string, unknown> = { phone: grupo, message: texto };
    if (citar) corpo.messageId = citar;
    if (enquete) {
      corpo.poll = enquete.opcoes.map((name) => ({ name }));
      corpo.pollMaxOptions = enquete.max;
    }
    const r = await fetchT(`https://api.z-api.io/instances/${ZI}/token/${ZT}/${enquete ? 'send-poll' : 'send-text'}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
      body: JSON.stringify(corpo),
    });
    const j = await r.json().catch(() => ({}));
    const id = r.ok ? (j?.messageId || j?.id || null) : null;
    // só o id e o status voltam: o corpo da Z-API pode ter dado da instância
    return json({ ok: !!id, msg_id: id, status: r.status });
  } catch (_) {
    // o erro do fetch pode trazer a URL, com o id da instância e o token: ele não sai daqui
    return json({ ok: false, erro: 'a Z-API não respondeu' }, 502);
  }
});
