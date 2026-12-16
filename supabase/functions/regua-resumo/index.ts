import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { avisarEquipe, destinoDoAviso, semSegredo } from './avisar_equipe.ts';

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

    if ((C.regua_resumo_ativa || '0') !== '1' && !body.forcar) return json({ ok: true, desligado: true });

    const { data: r } = await admin.rpc('regua_resumo_dia');
    const esperando = (r?.esperando || []) as any[];
    const saiHoje = (r?.sai_hoje || []) as any[];
    const venceAmanha = r?.vence_amanha || 0;

    // silencio quando nao ha nada a dizer: aviso que sempre chega vira ruido
    if (!esperando.length && !saiHoje.length) {
      return json({ ok: true, nada_a_avisar: true });
    }

    // 16/12 (Vitor: "otimizar ao máximo as mensagens ... no grupo"): o que sai às 17h, inteiro (até a v4
    // cortava em 8 e escrevia "e mais N"), sem menção (é só para saber, ninguém precisa agir) e sem
    // repetir o que espera aprovação: com a aprovação pelo grupo ligada, aquilo já está na lista das :35.
    const peloGrupo = (C.aprovacao_grupo_ativa || '0') === '1';
    // nada sai hoje e o que espera aprovação já está na lista do grupo: não há o que dizer
    if (!saiHoje.length && peloGrupo && !(venceAmanha > 0)) {
      return json({ ok: true, nada_a_avisar: true, esperando: esperando.length });
    }
    const L: string[] = [];
    if (saiHoje.length) {
      L.push(`📋 *Régua de hoje: ${saiHoje.length} ${saiHoje.length > 1 ? 'mensagens saem' : 'mensagem sai'} às 17h*`);
      for (const e of saiHoje) L.push(`• ${e.cliente} — ${e.assunto}`);
    } else {
      L.push('📋 *Régua de hoje: nada sai às 17h por enquanto*');
    }
    if (esperando.length) {
      if (peloGrupo) {
        L.push('', `📝 ${esperando.length} ${esperando.length > 1 ? 'esperam' : 'espera'} aprovação: ${esperando.length > 1 ? 'estão' : 'está'} na lista do grupo (escreva *lista* para ver de novo). O que não for aprovado não sai.`);
      } else {
        L.push('', `*${esperando.length} esperando sua autorização:*`);
        for (const e of esperando) {
          const tempo = e.dias_parada > 0 ? ` _(parada há ${e.dias_parada} dia${e.dias_parada > 1 ? 's' : ''})_` : '';
          L.push(`• ${e.cliente} — ${e.assunto}${tempo}`);
        }
        L.push('_Abra o Pós-venda → Régua para ler e aprovar. O que não for aprovado não sai._');
      }
    }
    if (venceAmanha > 0) L.push('', `⏰ ${venceAmanha} perde${venceAmanha > 1 ? 'm' : ''} a validade amanhã.`);
    const msg = L.join('\n').trim();

    if (body.simular) {
      return json({ ok: true, simulado: true, destino: destinoDoAviso(C, 'regua_resumo'), mensagem: msg });
    }

    const { data: resp } = await admin.from('equipe').select('nome,telefone')
      .eq('resp_posvenda', true).eq('ativo', true).maybeSingle();
    if (!resp?.telefone) return json({ erro: 'sem responsavel pelo pos-venda' }, 500);

    // 03/12: o aviso pode ir para o grupo do pós-venda, com menção (avisar_equipe.ts).
    // Se o grupo falha, vai no privado, como sempre foi.
    const envio = await avisarEquipe({ C, tipo: 'regua_resumo', texto: msg, privado: resp.telefone, mencionar: '' });

    return json({ ok: envio.ok, para: resp.nome, esperando: esperando.length,
                  sai_hoje: saiHoje.length, destino: envio.destino, canais: envio.canais });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
