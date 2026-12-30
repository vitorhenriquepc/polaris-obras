import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { avisarEquipe, semSegredo } from './avisar_equipe.ts';
import { fetchT } from './fetch_seguro.ts';

// Resumo do mês do cliente modelo (config.resumo_mensal_obras) e, desde 02/12, de todo
// cliente do pós-venda com usina (config.resumo_mensal_todos = 1; Vitor: "pode estender
// para os outros clientes"). Roda das 9h00 às 9h55, de 5 em 5 minutos (de 10 em 10 até
// 07/12), segunda a sexta, pelo cron `resumo-mensal`:
//
//  1. a partir do dia `resumo_mensal_preparo_dia` (2), põe na régua o resumo do mês que
//     fechou (resumo_mensal_enfileirar). Desde 06/12 (Vitor: "pode aplicar essa regra") a
//     regra da aprovação automática decide na entrada: de 70% a 130% do esperado e até 15
//     dias sem dado já entra aprovado; o resto espera a equipe, com o motivo; 30 dias ou
//     mais sem dado não vai (resumo_mensal_regra, resumo_auto_ativo). O aviso vai ao grupo
//     do pós-venda com menção (avisos_destino, tipo `resumo`): quantos saíram pela regra, o
//     que é para decidir e por quê, o que vale olhar e a visita sugerida;
//  2. envia no grupo do cliente o que está APROVADO e programado para hoje ou antes (dia 5,
//     ou o próximo dia útil). O que a regra aprovou é refeito e reavaliado antes de sair
//     (resumo_mensal_conferir_envio): se mudou de lado, volta para a equipe e não sai. O que
//     uma pessoa aprovou sai como ela aprovou. Em levas de até `resumo_mensal_por_rodada`
//     (11) por rodada, com `resumo_envio_pausa_seg` (10 s, variando 20% para mais ou para
//     menos) entre um e outro, e a rodada não passa de `resumo_rodada_max_seg` (110 s). O que
//     não coube sai na rodada seguinte, ainda nas 9h (12 rodadas: até ~120 por dia). Era 1,5 s:
//     em 07/12 às 9h01 saíram 15 resumos em 26 s, e o Vitor pediu cuidado para o número da
//     Isabela não cair por disparar muita mensagem ao mesmo tempo. O cron espera 60 s, mas a
//     função segue depois disso (a régua das 17h já roda 70 s assim).
//
// Os avisos à pós-venda não se repetem a cada rodada: o "falta aprovar" e o "falta o
// número da usina" do cliente modelo saem só na rodada das 9h00; a falta do número dos
// outros clientes vai uma vez, junto do aviso de que os resumos entraram na régua.
//
// Fim de semana e feriado não envia. Fora das 9h não envia (só enfileira), a
// menos que venha {forcar_hora:true}. O disparo das 17h não pega este modelo
// (regua_modelos.envio_proprio). {simular:true} não grava, não envia, não avisa.

