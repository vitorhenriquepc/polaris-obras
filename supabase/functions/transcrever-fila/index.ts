import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { avisarEquipe, destinoDoAviso, semSegredo } from './avisar_equipe.ts';
import { fetchT } from './fetch_seguro.ts';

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
    if ((C.transcricao_ativa || '0') !== '1' && !body.forcar) return json({ ok: true, desligado: true });

    const SRK = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const URLB = Deno.env.get('SUPABASE_URL')!;
    const maxSeg = parseInt(C.transcricao_max_segundos || '300', 10);
    const soCliente = (C.transcricao_so_cliente || '1') === '1';
    const limite = parseInt(body.limite || C.transcricao_lote || '5', 10);

    let q = admin.from('mensagens_recebidas')
      .select('id, obra_id, texto, midia_url, midia_segundos, da_equipe, recebida_em')
      .eq('tipo', 'audio')
      .not('midia_url', 'is', null)
      .is('transcrito_em', null)
      .gte('recebida_em', new Date(Date.now() - 7 * 86400000).toISOString())
      .order('recebida_em', { ascending: true })
      .limit(limite);
    if (soCliente && !body.incluir_equipe) q = q.eq('da_equipe', false);

    const { data: msgs } = await q;
    if (!msgs || !msgs.length) return json({ ok: true, transcritos: 0 });

    const feitos: any[] = [];
    let falhaCredito = false;
    let detalheFalha = '';

    for (const m of msgs as any[]) {
      if (m.midia_segundos && m.midia_segundos > maxSeg) {
        await admin.from('mensagens_recebidas')
          .update({ transcrito_em: new Date().toISOString(), transcricao: '[audio longo demais]' })
          .eq('id', m.id);
        feitos.push({ id: m.id, pulado: 'muito longo' });
        continue;
      }

      let texto = '';
      try {
        const r = await fetch(`${URLB}/functions/v1/transcrever`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + SRK },
          body: JSON.stringify({ url: m.midia_url }),
        });
        const d = await r.json();
        if (!r.ok || !d?.texto) {
          const st = d?.status || r.status;
          // 401 = chave recusada · 429 = sem crédito ou limite
          if (st === 401 || st === 402 || st === 429) { falhaCredito = true; detalheFalha = 'HTTP ' + st; }
          feitos.push({ id: m.id, erro: d?.erro || ('http ' + r.status), status: st });
          if (falhaCredito) break; // não insiste, poupa a fila
          continue;
        }
        texto = String(d.texto).trim();
      } catch (e) {
        feitos.push({ id: m.id, erro: String(e) });
        continue;
      }

      await admin.from('mensagens_recebidas').update({
        transcrito_em: new Date().toISOString(),
        transcricao: texto.slice(0, 4000),
        texto: texto ? ('[áudio] ' + texto).slice(0, 2000) : '[áudio]',
      }).eq('id', m.id);

      let virouNota: number | null = null;
      if (!m.da_equipe && texto && (C.nps_auto_ativo || '0') === '1') {
        const { data: obra } = await admin.from('obras')
          .select('id, nps_enviado_em').eq('id', m.obra_id).maybeSingle();
        const janela = parseInt(C.nps_janela_dias || '10', 10);
        if (obra?.nps_enviado_em) {
          const dias = (new Date(m.recebida_em).getTime() - new Date(obra.nps_enviado_em).getTime()) / 86400000;
          if (dias >= 0 && dias <= janela) {
            const { data: jaTem } = await admin.from('nps').select('id').eq('obra_id', obra.id).maybeSingle();
            if (!jaTem) {
              try {
                const rn = await fetch(`${URLB}/functions/v1/nps-resposta`, {
                  method: 'POST', headers: { 'Content-Type': 'application/json' },
                  body: JSON.stringify({ token: C.cron_token, obra_id: obra.id, texto }),
                });
                const dn = await rn.json();
                if (dn?.ok && dn.nota != null) {
                  virouNota = dn.nota;
                  await admin.from('mensagens_recebidas')
                    .update({ contexto: 'nps', metodo: 'nps', resumo: 'nota ' + dn.nota })
                    .eq('id', m.id);
                }
              } catch (_) { /* nao bloqueia */ }
            }
          }
        }
      }

      await admin.from('mensagens_recebidas')
        .update({ nps_checada_em: new Date().toISOString() }).eq('id', m.id);

      feitos.push({ id: m.id, segundos: m.midia_segundos, nota: virouNota, texto: texto.slice(0, 160) });
      await new Promise((res) => setTimeout(res, 400));
    }

    // ---- aviso de crédito acabando, no máximo 1 vez a cada 12h ----
    let avisou = false;
    let envio = null;
    if (falhaCredito) {
      const ultimo = C.alerta_credito_em ? new Date(C.alerta_credito_em).getTime() : 0;
      if (Date.now() - ultimo > 12 * 3600000) {
        const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
        const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
        const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
        const { count } = await admin.from('mensagens_recebidas')
          .select('id', { count: 'exact', head: true })
          .eq('tipo', 'audio').not('midia_url', 'is', null).is('transcrito_em', null);
        const texto = `⚠️ *Transcrição de áudio parou*\n\n` +
          `A OpenAI recusou a chamada (${detalheFalha}). O mais provável é que o *crédito pré-pago acabou*.\n\n` +
          `📬 ${count ?? 0} áudio(s) esperando na fila. Nada se perde — assim que recarregar, eles são transcritos.\n\n` +
          `Recarregue em: platform.openai.com → Billing`;
        // 07/12: com avisos_destino `transcricao` em grupo (ou ambos), o aviso vai uma vez ao
        // grupo do pós-venda, com menção à pós-venda (avisar_equipe.ts): o grupo alcança os
        // dois papéis. Fora da lista, vai no privado de cada papel, como sempre foi.
        if (destinoDoAviso(C, 'transcricao') === 'privado') {
          // 02/12 (item 11): vai para os dois papéis (pós-venda e alertas), não para números
          // chumbados; alerta_credito_destinos fica de reserva se ninguém estiver nos papéis
          const { data: papeis } = await admin.from('equipe').select('telefone')
            .eq('ativo', true).or('resp_posvenda.eq.true,resp_alertas.eq.true');
          let destinos = [...new Set((papeis || []).map((e: any) => String(e.telefone || '').trim()).filter(Boolean))];
          if (!destinos.length) destinos = (C.alerta_credito_destinos || '').split(',').map((s) => s.trim()).filter(Boolean);
          for (const d of destinos) {
            try {
              await fetchT(`https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`, {
                method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
                body: JSON.stringify({ phone: d, message: texto }),
              });
            } catch (_) { /* segue */ }
          }
        } else {
          const { data: resp } = await admin.from('equipe').select('telefone')
            .eq('resp_posvenda', true).eq('ativo', true).maybeSingle();
          envio = await avisarEquipe({ C, tipo: 'transcricao', texto, privado: resp?.telefone });
        }
        await admin.from('config').upsert({ chave: 'alerta_credito_em', valor: new Date().toISOString() });
        avisou = true;
      }
    }

    return json({ ok: true, transcritos: feitos.length, falha_credito: falhaCredito, avisou, envio, detalhe: feitos });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
