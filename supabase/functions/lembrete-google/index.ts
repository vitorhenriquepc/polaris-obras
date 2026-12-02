import { createClient } from '@supabase/supabase-js';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
}
const NOME_BRINDE: Record<string, string> = {
  copo: 'copo térmico personalizado',
  fone: 'fone Bluetooth',
};
const BASE_URL = 'https://obras.polarisenergiasolar.com';

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const bodyIn = await req.json().catch(() => ({}));
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();

    // ---- Agradecimento quando o cliente declara que avaliou ----
    if (bodyIn.acao === 'agradecer') {
      const { slug, token } = bodyIn;
      if (!slug || !token) return json({ error: 'Parâmetros incompletos.' }, 400);
      const { data: obra } = await admin.from('obras').select('id,cliente,whatsapp_grupo_id,nps_token').eq('slug', slug).maybeSingle();
      if (!obra || obra.nps_token !== token) return json({ error: 'Link inválido.' }, 403);
      if (!obra.whatsapp_grupo_id || !ZI || !ZT || !ZC) return json({ ok: true, enviado: false });

      const { data: n } = await admin.from('nps').select('brinde,voucher').eq('obra_id', obra.id).maybeSingle();
      const primeiro = String(obra.cliente || '').split(' ')[0];
      const temVoucher = !!n?.voucher;
      const brindeNome = NOME_BRINDE[n?.brinde || ''] || '';

      let msg = `💚 *${primeiro}, muito obrigado pela avaliação!*\n\n` +
        `De verdade: cada avaliação ajuda outras famílias da nossa região a encontrarem uma empresa de confiança para investir em energia solar. Isso vale muito para a nossa equipe. 🙏\n\n`;
      if (temVoucher) {
        msg += `🎁 Seu *${brindeNome}* está liberado para retirada!\nCódigo: *${n!.voucher}*\n\nCombine com a gente por aqui o melhor dia para buscar ou entregarmos. 😊\n\n`;
      } else {
        msg += `🎁 Você ainda tem um *brinde* para escolher! É só abrir o link abaixo e selecionar:\n${BASE_URL}/nps.html?id=${slug}&t=${token}\n\n`;
      }
      msg += `*Equipe Polaris Energia Solar* ☀️`;

      const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
      const r = await fetch(`${base}/send-text`, {
        method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
        body: JSON.stringify({ phone: obra.whatsapp_grupo_id, message: msg }),
      });
      return json({ ok: true, enviado: r.ok });
    }

    // ---- Rotina de lembrete (cron) ----
    const { data: tk } = await admin.from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
    if (!tk || !bodyIn.token || bodyIn.token !== tk.valor) return json({ error: 'Não autorizado.' }, 403);
    if (!ZI || !ZT || !ZC) return json({ error: 'Z-API não configurada.' }, 500);

    const { data: cfgUrl } = await admin.from('config').select('valor').eq('chave', 'google_review_url').maybeSingle();
    const linkGoogle = cfgUrl?.valor || 'https://g.page/r/CUf-E27VPrELEBM/review';

    const { data: alvos } = await admin.rpc('nps_para_lembrete_google');
    if (!alvos || !alvos.length) return json({ ok: true, enviados: 0 });

    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zH = { 'Content-Type': 'application/json', 'Client-Token': ZC };

    let enviados = 0;
    for (const a of alvos) {
      // Marca ANTES de enviar: evita reenvio se algo falhar no meio
      await admin.rpc('registrar_lembrete_google', { p_obra: a.obra_id });

      const primeiro = String(a.cliente || '').split(' ')[0];
      const temVoucher = !!a.voucher;
      const brindeNome = NOME_BRINDE[a.brinde || ''] || '';
      const linkNps = `${BASE_URL}/nps.html?id=${a.slug}&t=${a.nps_token}`;

      let msg = `💚 *${primeiro}, posso te pedir um favor de 30 segundos?*\n\n` +
        `Sua nota nos deixou muito felizes — e é exatamente por isso que estou te chamando.\n\n` +
        `Somos uma empresa da região, e cada avaliação no Google ajuda outras famílias a encontrarem alguém de confiança na hora de investir em energia solar. Para a gente, isso vale mais do que qualquer anúncio. 🙏\n\n` +
        `⭐ ${linkGoogle}\n\n`;
      if (temVoucher) {
        msg += `🎁 E assim que avaliar, seu *${brindeNome}* fica liberado para retirada!\n\n`;
      } else {
        msg += `🎁 E você ainda tem um *brinde* para escolher — é só abrir aqui:\n${linkNps}\n\n`;
      }
      msg += `Muito obrigado por fazer parte da nossa história.\n\n*Equipe Polaris Energia Solar* ☀️`;

      const r = await fetch(`${base}/send-text`, { method: 'POST', headers: zH, body: JSON.stringify({ phone: a.whatsapp_grupo_id, message: msg }) });
      if (r.ok) enviados++;
      await new Promise((res) => setTimeout(res, 1200));
    }
    return json({ ok: true, enviados, total: alvos.length });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
