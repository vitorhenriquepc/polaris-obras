import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { fetchR } from './fetch_seguro.ts';

function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { 'Content-Type': 'application/json' } });
}

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if ((body.token || '') !== C.cron_token) return json({ erro: 'nao autorizado' }, 403);

    const lat = C.clima_lat || '-21.2089';
    const lon = C.clima_lon || '-50.4328';
    const dias = parseInt(body.dias || '40', 10);

    const hoje = new Date();
    const fim = new Date(hoje.getTime() - 1 * 86400000);      // o arquivo fecha com 1 dia de atraso
    const ini = new Date(hoje.getTime() - dias * 86400000);
    const d = (x: Date) => x.toISOString().slice(0, 10);

    const url = `https://archive-api.open-meteo.com/v1/archive?latitude=${lat}&longitude=${lon}`
      + `&start_date=${d(ini)}&end_date=${d(fim)}`
      + `&daily=precipitation_sum,sunshine_duration,cloud_cover_mean&timezone=America%2FSao_Paulo`;

    const r = await fetchR(url);
    if (!r.ok) return json({ erro: 'clima indisponivel', status: r.status }, 400);
    const j = await r.json();
    const t: string[] = j?.daily?.time || [];
    if (!t.length) return json({ ok: true, dias: 0 });

    const linhas = t.map((dia: string, i: number) => ({
      dia,
      chuva_mm: j.daily.precipitation_sum?.[i] ?? null,
      sol_horas: j.daily.sunshine_duration?.[i] != null
        ? Math.round((j.daily.sunshine_duration[i] / 3600) * 10) / 10 : null,
      nuvens_pct: j.daily.cloud_cover_mean?.[i] ?? null,
      lido_em: new Date().toISOString(),
    })).filter((x: any) => x.chuva_mm != null || x.sol_horas != null);

    const { error } = await admin.from('clima_dia').upsert(linhas, { onConflict: 'dia' });
    if (error) return json({ erro: error.message }, 500);

    return json({ ok: true, dias: linhas.length, de: linhas[0]?.dia, ate: linhas[linhas.length - 1]?.dia });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