// 12/12: a resposta passa pela semSegredo (avisar_equipe.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { 'Content-Type': 'application/json' } });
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
    // 06/12: o aviso do resumo vai ao grupo do pós-venda com menção (avisos_destino `resumo`);
    // sem o grupo, ou se ele falhar, vai no privado, como antes
    const canais: unknown[] = [];
    const avisaEquipe = async (msg: string) => {
      if (simular) return;
      const r = await avisarEquipe({ C, tipo: 'resumo', texto: msg, privado: resp?.telefone });
      canais.push(r.canais);
    };
    const nome2 = (s: string) => String(s || '').split(' ').slice(0, 2).join(' ');
    // 18/12: o nome curto vem com o contrato ("Maria Teresinha #4950"), como na lista das 8h: só as duas
    // primeiras palavras não diziam qual era a Maria Aparecida.
    const quem = (o: any) => nome2(o?.cliente) + (o?.contrato ? ` #${o.contrato}` : '');
    const ddmm = (d: string) => `${d.slice(8, 10)}/${d.slice(5, 7)}`;
    const motivos = (i: any) => ((i.motivos || []) as string[]).join('; ');
    // a rodada das 9h00; as de 9h05 a 9h55 só enfileiram o que faltava e mandam o resto
    const primeiraRodada = agora.getUTCMinutes() < 5 || body.forcar_hora === true;
    const modelo = new Set((C.resumo_mensal_obras || '').split(',').map((x) => x.trim()).filter(Boolean));
    const porRodada = Math.max(1, parseInt(C.resumo_mensal_por_rodada || '11', 10) || 11);
    // pausa entre um envio e outro, e o tempo máximo da rodada (ver o cabeçalho)
    const pausaMs = Math.max(3, parseFloat(C.resumo_envio_pausa_seg || '10') || 10) * 1000;
    const rodadaMaxMs = Math.max(30, parseInt(C.resumo_rodada_max_seg || '110', 10) || 110) * 1000;
    const inicioRodada = Date.now();

    // ---------- 1. enfileirar o mês que fechou ----------
    let enfileirados: any[] = [];
    let naoVai: any[] = [];
    const preparo = parseInt(C.resumo_mensal_preparo_dia || '2', 10);
    if (diaMes >= preparo) {
      const { data: r, error } = await admin.rpc('resumo_mensal_enfileirar', { p_simular: simular });
      if (error) return json({ erro: 'enfileirar: ' + error.message }, 500);
      const itens = (r?.itens || []) as any[];
      enfileirados = itens.filter((i) => !i.pulado);
      naoVai = itens.filter((i) => i.decisao === 'nao_envia');
      const mes = r?.mes ? NOMES[parseInt(String(r.mes).slice(5, 7), 10) - 1] : '';
      // 18/12: o contrato junto do nome, como na lista das 8h (a fila não traz o contrato)
      const contratoDe: Record<string, string> = {};
      const idsObra = [...new Set(itens.map((i) => i.obra_id).filter(Boolean))];
      if (idsObra.length) {
        const { data: ob } = await admin.from('obras').select('id, contrato').in('id', idsObra);
        (ob || []).forEach((x: any) => { if (x.contrato) contratoDe[x.id] = x.contrato; });
      }
      const quemI = (i: any) => nome2(i.cliente) + (contratoDe[i.obra_id] ? ` #${contratoDe[i.obra_id]}` : '');
      if (enfileirados.length || naoVai.length) {
        const auto = enfileirados.filter((i) => i.aprovado === true);
        const decidir = enfileirados.filter((i) => i.aprovado !== true);
        const atencao = auto.filter((i) => i.atencao === true);
        const visita = enfileirados.filter((i) => Array.isArray(i.visita) && i.visita.length);
        const envio = String((enfileirados[0] || naoVai[0]).envio || '');
        const partes: string[] = [`☀️ *Resumo de ${mes} na régua*`];
        if (auto.length) {
          partes.push(`✅ *${auto.length} aprovado${auto.length > 1 ? 's' : ''} pela regra* (de ${C.resumo_auto_min_pct || '70'}% a `
            + `${C.resumo_auto_max_pct || '130'}% do esperado): ${auto.length > 1 ? 'saem' : 'sai'} às 9h de ${ddmm(envio)}.`);
        }
        if (decidir.length) {
          partes.push(`👀 *Para vocês decidirem (${decidir.length}):*\n`
            + decidir.map((i) => `• ${quemI(i)} — ${motivos(i) || 'confira'}`).join('\n')
            + `\n_Aprovando até as 9h de ${ddmm(envio)}, ${decidir.length > 1 ? 'saem' : 'sai'} junto. Pós-venda → Hoje._`);
        }
        if (atencao.length) {
          partes.push(`⚠️ *Saíram pela regra, mas vale olhar (abaixo de ${C.resumo_auto_atencao_pct || '85'}%):*\n`
            + atencao.map((i) => `• ${quemI(i)} — ${i.desempenho}% do esperado`).join('\n'));
        }
        if (visita.length) {
          partes.push(`🔧 *Sugestão de visita* (dois meses abaixo de ${C.resumo_auto_atencao_pct || '85'}%, sem causa anotada):\n`
            + visita.map((i) => `• ${quemI(i)} — `
              + (i.visita as any[]).map((v) => `${v.apelido} ${v.desempenho_ant}% e ${v.desempenho}%`).join('; ')).join('\n'));
        }
        if (naoVai.length) {
          partes.push(`📞 *Não vai, ligar para o cliente:*\n`
            + naoVai.map((i) => `• ${quemI(i)} — ${motivos(i)}`).join('\n'));
        }
        if (!auto.length && decidir.length && C.resumo_auto_ativo !== '1') {
          partes.push('_A aprovação automática está desligada (resumo_auto_ativo): todos esperam vocês._');
        }
        await avisaEquipe(partes.join('\n\n'));
      }
      // 02/12: usina sem o número do mês não entra como "0 kWh" (resumo_mensal_obra
      // devolve falta_geracao). Sem este aviso o cliente ficava sem resumo e ninguém
      // sabia por quê. Cliente modelo: todo dia até o dia 10, na rodada das 9h00. Os
      // outros: uma vez, quando os resumos do mês entram na régua.
      const faltam = itens.filter((i) => i.pulado && Array.isArray(i.falta_geracao));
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
      .select('id, obra_id, texto_custom, status_aprovacao, aprovada_por, data_programada, adiado_para, data_limite, obras(cliente, contrato, whatsapp_grupo_id, optout_em)')
      .eq('modelo', 'resumo_mensal').eq('status', 'pendente')
      .lte('data_programada', hoje).gte('data_limite', hoje).order('id');
    if (ef) return json({ erro: 'fila: ' + ef.message }, 500);

    const enviados: string[] = [];
    const esperando: string[] = [];
    const bloqueados: string[] = [];
    const voltaram: string[] = [];
    const prontos: any[] = [];
    for (const c of (fila || []) as any[]) {
      const o = c.obras || {};
      if ((c.adiado_para || c.data_programada) > hoje) continue;
      if (c.status_aprovacao !== 'aprovada') { esperando.push(quem(o)); continue; }
      if (!o.whatsapp_grupo_id || String(o.whatsapp_grupo_id).startsWith('http') || o.optout_em || !c.texto_custom) {
        bloqueados.push(quem(o)); continue;
      }
      prontos.push(c);
    }
    // a leva desta rodada; o resto sai na próxima (de 5 em 5 minutos, até 9h55)
    const leva = prontos.slice(0, porRodada);
    const restantes = prontos.length - leva.length;

    // o que a regra aprovou é refeito e reavaliado agora, antes de sair
    const conferidos = new Map<number, any>();
    const autoIds = leva.filter((c) => c.aprovada_por === 'regra automática').map((c) => c.id);
    let erroConferir: string | null = null;
    if (autoIds.length) {
      const { data: cf, error: ecf } = await admin.rpc('resumo_mensal_conferir_envio', { p_ids: autoIds, p_simular: simular });
      if (ecf || !cf?.ok) erroConferir = ecf?.message || cf?.erro || 'sem resposta';
      for (const it of ((cf?.itens || []) as any[])) conferidos.set(Number(it.id), it);
    }

    let adiados = 0;   // não couberam no tempo da rodada: saem na próxima
    for (const c of leva) {
      const o = c.obras || {};
      let texto: string = c.texto_custom;
      if (c.aprovada_por === 'regra automática') {
        const it = conferidos.get(Number(c.id));
        // sem conseguir conferir, não manda: fica para a próxima rodada
        if (!it) { bloqueados.push(`${quem(o)} (não consegui conferir a regra${erroConferir ? ': ' + erroConferir : ''})`); continue; }
        if (!it.enviar) { voltaram.push(`${quem(o)} — ${motivos(it) || 'mudou de lado'}`); continue; }
        texto = it.texto || texto;
      }
      if (simular) { enviados.push(quem(o)); continue; }
      if (!ZI || !ZT || !ZC) return json({ erro: 'Z-API não configurada.' }, 500);
      if (enviados.length) {
        const espera = pausaMs * (0.8 + Math.random() * 0.4);
        if (Date.now() - inicioRodada + espera > rodadaMaxMs) { adiados++; continue; }
        await new Promise((res) => setTimeout(res, espera));
      }
      const r = await fetchT(`${base}/send-text`, { method: 'POST', headers: zH,
        body: JSON.stringify({ phone: o.whatsapp_grupo_id, message: texto }) });
      if (!r.ok) { bloqueados.push(`${quem(o)} (Z-API ${r.status})`); continue; }
      await admin.rpc('regua_marcar_enviado', { p_id: c.id, p_texto: texto });
      enviados.push(quem(o));
    }

    // "falta aprovar" e "sem grupo" só na rodada das 9h00: nas outras seria o mesmo aviso
    // de novo. Recusa da Z-API, falha na conferência e o que voltou da regra são desta
    // rodada e vão sempre.
    const avisarEsperando = primeiraRodada ? esperando : [];
    const avisarBloq = primeiraRodada ? bloqueados : bloqueados.filter((b) => b.includes('Z-API') || b.includes('conferir'));
    const ultimaRodada = agora.getUTCMinutes() >= 55;
    const faltamSair = restantes + adiados;
    if (enviados.length || avisarEsperando.length || avisarBloq.length || voltaram.length) {
      // 18/12: a lista vai inteira (cortava em 15 e virava "N clientes"), como os outros avisos desde 16/12
      const lista = (ns: string[]) => ns.map((n) => `• ${n}`).join('\n');
      await avisaEquipe(
        (enviados.length ? `📬 *Resumo do mês enviado*\n${lista(enviados)}\n`
           + (faltamSair ? `_Mais ${faltamSair} ${ultimaRodada ? 'às 9h do próximo dia útil' : 'na próxima leva, em 5 minutos'}._\n` : '') : '')
        + (voltaram.length ? `\n🔁 *Voltaram para vocês na hora do envio* (a regra refez o resumo e ele mudou de lado):\n`
           + voltaram.map((n) => `• ${n}`).join('\n') + `\n_Aprovando, sai às 9h do próximo dia útil._\n` : '')
        + (avisarEsperando.length ? `\n⏳ *Não saiu — falta aprovar:*\n${lista(avisarEsperando)}\n`
           + `_Aprovando, sai às 9h do próximo dia útil._\n` : '')
        + (avisarBloq.length ? `\n⚠️ *Não saiu:*\n${avisarBloq.map((n) => `• ${n}`).join('\n')}\n` : ''));
    }

    return json({ ok: true, simular, enfileirados: enfileirados.length, enviados, restantes: faltamSair, esperando, bloqueados, voltaram, canais });
  } catch (e) {
    return json({ erro: String((e as Error)?.message || e) }, 500);
  }
});
