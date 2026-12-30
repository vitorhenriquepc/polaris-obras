import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { fetchR } from './fetch_seguro.ts';

const BASE = 'https://api.solarview.com.br/v2';
const UA = 'POLARISENERGIASOLAR (polarisenergiasolar; engenharia@polarisenergiasolar.com)';

function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { 'Content-Type': 'application/json' } });
}

async function pegarToken(admin: any, C: Record<string, string>, forcar = false) {
  const idade = C.solarview_token_em ? (Date.now() - new Date(C.solarview_token_em).getTime()) / 86400000 : 999;
  if (!forcar && C.solarview_token && idade < 6) return { token: C.solarview_token, reaproveitado: true };
  if (!C.solarview_apikey || !C.solarview_senha) return { erro: 'faltam solarview_apikey ou solarview_senha' };
  const r = await fetchR(`${BASE}/authenticate`, {
    headers: {
      'solarview-apikey': C.solarview_apikey,
      'Authorization': 'Basic ' + btoa(`${C.solarview_user}:${C.solarview_senha}`),
      'User-Agent': UA,
    },
  });
  const txt = await r.text();
  if (!r.ok) return { erro: 'autenticacao recusada', status: r.status, corpo: txt.slice(0, 200) };
  let d: any; try { d = JSON.parse(txt); } catch (_) { return { erro: 'resposta nao era json' }; }
  const tk = d['solarview-token'];
  if (!tk) return { erro: 'sem token na resposta' };
  await admin.from('config').upsert([
    { chave: 'solarview_token', valor: tk },
    { chave: 'solarview_token_em', valor: new Date().toISOString() },
  ]);
  return { token: tk, reaproveitado: false };
}

// A API devolve "content" como lista de listas. Achata em qualquer profundidade.
function achatar(v: any): any[] {
  if (!v) return [];
  if (Array.isArray(v)) return v.flatMap(achatar);
  return [v];
}

const STATUS_USINA: Record<string, string> = {
  '1': 'nao monitorada', '2': 'operando normal', '3': 'datalogger offline',
  '4': 'datalogger sem coletar', '5': 'nao injetando', '6': 'nao injetando (com evento)',
  '7': 'inversores inativos', '8': 'medidores inativos', '9': 'sem status',
};

