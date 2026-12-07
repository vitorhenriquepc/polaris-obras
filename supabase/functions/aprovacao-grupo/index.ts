// aprovacao-grupo — posta no grupo do pós-venda as mensagens da régua que esperam aprovação (07/12).
//
// Vitor: "A gente conseguiria aprovar tudo dentro do grupo do pós-venda?". Esta função só POSTA:
// um cabeçalho numerado, com menção a quem está no pós-venda, e depois uma mensagem por item,
// com o texto exato que o cliente vai ler. Cada mensagem postada fica em aprovacao_grupo com o
// id que a Z-API devolveu; é por ele que o webhook-whatsapp-v2 sabe a que mensagem alguém
// respondeu (aprovacao_grupo_responder). Quem monta os textos é o banco
// (aprovacao_grupo_preparar); aqui só se manda, com pausa entre uma mensagem e outra para não
// disparar muita coisa de uma vez pelo número da Isabela.
//
// Corpo: { token, simular?, itens? }
//   token   — o cron_token;
//   simular — devolve o que mandaria, sem mandar nada;
//   itens   — ids da régua: posta a versão nova desses (texto ajustado), respondendo à anterior.
//             Sem itens: um lote novo com o que espera aprovação e ainda não foi postado.
// Desligada com config.aprovacao_grupo_ativa = 0 (simular funciona mesmo desligada).

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { 'Content-Type': 'application/json' } });
}
const so = (t: unknown) => String(t ?? '').replace(/\D/g, '');

Deno.serve(async (req: Request) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if (!C.cron_token || (body.token || '') !== C.cron_token) return json({ erro: 'Não autorizado.' }, 403);

    const simular = body.simular === true;
    if (!simular && (C.aprovacao_grupo_ativa || '0') !== '1') return json({ ok: true, desligada: true });
    const grupo = String(C.posvenda_grupo_id || '').trim();
    if (!grupo) return json({ erro: 'O grupo do pós-venda não está configurado.' }, 500);

    const itens = Array.isArray(body.itens)
      ? body.itens.map((x: unknown) => Number(x)).filter((x: number) => Number.isFinite(x) && x > 0)
      : null;
    const { data: p, error: eP } = await admin.rpc('aprovacao_grupo_preparar', { p_itens: itens && itens.length ? itens : null });
    if (eP) return json({ erro: eP.message }, 500);
    const lista: any[] = Array.isArray(p?.itens) ? p.itens : [];
    if (!lista.length) return json({ ok: true, nada_a_postar: true, simular });
    if (simular) return json({ ok: true, simular: true, cabecalho: p.cabecalho ?? null, mencionar: !!p.mencionar, itens: lista });

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ erro: 'Z-API não configurada.' }, 500);
    const url = `https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`;
    // devolve o id da mensagem no WhatsApp (é ele que volta como referenceMessageId na resposta)
    const manda = async (corpo: Record<string, unknown>): Promise<string | null> => {
      try {
        const r = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC }, body: JSON.stringify(corpo) });
        const j = await r.json().catch(() => ({}));
        return r.ok ? (j?.messageId || j?.id || null) : null;
      } catch (_) {
        return null;
      }
    };

    const pausaMs = Math.max(3, parseFloat(C.aprovacao_grupo_pausa_seg || '6') || 6) * 1000;
    const maxMs = 110_000;
    const inicio = Date.now();

    let lote: number | null = null;
    if (p.cabecalho) {
      const fone = so(p.mencionar);
      const corpo: Record<string, unknown> = { phone: grupo, message: fone ? `${p.cabecalho}\n\n@${fone}` : p.cabecalho };
      if (fone) corpo.mentioned = [fone];
      const mid = await manda(corpo);
      if (!mid) return json({ erro: 'O cabeçalho não saiu; nada foi postado.' }, 502);
      const { data: lid } = await admin.rpc('aprovacao_grupo_registrar', {
        p_tipo: 'lista', p_message_id: mid, p_regua_ids: lista.map((i) => i.regua_id),
        p_lote: null, p_ordem: null, p_texto: null,
      });
      lote = lid ?? null;
    }

    const postados: number[] = [];
    const faltaram: number[] = [];
    // pausa depois do cabeçalho e entre um item e outro; a versão nova de um item só (sem
    // cabeçalho) sai na hora, porque quem chama é o webhook, esperando a resposta
    let esperar = !!p.cabecalho;
    for (const it of lista) {
      const espera = esperar ? pausaMs * (0.8 + Math.random() * 0.4) : 0;
      esperar = true;
      if (Date.now() - inicio + espera > maxMs) { faltaram.push(it.regua_id); continue; }
      if (espera) await new Promise((res) => setTimeout(res, espera));
      const corpo: Record<string, unknown> = { phone: grupo, message: it.texto_pedido };
      if (it.responder_a) corpo.messageId = it.responder_a;
      const mid = await manda(corpo);
      if (!mid) { faltaram.push(it.regua_id); continue; }
      await admin.rpc('aprovacao_grupo_registrar', {
        p_tipo: 'pedido', p_message_id: mid, p_regua_ids: [it.regua_id],
        p_lote: lote ?? it.lote ?? null, p_ordem: it.ordem ?? null, p_texto: it.texto_cliente ?? null,
      });
      postados.push(it.regua_id);
    }
    return json({ ok: true, lote, postados, faltaram });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
