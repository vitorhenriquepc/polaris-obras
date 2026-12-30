// zapi-status (16/12): guarda, por um tempo, o aviso de status das mensagens que a Z-API manda
// (enviada, recebida, lida, ouvida), só para medir. Nada vai ao cliente e nada muda no atendimento.
//
// É o item 6 da proposta das mensagens curtas, aprovada pelo Vitor em 15/12: "ligar o aviso de status
// da Z-API só para guardar, por 2 semanas, e ver o que ele diz em grupo". O sistema não sabe quando o
// cliente lê, e o aviso de «lido» pode dizer, ao menos, se alguém do grupo leu. A Z-API não diz quem leu
// (o aviso não tem participante).
//
// Função separada do webhook-whatsapp-v2 de propósito: por ele passa toda mensagem de cliente, e um aviso
// de status que ele lesse como mensagem iria para a escada da Isabela. Aqui, se algo der errado, só
// deixa de guardar.
//
// Dois jeitos de chamar:
//   - a Z-API: POST com ?t=<webhook_token> (o mesmo do webhook de mensagens) e o corpo do aviso
//     (type "MessageStatusCallback", status, ids, phone, isGroup, momment). Guarda em zapi_status
//     enquanto config.zapi_status_guardar = 1 e agora < config.zapi_status_ate; fora disso, responde
//     ok e não guarda;
//   - a equipe (com o cron_token): { token, acao: 'ligar' | 'desligar' | 'estado', dias? }
//       ligar     aponta o webhook de status da Z-API para esta função e guarda por `dias` (14);
//       desligar  tira o endereço do webhook de status da Z-API e para de guardar;
//       estado    quantos avisos foram guardados, por status, e até quando guarda.
//     A resposta nunca traz o endereço (ele tem o webhook_token) nem o retorno cru da Z-API.
import { createClient } from '@supabase/supabase-js';
import { semSegredo } from './sem_segredo.ts';
import { fetchT } from './fetch_seguro.ts';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
}
const STATUS = new Set(['SENT', 'RECEIVED', 'READ', 'READ_BY_ME', 'PLAYED']);

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const url = new URL(req.url);
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cf } = await admin.from('config').select('chave,valor')
      .in('chave', ['webhook_token', 'cron_token', 'zapi_status_guardar', 'zapi_status_ate']);
    const C: Record<string, string> = {};
    (cf || []).forEach((c: any) => { C[c.chave] = String(c.valor ?? ''); });

    // ---------- o aviso da Z-API ----------
    if (url.searchParams.has('t')) {
      if (!C.webhook_token || url.searchParams.get('t') !== C.webhook_token) return json({ error: 'Não autorizado.' }, 403);
      const ate = Date.parse(C.zapi_status_ate || '');
      if (C.zapi_status_guardar !== '1' || !(ate > Date.now())) return json({ ok: true, guardado: false, motivo: 'desligado' });
      if (body?.type !== 'MessageStatusCallback') return json({ ok: true, guardado: false, motivo: 'não é aviso de status' });
      const status = String(body.status || '').toUpperCase();
      const ids = (Array.isArray(body.ids) ? body.ids : [body.ids]).filter((x: unknown) => x != null && String(x) !== '').map(String).slice(0, 50);
      if (!STATUS.has(status) || !ids.length) return json({ ok: true, guardado: false, motivo: 'sem status ou sem id' });
      const ms = Number(body.momment);
      // o corpo inteiro fica para ler depois, sem a instância
      const { instanceId: _i, ...corpo } = body || {};
      const { error } = await admin.from('zapi_status').insert({
        status, ids, chat: body.phone ? String(body.phone) : null,
        is_group: typeof body.isGroup === 'boolean' ? body.isGroup : null,
        momento: Number.isFinite(ms) && ms > 0 ? new Date(ms).toISOString() : null,
        corpo,
      });
      if (error) return json({ ok: false, erro: error.message }, 500);
      return json({ ok: true, guardado: true });
    }

    // ---------- a equipe ----------
    if (!C.cron_token || !body?.token || body.token !== C.cron_token) return json({ error: 'Não autorizado.' }, 403);
    const acao = String(body.acao || 'estado');

    if (acao === 'estado') {
      const { data: porStatus } = await admin.rpc('zapi_status_resumo');
      return json({ ok: true, guardar: C.zapi_status_guardar === '1', ate: C.zapi_status_ate || null, resumo: porStatus ?? null });
    }

    if (acao !== 'ligar' && acao !== 'desligar') return json({ error: 'acao deve ser ligar, desligar ou estado' }, 400);
    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ error: 'Z-API não configurada.' }, 500);
    if (acao === 'ligar' && !C.webhook_token) return json({ error: 'sem webhook_token' }, 500);

    const destino = acao === 'ligar'
      ? `${Deno.env.get('SUPABASE_URL')}/functions/v1/zapi-status?t=${encodeURIComponent(C.webhook_token)}`
      : '';
    // grava a config antes de ligar (o primeiro aviso já encontra a chave) e depois de desligar
    const dias = Math.max(1, Math.min(30, parseInt(String(body.dias ?? '14'), 10) || 14));
    const ateNovo = new Date(Date.now() + dias * 86400000).toISOString();
    if (acao === 'ligar') {
      const { error } = await admin.from('config').upsert([
        { chave: 'zapi_status_guardar', valor: '1' }, { chave: 'zapi_status_ate', valor: ateNovo }], { onConflict: 'chave' });
      if (error) return json({ ok: false, erro: 'config: ' + error.message }, 500);
    }
    const r = await fetchT(`https://api.z-api.io/instances/${ZI}/token/${ZT}/update-webhook-message-status`, {
      method: 'PUT', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC }, body: JSON.stringify({ value: destino }),
    });
    const z = await r.json().catch(() => ({}));
    const aceitou = r.ok && (z?.value === true || z?.value === 'true');
    if (acao === 'desligar' || !aceitou) {
      await admin.from('config').upsert([{ chave: 'zapi_status_guardar', valor: '0' }], { onConflict: 'chave' });
    }
    return json({ ok: aceitou, acao, http: r.status, zapi_aceitou: aceitou,
      ...(acao === 'ligar' && aceitou ? { guarda_ate: ateNovo } : {}),
      ...(!aceitou ? { zapi_erro: typeof z?.error === 'string' ? z.error.slice(0, 200) : null } : {}) });
  } catch (e) {
    return json({ ok: false, erro: String((e as Error)?.message || e).slice(0, 300) }, 500);
  }
});
