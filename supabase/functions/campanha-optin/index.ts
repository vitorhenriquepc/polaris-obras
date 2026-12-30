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

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const body = await req.json().catch(() => ({}));
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    // Só a equipe do pós-venda dispara esta campanha — nunca automático
    const auth = req.headers.get('Authorization') ?? '';
    if (!auth) return json({ error: 'Não autorizado.' }, 403);
    const u = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, { global: { headers: { Authorization: auth } } });
    const { data: pode } = await u.rpc('pode_agir_posvenda');
    if (!pode) return json({ error: 'Somente a equipe do pós-venda.' }, 403);

    const cfg = async (k: string, d: string) => {
      const { data } = await admin.from('config').select('valor').eq('chave', k).maybeSingle();
      return data?.valor ?? d;
    };

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ error: 'Z-API não configurada.' }, 500);
    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zH = { 'Content-Type': 'application/json', 'Client-Token': ZC };

    const modelo = await cfg('optin_pedido_texto', '');
    if (!modelo) return json({ error: 'Texto do pedido não configurado.' }, 500);

    // Envio para uma obra específica
    if (body.obra_id) {
      const { data: o } = await admin.from('obras')
        .select('id, cliente, whatsapp_grupo_id, optin_em, optout_em, optin_pedido_em')
        .eq('id', body.obra_id).maybeSingle();
      if (!o) return json({ error: 'Obra não encontrada' }, 404);
      if (o.optin_em) return json({ error: 'Cliente já autorizou' }, 409);
      if (o.optout_em) return json({ error: 'Cliente pediu para sair' }, 409);
      if (o.optin_pedido_em && !body.forcar) return json({ error: 'Pedido já enviado antes' }, 409);
      if (!o.whatsapp_grupo_id) return json({ error: 'Obra sem grupo' }, 400);

      const msg = modelo.replace(/\{nome\}/g, String(o.cliente || '').split(' ')[0]);
      const r = await fetchT(`${base}/send-text`, { method: 'POST', headers: zH, body: JSON.stringify({ phone: o.whatsapp_grupo_id, message: msg }) });
      if (!r.ok) return json({ error: 'Falha no envio' }, 502);
      await admin.from('obras').update({ optin_pedido_em: new Date().toISOString() }).eq('id', o.id);
      return json({ ok: true, enviados: 1, cliente: o.cliente });
    }

    // Lote
    const porDia = parseInt(body.quantidade || (await cfg('optin_campanha_por_dia', '8')), 10);
    const { data: lista } = await admin.rpc('obras_para_optin', { p_limite: porDia });
    if (!lista?.length) return json({ ok: true, enviados: 0, motivo: 'ninguém pendente' });

    let enviados = 0;
    const nomes: string[] = [];
    for (const o of lista) {
      const msg = modelo.replace(/\{nome\}/g, String(o.cliente || '').split(' ')[0]);
      const r = await fetchT(`${base}/send-text`, { method: 'POST', headers: zH, body: JSON.stringify({ phone: o.whatsapp_grupo_id, message: msg }) });
      if (r.ok) {
        enviados++;
        nomes.push(o.cliente);
        await admin.from('obras').update({ optin_pedido_em: new Date().toISOString() }).eq('id', o.id);
      }
      await new Promise((res) => setTimeout(res, 7000));
    }

    const { data: restam } = await admin.rpc('obras_para_optin', { p_limite: 500 });
    return json({ ok: true, enviados, clientes: nomes, restantes: (restam || []).length });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
