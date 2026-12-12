import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { avisarEquipe, semSegredo } from './avisar_equipe.ts';

// 12/12: a resposta passa pela semSegredo (avisar_equipe.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { 'Content-Type': 'application/json' } });
}

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if ((body.token || '') !== C.cron_token) return json({ erro: 'nao autorizado' }, 403);
    if ((C.tarifa_lembrete_ativo || '1') !== '1' && !body.forcar) return json({ ok: true, desligado: true });

    const { data: st } = await admin.rpc('tarifa_status');
    const meses = Number(st?.meses_sem_calibrar || 0);
    const valor = Number(st?.valor_atual || 0);
    const hoje = new Date();
    const mes = hoje.getMonth() + 1;

    const mesTarifa = parseInt(C.tarifa_lembrete_mes || '5', 10);   // maio: conta com tarifa nova
    const mesFioB = parseInt(C.fio_b_lembrete_mes || '2', 10);       // fevereiro: degrau do Fio B

    let motivo: string | null = null;
    if (mes === mesTarifa) motivo = 'reajuste da CPFL de abril ja apareceu nas contas';
    else if (mes === mesFioB) motivo = 'o Fio B subiu mais um degrau em janeiro';
    else if (meses >= 12) motivo = `a tarifa esta sem calibrar ha ${meses} meses`;

    if (!motivo && !body.forcar) return json({ ok: true, sem_motivo: true, meses });
    if (body.simular === true) return json({ ok: true, motivo, meses, valor });

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    const destino = C.conferencia_telefone
      || (await admin.from('equipe').select('telefone').eq('resp_posvenda', true)
            .eq('ativo', true).maybeSingle()).data?.telefone;

    // 07/12: o aviso pode ir para o grupo do pós-venda, com menção (avisar_equipe.ts,
    // avisos_destino `tarifa`). Fora da lista, vai no privado (destino), como sempre foi.
    let envio = null;
    if (ZI && ZT && ZC && destino) {
      const msg = `⚡ *Hora de conferir a tarifa*\n\n`
        + `Motivo: ${motivo}.\n\n`
        + `Estamos usando *R$ ${valor.toFixed(2).replace('.', ',')} por kWh* de economia`
        + (meses ? `, calibrado ha ${meses} meses` : '') + `.\n\n`
        + `Esse numero aparece em toda economia que mostramos ao cliente e nas mensagens automáticas. `
        + `Pegue uma conta de luz recente de um cliente e confira quanto ele economiza por kWh de verdade.\n\n`
        + `_Depois e so me passar o valor novo que eu atualizo._`;
      envio = await avisarEquipe({ C, tipo: 'tarifa', texto: msg, privado: destino });
    }

    return json({ ok: true, avisado: true, motivo, meses, valor, envio });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
