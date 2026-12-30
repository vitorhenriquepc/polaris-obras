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
function pickId(obj: any): string | null {
  for (const v of [obj?.phone, obj?.id, obj?.groupId, obj?.chatId]) {
    if (typeof v === 'string' && v && !v.startsWith('http')) return v;
  }
  return null;
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const authHeader = req.headers.get('Authorization') ?? '';
    const userClient = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_ANON_KEY')!,
      { global: { headers: { Authorization: authHeader } } },
    );
    const { data: ok } = await userClient.rpc('is_autorizado');
    if (!ok) return json({ error: 'Não autorizado.' }, 403);

    const { convite, equipe_id } = await req.json();
    if (!convite) return json({ error: 'Informe o link do convite.' }, 400);

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ error: 'Z-API não configurada.' }, 500);

    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zH = { 'Content-Type': 'application/json', 'Client-Token': ZC };

    // Limpa parâmetros extras do link de convite
    const limpo = String(convite).split('?')[0].trim();
    const r = await fetchT(`${base}/group-invitation-metadata?url=${encodeURIComponent(limpo)}`, { headers: zH });
    const meta = await r.json().catch(() => ({}));
    if (!r.ok) return json({ error: 'Z-API: ' + (meta?.error || meta?.message || r.status), detalhe: meta }, 502);

    let gid = pickId(meta);
    if (gid && /^\d+$/.test(gid)) gid = gid + '-group';
    if (!gid) return json({ error: 'Não consegui extrair o ID do grupo.', detalhe: meta }, 502);

    let salvo = false;
    if (equipe_id) {
      const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
      const { error } = await admin.from('equipe').update({ whatsapp_grupo_id: gid }).eq('id', equipe_id);
      salvo = !error;
    }

    return json({ ok: true, grupo_id: gid, nome: meta?.subject || meta?.name || null, participantes: meta?.size || meta?.participants?.length || null, salvo });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
