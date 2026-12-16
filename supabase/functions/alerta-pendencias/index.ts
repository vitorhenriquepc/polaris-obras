import { createClient } from '@supabase/supabase-js';
import { avisarEquipe, destinoDoAviso, semSegredo } from './avisar_equipe.ts';
import { montarPendencias } from './montar.ts';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
// 12/12: a resposta passa pela semSegredo (avisar_equipe.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
}

// O primeiro dia útil da semana (segunda; se a segunda foi feriado, o dia útil seguinte): é nele
// que vai a lista da semana. O cron só roda em dia útil (hoje_e_dia_util), então basta ver se algum
// dia desde a segunda foi útil.
async function primeiroDiaUtilDaSemana(admin: any): Promise<boolean> {
  const hoje = new Date(Date.now() - 3 * 3600000);   // dia de Brasília
  const dow = hoje.getUTCDay();                       // 0 = domingo
  if (dow === 0 || dow === 6) return false;
  if (dow === 1) return true;
  const ymd = (d: Date) => d.toISOString().slice(0, 10);
  const antes: string[] = [];
  for (let k = dow - 1; k >= 1; k--) antes.push(ymd(new Date(hoje.getTime() - k * 86400000)));
  const { data } = await admin.from('feriados').select('data').in('data', antes).eq('ativo', true);
  const feriados = new Set((data || []).map((f: any) => String(f.data).slice(0, 10)));
  return antes.every((d) => feriados.has(d));
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const body = await req.json().catch(() => ({}));
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    const { data: tk } = await admin.from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
    if (!tk || body.token !== tk.valor) return json({ error: 'Não autorizado.' }, 403);

    const simular = body.simular === true;

    const { data: cfg } = await admin.from('config').select('valor').eq('chave', 'alerta_pendencias_ativo').maybeSingle();
    if (cfg?.valor !== '1' && !body.forcar && !simular) return json({ ok: true, enviado: false, motivo: 'desativado' });

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!simular && (!ZI || !ZT || !ZC)) return json({ error: 'Z-API não configurada.' }, 500);

    const { data: p } = await admin.rpc('pendencias_posvenda');
    if (!p) return json({ error: 'Sem dados.' }, 500);

    // 16/12: o texto sai do montar.ts. Todo cliente aparece (até a v14 cada seção parava em 6 e
    // escrevia "...e mais N"), a mensagem do dia traz só o que pede ação hoje, e as listas que quase
    // não mudam vêm completas uma vez por semana, numa mensagem só delas (o primeiro dia útil).
    const { data: cfgMax } = await admin.from('config').select('valor').eq('chave', 'usina_reconexao_max').maybeSingle();
    const maxAvisos = parseInt(cfgMax?.valor || '3', 10) || 3;
    const semanal = body.semanal === true || body.mostrar_instavel === true
      || (body.semanal !== false && await primeiroDiaUtilDaSemana(admin));
    const m = montarPendencias(p, { semanal, maxAvisos });
    const total = Object.values(m.contas).reduce((a, b) => a + Number(b || 0), 0);

    if (!m.diaria && !m.semanal) {
      return json({ ok: true, enviado: false, motivo: 'nada pendente hoje', contas: m.contas });
    }

    const { data: r } = await admin.from('equipe')
      .select('nome, telefone').eq('resp_posvenda', true).eq('ativo', true).maybeSingle();
    if (!r?.telefone) return json({ error: 'Sem responsável pelo pós-venda definido.' }, 500);

    // 03/12: o aviso pode ir para o grupo do pós-venda, com menção (avisar_equipe.ts).
    // Se o grupo falha, vai no privado, como sempre foi.
    const { data: cfgDest } = await admin.from('config').select('chave, valor')
      .in('chave', ['avisos_destino', 'posvenda_grupo_id']);
    const C: Record<string, string> = {};
    (cfgDest || []).forEach((c: any) => { C[c.chave] = c.valor; });

    // Simular nao envia nada: devolve as mensagens exatas para conferir antes.
    if (simular) {
      return json({ ok: true, simulado: true, para: r.nome, itens: total, semanal,
                    destino: destinoDoAviso(C, 'pendencias'), contas: m.contas,
                    mensagem: m.diaria, mensagem_semanal: m.semanal });
    }

    // a do dia menciona quem age; a da semana é consulta e vai sem menção (menos quando é a única)
    const envios: unknown[] = [];
    let ok = true;
    if (m.diaria) {
      const e = await avisarEquipe({ C, tipo: 'pendencias', texto: m.diaria, privado: r.telefone });
      envios.push({ qual: 'diaria', destino: e.destino, canais: e.canais });
      ok = ok && e.ok;
    }
    if (m.semanal) {
      const e = await avisarEquipe({ C, tipo: 'pendencias', texto: m.semanal, privado: r.telefone,
                                     mencionar: m.diaria ? '' : undefined });
      envios.push({ qual: 'semanal', destino: e.destino, canais: e.canais });
      ok = ok && e.ok;
    }

    return json({ ok: true, enviado: ok, para: r.nome, itens: total, semanal, envios });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
