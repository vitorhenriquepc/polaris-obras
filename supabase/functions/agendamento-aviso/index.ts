import { createClient } from '@supabase/supabase-js';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
}
function pickGroupId(obj: any): string | null {
  for (const v of [obj?.phone, obj?.id, obj?.groupId, obj?.chatId]) {
    if (typeof v === 'string' && v && !v.startsWith('http')) return v;
  }
  return null;
}
function normalizeGid(gid: string): string {
  gid = gid.trim();
  return /^\d+$/.test(gid) ? gid + '-group' : gid;
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const { token, obra_id } = await req.json().catch(() => ({}));
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    const { data: tk } = await admin.from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
    if (!tk || !token || token !== tk.valor) return json({ error: 'Não autorizado.' }, 403);
    if (!obra_id) return json({ error: 'obra_id é obrigatório.' }, 400);

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ error: 'Z-API não configurada.' }, 500);

    const { data: o } = await admin.from('obras')
      .select('id,cliente,telefone,whatsapp_grupo_id,endereco,data_instalacao,data_fim,trilha,tipo_manutencao,instalador_id')
      .eq('id', obra_id).maybeSingle();
    if (!o) return json({ error: 'Obra não encontrada.' }, 404);
    if (o.trilha !== 'manutencao') return json({ error: 'Só vale para manutenção.' }, 400);
    if (!o.data_instalacao) return json({ error: 'Sem data de atendimento.' }, 400);

    let equipe = '';
    if (o.instalador_id) {
      const { data: e } = await admin.from('equipe').select('nome').eq('id', o.instalador_id).maybeSingle();
      equipe = e?.nome || '';
    }

    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zH = { 'Content-Type': 'application/json', 'Client-Token': ZC };

    // destino: grupo (resolvendo link de convite) ou telefone
    let gid = String(o.whatsapp_grupo_id || '').trim();
    if (gid.startsWith('http')) {
      const clean = gid.split('?')[0];
      const rMeta = await fetch(`${base}/group-invitation-metadata?url=${encodeURIComponent(clean)}`, { headers: zH });
      const meta = await rMeta.json().catch(() => ({}));
      const resolved = pickGroupId(meta);
      if (resolved) {
        gid = normalizeGid(resolved);
        await admin.from('obras').update({ whatsapp_grupo_id: gid }).eq('id', o.id);
      } else {
        gid = '';
      }
    }
    const destino = gid ? normalizeGid(gid) : (o.telefone || '');
    if (!destino) return json({ error: 'Sem grupo nem telefone válido.' }, 400);

    const fmt = (d: string) => String(d).split('-').reverse().slice(0, 2).join('/');
    const DIAS = ['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'];
    const primeiro = String(o.cliente || '').trim().split(' ')[0];
    const nome = primeiro.charAt(0).toUpperCase() + primeiro.slice(1).toLowerCase();
    const serv = o.tipo_manutencao === 'corretiva' ? 'Manutenção corretiva'
      : o.tipo_manutencao === 'diagnostico' ? 'Avaliação do sistema' : 'Manutenção preventiva';

    let periodo: string, varios = false;
    if (o.data_fim && o.data_fim > o.data_instalacao) {
      const d = Math.round((new Date(o.data_fim).getTime() - new Date(o.data_instalacao).getTime()) / 864e5) + 1;
      periodo = `de *${fmt(o.data_instalacao)}* a *${fmt(o.data_fim)}* (${d} dias de trabalho)`;
      varios = true;
    } else {
      const dt = new Date(o.data_instalacao + 'T12:00:00');
      periodo = `*${fmt(o.data_instalacao)} (${DIAS[dt.getDay()]})*`;
    }

    const coord = String(o.endereco || '').match(/-?\d+\.\d+\s*,\s*-?\d+\.\d+/);
    let msg = `✅ *${nome}, seu atendimento está agendado!*\n\n`;
    msg += `Serviço: *${serv}*\n📅 Período: ${periodo}\n`;
    if (equipe) msg += `👷 Equipe: ${equipe}\n`;
    if (o.endereco) msg += `📍 Local: ${o.endereco.replace(/-?\d+\.\d+\s*,\s*-?\d+\.\d+\s*/, '').replace(/[()]/g, '').trim() || o.endereco}\n`;
    if (coord) msg += `🗺️ https://www.google.com/maps/search/?api=1&query=${coord[0].replace(/\s/g, '')}\n`;
    msg += `\nPrecisamos que alguém esteja no local para *liberar o acesso* — telhado, inversor e quadro de energia.\n\n`;
    if (o.tipo_manutencao === 'corretiva')
      msg += `Se precisar de alguma peça, enviamos o orçamento antes de qualquer troca — nada é feito sem sua aprovação.\n\n`;
    msg += varios
      ? `Vamos acompanhar cada etapa por aqui e, ao final, você recebe o *relatório completo com fotos e laudo*.\n\n`
      : `Na véspera mandamos um lembrete por aqui. Se precisar remarcar, é só avisar. 💚\n\n`;
    msg += `*Polaris Energia Solar* ☀️`;

    const r = await fetch(`${base}/send-text`, { method: 'POST', headers: zH, body: JSON.stringify({ phone: destino, message: msg }) });
    const res = await r.json().catch(() => ({}));
    if (!r.ok) return json({ error: 'Z-API: ' + (res?.error || res?.message || r.status), destino }, 502);

    return json({ ok: true, destino, cliente: o.cliente, mensagem: msg });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
