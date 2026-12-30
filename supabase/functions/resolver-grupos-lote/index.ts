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
function pickGroupId(o: any): string | null {
  for (const v of [o?.phone, o?.id, o?.groupId, o?.chatId]) {
    if (typeof v === 'string' && v && !v.startsWith('http')) return v;
  }
  return null;
}
function norm(g: string): string {
  g = g.trim();
  return /^\d+$/.test(g) ? g + '-group' : g;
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
    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zH = { 'Content-Type': 'application/json', 'Client-Token': ZC };

    // 06/12: { membros_lote: ["<grupo>", ...] } — SÓ LEITURA, como o "membros" abaixo. Diz
    // quem está em cada grupo pelo núcleo do telefone (DDD + 8 últimos dígitos), sem a equipe
    // (telefone e telefones_extra) e sem a Isabela. Serve para cruzar com a planilha dos leads
    // da IA: quem chamou pelo anúncio às vezes é o cônjuge, que está no grupo e nunca escreveu
    // (a mensagens_recebidas só vê quem escreveu). Membro que vem pelo LID (armadilha 54) não
    // tem telefone: só é contado. No máximo 40 grupos por chamada (o pedido tem 150 s).
    // Usa a consulta leve da Z-API (sem o link de convite): a completa devolveu "The
    // smartphone is not responding" depois de ~15 s em cada grupo, em 06/12. Cada grupo
    // espera no máximo 12 s.
    if (Array.isArray(body.membros_lote)) {
      const nucleo = (t: unknown) => {
        let d = String(t || '').replace(/\D/g, '');
        if (d.length >= 12 && d.startsWith('55')) d = d.slice(2);
        return d.length >= 10 ? d.slice(0, 2) + d.slice(-8) : null;
      };
      const dv = await fetchT(`${base}/device`, { headers: zH });
      const device = await dv.json().catch(() => ({}));
      const fora = new Set<string>();
      const isa = nucleo(device?.phone);
      if (isa) fora.add(isa);
      const { data: eq } = await admin.from('equipe').select('telefone, telefones_extra');
      for (const e of eq || []) {
        for (const t of [e.telefone, ...(Array.isArray(e.telefones_extra) ? e.telefones_extra : [])]) {
          const n = nucleo(t);
          if (n) fora.add(n);
        }
      }
      const grupos: string[] = body.membros_lote.slice(0, 40).map((g: unknown) => String(g));
      const saida: unknown[] = [];
      for (const g of grupos) {
        let gm: Response;
        try {
          gm = await fetchT(`${base}/light-group-metadata/${encodeURIComponent(g)}`,
                           { headers: zH }, 12000);
        } catch (e) {
          saida.push({ grupo: g, ok: false, membros: 0, equipe: 0, lid: 0, numeros: [], resposta: 'sem resposta em 12 s: ' + String(e).slice(0, 60) });
          continue;
        }
        const meta = await gm.json().catch(() => ({}));
        const parts: any[] = Array.isArray(meta?.participants) ? meta.participants : [];
        const numeros: string[] = [];
        let lid = 0, equipe = 0;
        for (const p of parts) {
          const s = String(p?.phone || '');
          const d = s.replace(/\D/g, '');
          if (s.includes('@lid') || d.length >= 14 || (d.length >= 12 && !d.startsWith('55'))) { lid++; continue; }
          const n = nucleo(s);
          if (!n) continue;
          if (fora.has(n)) { equipe++; continue; }
          numeros.push(n);
        }
        saida.push({ grupo: g, ok: gm.ok && parts.length > 0, membros: parts.length, equipe, lid, numeros,
                     ...(gm.ok && parts.length ? {} : { resposta: JSON.stringify(meta).slice(0, 120) }) });
      }
      return json({ ok: true, grupos: saida });
    }

    // 02/10: modo SÓ LEITURA. Recebe um link de convite e diz que grupo é —
    // id, nome e tamanho — sem gravar nada em lugar nenhum e sem entrar no
    // grupo. Serve para conferir, antes de ligar, se o link é mesmo o grupo
    // certo (o Júnior Bassetto tem dois grupos com a Polaris) e se ele já está
    // cadastrado em alguma obra.
    if (body.convite) {
      const limpo = String(body.convite).split('?')[0].trim();
      const r = await fetchT(`${base}/group-invitation-metadata?url=${encodeURIComponent(limpo)}`, { headers: zH });
      const meta = await r.json().catch(() => ({}));
      const gid = pickGroupId(meta);
      if (!r.ok || !gid) return json({ ok: false, resposta: JSON.stringify(meta).slice(0, 200) }, r.ok ? 200 : 502);
      const id = norm(gid);
      const { data: obras } = await admin.from('obras').select('id, contrato, cliente, trilha').eq('whatsapp_grupo_id', id);
      const saida: Record<string, unknown> = { ok: true, grupo_id: id, nome: meta?.subject || meta?.name || null,
                    participantes: meta?.size || meta?.participants?.length || null,
                    ja_cadastrado_em: obras || [] };

      // 02/12: { membros: true } diz também quem está no grupo — o nome de quem é da
      // equipe e só os 4 últimos dígitos de quem não é — e se o número da Isabela
      // (o desta instância) está nele. Continua só leitura. Serve para conferir o
      // grupo interno do pós-venda antes de mandar aviso para lá.
      if (body.membros) {
        const nucleo = (t: unknown) => {
          let d = String(t || '').replace(/\D/g, '');
          if (d.length >= 12 && d.startsWith('55')) d = d.slice(2);
          return d.length >= 10 ? d.slice(0, 2) + d.slice(-8) : null;
        };
        const gm = await fetchT(`${base}/group-metadata/${encodeURIComponent(id)}`, { headers: zH });
        const gmeta = await gm.json().catch(() => ({}));
        const dv = await fetchT(`${base}/device`, { headers: zH });
        const device = await dv.json().catch(() => ({}));
        const isabela = nucleo(device?.phone);
        const { data: eq } = await admin.from('equipe').select('nome, papel, telefone, telefones_extra, ativo, resp_posvenda, resp_alertas');
        const parts: any[] = Array.isArray(gmeta?.participants) ? gmeta.participants : [];
        saida.metadata = gm.ok && parts.length ? 'ok' : ('sem participantes: ' + JSON.stringify(gmeta).slice(0, 160));
        // 03/12: o WhatsApp pode mostrar um membro pelo "LID" (um identificador que não é o
        // telefone) em vez do número, e a própria Isabela veio assim no grupo do pós-venda.
        // Por isso ela é procurada pelo telefone E pelo LID (o /device devolve os dois).
        // `formato` diz como cada membro veio, sem mostrar o número inteiro.
        const formato = (t: unknown) => {
          const s = String(t || '');
          const d = s.replace(/\D/g, '');
          if (s.includes('@lid')) return 'lid';
          if (d.length >= 14 || (d.length >= 12 && !d.startsWith('55'))) return 'lid?';
          return 'telefone';
        };
        const isabelaLid = String(device?.lid || '').replace(/\D/g, '');
        const lidDe = (p: any) => {
          const l = String(p?.lid || '').replace(/\D/g, '');
          if (l) return l;
          const s = String(p?.phone || '');
          return s.includes('@lid') ? s.replace(/\D/g, '') : '';
        };
        const ehIsabela = (p: any): string | null => {
          if (isabela && formato(p?.phone) === 'telefone' && nucleo(p?.phone) === isabela) return 'telefone';
          if (isabelaLid && lidDe(p) === isabelaLid) return 'lid';
          return null;
        };
        saida.isabela_conhecida = !!(isabela || isabelaLid);
        saida.isabela_final = isabela ? isabela.slice(-4) : null;
        const achada = parts.map(ehIsabela).find((x) => x) || null;
        saida.isabela_no_grupo = saida.isabela_conhecida ? !!achada : null;
        saida.isabela_por = achada;
        saida.membros = parts.map((p) => {
          const n = formato(p?.phone) === 'telefone' ? nucleo(p?.phone) : null;
          const pessoa = (eq || []).find((e: any) => n && (nucleo(e.telefone) === n
            || (Array.isArray(e.telefones_extra) && e.telefones_extra.some((x: string) => nucleo(x) === n))));
          return { nome: pessoa?.nome || (ehIsabela(p) ? 'Isabela' : null), papel: pessoa?.papel || null,
                   ativo: pessoa ? pessoa.ativo : null,
                   resp_posvenda: pessoa?.resp_posvenda || false, resp_alertas: pessoa?.resp_alertas || false,
                   isabela: !!ehIsabela(p), admin: !!(p?.isAdmin || p?.isSuperAdmin),
                   final: n ? n.slice(-4) : String(p?.phone || '').replace(/\D/g, '').slice(-4),
                   formato: formato(p?.phone) };
        });
      }
      return json(saida);
    }

    if (body.so_status) {
      const st = await fetchT(`${base}/status`, { headers: zH });
      const s = await st.json().catch(() => ({}));
      const { count } = await admin.from('obras').select('id', { count: 'exact', head: true }).like('whatsapp_grupo_id', 'http%');
      return json({ status: s, grupos_em_link: count });
    }

    // uma obra específica (usado pelo gatilho, logo após salvar)
    let alvo: any[] = [];
    if (body.obra_id) {
      const { data } = await admin.from('obras')
        .select('id, cliente, whatsapp_grupo_id').eq('id', body.obra_id).maybeSingle();
      if (data && String(data.whatsapp_grupo_id || '').startsWith('http')) alvo = [data];
    } else {
      const lote = Math.min(parseInt(body.lote || '5', 10), 8);
      const { data } = await admin.from('obras')
        .select('id, cliente, whatsapp_grupo_id').like('whatsapp_grupo_id', 'http%').limit(lote);
      alvo = data || [];
    }

    const res: any[] = [];
    for (const o of alvo) {
      const limpo = String(o.whatsapp_grupo_id).split('?')[0].trim();
      const r = await fetchT(`${base}/group-invitation-metadata?url=${encodeURIComponent(limpo)}`, { headers: zH });
      const meta = await r.json().catch(() => ({}));
      const gid = pickGroupId(meta);
      if (gid) {
        await admin.from('obras').update({ whatsapp_grupo_id: norm(gid) }).eq('id', o.id);
        res.push({ cliente: o.cliente, ok: true, id: norm(gid) });
      } else {
        res.push({ cliente: o.cliente, ok: false, resposta: JSON.stringify(meta).slice(0, 120) });
      }
    }
    const { count: restam } = await admin.from('obras').select('id', { count: 'exact', head: true }).like('whatsapp_grupo_id', 'http%');
    return json({ processados: res.length, ok: res.filter((x) => x.ok).length, falhas: res.filter((x) => !x.ok), restam });
  } catch (err) {
    return json({ error: 'Erro: ' + (err as Error).message }, 500);
  }
});
