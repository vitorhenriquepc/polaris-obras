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

    const { data: tk } = await admin.from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
    if (!tk || !body.token || body.token !== tk.valor) return json({ error: 'Não autorizado.' }, 403);

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ error: 'Z-API não configurada.' }, 500);

    const cfg = async (k: string, def: string) => {
      const { data } = await admin.from('config').select('valor').eq('chave', k).maybeSingle();
      return data?.valor ?? def;
    };
    const limiteDias = parseInt(await cfg('alerta_dias', '30'), 10);
    // 02/12 (item 11): quem recebe é o PAPEL (equipe.resp_alertas), não um número
    // chumbado: trocar a pessoa é trocar o papel no painel. A chave alerta_destinos
    // fica de reserva para o dia em que ninguém estiver no papel (nada fica calado).
    const { data: papel } = await admin.from('equipe').select('telefone')
      .eq('ativo', true).eq('resp_alertas', true);
    let destinos = (papel || []).map((e: any) => String(e.telefone || '').trim()).filter(Boolean);
    if (!destinos.length) destinos = (await cfg('alerta_destinos', '')).split(',').map((s) => s.trim()).filter(Boolean);
    if (!destinos.length) return json({ error: 'Sem destinos configurados.' }, 500);

    // LISTA SEMPRE COMPLETA
    const { data: obras } = await admin.rpc('obras_para_alerta', { p_dias: limiteDias });
    if (!obras || !obras.length) return json({ ok: true, enviado: false, motivo: 'nenhuma obra no limite' });

    // ----- CADÊNCIA -----
    const hoje = new Date().toISOString().slice(0, 10);
    const ultimoEnvio = await cfg('alerta_ultimo_envio', '2000-01-01');
    const diasDesde = Math.floor((new Date(hoje).getTime() - new Date(ultimoEnvio).getTime()) / 86400000);

    const criticas = obras.filter((o: any) => o.dias > 60);
    const novas = obras.filter((o: any) => !o.alertada_antes);

    let deveEnviar = false; let motivo = '';
    if (body.forcar) { deveEnviar = true; motivo = 'manual'; }
    else if (criticas.length) { deveEnviar = true; motivo = 'obra acima de 60 dias'; }        // todo dia
    else if (novas.length) { deveEnviar = true; motivo = 'nova obra no limite'; }             // entrou na lista
    else if (diasDesde >= 3) { deveEnviar = true; motivo = 'cadência de 3 dias'; }

    if (!deveEnviar) {
      return json({ ok: true, enviado: false, motivo: `aguardando cadência (último envio há ${diasDesde} dia(s))`, obras: obras.length });
    }

    // Nomes das etapas por trilha
    const { data: etapas } = await admin.from('etapas').select('trilha,numero,nome,icone');
    const ET: Record<string, any> = {};
    (etapas || []).forEach((e: any) => { ET[`${e.trilha}:${e.numero}`] = e; });

    let linhas = '';
    for (const o of obras) {
      const e = ET[`${o.trilha || 'padrao'}:${o.etapa_numero}`] || {};
      const sinal = o.dias > 60 ? ' 🔴' : (o.dias >= 45 ? ' 🟠' : '');
      const nova = !o.alertada_antes ? ' ✨' : '';
      linhas += `• *${o.cliente}*${o.contrato ? ' #' + o.contrato : ''} — *${o.dias} dias*${sinal}${nova}\n   ${e.icone || ''} ${(e.nome || '').replace('!', '')}\n`;
    }

    const nCrit = criticas.length;
    let cabecalho = `🚨 *Alerta de prazos — Polaris Obras*\n\n`;
    cabecalho += `*${obras.length}* obra${obras.length > 1 ? 's' : ''} em andamento há ${limiteDias}+ dias`;
    if (nCrit) cabecalho += ` — 🔴 *${nCrit} passou do prazo de 60 dias!*`;
    cabecalho += `\n\n`;

    const rodape = `\n🔴 acima de 60 · 🟠 acima de 45 · ✨ primeira vez na lista\n\n📊 Painel: https://obras.polarisenergiasolar.com/painel.html`;
    const msg = cabecalho + linhas + rodape;

    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zH = { 'Content-Type': 'application/json', 'Client-Token': ZC };
    let enviados = 0;
    for (const d of destinos) {
      const r = await fetchT(`${base}/send-text`, { method: 'POST', headers: zH, body: JSON.stringify({ phone: d, message: msg }) });
      if (r.ok) enviados++;
      await new Promise((res) => setTimeout(res, 600));
    }

    if (enviados) {
      await admin.from('obras').update({ ultimo_alerta_prazo: hoje }).in('id', obras.map((o: any) => o.id));
      await admin.from('config').update({ valor: hoje }).eq('chave', 'alerta_ultimo_envio');
    }

    return json({ ok: true, enviado: true, motivo, obras: obras.length, criticas: nCrit, novas: novas.length, enviados });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
