import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { semSegredo } from './sem_segredo.ts';
import { mandarEnquete } from './enquete.ts';
import { fetchT } from './fetch_seguro.ts';

// 12/12: a resposta passa pela semSegredo (sem_segredo.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { 'Content-Type': 'application/json' } });
}
const BASE = 'https://obras.polarisenergiasolar.com';

// 16/12 (v4, à noite; Vitor: "a parte do brinde poderíamos fazer por enquete fone ou copo"): com
// config.enquete_brinde_ativa = 1, o lembrete de quem já avaliou e não escolheu o brinde é curto ("🎁 Celia, falta escolher
// seu brinde! É só votar aqui embaixo.") e vem com a enquete "Qual brinde você prefere?" (enquete_brinde_spec, tipo
// brinde), guardada pela enquete.ts (origem lembrete_brinde). O voto escolhe o brinde (enquete_votar, no webhook v22).
// Desligada, o lembrete é o de antes, com o link da página do brinde. Saiu a parte do pedido do Google: ela chamava a
// nps_para_lembrete_google, apagada em 17/09, levava erro e não mandava nada (não há segunda cobrança automática do
// Google; a segunda é o botão da ficha).

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if ((body.token || '') !== C.cron_token) return json({ erro: 'nao autorizado' }, 403);
    if ((C.nps_lembretes_ativo || '0') !== '1' && !body.forcar) return json({ ok: true, desligado: true });

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ erro: 'z-api nao configurada' }, 500);
    const enviar = (phone: string, message: string) =>
      fetchT(`https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`, {
        method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
        body: JSON.stringify({ phone, message }),
      });

    const feitos: any[] = [];
    const enquetes: unknown[] = [];
    const enqueteAtiva = (C.enquete_brinde_ativa || '0') === '1';

    // ---------- ja avaliou mas nunca escolheu o brinde ----------
    const diasBrinde = parseInt(C.lembrete_brinde_dias || '3', 10);
    const corte = new Date(Date.now() - diasBrinde * 86400000).toISOString();
    const { data: semBrinde } = await admin.from('nps')
      .select('id, obra_id, criado_em, lembrete_brinde_em, obras!inner(cliente, slug, nps_token, whatsapp_grupo_id, optout_em)')
      .gte('nota', 9)
      .is('brinde', null)
      .not('avaliou_google_em', 'is', null)
      .is('lembrete_brinde_em', null)
      .lte('criado_em', corte)
      .limit(10);

    for (const n of (semBrinde || []) as any[]) {
      const o = n.obras;
      if (!o?.whatsapp_grupo_id || o.optout_em) continue;
      const primeiro = String(o.cliente || '').split(' ')[0];
      // v4: a enquete do brinde, se ligada e se é o caso dela (avaliou e não escolheu)
      let spec: any = null;
      if (enqueteAtiva) {
        const { data: sp } = await admin.rpc('enquete_brinde_spec', { p_obra: n.obra_id });
        if (sp && sp.tipo === 'brinde' && Array.isArray(sp.opcoes) && sp.opcoes.length) spec = sp;
      }
      let msg: string;
      if (spec) {
        // o nome da obra_chamar, como nas outras mensagens: empresa sem "chamar de" lê sem nome
        const { data: chamar } = await admin.rpc('obra_chamar', { p_obra: n.obra_id });
        const nome = typeof chamar === 'string' && chamar.trim() ? chamar.trim() : null;
        msg = `🎁 ${nome ? nome + ', falta' : 'Falta'} escolher seu brinde! É só votar aqui embaixo.\n\n` +
          `*Equipe Polaris Energia Solar* ☀️`;
      } else {
        const linkNps = `${BASE}/nps.html?id=${o.slug}&t=${o.nps_token}`;
        msg = `🎁 *${primeiro}, seu brinde ainda está aqui esperando!*\n\n` +
          `Você avaliou a gente e não escolheu o seu. É *fone Bluetooth* ou *copo térmico personalizado* — você decide.\n\n` +
          `👉 ${linkNps}\n\n` +
          `*Equipe Polaris Energia Solar* ☀️`;
      }
      const r = await enviar(o.whatsapp_grupo_id, msg);
      if (r.ok) {
        await admin.from('nps').update({ lembrete_brinde_em: new Date().toISOString() }).eq('id', n.id);
        feitos.push({ tipo: 'brinde', cliente: primeiro, enquete: !!spec });
        if (spec) {
          const e = await mandarEnquete({
            admin, z: { ZI, ZT, ZC }, obraId: n.obra_id, grupo: o.whatsapp_grupo_id, spec, origem: 'lembrete_brinde',
          });
          enquetes.push({ obra_id: n.obra_id, ...e });
        }
      }
      await new Promise((s) => setTimeout(s, 1200));
    }

    return json({ ok: true, enviados: feitos.length, detalhe: feitos, enquetes });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
