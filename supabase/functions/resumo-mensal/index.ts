import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// Resumo do mês do cliente modelo (config.resumo_mensal_obras) e, desde 02/12, de todo
// cliente do pós-venda com usina (config.resumo_mensal_todos = 1; Vitor: "pode estender
// para os outros clientes"). Roda das 9h00 às 9h50, de 10 em 10 minutos, segunda a
// sexta, pelo cron `resumo-mensal`:
//
//  1. a partir do dia `resumo_mensal_preparo_dia` (3), põe na régua o resumo do
//     mês que fechou, como `aguardando` (resumo_mensal_enfileirar), e avisa a
//     Lívia que tem resumo para aprovar;
//  2. envia no grupo o que já foi APROVADO e está programado para hoje ou antes
//     (dia 5, ou o próximo dia útil). Nada sai sem aprovação (regra 3.5). Em levas de
//     até `resumo_mensal_por_rodada` (15) por rodada, 1,5 s entre uma e outra: o cron
//     espera 60 s, e com todos os clientes são ~60 resumos no mesmo dia. O que não
//     coube sai na rodada seguinte, ainda nas 9h.
//
// Os avisos à pós-venda não se repetem a cada rodada: o "falta aprovar" e o "falta o
// número da usina" do cliente modelo saem só na rodada das 9h00; a falta do número dos
// outros clientes vai uma vez, junto do aviso de que os resumos entraram na régua.
//
// Fim de semana e feriado não envia. Fora das 9h não envia (só enfileira), a
// menos que venha {forcar_hora:true}. O disparo das 17h não pega este modelo
// (regua_modelos.envio_proprio). {simular:true} não grava, não envia, não avisa.

function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { 'Content-Type': 'application/json' } });
}

