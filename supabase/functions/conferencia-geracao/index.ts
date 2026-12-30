import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { fetchR } from './fetch_seguro.ts';

const BASE = 'https://api.solarview.com.br/v2';
const UA = 'POLARISENERGIASOLAR (polarisenergiasolar; engenharia@polarisenergiasolar.com)';

function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { 'Content-Type': 'application/json' } });
}
function ymd(d: Date) {
  return d.toISOString().slice(0, 10).replace(/-/g, '');
}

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
    if (!tk) return json({ erro: 'sem token do solarview' }, 400);
    const H = { 'solarview-token': tk, 'User-Agent': UA };

    const dias = parseInt(body.dias || '30', 10);
    const fim = new Date();
    const ini = new Date(Date.now() - dias * 86400000);
    const hsp = parseFloat(C.hsp || '4.9');
    const pr = parseFloat(C.perf_ratio || '0.8');
    const tarifa = parseFloat(C.economia_por_kwh || '0.73');

    const { data: usinas } = await admin.from('v_usinas_monitoradas').select('*').eq('plataforma', 'solarview');
    if (!usinas?.length) return json({ ok: true, usinas: 0 });

    const limite = parseInt(body.limite || '60', 10);
    const linhas: any[] = [];

    for (const u of (usinas as any[]).slice(0, limite)) {
      const url = `${BASE}/consumerUnit/${u.id_externo}/generationEnergy/aggregated,${ymd(ini)},${ymd(fim)}`;
      let gerado: number | null = null, erro: string | null = null;
      try {
        const r = await fetchR(url, { headers: H });
        if (!r.ok) { erro = 'http ' + r.status; }
        else {
          const d = await r.json();
          const v = parseFloat(d?.value ?? d?.result?.value ?? 'NaN');
          gerado = isFinite(v) ? v : null;
          if (gerado === null) erro = 'sem valor';
        }
      } catch (e) { erro = String(e).slice(0, 60); }

      const kwp = parseFloat(u.potencia_kwp || '0');
      const esperado = kwp > 0 ? kwp * hsp * pr * dias : null;
      const desempenho = (gerado != null && esperado) ? gerado / esperado : null;

      linhas.push({
        contrato: u.contrato, cliente: u.cliente, usina: u.apelido, papel: u.papel,
        kwp_nosso: kwp, status: u.status_atual,
        gerado_kwh: gerado != null ? Math.round(gerado) : null,
        esperado_kwh: esperado ? Math.round(esperado) : null,
        desempenho_pct: desempenho != null ? Math.round(desempenho * 100) : null,
        economia_reais: gerado != null ? Math.round(gerado * tarifa) : null,
        erro,
      });
      await new Promise((s) => setTimeout(s, 120));
    }

    const comDado = linhas.filter((l) => l.gerado_kwh != null);
    const resumo = {
      usinas: linhas.length,
      responderam: comDado.length,
      sem_dado: linhas.length - comDado.length,
      gerado_total_kwh: comDado.reduce((a, l) => a + l.gerado_kwh, 0),
      economia_total: comDado.reduce((a, l) => a + l.economia_reais, 0),
      desempenho_medio: comDado.length
        ? Math.round(comDado.reduce((a, l) => a + (l.desempenho_pct || 0), 0) / comDado.length) : null,
      fora_da_faixa: comDado.filter((l) => l.desempenho_pct != null && (l.desempenho_pct < 60 || l.desempenho_pct > 140)).length,
      periodo: { de: ini.toISOString().slice(0, 10), ate: fim.toISOString().slice(0, 10), dias },
      premissas: { hsp, performance_ratio: pr, tarifa },
    };

    if (body.gravar === true) {
      await admin.from('config').upsert({ chave: 'conferencia_geracao', valor: JSON.stringify({ em: new Date().toISOString(), resumo }) });
    }

    return json({ ok: true, resumo, linhas });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
