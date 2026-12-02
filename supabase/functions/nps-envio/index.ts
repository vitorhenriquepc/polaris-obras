import { createClient } from '@supabase/supabase-js';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const { token } = await req.json().catch(() => ({}));
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    const { data: tk } = await admin.from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
    if (!tk || !token || token !== tk.valor) return json({ error: 'Não autorizado.' }, 403);

    const ZAPI_INSTANCE = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZAPI_TOKEN = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZAPI_CLIENT_TOKEN = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZAPI_INSTANCE || !ZAPI_TOKEN || !ZAPI_CLIENT_TOKEN) return json({ error: 'Z-API não configurada.' }, 500);

    const { data: obras } = await admin.rpc('obras_para_nps');
    if (!obras || !obras.length) return json({ ok: true, enviados: 0 });

    const base = `https://api.z-api.io/instances/${ZAPI_INSTANCE}/token/${ZAPI_TOKEN}`;
    const zHeaders = { 'Content-Type': 'application/json', 'Client-Token': ZAPI_CLIENT_TOKEN };

    let enviados = 0;
    for (const o of obras) {
      const link = `https://obras.polarisenergiasolar.com/nps.html?id=${o.slug}&t=${o.nps_token}`;
      const primeiro = String(o.cliente || '').split(' ')[0];
      const msg = `⭐ *${primeiro}, como foi sua experiência com a Polaris?*\n\n` +
        `Sua obra foi concluída e queremos muito saber sua opinião. É bem rápido: *uma nota de 0 a 10* em uma única tela. 🙏\n\n` +
        `👉 ${link}\n\n` +
        `Sua resposta nos ajuda a melhorar cada instalação.\n\n*Equipe Polaris Energia Solar* ☀️`;
      const r = await fetch(`${base}/send-text`, { method: 'POST', headers: zHeaders, body: JSON.stringify({ phone: o.whatsapp_grupo_id, message: msg }) });
      if (r.ok) {
        enviados++;
        await admin.from('obras').update({ nps_enviado_em: new Date().toISOString() }).eq('id', o.id);
      }
      await new Promise((res) => setTimeout(res, 1200));
    }
    return json({ ok: true, enviados });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
