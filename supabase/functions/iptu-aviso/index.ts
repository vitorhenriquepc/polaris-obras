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

    const cfg = async (k: string, d: string) => {
      const { data } = await admin.from('config').select('valor').eq('chave', k).maybeSingle();
      return data?.valor ?? d;
    };

    if ((await cfg('iptu_envio_ativo', '1')) !== '1') {
      return json({ ok: true, enviados: 0, motivo: 'envio desativado' });
    }

    const porDia = parseInt(await cfg('iptu_por_dia', '6'), 10);

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ error: 'Z-API não configurada.' }, 500);

    const { data: obras } = await admin.rpc('obras_para_iptu', { p_limite: porDia });
    if (!obras || !obras.length) return json({ ok: true, enviados: 0, motivo: 'nenhuma obra pendente' });

    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zH = { 'Content-Type': 'application/json', 'Client-Token': ZC };

    let enviados = 0;
    for (const o of obras) {
      const primeiro = String(o.cliente || '').split(' ')[0];
      let msg = `🏛️ *${primeiro}, você pode pagar menos IPTU por causa do seu sistema solar.*\n\n` +
        `${o.cidade} tem um programa de desconto no IPTU para imóveis com práticas sustentáveis — e *energia solar fotovoltaica está na lista*. ☀️\n\n` +
        `📉 Desconto: *${o.percentual}*\n` +
        (o.nome_lei ? `📜 ${o.nome_lei}\n` : '') +
        (o.prazo ? `\n⏰ *Atenção ao prazo:* o pedido precisa ser protocolado até *${o.prazo}*.\n` : '') +
        `\n📄 *A parte boa: nós preparamos a documentação para você.*\n` +
        `Já temos o projeto, a ART e a homologação do seu sistema. É só organizarmos tudo e te orientarmos no protocolo — *sem custo*, faz parte do nosso pós-venda.\n\n` +
        `Quer que a gente prepare? É só responder aqui. 🙌\n\n*Equipe Polaris Energia Solar* ☀️`;

      const r = await fetchT(`${base}/send-text`, { method: 'POST', headers: zH, body: JSON.stringify({ phone: o.whatsapp_grupo_id, message: msg }) });
      if (r.ok) {
        enviados++;
        await admin.from('obras').update({ iptu_avisado_em: new Date().toISOString() }).eq('id', o.id);
      }
      // Espaçamento entre envios para não parecer disparo em massa
      await new Promise((res) => setTimeout(res, 4000));
    }

    const { data: restantes } = await admin.rpc('obras_para_iptu', { p_limite: 200 });
    return json({ ok: true, enviados, restantes: (restantes || []).length });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
