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
    if ((C.conferencia_ativa || '1') !== '1' && !body.forcar) return json({ ok: true, desligado: true });

    const { data: achados, error } = await admin.rpc('conferir_saude');
    if (error) return json({ erro: error.message }, 500);
    const lista = (achados || []) as any[];

    // guarda o resultado, para dar para acompanhar a evolucao
    await admin.from('conferencia_log').insert({
      achados: lista.length, detalhe: lista,
    });

    if (!lista.length) return json({ ok: true, achados: 0 });
    if (body.simular === true) return json({ ok: true, achados: lista.length, lista });

    // so avisa se apareceu coisa nova ou piorou desde a ultima checagem
    const { data: anterior } = await admin.from('conferencia_log')
      .select('detalhe').order('criado_em', { ascending: false }).range(1, 1).maybeSingle();
    const antes = new Map<string, number>();
    ((anterior?.detalhe || []) as any[]).forEach((a) => antes.set(a.achado, a.qtd));
    const novos = lista.filter((a) => (antes.get(a.achado) || 0) < a.qtd);
    if (!novos.length && !body.forcar) return json({ ok: true, achados: lista.length, sem_novidade: true });

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    const destino = C.conferencia_telefone
      || (await admin.from('equipe').select('telefone').eq('resp_posvenda', true)
            .eq('ativo', true).maybeSingle()).data?.telefone;

    if (ZI && ZT && ZC && destino) {
      const msg = `🔍 *Conferência do sistema — ${lista.length} ponto${lista.length > 1 ? 's' : ''} para olhar*\n\n`
        + lista.slice(0, 10).map((a: any) =>
            `• ${a.achado}: *${a.qtd}*${(antes.get(a.achado) || 0) < a.qtd ? ' ← novo' : ''}`).join('\n')
        + `\n\n_Sem ação urgente: é uma varredura preventiva._`;
      await fetch(`https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`, {
        method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
        body: JSON.stringify({ phone: destino, message: msg }),
      });
    }

    return json({ ok: true, achados: lista.length, novos: novos.length, lista });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
