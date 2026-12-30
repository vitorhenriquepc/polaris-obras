// aprovacao-grupo — posta no grupo do pós-venda as mensagens da régua que esperam aprovação.
//
// v1 (07/12): Vitor, "A gente conseguiria aprovar tudo dentro do grupo do pós-venda?". Esta
// função só POSTA: uma lista numerada e depois uma mensagem por item, com o texto exato que o
// cliente vai ler. Cada mensagem postada fica em aprovacao_grupo com o id que a Z-API devolveu;
// é por ele que o webhook-whatsapp-v2 sabe a que mensagem alguém respondeu
// (aprovacao_grupo_responder). Quem monta os textos é o banco (aprovacao_grupo_montar); aqui só
// se manda, com pausa entre uma mensagem e outra para não disparar muita coisa de uma vez pelo
// número da Isabela.
// v2 (09/12): Vitor, "eu pedi pra enviar as mensagens ali pra aprovar e não apareceu ... de
// forma inteligente automatizada". A lista passa a sair sozinha (cron aprovacao-grupo, às :35
// das 9h35 às 16h35 em dia útil, modo 'novas') e quando alguém pede no grupo ("lista", "o que
// tem pra aprovar?": o webhook chama com modo 'todas'). Uma postagem por vez
// (aprovacao_grupo_trava): a segunda espera a primeira terminar.
// v3 (12/12): a resposta passa pela semSegredo (sem_segredo.ts): o erro de rede da Z-API traz o token na URL.
//
// Corpo: { token, simular?, modo?, itens?, auto? }
//   token   — o cron_token;
//   simular — devolve o que mandaria, sem mandar nada (funciona mesmo desligada);
//   modo    — 'novas' (padrão): o que espera aprovação e não foi mostrado no grupo nos últimos
//             3 dias, com menção à pós-venda; 'todas': tudo o que espera (o pedido de lista);
//   itens   — ids da régua: posta a versão nova desses (texto ajustado), respondendo à anterior;
//   auto    — chamada do horário automático: respeita config.aprovacao_grupo_auto.
// Desligada com config.aprovacao_grupo_ativa = 0.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { semSegredo } from './sem_segredo.ts';
import { fetchT } from './fetch_seguro.ts';

// 12/12: a resposta passa pela semSegredo (sem_segredo.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { 'Content-Type': 'application/json' } });
}
const so = (t: unknown) => String(t ?? '').replace(/\D/g, '');
const dorme = (ms: number) => new Promise((res) => setTimeout(res, ms));

Deno.serve(async (req: Request) => {
  const inicio = Date.now();
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if (!C.cron_token || (body.token || '') !== C.cron_token) return json({ erro: 'Não autorizado.' }, 403);

    const simular = body.simular === true;
    if (!simular && (C.aprovacao_grupo_ativa || '0') !== '1') return json({ ok: true, desligada: true });
    if (!simular && body.auto === true && (C.aprovacao_grupo_auto || '0') !== '1') {
      return json({ ok: true, automatico_desligado: true });
    }
    const grupo = String(C.posvenda_grupo_id || '').trim();
    if (!grupo) return json({ erro: 'O grupo do pós-venda não está configurado.' }, 500);

    const itens = Array.isArray(body.itens)
      ? body.itens.map((x: unknown) => Number(x)).filter((x: number) => Number.isFinite(x) && x > 0)
      : [];
    const modo = itens.length ? 'itens' : (body.modo === 'todas' ? 'todas' : 'novas');
    const monta = () => admin.rpc('aprovacao_grupo_montar', { p_modo: modo, p_itens: itens.length ? itens : null });

    if (simular) {
      const { data: p, error: eP } = await monta();
      if (eP) return json({ erro: eP.message }, 500);
      return json({ ok: true, simular: true, modo, cabecalho: p?.cabecalho ?? null, mencionar: !!p?.mencionar,
                    itens: Array.isArray(p?.itens) ? p.itens : [] });
    }

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ erro: 'Z-API não configurada.' }, 500);

    // uma postagem por vez: espera a outra terminar (até ~1 minuto)
    let pegou = false;
    for (let t = 0; t < 20; t++) {
      const { data: ok, error: eT } = await admin.rpc('aprovacao_grupo_trava', { p_pegar: true });
      if (eT) return json({ erro: 'trava: ' + eT.message }, 500);
      if (ok === true) { pegou = true; break; }
      await dorme(3000);
    }
    if (!pegou) return json({ ok: true, ocupado: true });
    // até 110 s postando, e a chamada inteira (com a espera) em menos de 140 s: o Supabase
    // corta a resposta em 150 s
    const limite = Math.min(Date.now() + 110_000, inicio + 140_000);

    try {
      const { data: p, error: eP } = await monta();
      if (eP) return json({ erro: eP.message }, 500);
      const lista: any[] = Array.isArray(p?.itens) ? p.itens : [];
      if (!lista.length && !p?.cabecalho) return json({ ok: true, modo, nada_a_postar: true });

      const url = `https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`;
      // devolve o id da mensagem no WhatsApp (é ele que volta como referenceMessageId na resposta)
      const manda = async (corpo: Record<string, unknown>): Promise<string | null> => {
        try {
          const r = await fetchT(url, { method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC }, body: JSON.stringify(corpo) });
          const j = await r.json().catch(() => ({}));
          return r.ok ? (j?.messageId || j?.id || null) : null;
        } catch (_) {
          return null;
        }
      };

      const pausaMs = Math.max(3, parseFloat(C.aprovacao_grupo_pausa_seg || '6') || 6) * 1000;

      let lote: number | null = null;
      if (p.cabecalho) {
        const fone = so(p.mencionar);
        const corpo: Record<string, unknown> = { phone: grupo, message: fone ? `${p.cabecalho}\n\n@${fone}` : p.cabecalho };
        if (fone) corpo.mentioned = [fone];
        const mid = await manda(corpo);
        if (!mid) return json({ erro: 'A lista não saiu; nada foi postado.' }, 502);
        const ids = Array.isArray(p.regua_ids) ? p.regua_ids : lista.map((i) => i.regua_id);
        const { data: lid } = await admin.rpc('aprovacao_grupo_registrar', {
          p_tipo: 'lista', p_message_id: mid, p_regua_ids: ids,
          p_lote: null, p_ordem: p.ate ?? null, p_texto: null,
        });
        lote = lid ?? null;
      }

      const postados: number[] = [];
      const faltaram: number[] = [];
      // pausa depois da lista e entre um item e outro; a versão nova de um item só (sem lista)
      // sai na hora
      let esperar = !!p.cabecalho;
      for (const it of lista) {
        const espera = esperar ? pausaMs * (0.8 + Math.random() * 0.4) : 0;
        esperar = true;
        if (Date.now() + espera > limite) { faltaram.push(it.regua_id); continue; }
        if (espera) await dorme(espera);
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
      return json({ ok: true, modo, lote, postados, faltaram });
    } finally {
      await admin.rpc('aprovacao_grupo_trava', { p_pegar: false });
    }
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
