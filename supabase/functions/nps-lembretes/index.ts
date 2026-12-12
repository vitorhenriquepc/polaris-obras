import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { semSegredo } from './sem_segredo.ts';

// 12/12: a resposta passa pela semSegredo (sem_segredo.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { 'Content-Type': 'application/json' } });
}
const NOME_BRINDE: Record<string, string> = {
  copo: 'copo térmico personalizado',
  fone: 'fone Bluetooth',
};
const BASE = 'https://obras.polarisenergiasolar.com';

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if ((body.token || '') !== C.cron_token) return json({ erro: 'nao autorizado' }, 403);
    if ((C.nps_lembretes_ativo || '0') !== '1' && !body.forcar) return json({ ok: true, desligado: true });

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ erro: 'z-api nao configurada' }, 500);
    const enviar = (phone: string, message: string) =>
      fetch(`https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`, {
        method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
        body: JSON.stringify({ phone, message }),
      });

    const linkGoogle = C.google_review_url || 'https://g.page/r/CUf-E27VPrELEBM/review';
    const intervalo = parseInt(C.google_intervalo_minimo_dias || '7', 10);
    const feitos: any[] = [];
    const pulados: any[] = [];

    // ---------- 1) ainda nao avaliou no Google ----------
    const { data: paraGoogle } = await admin.rpc('nps_para_lembrete_google');
    for (const o of (paraGoogle || []) as any[]) {
      if (!o.whatsapp_grupo_id) continue;

      // trava de seguranca: nunca dois pedidos dentro do intervalo minimo,
      // mesmo que o contador da RPC esteja desatualizado.
      const { data: atual } = await admin.from('nps')
        .select('id, lembrete_google_em, lembretes_google')
        .eq('obra_id', o.obra_id).maybeSingle();
      if (atual?.lembrete_google_em) {
        const dias = (Date.now() - new Date(atual.lembrete_google_em).getTime()) / 86400000;
        if (dias < intervalo) {
          pulados.push({ cliente: o.cliente, motivo: `ultimo pedido ha ${Math.floor(dias)} dia(s)` });
          continue;
        }
      }

      const primeiro = String(o.cliente || '').split(' ')[0];
      const linkNps = `${BASE}/nps.html?id=${o.slug}&t=${o.nps_token}`;
      let msg = `💚 *${primeiro}, 30 segundos e você ajuda uma família daqui.*\n\n` +
        `Quem está pensando em energia solar na região não sabe em quem confiar. Sua avaliação resolve isso melhor do que qualquer anúncio nosso. 🙏\n\n` +
        `⭐ ${linkGoogle}\n\n`;
      msg += o.brinde
        ? `🎁 Assim que avaliar, seu *${NOME_BRINDE[o.brinde] || 'brinde'}* fica liberado para retirada.\n\n`
        : `🎁 Depois de avaliar, é só escolher seu brinde: *fone Bluetooth* ou *copo térmico personalizado*.\n👉 ${linkNps}\n\n`;
      msg += `*Equipe Polaris Energia Solar* ☀️`;

      const r = await enviar(o.whatsapp_grupo_id, msg);
      if (r.ok) {
        // grava direto na nota: nao depende de RPC com parametro trocado
        if (atual?.id) {
          await admin.from('nps').update({
            lembrete_google_em: new Date().toISOString(),
            lembretes_google: (atual.lembretes_google || 0) + 1,
            google_agendado_para: null,
          }).eq('id', atual.id);
        }
        feitos.push({ tipo: 'google', cliente: primeiro });
      }
      await new Promise((s) => setTimeout(s, 1200));
    }

    // ---------- 2) ja avaliou mas nunca escolheu o brinde ----------
    const diasBrinde = parseInt(C.lembrete_brinde_dias || '3', 10);
    const corte = new Date(Date.now() - diasBrinde * 86400000).toISOString();
    const { data: semBrinde } = await admin.from('nps')
      .select('id, obra_id, criado_em, lembrete_brinde_em, obras!inner(cliente, slug, nps_token, whatsapp_grupo_id, optout_em)')
      .gte('nota', 9)
      .is('brinde', null)
      .not('avaliou_google_em', 'is', null)
      .is('lembrete_brinde_em', null)
      .lte('criado_em', corte)
      .limit(10);

    for (const n of (semBrinde || []) as any[]) {
      const o = n.obras;
      if (!o?.whatsapp_grupo_id || o.optout_em) continue;
      const primeiro = String(o.cliente || '').split(' ')[0];
      const linkNps = `${BASE}/nps.html?id=${o.slug}&t=${o.nps_token}`;
      const msg = `🎁 *${primeiro}, seu brinde ainda está aqui esperando!*\n\n` +
        `Você avaliou a gente e não escolheu o seu. É *fone Bluetooth* ou *copo térmico personalizado* — você decide.\n\n` +
        `👉 ${linkNps}\n\n` +
        `*Equipe Polaris Energia Solar* ☀️`;
      const r = await enviar(o.whatsapp_grupo_id, msg);
      if (r.ok) {
        await admin.from('nps').update({ lembrete_brinde_em: new Date().toISOString() }).eq('id', n.id);
        feitos.push({ tipo: 'brinde', cliente: primeiro });
      }
      await new Promise((s) => setTimeout(s, 1200));
    }

    return json({ ok: true, enviados: feitos.length, pulados: pulados.length, detalhe: feitos, nao_repetidos: pulados });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
