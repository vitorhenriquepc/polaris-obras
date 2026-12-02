import { createClient } from '@supabase/supabase-js';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
}
const BASE = 'https://app.solarz.com.br';

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const body = await req.json().catch(() => ({}));
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const { data: tk } = await admin.from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
    if (!tk || body.token !== tk.valor) return json({ error: 'Não autorizado.' }, 403);

    const u = (Deno.env.get('SOLARZ_USER') || '').trim();
    const p = (Deno.env.get('SOLARZ_PASS') || '').trim();
    const auth = 'Basic ' + btoa(`${u}:${p}`);
    const H = { 'Content-Type': 'application/json', 'Authorization': auth };

    const tentativas: any[] = [];

    async function tenta(nome: string, url: string, metodo: string, corpo?: unknown) {
      try {
        const r = await fetch(url, {
          method: metodo, headers: H,
          body: metodo === 'POST' ? JSON.stringify(corpo ?? {}) : undefined,
        });
        const t = await r.text();
        let d: any = null;
        try { d = JSON.parse(t); } catch (_) { /* texto */ }
        const arr = Array.isArray(d) ? d : (d?.content || d?.data || d?.items || null);
        tentativas.push({
          nome, status: r.status,
          qtd: Array.isArray(arr) ? arr.length : null,
          chaves: d && !Array.isArray(d) ? Object.keys(d).slice(0, 10) : null,
          amostra: Array.isArray(arr) && arr[0] ? Object.keys(arr[0]).slice(0, 14) : null,
          corpo: (!arr || (Array.isArray(arr) && !arr.length)) ? t.slice(0, 220) : undefined,
        });
      } catch (e) {
        tentativas.push({ nome, erro: (e as Error).message });
      }
    }

    await tenta('POST list vazio', `${BASE}/openApi/seller/plant/list`, 'POST', {});
    await tenta('POST list page', `${BASE}/openApi/seller/plant/list?page=0&size=100`, 'POST', {});
    await tenta('POST list pageable', `${BASE}/openApi/seller/plant/list`, 'POST', { pageable: { page: 0, size: 100 } });
    await tenta('GET list', `${BASE}/openApi/seller/plant/list`, 'GET');
    await tenta('GET plant', `${BASE}/openApi/seller/plant`, 'GET');
    await tenta('GET status', `${BASE}/openApi/seller/plant/status`, 'GET');

    return json({ tentativas });
  } catch (err) {
    return json({ erro: (err as Error).message });
  }
});
