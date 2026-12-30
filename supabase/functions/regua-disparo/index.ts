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

    // Autorização: cron ou equipe do pós-venda
    let ok = false;
    let manual = false;
    const { data: tk } = await admin.from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
    if (tk && body.token === tk.valor) ok = true;
    if (!ok) {
      const auth = req.headers.get('Authorization') ?? '';
      if (auth) {
        const u = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, { global: { headers: { Authorization: auth } } });
        const { data: a } = await u.rpc('pode_agir_posvenda');
        if (a) { ok = true; manual = true; }
      }
    }
    if (!ok) return json({ error: 'Não autorizado.' }, 403);

    const cfg = async (k: string, d: string) => {
      const { data } = await admin.from('config').select('valor').eq('chave', k).maybeSingle();
      return data?.valor ?? d;
    };

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ error: 'Z-API não configurada.' }, 500);
    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zH = { 'Content-Type': 'application/json', 'Client-Token': ZC };

    // ---------- Envio avulso de um contato ----------
    if (body.contato_id) {
      const { data: p } = await admin.rpc('regua_previa', { p_id: body.contato_id });
      if (!p || p.erro) return json({ error: p?.erro || 'Contato não encontrado' }, 400);
      if (p.bloqueio && !body.forcar) return json({ error: 'Bloqueado: ' + p.bloqueio }, 409);

      const { data: c } = await admin.from('regua_contatos')
        .select('obra_id, status').eq('id', body.contato_id).maybeSingle();
      if (!c || c.status !== 'pendente') return json({ error: 'Já enviado ou cancelado' }, 409);
      const { data: o } = await admin.from('obras')
        .select('whatsapp_grupo_id').eq('id', c.obra_id).maybeSingle();
      if (!o?.whatsapp_grupo_id) return json({ error: 'Obra sem grupo' }, 400);

      const r = await fetchT(`${base}/send-text`, { method: 'POST', headers: zH, body: JSON.stringify({ phone: o.whatsapp_grupo_id, message: p.texto }) });
      if (!r.ok) return json({ error: 'Falha no envio pela Z-API' }, 502);
      await admin.rpc('regua_marcar_enviado', { p_id: body.contato_id, p_texto: p.texto });
      return json({ ok: true, enviado: 1, cliente: p.cliente, modelo: p.modelo });
    }

    // ---------- Rodada automática ----------
    if (!manual && (await cfg('regua_ativa', '0')) !== '1') {
      return json({ ok: true, enviados: 0, motivo: 'régua desativada' });
    }

    await admin.rpc('regua_expirar');

    const porDia = parseInt(await cfg('regua_por_dia', '12'), 10);
    const { data: fila } = await admin.rpc('regua_fila', { p_limite: porDia * 3 });
    if (!fila?.length) return json({ ok: true, enviados: 0, motivo: 'fila vazia' });

    let enviados = 0;
    let bloqueados = 0;
    const detalhes: string[] = [];
    const falhas: string[] = [];

    for (const f of fila) {
      if (enviados >= porDia) break;
      if (f.bloqueio) { bloqueados++; continue; }
      if (!f.grupo || !f.texto) { bloqueados++; continue; }

      const r = await fetchT(`${base}/send-text`, { method: 'POST', headers: zH, body: JSON.stringify({ phone: f.grupo, message: f.texto }) });
      if (r.ok) {
        enviados++;
        detalhes.push(`${f.cliente} — ${f.nome_modelo}`);
        await admin.rpc('regua_marcar_enviado', { p_id: f.id, p_texto: f.texto });
      } else {
        falhas.push(`${f.cliente} — ${f.nome_modelo}`);
      }
      // Espaçamento humano entre envios
      await new Promise((res) => setTimeout(res, 6000));
    }

    // Resumo para a equipe do pós-venda.
    // 07/12: o resumo pode ir para o grupo do pós-venda, com menção (avisar_equipe.ts,
    // avisos_destino `regua_disparo`). Fora da lista, vai no privado, como sempre foi.
    // Os envios aos clientes, acima, não mudaram.
    // 16/12 (Vitor: "otimizar ao máximo as mensagens ... no grupo"): o "📬 Régua de pós-venda — N envios
    // hoje" repetia a lista que o resumo das 11h já tinha mostrado, e o "N contatos bloqueados — veja no
    // painel" era o mesmo todo dia (bloqueio fica fora da régua de propósito). Agora o aviso das 17h só
    // sai quando um envio falhou, com o nome de quem ficou sem a mensagem. Para voltar ao resumo de
    // sempre: config.regua_disparo_aviso = sempre.
    let envio = null;
    const sempre = (await cfg('regua_disparo_aviso', 'falha')) === 'sempre';
    if (!manual && (falhas.length || (sempre && enviados))) {
      const { data: resp } = await admin.from('equipe')
        .select('nome, telefone').eq('resp_posvenda', true).eq('ativo', true).maybeSingle();
      if (resp?.telefone) {
        const msg = falhas.length
          ? `⚠️ *Régua das 17h: ${falhas.length} ${falhas.length > 1 ? 'mensagens não saíram' : 'mensagem não saiu'}* (a Z-API recusou; ${enviados} ${enviados === 1 ? 'saiu' : 'saíram'})\n`
            + falhas.map((d) => `• ${d}`).join('\n')
            + (falhas.length > 1
              ? `\n_Elas continuam na fila e saem na régua de amanhã, se ainda valerem._`
              : `\n_Ela continua na fila e sai na régua de amanhã, se ainda valer._`)
          : `📬 *Régua de pós-venda — ${enviados} envio${enviados > 1 ? 's' : ''} hoje*\n\n` + detalhes.map((d) => `• ${d}`).join('\n');
        const C: Record<string, string> = {
          avisos_destino: await cfg('avisos_destino', ''),
          posvenda_grupo_id: await cfg('posvenda_grupo_id', ''),
        };
        envio = await avisarEquipe({ C, tipo: 'regua_disparo', texto: msg, privado: resp.telefone,
                                     mencionar: falhas.length ? undefined : '' });
      }
    }

    return json({ ok: true, enviados, bloqueados, falhas, detalhes, envio });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
