import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { fetchR } from './fetch_seguro.ts';

const BASE = 'https://api.solarview.com.br/v2';
const UA = 'POLARISENERGIASOLAR (polarisenergiasolar; engenharia@polarisenergiasolar.com)';

function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { 'Content-Type': 'application/json' } });
}
function ymd(d: Date) { return d.toISOString().slice(0, 10).replace(/-/g, ''); }

async function pegarToken(admin: any, C: Record<string, string>) {
  const idade = C.solarview_token_em ? (Date.now() - new Date(C.solarview_token_em).getTime()) / 86400000 : 999;
  if (C.solarview_token && idade < 6) return C.solarview_token;
  const r = await fetchR(`${BASE}/authenticate`, {
    headers: {
      'solarview-apikey': C.solarview_apikey,
      'Authorization': 'Basic ' + btoa(`${C.solarview_user}:${C.solarview_senha}`),
      'User-Agent': UA,
    },
  });
  if (!r.ok) return null;
  const d = await r.json();
  const tk = d['solarview-token'];
  if (tk) {
    await admin.from('config').upsert([
      { chave: 'solarview_token', valor: tk },
      { chave: 'solarview_token_em', valor: new Date().toISOString() },
    ]);
  }
  return tk || null;
}

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if ((body.token || '') !== C.cron_token) return json({ erro: 'nao autorizado' }, 403);

    const tk = await pegarToken(admin, C);
    if (!tk) return json({ erro: 'sem token' }, 400);
    const H = { 'solarview-token': tk, 'User-Agent': UA };

    const meses = parseInt(body.meses || '13', 10);
    const fim = new Date();
    const ini = new Date(fim.getFullYear(), fim.getMonth() - meses + 1, 1);

    let q = admin.from('v_usinas_monitoradas').select('usina_id, apelido, cliente, id_externo')
      .eq('plataforma', 'solarview');
    if (body.usina_id) q = q.eq('usina_id', body.usina_id);
    const { data: usinas } = await q;
    if (!usinas?.length) return json({ ok: true, usinas: 0 });

    const limite = parseInt(body.limite || '60', 10);
    let gravados = 0, falhas = 0;
    const detalhe: any[] = [];

    for (const u of (usinas as any[]).slice(0, limite)) {
      const url = `${BASE}/consumerUnit/${u.id_externo}/generationEnergy/timeseries,${ymd(ini)},${ymd(fim)},month`;
      try {
        const r = await fetchR(url, { headers: H });
        if (!r.ok) { falhas++; detalhe.push({ usina: u.apelido, erro: 'http ' + r.status }); continue; }
        const d = await r.json();
        const linhas = (d?.result || []).filter((x: any) => x?.date);
        if (!linhas.length) { detalhe.push({ usina: u.apelido, meses: 0 }); continue; }
        const registros = linhas.map((x: any) => ({
          usina_id: u.usina_id,
          referencia: String(x.date).slice(0, 7) + '-01',
          kwh: Number(x.value) || 0,
          origem: 'solarview',
          lido_em: new Date().toISOString(),
        }));
        const { error } = await admin.from('usina_geracao')
          .upsert(registros, { onConflict: 'usina_id,referencia' });
        if (error) { falhas++; detalhe.push({ usina: u.apelido, erro: error.message }); continue; }
        gravados += registros.length;
        detalhe.push({ usina: u.apelido, meses: registros.length });
      } catch (e) {
        falhas++; detalhe.push({ usina: u.apelido, erro: String(e).slice(0, 60) });
      }
      await new Promise((s) => setTimeout(s, 120));
    }

    return json({ ok: true, usinas: Math.min(usinas.length, limite), meses_gravados: gravados, falhas,
                  detalhe: body.detalhe ? detalhe : detalhe.slice(0, 5) });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
