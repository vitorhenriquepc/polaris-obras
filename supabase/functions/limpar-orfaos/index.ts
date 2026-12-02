import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { 'Content-Type': 'application/json' } });
}

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cfgRows } = await admin.from('config').select('chave,valor').eq('chave', 'cron_token');
    const token = cfgRows?.[0]?.valor;
    if ((body.token || '') !== token) return json({ erro: 'nao autorizado' }, 403);

    // arquivos no bucket sem registro em obra_relatorios = sobra de envio interrompido
    const { data: registros } = await admin.from('obra_relatorios')
      .select('arquivo_path').not('arquivo_path', 'is', null);
    const usados = new Set((registros || []).map((r: any) => r.arquivo_path));

    const { data: pastas } = await admin.storage.from('relatorios-obras').list('', { limit: 1000 });
    const orfaos: string[] = [];
    const idade = parseInt(body.min_horas || '1', 10) * 3600000;

    for (const p of pastas || []) {
      if ((p as any).id) continue; // arquivo solto na raiz
      const { data: arqs } = await admin.storage.from('relatorios-obras').list(p.name, { limit: 1000 });
      for (const a of arqs || []) {
        const caminho = `${p.name}/${a.name}`;
        if (usados.has(caminho)) continue;
        const criado = new Date((a as any).created_at || 0).getTime();
        if (Date.now() - criado < idade) continue; // recem enviado, pode estar em uso
        orfaos.push(caminho);
      }
    }

    if (body.simular === true) return json({ ok: true, orfaos, quantos: orfaos.length });
    if (!orfaos.length) return json({ ok: true, apagados: 0 });

    const { error } = await admin.storage.from('relatorios-obras').remove(orfaos);
    if (error) return json({ erro: error.message, orfaos }, 500);
    return json({ ok: true, apagados: orfaos.length, quais: orfaos });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
