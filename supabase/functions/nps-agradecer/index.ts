import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { semSegredo } from './sem_segredo.ts';
import { fetchT } from './fetch_seguro.ts';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
// 12/12: a resposta passa pela semSegredo (sem_segredo.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
}
const NOME_BRINDE: Record<string, string> = {
  copo: 'copo térmico personalizado',
  fone: 'fone Bluetooth',
};
const BASE_URL = 'https://obras.polarisenergiasolar.com';

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const { slug, token } = await req.json().catch(() => ({}));
    if (!slug || !token) return json({ erro: 'parametros incompletos' }, 400);

    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    // o proprio link do cliente e a credencial: slug + token tem que bater
    const { data: obra } = await admin.from('obras')
      .select('id,cliente,whatsapp_grupo_id,nps_token').eq('slug', slug).maybeSingle();
    if (!obra || obra.nps_token !== token) return json({ erro: 'link invalido' }, 403);

    const { data: cfgRows } = await admin.from('config').select('chave,valor')
      .in('chave', ['loja_endereco', 'loja_horario']);
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!obra.whatsapp_grupo_id || !ZI || !ZT || !ZC) return json({ ok: true, enviado: false });

    const { data: n } = await admin.from('nps').select('brinde,voucher,entregue_em')
      .eq('obra_id', obra.id).maybeSingle();
    const primeiro = String(obra.cliente || '').split(' ')[0];

    let msg = `💚 *${primeiro}, obrigado de verdade!*\n\n` +
      `Sua avaliação vai ajudar outra família daqui a decidir com mais segurança. 🙏\n\n`;

    if (n?.voucher && !n?.entregue_em) {
      const nome = NOME_BRINDE[n.brinde || ''] || 'brinde';
      msg += `🎁 Seu *${nome}* está liberado — código *${n.voucher}*.\n\n` +
        `É só passar aqui na loja para retirar: ${C.loja_endereco || ''}, ${C.loja_horario || ''}.\n\n` +
        `Qual dia fica melhor para você? 😊\n\n`;
    } else if (!n?.voucher) {
      msg += `🎁 Você ainda tem um brinde para escolher: *fone Bluetooth* ou *copo térmico personalizado*.\n👉 ${BASE_URL}/nps.html?id=${slug}&t=${token}\n\n`;
    }

    msg += `*Equipe Polaris Energia Solar* ☀️`;

    const r = await fetchT(`https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`, {
      method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
      body: JSON.stringify({ phone: obra.whatsapp_grupo_id, message: msg }),
    });
    return json({ ok: true, enviado: r.ok });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
