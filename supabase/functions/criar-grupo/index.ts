import { createClient } from '@supabase/supabase-js';
import { semSegredo } from './sem_segredo.ts';
import { fetchT } from './fetch_seguro.ts';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

// 12/12: a resposta passa pela semSegredo (sem_segredo.ts): o erro de rede da Z-API traz o token na URL
function json(body: unknown, status = 200) {
  return new Response(semSegredo(JSON.stringify(body)), {
    status,
    headers: { ...CORS, 'Content-Type': 'application/json' },
  });
}

function pickGroupId(obj: any): string | null {
  const cands = [obj?.phone, obj?.id, obj?.groupId, obj?.chatId];
  for (const v of cands) {
    if (typeof v === 'string' && v && !v.startsWith('http')) return v;
  }
  return null;
}
function pickInviteLink(obj: any): string | null {
  const cands = [obj?.invitationLink, obj?.invitation_link, obj?.link, obj?.phone, obj?.id];
  for (const v of cands) {
    if (typeof v === 'string' && v.startsWith('http')) return v;
  }
  return null;
}
function normalizeGid(gid: string): string {
  gid = gid.trim();
  if (/^\d+$/.test(gid)) return gid + '-group';
  return gid;
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const ZAPI_INSTANCE = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZAPI_TOKEN = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZAPI_CLIENT_TOKEN = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZAPI_INSTANCE || !ZAPI_TOKEN || !ZAPI_CLIENT_TOKEN) {
      return json({ error: 'Secrets da Z-API faltando no Supabase.' }, 500);
    }

    const authHeader = req.headers.get('Authorization') ?? '';
    const userClient = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_ANON_KEY')!,
      { global: { headers: { Authorization: authHeader } } },
    );
    const { data: autorizado } = await userClient.rpc('is_autorizado');
    if (!autorizado) return json({ error: 'Acesso não autorizado.' }, 403);

    const { obra_id } = await req.json();
    if (!obra_id) return json({ error: 'obra_id é obrigatório.' }, 400);

    const admin = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );
    const { data: obra, error: e1 } = await admin.from('obras').select('*').eq('id', obra_id).single();
    if (e1 || !obra) return json({ error: 'Obra não encontrada.' }, 404);
    if (obra.whatsapp_grupo_id) return json({ error: 'Esta obra já tem grupo.' }, 400);
    if (!obra.telefone) return json({ error: 'Cliente sem telefone cadastrado.' }, 400);

    const fone = (t: string) => { let d = (t || '').replace(/\D/g, ''); if (d && d.length <= 11 && !d.startsWith('55')) d = '55' + d; return d; };

    // Participantes: cliente + vendedor da obra + quem está nos papéis de pós-venda e de
    // alertas (02/12, item 11: trocar a pessoa do papel troca quem entra nos grupos novos).
    // A chave grupo_fixos (números) fica de reserva se ninguém estiver nos papéis.
    const phones = new Set<string>();
    phones.add(fone(obra.telefone));

    if (obra.vendedor_id) {
      const { data: vend } = await admin.from('equipe').select('telefone').eq('id', obra.vendedor_id).maybeSingle();
      if (vend?.telefone) { const f = fone(vend.telefone); if (f) phones.add(f); }
    }

    const { data: papeis } = await admin.from('equipe').select('telefone')
      .eq('ativo', true).or('resp_posvenda.eq.true,resp_alertas.eq.true');
    const fixos = (papeis || []).map((e: any) => String(e.telefone || '')).filter(Boolean);
    if (fixos.length) {
      fixos.forEach((n: string) => { const f = fone(n); if (f) phones.add(f); });
    } else {
      const { data: cfg } = await admin.from('config').select('valor').eq('chave', 'grupo_fixos').maybeSingle();
      (cfg?.valor || '').split(',').forEach((n: string) => { const f = fone(n); if (f) phones.add(f); });
    }

    const groupName = `Polaris ☀️ ${obra.cliente}${obra.contrato ? ' #' + obra.contrato : ''}`;
    const base = `https://api.z-api.io/instances/${ZAPI_INSTANCE}/token/${ZAPI_TOKEN}`;
    const zHeaders = { 'Content-Type': 'application/json', 'Client-Token': ZAPI_CLIENT_TOKEN };

    const rG = await fetchT(`${base}/create-group`, {
      method: 'POST', headers: zHeaders,
      body: JSON.stringify({ groupName, phones: Array.from(phones), autoInvite: true }),
    });
    const gData = await rG.json().catch(() => ({}));
    if (!rG.ok) return json({ error: 'Z-API (criar grupo): ' + (gData?.error || gData?.message || rG.status) }, 502);

    let grupoId = pickGroupId(gData);
    if (!grupoId) {
      const invite = pickInviteLink(gData);
      if (invite) {
        const rMeta = await fetchT(`${base}/group-invitation-metadata?url=${encodeURIComponent(invite.split('?')[0])}`, { headers: zHeaders });
        const meta = await rMeta.json().catch(() => ({}));
        grupoId = pickGroupId(meta);
      }
    }
    if (!grupoId) return json({ error: 'Z-API não retornou o ID do grupo.', detalhe: gData }, 502);
    grupoId = normalizeGid(grupoId);

    await admin.from('obras').update({ whatsapp_grupo_id: grupoId }).eq('id', obra_id);

    const link = `https://obras.polarisenergiasolar.com/cliente.html?id=${obra.slug}`;
    const msg = `☀️ Olá, *${obra.cliente}*! Seja muito bem-vindo(a) à *Polaris Energia Solar*!\n\nEste grupo foi criado para acompanhar de perto a instalação do seu sistema. Aqui você recebe as atualizações de cada etapa e pode tirar dúvidas direto com nossa equipe. 🤝\n\n🔗 Acompanhe sua obra em tempo real:\n${link}\n\n*Equipe Polaris Energia Solar* ☀️`;
    const rM = await fetchT(`${base}/send-text`, {
      method: 'POST', headers: zHeaders,
      body: JSON.stringify({ phone: grupoId, message: msg }),
    });
    const mData = await rM.json().catch(() => ({}));

    return json({ ok: true, grupo_id: grupoId, participantes: Array.from(phones).length, boas_vindas: rM.ok, detalhe_msg: rM.ok ? undefined : mData });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
