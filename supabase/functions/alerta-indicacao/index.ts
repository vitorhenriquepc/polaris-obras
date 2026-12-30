import { createClient } from '@supabase/supabase-js';
import { avisarEquipe, semSegredo } from './avisar_equipe.ts';
import { fetchT } from './fetch_seguro.ts';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
// 12/12: a resposta passa pela semSegredo (avisar_equipe.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const body = await req.json().catch(() => ({}));
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    const { data: tk } = await admin.from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
    if (!tk || body.token !== tk.valor) return json({ error: 'Não autorizado.' }, 403);

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ error: 'Z-API não configurada.' }, 500);
    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zH = { 'Content-Type': 'application/json', 'Client-Token': ZC };

    const cfg = async (k: string, d: string) => {
      const { data } = await admin.from('config').select('valor').eq('chave', k).maybeSingle();
      return data?.valor ?? d;
    };
    const horas = parseInt(await cfg('escalada_indicacao_horas', '4'), 10);

    // 07/12: o aviso à pós-venda pode ir para o grupo do pós-venda, com menção
    // (avisar_equipe.ts, avisos_destino `indicacao`). Fora da lista, vai no privado,
    // como sempre foi; se o grupo falha, também. O aviso ao vendedor continua no privado.
    const { data: cfgDest } = await admin.from('config').select('chave, valor')
      .in('chave', ['avisos_destino', 'posvenda_grupo_id']);
    const C: Record<string, string> = {};
    (cfgDest || []).forEach((c: any) => { C[c.chave] = c.valor; });

    // ---------- MODO 1: alerta imediato de uma indicação ----------
    if (body.mensagem_id) {
      const { data: m } = await admin.from('mensagens_recebidas')
        .select('id, texto, resumo, nome_indicado, telefone_indicado, obra_id, alerta_enviado_em')
        .eq('id', body.mensagem_id).maybeSingle();
      if (!m || m.alerta_enviado_em) return json({ ok: true, ignorado: 'já alertado' });

      const { data: o } = await admin.from('obras')
        .select('cliente, contrato, vendedor_id').eq('id', m.obra_id).maybeSingle();
      const { data: vend } = o?.vendedor_id
        ? await admin.from('equipe').select('nome, telefone').eq('id', o.vendedor_id).maybeSingle()
        : { data: null };

      let msg = `🎁 *Nova indicação!*\n\n` +
        `👤 Cliente: *${o?.cliente}*${o?.contrato ? ' · #' + o.contrato : ''}\n`;
      if (m.nome_indicado) msg += `🤝 Indicou: *${m.nome_indicado}*\n`;
      if (m.telefone_indicado) msg += `📱 ${m.telefone_indicado}\n`;
      msg += `\n💬 “${(m.texto || '').slice(0, 220)}”\n`;
      if (vend?.nome) msg += `\n👔 Vendedor: *${vend.nome}* — tem ${horas}h para responder no grupo.`;
      else msg += `\n⚠️ Esta obra não tem vendedor definido.`;
      msg += `\n\n*Polaris — Pós-venda* ☀️`;

      const destinos: string[] = [];
      if (vend?.telefone) destinos.push(vend.telefone);
      const { data: resp } = await admin.from('equipe')
        .select('telefone').eq('resp_posvenda', true).eq('ativo', true).maybeSingle();

      let enviados = 0;
      for (const d of destinos) {
        const r = await fetchT(`${base}/send-text`, { method: 'POST', headers: zH, body: JSON.stringify({ phone: d, message: msg }) });
        if (r.ok) enviados++;
        await new Promise((res) => setTimeout(res, 700));
      }
      // a pós-venda: se ela é o próprio vendedor, já recebeu acima
      let envio = null;
      if (resp?.telefone && !destinos.includes(resp.telefone)) {
        envio = await avisarEquipe({ C, tipo: 'indicacao', texto: msg, privado: resp.telefone });
        if (envio.ok) enviados++;
      }
      await admin.from('mensagens_recebidas').update({ alerta_enviado_em: new Date().toISOString() }).eq('id', m.id);
      return json({ ok: true, enviados, envio });
    }

    // ---------- MODO 2: escalada (cron) ----------
    const limite = new Date(Date.now() - horas * 3600000).toISOString();
    const { data: pendentes } = await admin.from('mensagens_recebidas')
      .select('id, texto, nome_indicado, telefone_indicado, obra_id, recebida_em')
      .eq('contexto', 'indicacao').is('lida_em', null).is('escalado_em', null)
      .lt('recebida_em', limite).limit(10);

    if (!pendentes?.length) return json({ ok: true, escalados: 0 });

    const { data: resp } = await admin.from('equipe')
      .select('nome, telefone').eq('resp_posvenda', true).eq('ativo', true).maybeSingle();
    if (!resp?.telefone) return json({ error: 'Sem responsável pelo pós-venda definido.' }, 500);

    let escalados = 0;
    const canais: unknown[] = [];
    for (const p of pendentes) {
      const { data: o } = await admin.from('obras')
        .select('cliente, contrato, vendedor_id').eq('id', p.obra_id).maybeSingle();
      const { data: v } = o?.vendedor_id
        ? await admin.from('equipe').select('nome').eq('id', o.vendedor_id).maybeSingle()
        : { data: null };

      const msg = `⏰ *Indicação sem resposta há ${horas} horas*\n\n` +
        `👤 Cliente: *${o?.cliente}*${o?.contrato ? ' · #' + o.contrato : ''}\n` +
        (p.nome_indicado ? `🤝 Indicou: *${p.nome_indicado}*\n` : '') +
        (p.telefone_indicado ? `📱 ${p.telefone_indicado}\n` : '') +
        (v?.nome ? `\n👔 ${v.nome} ainda não respondeu no grupo.\n` : '') +
        `\n💬 “${(p.texto || '').slice(0, 200)}”\n\n` +
        `A indicação passa a ser sua. 🙏\n\n*Polaris — Pós-venda* ☀️`;

      const envio = await avisarEquipe({ C, tipo: 'indicacao', texto: msg, privado: resp.telefone });
      canais.push(envio.canais);
      if (envio.ok) {
        escalados++;
        await admin.from('mensagens_recebidas').update({ escalado_em: new Date().toISOString() }).eq('id', p.id);
      }
      await new Promise((res) => setTimeout(res, 900));
    }
    return json({ ok: true, escalados, responsavel: resp.nome, canais });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
