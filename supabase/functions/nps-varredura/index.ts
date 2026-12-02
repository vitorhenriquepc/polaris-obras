import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { 'Content-Type': 'application/json' } });
}

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));

    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if ((body.token || '') !== C.cron_token) return json({ erro: 'nao autorizado' }, 403);

    const janela = parseInt(C.nps_janela_dias || '10', 10);
    const limite = new Date(Date.now() - janela * 86400000).toISOString();

    // obras que pediram nota, ainda não têm nota, dentro da janela
    const { data: obras } = await admin.from('obras')
      .select('id, cliente, nps_enviado_em')
      .not('nps_enviado_em', 'is', null)
      .gte('nps_enviado_em', limite)
      .limit(50);
    if (!obras || !obras.length) return json({ ok: true, olhadas: 0 });

    let lidas = 0, registradas = 0;
    const detalhe: any[] = [];

    for (const o of obras as any[]) {
      const { data: jaTem } = await admin.from('nps').select('id').eq('obra_id', o.id).maybeSingle();

      const { data: msgs } = await admin.from('mensagens_recebidas')
        .select('id, texto, tipo')
        .eq('obra_id', o.id)
        .eq('da_equipe', false)
        .is('nps_checada_em', null)
        .gte('recebida_em', o.nps_enviado_em)
        .order('recebida_em', { ascending: true })
        .limit(10);
      if (!msgs || !msgs.length) continue;

      for (const m of msgs as any[]) {
        // marca antes de examinar: nunca examina a mesma mensagem duas vezes
        await admin.from('mensagens_recebidas').update({ nps_checada_em: new Date().toISOString() }).eq('id', m.id);

        if (jaTem) continue;
        const t = String(m.texto || '').trim();
        if (!t || m.tipo !== 'texto' || t.length > 600) continue;
        if (t.startsWith('[')) continue; // [áudio], [imagem], [documento]

        lidas++;
        const r = await fetch(`${Deno.env.get('SUPABASE_URL')}/functions/v1/nps-resposta`, {
          method: 'POST', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ token: C.cron_token, obra_id: o.id, texto: t }),
        });
        const d = await r.json().catch(() => ({}));
        if (d?.ok && d.nota != null) {
          registradas++;
          detalhe.push({ cliente: o.cliente, nota: d.nota, tipo: d.tipo, google_para: d.google_para });
          await admin.from('mensagens_recebidas')
            .update({ contexto: 'nps', resumo: 'nota ' + d.nota, metodo: 'nps' }).eq('id', m.id);
          break; // uma nota por obra
        }
      }
    }

    return json({ ok: true, obras: obras.length, mensagens_lidas: lidas, notas_registradas: registradas, detalhe });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