function normaliza(s: string) {
  return String(s || '').toLowerCase()
    .normalize('NFD').replace(/[̀-ͯ]/g, '')
    .replace(/[^a-z0-9 ]/g, ' ').replace(/\s+/g, ' ').trim();
}
function parecidos(a: string, b: string) {
  const A = new Set(normaliza(a).split(' ').filter((w) => w.length > 2));
  const B = new Set(normaliza(b).split(' ').filter((w) => w.length > 2));
  if (!A.size || !B.size) return 0;
  let iguais = 0;
  for (const w of A) if (B.has(w)) iguais++;
  return iguais / Math.min(A.size, B.size);
}

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if ((body.token || '') !== C.cron_token) return json({ erro: 'nao autorizado' }, 403);

    const acao = body.acao || 'testar';
    const t = await pegarToken(admin, C, body.forcar_login === true);
    if (t.erro) return json({ ok: false, etapa: 'autenticacao', ...t }, 400);
    if (acao === 'testar') return json({ ok: true, autenticado: true, token_reaproveitado: t.reaproveitado });

    const H = { 'solarview-token': t.token!, 'User-Agent': UA };

    const usinas: any[] = [];
    let pagina = 1, totalPaginas = 1, totalElementos = 0;
    while (pagina <= totalPaginas && pagina <= 30) {
      const r = await fetchR(`${BASE}/portfolio/1/consumerUnit/${pagina}`, { headers: H });
      if (!r.ok) return json({ ok: false, etapa: 'portfolio', pagina, status: r.status, corpo: (await r.text()).slice(0, 200) }, 400);
      const d = await r.json();
      const p = d.PaginationOfConsumerUnit || d;
      for (const flat of achatar(p.content)) {
        if (!flat || typeof flat !== 'object') continue;
        usinas.push({
          id: String(flat.consumerUnitEntityID || flat.consumerUnitId || flat.id || ''),
          nome: flat.consumerUnitName || '',
          kwp: parseFloat(flat.consumerUnitConfiguration?.systemSize || '0') || 0,
          instalada: (flat.consumerUnitConfiguration?.installDate || '').slice(0, 10),
          cidade: flat.consumerUnitLocation?.city || null,
          status_cod: String(flat.powerPlantStatus ?? ''),
          status: STATUS_USINA[String(flat.powerPlantStatus ?? '')] || String(flat.powerPlantStatus ?? ''),
        });
      }
      totalPaginas = parseInt(p.totalPages || '1', 10);
      totalElementos = parseInt(p.totalElements || '0', 10);
      pagina++;
    }

    if (acao === 'listar') {
      // Busca por nome, para conferir se uma usina existe mesmo no portfolio.
      // Sem isso so dava para ver 5 de 610, e nao havia como diagnosticar
      // por que uma obra nao casou.
      if (body.busca) {
        const termos = normaliza(body.busca).split(' ').filter((w) => w.length > 2);
        const achadas = usinas.filter((u) => {
          const n = normaliza(u.nome);
          return termos.some((w) => n.includes(w));
        });
        return json({ ok: true, total_lido: usinas.length, busca: body.busca,
                      termos, encontradas: achadas.length, usinas: achadas.slice(0, 40) });
      }
      const porStatus: Record<string, number> = {};
      usinas.forEach((u) => { porStatus[u.status] = (porStatus[u.status] || 0) + 1; });
      return json({ ok: true, total_lido: usinas.length, total_informado: totalElementos, paginas: totalPaginas, por_status: porStatus,
                    amostra: usinas.slice(0, 5) });
    }

    // ---------- cruza com as obras ----------
    const { data: obras } = await admin.from('obras')
      .select('id, cliente, contrato, potencia_kwp, cidade, solarview_id')
      .eq('status', 'Finalizado');

    const casados: any[] = [], duvidosos: any[] = [];
    const usados = new Set<string>();

    for (const o of (obras || []) as any[]) {
      let melhor: any = null, score = 0;
      for (const u of usinas) {
        if (usados.has(u.id)) continue;
        let s = parecidos(u.nome, o.cliente || '');
        // o contrato dentro do nome da usina e prova forte
        if (o.contrato && normaliza(u.nome).includes(String(o.contrato))) s += 1.0;
        const dk = Math.abs((u.kwp || 0) - parseFloat(o.potencia_kwp || '0'));
        if (u.kwp > 0 && dk <= 0.05) s += 0.5;
        else if (u.kwp > 0 && dk > 1.5) s -= 0.3;
        if (s > score) { score = s; melhor = u; }
      }
      if (!melhor) continue;
      const linha = { contrato: o.contrato, obra: o.cliente, kwp_obra: o.potencia_kwp,
                      usina: melhor.nome, usina_id: melhor.id, kwp_usina: melhor.kwp,
                      status: melhor.status, confianca: Math.round(score * 100) / 100 };
      if (score >= 1.0) { casados.push(linha); usados.add(melhor.id); }
      else if (score >= 0.5) duvidosos.push(linha);
    }

    const obrasSemUsina = ((obras || []) as any[])
      .filter((o) => !casados.some((c) => c.contrato === o.contrato))
      .map((o) => ({ contrato: o.contrato, obra: o.cliente, kwp: o.potencia_kwp }));

    let gravados = 0;
    if (acao === 'vincular') {
      for (const c of casados) {
        const o = ((obras || []) as any[]).find((x) => x.contrato === c.contrato);
        if (!o) continue;
        const r = await admin.from('obras').update({ solarview_id: c.usina_id }).eq('id', o.id);
        if (!r.error) gravados++;
      }
    }

    return json({
      ok: true,
      resumo: { usinas_no_solarview: usinas.length, obras_finalizadas: (obras || []).length,
                casadas: casados.length, duvidosas: duvidosos.length,
                obras_sem_usina: obrasSemUsina.length, gravados },
      casados, duvidosos, obras_sem_usina: obrasSemUsina,
    });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
