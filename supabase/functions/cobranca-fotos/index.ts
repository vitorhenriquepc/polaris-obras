import { createClient } from '@supabase/supabase-js';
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
const BASE_URL = 'https://obras.polarisenergiasolar.com';

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const { token } = await req.json().catch(() => ({}));
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    const { data: tk } = await admin.from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
    if (!tk || !token || token !== tk.valor) return json({ error: 'Não autorizado.' }, 403);

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ error: 'Z-API não configurada.' }, 500);

    const { data: obras, error } = await admin.rpc('obras_cobranca_fotos');
    if (error) return json({ error: error.message }, 500);
    if (!obras || !obras.length) return json({ ok: true, enviadas: 0 });

    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zH = { 'Content-Type': 'application/json', 'Client-Token': ZC };
    const fmt = (d: string) => String(d).split('-').reverse().slice(0, 2).join('/');

    let enviadas = 0;
    for (const o of obras) {
      const segunda = (o.cobranca_qtd || 0) >= 1;
      const link = `${BASE_URL}/instalador.html?id=${o.slug}&t=${o.instalador_token}`;
      const falta = Number(o.obrig) - Number(o.feitos);

      let msg = segunda
        ? `⚠️ *Segundo aviso — relatório pendente*\n\n`
        : `📋 *Faltam fotos no relatório*\n\n`;

      msg += `*${o.cliente}*${o.contrato ? ` · #${o.contrato}` : ''}\n`;
      msg += `Instalada em ${fmt(o.data_instalacao)} — há ${o.dias_atraso} dia${o.dias_atraso > 1 ? 's' : ''}.\n\n`;
      // 15/12: "item" + "s" dava "Faltam *3* items", e com um só, "Faltam *1* item"
      msg += `${falta > 1 ? 'Faltam' : 'Falta'} *${falta}* ${falta > 1 ? 'itens obrigatórios' : 'item obrigatório'} de ${o.obrig}:\n${o.faltantes}\n`;
      if (!o.assinado) msg += `\n✍️ Falta também a *assinatura do cliente*.\n`;
      msg += `\n📲 ${link}\n`;

      msg += segunda
        ? `\n_Este é o segundo e último aviso automático. O pagamento desta obra fica retido até o relatório ser concluído._`
        : `\n_Assim que subir as fotos, o relatório é liberado automaticamente._`;

      msg += `\n\n*Polaris Energia Solar*`;

      const r = await fetchT(`${base}/send-text`, {
        method: 'POST', headers: zH,
        body: JSON.stringify({ phone: o.instalador_grupo, message: msg }),
      });
      if (r.ok) {
        enviadas++;
        await admin.rpc('marcar_cobranca_fotos', { p_obra: o.id });
      }
      await new Promise((res) => setTimeout(res, 1200));
    }

    return json({ ok: true, enviadas });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