const NOMES = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto',
  'setembro', 'outubro', 'novembro', 'dezembro'];

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if (!C.cron_token || (body.token || '') !== C.cron_token) return json({ erro: 'Não autorizado.' }, 403);

    const simular = body.simular === true;
    if ((C.resumo_mensal_ativo || '0') !== '1' && !simular) return json({ ok: true, desligado: true });

    const agora = new Date(Date.now() - 3 * 3600000);   // Brasília
    const hoje = agora.toISOString().slice(0, 10);
    const hora = agora.getUTCHours();
    const diaMes = agora.getUTCDate();

    const { data: util } = await admin.rpc('proximo_dia_util', { p: hoje });
    const diaUtil = util === hoje;

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zH = { 'Content-Type': 'application/json', 'Client-Token': ZC };
    const { data: resp } = await admin.from('equipe').select('telefone')
      .eq('resp_posvenda', true).eq('ativo', true).maybeSingle();
    const avisaEquipe = async (msg: string) => {
      if (simular || !ZI || !ZT || !ZC || !resp?.telefone) return;
      await fetch(`${base}/send-text`, { method: 'POST', headers: zH,
        body: JSON.stringify({ phone: resp.telefone, message: msg }) });
    };
    const nome2 = (s: string) => String(s || '').split(' ').slice(0, 2).join(' ');
    const ddmm = (d: string) => `${d.slice(8, 10)}/${d.slice(5, 7)}`;
    // a rodada das 9h00; as de 9h10 a 9h50 só enfileiram o que faltava e mandam o resto
    const primeiraRodada = agora.getUTCMinutes() < 10 || body.forcar_hora === true;
    const modelo = new Set((C.resumo_mensal_obras || '').split(',').map((x) => x.trim()).filter(Boolean));
    const porRodada = Math.max(1, parseInt(C.resumo_mensal_por_rodada || '15', 10) || 15);

    // ---------- 1. enfileirar o mês que fechou ----------
    let enfileirados: any[] = [];
    const preparo = parseInt(C.resumo_mensal_preparo_dia || '3', 10);
    if (diaMes >= preparo) {
      const { data: r, error } = await admin.rpc('resumo_mensal_enfileirar', { p_simular: simular });
      if (error) return json({ erro: 'enfileirar: ' + error.message }, 500);
      enfileirados = ((r?.itens || []) as any[]).filter((i) => !i.pulado);
      const mes = r?.mes ? NOMES[parseInt(String(r.mes).slice(5, 7), 10) - 1] : '';
      if (enfileirados.length) {
        // com todos os clientes a lista passa de 50 nomes: aí vai a conta, e o nome só de
        // quem teve dia sem internet (o texto já explica ao cliente; vale olhar antes)
        const semNet = enfileirados.filter((i) => i.sem_comunicacao === true).map((i) => nome2(i.cliente));
        const corpo = enfileirados.length <= 10
          ? enfileirados.map((i) => `• ${nome2(i.cliente)} — sai às 9h de ${ddmm(String(i.envio))} se aprovado`).join('\n')
          : `${enfileirados.length} clientes, para sair às 9h de ${ddmm(String(enfileirados[0].envio))} se aprovados.`
            + (semNet.length ? `\n\n📶 Com dias sem internet no mês: ${semNet.join(', ')}.` : '');
        await avisaEquipe(`☀️ *Resumo de ${mes} esperando revisão*\n\n${corpo}`
          + `\n\n_Abra o Pós-venda → Hoje para ler e aprovar. Nada sai sem sua confirmação._`);
      }
      // 02/12: usina sem o número do mês não entra como "0 kWh" (resumo_mensal_obra
      // devolve falta_geracao). Sem este aviso o cliente ficava sem resumo e ninguém
      // sabia por quê. Cliente modelo: todo dia até o dia 10, na rodada das 9h00. Os
      // outros: uma vez, quando os resumos do mês entram na régua.
      const faltam = ((r?.itens || []) as any[]).filter((i) => i.pulado && Array.isArray(i.falta_geracao));
      const avisar = faltam.filter((i) => modelo.has(String(i.obra_id))
        ? (primeiraRodada && diaMes <= 10) : enfileirados.length > 0);
      if (avisar.length) {
        await avisaEquipe(`⚠️ *Resumo de ${mes} parado: falta o número de usina*\n\n`
          + avisar.map((i) => `• ${i.cliente}: ${(i.falta_geracao as string[]).join(', ')}`).join('\n')
          + `\n\n_Sem o número do mês o resumo diria 0 kWh, então ele não entra na régua. Lance a geração dessas usinas`
          + ` (pelo app do fabricante, se não têm API) e ele entra na rodada seguinte, às 9h._`);
      }
    }

    // ---------- 2. enviar o que foi aprovado ----------
    if (!diaUtil) return json({ ok: true, simular, enfileirados: enfileirados.length, enviados: 0, motivo: 'não é dia útil' });
    if (hora !== 9 && !body.forcar_hora) {
      return json({ ok: true, simular, enfileirados: enfileirados.length, enviados: 0, motivo: `envio só às 9h (agora ${hora}h)` });
    }

    const { data: fila, error: ef } = await admin.from('regua_contatos')
      .select('id, obra_id, texto_custom, status_aprovacao, data_programada, adiado_para, data_limite, obras(cliente, whatsapp_grupo_id, optout_em)')
      .eq('modelo', 'resumo_mensal').eq('status', 'pendente')
      .lte('data_programada', hoje).gte('data_limite', hoje).order('id');
    if (ef) return json({ erro: 'fila: ' + ef.message }, 500);

    const enviados: string[] = [];
    const esperando: string[] = [];
    const bloqueados: string[] = [];
    let restantes = 0;
    for (const c of (fila || []) as any[]) {
      const o = c.obras || {};
      if ((c.adiado_para || c.data_programada) > hoje) continue;
      if (c.status_aprovacao !== 'aprovada') { esperando.push(nome2(o.cliente)); continue; }
      if (!o.whatsapp_grupo_id || String(o.whatsapp_grupo_id).startsWith('http') || o.optout_em || !c.texto_custom) {
        bloqueados.push(nome2(o.cliente)); continue;
      }
      // a leva desta rodada já foi: o resto sai na próxima (de 10 em 10 minutos, até 9h50)
      if (enviados.length >= porRodada) { restantes++; continue; }
      if (simular) { enviados.push(nome2(o.cliente)); continue; }
      if (!ZI || !ZT || !ZC) return json({ erro: 'Z-API não configurada.' }, 500);
      if (enviados.length) await new Promise((res) => setTimeout(res, 1500));
      const r = await fetch(`${base}/send-text`, { method: 'POST', headers: zH,
        body: JSON.stringify({ phone: o.whatsapp_grupo_id, message: c.texto_custom }) });
      if (!r.ok) { bloqueados.push(`${nome2(o.cliente)} (Z-API ${r.status})`); continue; }
      await admin.rpc('regua_marcar_enviado', { p_id: c.id, p_texto: c.texto_custom });
      enviados.push(nome2(o.cliente));
    }

    // "falta aprovar" e "sem grupo" só na rodada das 9h00: nas outras seria o mesmo aviso
    // de novo. Recusa da Z-API é desta rodada e vai sempre.
    const avisarEsperando = primeiraRodada ? esperando : [];
    const avisarBloq = primeiraRodada ? bloqueados : bloqueados.filter((b) => b.includes('Z-API'));
    const ultimaRodada = agora.getUTCMinutes() >= 50;
    if (enviados.length || avisarEsperando.length || avisarBloq.length) {
      const lista = (ns: string[]) => ns.length <= 15 ? ns.map((n) => `• ${n}`).join('\n') : `${ns.length} clientes`;
      await avisaEquipe(
        (enviados.length ? `📬 *Resumo do mês enviado*\n${lista(enviados)}\n`
           + (restantes ? `_Mais ${restantes} ${ultimaRodada ? 'às 9h do próximo dia útil' : 'na próxima leva, em 10 minutos'}._\n` : '') : '')
        + (avisarEsperando.length ? `\n⏳ *Não saiu — falta aprovar:*\n${lista(avisarEsperando)}\n`
           + `_Aprovando, sai às 9h do próximo dia útil._\n` : '')
        + (avisarBloq.length ? `\n⚠️ *Não saiu:*\n${avisarBloq.map((n) => `• ${n}`).join('\n')}\n` : ''));
    }

    return json({ ok: true, simular, enfileirados: enfileirados.length, enviados, restantes, esperando, bloqueados });
  } catch (e) {
    return json({ erro: String((e as Error)?.message || e) }, 500);
  }
});
