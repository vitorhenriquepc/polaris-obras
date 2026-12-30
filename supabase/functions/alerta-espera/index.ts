import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { semSegredo } from './sem_segredo.ts';
import { fetchT } from './fetch_seguro.ts';

// 12/12: a resposta passa pela semSegredo (sem_segredo.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { 'Content-Type': 'application/json' } });
}
function tempo(min: number) {
  if (min < 60) return `${min}min`;
  const h = Math.floor(min / 60);
  if (h < 24) return `${h}h`;
  return `${Math.floor(h / 24)}d`;
}

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));

    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if ((body.token || '') !== C.cron_token) return json({ erro: 'nao autorizado' }, 403);
    if ((C.alerta_espera_ativo || '0') !== '1' && !body.forcar) return json({ ok: true, desligado: true });

    // horario comercial de Brasilia
    const agora = new Date(Date.now() - 3 * 3600000);
    const h = agora.getUTCHours();
    const dia = agora.getUTCDay();
    const hIni = parseInt(C.alerta_espera_hora_ini || '8', 10);
    const hFim = parseInt(C.alerta_espera_hora_fim || '19', 10);
    if (!body.forcar && (dia === 0 || h < hIni || h >= hFim)) {
      return json({ ok: true, fora_do_horario: true });
    }

    const minutos = parseInt(C.alerta_espera_minutos || '60', 10);
    const { data: lista } = await admin.rpc('clientes_esperando', { p_minutos: minutos });
    if (!lista || !lista.length) return json({ ok: true, esperando: 0 });

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ erro: 'z-api nao configurada' }, 500);

    const { data: resp } = await admin.from('equipe')
      .select('nome,telefone').eq('resp_posvenda', true).eq('ativo', true).maybeSingle();
    if (!resp?.telefone) return json({ erro: 'sem responsavel de posvenda' }, 500);

    const n = lista.length;
    let msg = `⏳ *${n} cliente${n > 1 ? 's' : ''} esperando resposta*\n\n`;
    for (const c of lista.slice(0, 8)) {
      msg += `• *${String(c.cliente).split(' ').slice(0, 2).join(' ')}* (${c.contrato}) — há ${tempo(c.minutos)}\n`;
      if (c.trecho) msg += `  _“${String(c.trecho).slice(0, 60)}”_\n`;
    }
    if (n > 8) msg += `\n…e mais ${n - 8}.\n`;
    msg += `\n_A última mensagem do grupo foi do cliente._`;

    const r = await fetchT(`https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`, {
      method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
      body: JSON.stringify({ phone: resp.telefone, message: msg }),
    });

    // so marca como avisado se a mensagem saiu
    if (r.ok) {
      const ids = lista.map((c: any) => c.obra_id);
      await admin.from('obras').update({ alerta_espera_em: new Date().toISOString() }).in('id', ids);
    }

    return json({ ok: true, esperando: n, enviado: r.ok, para: resp.nome });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
