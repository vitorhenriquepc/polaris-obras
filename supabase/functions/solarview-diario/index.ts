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

    const dias = parseInt(body.dias || C.ger_dias_janela || '35', 10);
    // Dia de hoje NAO entra: leitura de manha traria quase zero e viraria
    // um falso "nao gerou ontem" no dia seguinte. So dias ja fechados.
    const incluirHoje = body.incluir_hoje === true;
    const hoje = new Date();
    const fim = incluirHoje ? hoje : new Date(hoje.getTime() - 86400000);
    const ini = new Date(fim.getTime() - dias * 86400000);

    let q = admin.from('v_usinas_monitoradas')
      .select('usina_id, apelido, cliente, id_externo, potencia_kwp')
      .eq('plataforma', 'solarview');
    if (body.usina_id) q = q.eq('usina_id', body.usina_id);
    const { data: usinas } = await q;
    if (!usinas?.length) return json({ ok: true, usinas: 0 });

    const limite = parseInt(body.limite || '80', 10);
    let gravados = 0, falhas = 0;
    const erros: any[] = [];
    const corte = fim.toISOString().slice(0, 10);

    for (const u of (usinas as any[]).slice(0, limite)) {
      const url = `${BASE}/consumerUnit/${u.id_externo}/generationEnergy/timeseries,${ymd(ini)},${ymd(fim)},day`;
      try {
        const r = await fetchR(url, { headers: H });
        if (!r.ok) { falhas++; erros.push({ usina: u.apelido, erro: 'http ' + r.status }); continue; }
        const d = await r.json();
        const linhas = (d?.result || []).filter((x: any) => x?.date && String(x.date).slice(0, 10) <= corte);
        if (!linhas.length) continue;
        const kwp = parseFloat(u.potencia_kwp || '0') || 0;
        const registros = linhas.map((x: any) => {
          const kwh = Number(x.value) || 0;
          return {
            usina_id: u.usina_id,
            dia: String(x.date).slice(0, 10),
            kwh,
            kwh_kwp: kwp > 0 ? Math.round((kwh / kwp) * 1000) / 1000 : null,
            origem: 'solarview',
            lido_em: new Date().toISOString(),
          };
        });
        const { error } = await admin.from('usina_dia').upsert(registros, { onConflict: 'usina_id,dia' });
        if (error) { falhas++; erros.push({ usina: u.apelido, erro: error.message }); continue; }
        gravados += registros.length;
      } catch (e) {
        falhas++; erros.push({ usina: u.apelido, erro: String(e).slice(0, 60) });
      }
      await new Promise((s) => setTimeout(s, 110));
    }

    return json({ ok: true, usinas: Math.min(usinas.length, limite), ate: corte,
                  dias_gravados: gravados, falhas, erros: erros.slice(0, 5) });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
