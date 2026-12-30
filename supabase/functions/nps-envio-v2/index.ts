import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { semSegredo } from './sem_segredo.ts';
import { fetchT } from './fetch_seguro.ts';

// 12/12: a resposta passa pela semSegredo (sem_segredo.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { 'Content-Type': 'application/json' } });
}

Deno.serve(async (req: Request) => {
  try {
    const { token } = await req.json().catch(() => ({}));
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    const { data: tk } = await admin.from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
    if (!tk || !token || token !== tk.valor) return json({ error: 'Não autorizado.' }, 403);

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ error: 'Z-API não configurada.' }, 500);

    const { data: obras } = await admin.rpc('obras_para_nps');
    if (!obras || !obras.length) return json({ ok: true, enviados: 0 });

    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zHeaders = { 'Content-Type': 'application/json', 'Client-Token': ZC };

    let enviados = 0;
    const nomes: string[] = [];
    for (const o of obras as any[]) {
      const link = `https://obras.polarisenergiasolar.com/nps.html?id=${o.slug}&t=${o.nps_token}`;
      const primeiro = String(o.cliente || '').split(' ')[0];
      const msg = `⭐ *${primeiro}, como foi sua experiência com a Polaris?*\n\n` +
        `É rápido: responda aqui mesmo com uma *nota de 0 a 10* — de preferência por escrito, assim já registro na hora. ✍️\n\n` +
        `Ou, se preferir, pela tela: 👉 ${link}\n\n` +
        `*Equipe Polaris Energia Solar* ☀️`;
      const r = await fetchT(`${base}/send-text`, {
        method: 'POST', headers: zHeaders,
        body: JSON.stringify({ phone: o.whatsapp_grupo_id, message: msg }),
      });
      if (r.ok) {
        enviados++;
        nomes.push(primeiro);
        await admin.from('obras').update({ nps_enviado_em: new Date().toISOString() }).eq('id', o.id);
      }
      await new Promise((res) => setTimeout(res, 1200));
    }
    return json({ ok: true, enviados, clientes: nomes });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
