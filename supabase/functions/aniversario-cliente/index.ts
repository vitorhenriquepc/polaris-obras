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

    const cfg = async (k: string, d: string) => {
      const { data } = await admin.from('config').select('valor').eq('chave', k).maybeSingle();
      return data?.valor ?? d;
    };
    if ((await cfg('aniversario_ativo', '1')) !== '1') return json({ ok: true, enviados: 0, motivo: 'desativado' });

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ error: 'Z-API não configurada.' }, 500);

    const { data: lista } = await admin.rpc('aniversariantes_hoje');
    const pendentes = (lista || []).filter((a: any) => !a.ja_enviado);
    if (!pendentes.length) return json({ ok: true, enviados: 0, total_hoje: (lista || []).length });

    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zH = { 'Content-Type': 'application/json', 'Client-Token': ZC };
    const modelo = await cfg('aniversario_texto', '🎂 *Feliz aniversário, {nome}!*');
    const ano = new Date().getFullYear();

    let enviados = 0;
    const nomes: string[] = [];

    for (const a of pendentes) {
      const primeiro = String(a.cliente || '').split(' ')[0];
      const msg = modelo.replace(/\{nome\}/g, primeiro);
      const r = await fetchT(`${base}/send-text`, { method: 'POST', headers: zH, body: JSON.stringify({ phone: a.whatsapp_grupo_id, message: msg }) });
      if (r.ok) {
        enviados++;
        nomes.push(a.cliente + (a.vendedor ? ` (vend.: ${a.vendedor})` : ''));
        await admin.from('obras').update({ aniversario_enviado_ano: ano }).eq('id', a.id);
      }
      await new Promise((res) => setTimeout(res, 1500));
    }

    // Avisa a equipe do pós-venda para complementar se quiser.
    // 07/12: o aviso pode ir para o grupo do pós-venda, com menção (avisar_equipe.ts,
    // avisos_destino `aniversario`). Fora da lista, vai no privado, como sempre foi.
    let envio = null;
    if (enviados) {
      const { data: resp } = await admin.from('equipe')
        .select('nome, telefone').eq('resp_posvenda', true).eq('ativo', true).maybeSingle();
      if (resp?.telefone) {
        const msgEq = `🎂 *Aniversário hoje*\n\n` +
          nomes.map((n) => `• ${n}`).join('\n') +
          `\n\n✅ Já mandamos os parabéns no grupo${enviados > 1 ? ' de cada um' : ''}.\n` +
          `Se quiser complementar com algo pessoal, é uma boa hora. 😊\n\n*Polaris — Pós-venda*`;
        const C: Record<string, string> = {
          avisos_destino: await cfg('avisos_destino', ''),
          posvenda_grupo_id: await cfg('posvenda_grupo_id', ''),
        };
        envio = await avisarEquipe({ C, tipo: 'aniversario', texto: msgEq, privado: resp.telefone });
      }
    }

    return json({ ok: true, enviados, clientes: nomes, envio });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
