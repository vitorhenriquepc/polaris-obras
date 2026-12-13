import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { semSegredo } from './sem_segredo.ts';

const NOME_BRINDE: Record<string, string> = {
  copo: 'copo térmico personalizado',
  fone: 'fone Bluetooth',
};
const BASE_URL = 'https://obras.polarisenergiasolar.com';

// 12/12: a resposta passa pela semSegredo (sem_segredo.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { 'Content-Type': 'application/json' } });
}

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));

    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if ((body.token || '') !== C.cron_token) return json({ erro: 'nao autorizado' }, 403);

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ erro: 'z-api nao configurada' }, 500);

    const linkGoogle = C.google_review_url || 'https://g.page/r/CUf-E27VPrELEBM/review';

    const { data: fila } = await admin.from('nps')
      .select('id, obra_id, brinde, voucher, obras!inner(cliente, slug, nps_token, whatsapp_grupo_id)')
      .not('google_agendado_para', 'is', null)
      .lte('google_agendado_para', new Date().toISOString())
      .is('avaliou_google_em', null)
      .limit(10);

    if (!fila || !fila.length) return json({ ok: true, enviados: 0 });

    let enviados = 0;
    for (const n of fila as any[]) {
      const o = n.obras;
      // marca ANTES de enviar: se falhar no meio, nao repete
      await admin.from('nps').update({
        google_agendado_para: null,
        lembrete_google_em: new Date().toISOString(),
      }).eq('id', n.id);

      if (!o?.whatsapp_grupo_id) continue;
      const primeiro = String(o.cliente || '').split(' ')[0];
      const linkNps = `${BASE_URL}/nps.html?id=${o.slug}&t=${o.nps_token}`;

      let msg = `💚 *${primeiro}, 30 segundos e você ajuda uma família daqui.*\n\n` +
        `Quem está pensando em energia solar na região não sabe em quem confiar. Sua avaliação resolve isso melhor do que qualquer anúncio nosso. 🙏\n\n` +
        `⭐ ${linkGoogle}\n\n`;
      if (n.brinde) {
        msg += `🎁 Assim que avaliar, seu *${NOME_BRINDE[n.brinde] || 'brinde'}* fica liberado para retirada.\n\n`;
      } else {
        msg += `🎁 Depois de avaliar, é só escolher seu brinde: *fone Bluetooth* ou *copo térmico personalizado*.\n👉 ${linkNps}\n\n`;
      }
      msg += `*Equipe Polaris Energia Solar* ☀️`;

      const r = await fetch(`https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`, {
        method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
        body: JSON.stringify({ phone: o.whatsapp_grupo_id, message: msg })
      });
      if (r.ok) enviados++;
      await new Promise((res) => setTimeout(res, 1000));
    }
    return json({ ok: true, enviados, total: fila.length });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
