// usina-status — o status de cada usina no SolarView (cron `usina-status` e
// `usina-status-volta`; verify_jwt false + cron_token no corpo, armadilha 18).
//
// Dois modos:
//   - leitura completa (09h15, 13h15, 16h15): grava uma linha em usina_leitura
//     por usina, atualiza usinas.status_atual e, depois, decide o alerta à
//     pós-venda (duas leituras ruins seguidas, com sol);
//   - "voltou?" ({"so_voltou": true}, de hora em hora das 8h às 19h, 14/11): lê o
//     mesmo portfólio, mas só registra a VOLTA — usina que estava com status ruim
//     e o SolarView diz "operando" de novo. Não grava queda nova nem manda alerta:
//     detectar queda continua com as três leituras de sempre. Sem isso, a usina
//     que voltava às 16h30 seguia "sem comunicação" na tela até as 9h15 do dia
//     seguinte. Quando alguma volta, chama regua_usina_resolvidos() para tirar da
//     régua o aviso de internet que já não vale. Aceita {"simular": true}.
// Os dois carimbam config.usina_status_conferido_em, que a aba Usinas mostra.
// 02/12: o "voltou?" também lê a geração de HOJE de quem segue sem comunicar. Se chegou
// dado, o inversor voltou a falar antes do status mudar: fica em usinas.geracao_hoje_*
// e a aba Usinas mostra ("mas o dado de hoje está chegando"). Não muda estado nem alerta.
// {"pedido_pela_tela": true} é o botão "Conferir agora" (usina_conferir_agora()).
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { avisarEquipe, semSegredo } from './avisar_equipe.ts';
import { fetchR } from './fetch_seguro.ts';

const BASE = 'https://api.solarview.com.br/v2';
const UA = 'POLARISENERGIASOLAR (polarisenergiasolar; engenharia@polarisenergiasolar.com)';

const STATUS: Record<string, string> = {
  '1': 'nao monitorada', '2': 'operando', '3': 'datalogger offline',
  '4': 'datalogger sem coletar', '5': 'nao injetando', '6': 'nao injetando com evento',
  '7': 'inversores inativos', '8': 'medidores inativos', '9': 'sem status',
};
// perdeu contato: pode estar gerando, so nao conseguimos ver
const COMUNICACAO = new Set(['3', '4']);
// a plataforma AFIRMA que o equipamento parou
const FALHA = new Set(['5', '6', '7', '8']);
const RUINS = new Set([...COMUNICACAO, ...FALHA]);

// 12/12: a resposta passa pela semSegredo (avisar_equipe.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { 'Content-Type': 'application/json' } });
}

async function token(admin: any, C: Record<string, string>) {
  const idade = C.solarview_token_em ? (Date.now() - new Date(C.solarview_token_em).getTime()) / 86400000 : 999;
  if (C.solarview_token && idade < 6) return C.solarview_token;
  const r = await fetchR(`${BASE}/authenticate`, {
    headers: {
      'solarview-apikey': C.solarview_apikey,
      'Authorization': 'Basic ' + btoa(`${C.solarview_user}:${C.solarview_senha}`),
      'User-Agent': UA,
    },
  });
  if (!r.ok) return null;
  const d = await r.json();
  const tk = d['solarview-token'];
  if (tk) {
    await admin.from('config').upsert([
      { chave: 'solarview_token', valor: tk },
      { chave: 'solarview_token_em', valor: new Date().toISOString() },
    ]);
  }
  return tk || null;
}

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if ((body.token || '') !== C.cron_token) return json({ erro: 'nao autorizado' }, 403);

    const soVoltou = body.so_voltou === true;
    const agora = new Date(Date.now() - 3 * 3600000);
    const h = agora.getUTCHours();
    const hIni = parseInt(C.usina_hora_ini || '9', 10);
    const hFim = parseInt(C.usina_hora_fim || '17', 10);
    const jIni = soVoltou ? parseInt(C.usina_volta_hora_ini || '8', 10) : hIni;
    const jFim = soVoltou ? parseInt(C.usina_volta_hora_fim || '19', 10) : hFim;
    if ((h < jIni || h >= jFim) && !body.forcar) {
      return json({ ok: true, fora_da_janela: true, hora: h, modo: soVoltou ? 'so_voltou' : 'completa' });
    }

    const tk = await token(admin, C);
    if (!tk) return json({ erro: 'sem token' }, 400);

    const mapa = new Map<string, string>();
    let pagina = 1, totalPaginas = 1;
    while (pagina <= totalPaginas && pagina <= 30) {
      const r = await fetchR(`${BASE}/portfolio/1/consumerUnit/${pagina}`, {
        headers: { 'solarview-token': tk, 'User-Agent': UA },
      });
      if (!r.ok) return json({ erro: 'portfolio', status: r.status }, 400);
      const d = await r.json();
      const p = d.PaginationOfConsumerUnit || d;
      const achatar = (v: any): any[] => !v ? [] : Array.isArray(v) ? v.flatMap(achatar) : [v];
      for (const u of achatar(p.content)) {
        const id = String(u?.consumerUnitEntityID || u?.consumerUnitId || '');
        if (id) mapa.set(id, String(u?.powerPlantStatus ?? ''));
      }
      totalPaginas = parseInt(p.totalPages || '1', 10);
      pagina++;
    }

    const { data: usinas } = await admin.from('v_usinas_monitoradas').select('*').eq('plataforma', 'solarview');
    if (!usinas?.length) return json({ ok: true, usinas: 0 });

    const carimbo = new Date().toISOString();

    // ---- modo "voltou?": só a volta, nada de queda nova nem alerta ----
    if (soVoltou) {
      const voltaram: any[] = [];
      let vistas = 0;
      for (const u of usinas as any[]) {
        const cod = mapa.get(String(u.id_externo));
        if (cod === undefined) continue;
        vistas++;
        if (cod === '2' && u.status_atual && u.status_atual !== 'operando') voltaram.push(u);
      }
      const detalhe = voltaram.map((u: any) => ({
        cliente: u.cliente, contrato: u.contrato, apelido: u.apelido,
        estava: u.status_atual, desde: u.status_desde,
      }));

      // quem segue sem comunicar: a geração de hoje já está chegando? (02/12)
      // A API pede a data sem hífen (20261202), como no solarview-diario; a resposta
      // traz a data com hífen.
      const hoje = agora.toISOString().slice(0, 10);
      const hojeApi = hoje.replace(/-/g, '');
      const lerHoje = async (u: any): Promise<number | null> => {
        try {
          const r = await fetchR(`${BASE}/consumerUnit/${u.id_externo}/generationEnergy/timeseries,${hojeApi},${hojeApi},day`, {
            headers: { 'solarview-token': tk, 'User-Agent': UA },
          });
          if (!r.ok) return null;
          const d = await r.json();
          const linha = (d?.result || []).find((x: any) => String(x?.date || '').slice(0, 10) === hoje);
          return Number(linha?.value) || 0;
        } catch (_) { return null; }
      };
      const offline = (usinas as any[]).filter((u: any) => COMUNICACAO.has(mapa.get(String(u.id_externo)) || ''));
      const dadoHoje: any[] = [];
      let falhasLeitura = 0;
      for (const u of offline.slice(0, 40)) {
        const kwh = await lerHoje(u);
        if (kwh === null) falhasLeitura++;
        else if (kwh > 0) dadoHoje.push({ usina_id: u.usina_id, cliente: u.cliente, apelido: u.apelido, kwh: Math.round(kwh * 10) / 10 });
        await new Promise((res) => setTimeout(res, 110));
      }
      const chegando = dadoHoje.map((x) => ({ cliente: x.cliente, apelido: x.apelido, kwh: x.kwh }));

      if (body.simular === true) {
        // prova de que a leitura do dia funciona: a mesma conta numa usina que está operando
        const ok = (usinas as any[]).find((u: any) => mapa.get(String(u.id_externo)) === '2');
        const controle = ok ? { apelido: ok.apelido, cliente: ok.cliente, kwh_hoje: await lerHoje(ok) } : null;
        return json({ ok: true, modo: 'so_voltou', simular: true, vistas, voltaram: detalhe,
                      sem_comunicar: offline.length, dado_chegando: chegando, falhas_leitura: falhasLeitura, controle });
      }

      for (const x of dadoHoje) {
        await admin.from('usinas').update({ geracao_hoje_kwh: x.kwh, geracao_hoje_em: carimbo, geracao_hoje_dia: hoje })
          .eq('id', x.usina_id);
      }

      let regua: any = null;
      if (voltaram.length) {
        const { error: eIns } = await admin.from('usina_leitura').insert(voltaram.map((u: any) => ({
          usina_id: u.usina_id, plataforma: 'solarview', status_cod: '2', status: 'operando',
        })));
        if (eIns) return json({ erro: 'leitura', detalhe: eIns.message }, 500);
        const { error: eUp } = await admin.from('usinas')
          .update({ status_atual: 'operando', status_desde: carimbo })
          .in('id', voltaram.map((u: any) => u.usina_id));
        if (eUp) return json({ erro: 'status', detalhe: eUp.message }, 500);
        // o aviso de internet que esperava na régua já não vale
        const { data: rr, error: eR } = await admin.rpc('regua_usina_resolvidos', { p_simular: false });
        regua = eR ? { erro: eR.message } : { tirados: rr?.n ?? 0 };
      }
      await admin.from('config').upsert({ chave: 'usina_status_conferido_em', valor: carimbo });
      return json({ ok: true, modo: 'so_voltou', vistas, voltaram: detalhe, regua, dado_chegando: chegando,
                    falhas_leitura: falhasLeitura, pedido_pela_tela: body.pedido_pela_tela === true });
    }

    let ruins = 0, lidas = 0;
    const linhas: any[] = [];
    for (const u of usinas as any[]) {
      const cod = mapa.get(String(u.id_externo));
      if (cod === undefined) continue;
      lidas++;
      if (RUINS.has(cod)) ruins++;
      linhas.push({ usina_id: u.usina_id, status_cod: cod, status: STATUS[cod] || cod });
    }
    if (!lidas) return json({ ok: true, lidas: 0 });

    await admin.from('usina_leitura').insert(
      linhas.map((l) => ({ usina_id: l.usina_id, plataforma: 'solarview', status_cod: l.status_cod, status: l.status })),
    );

    for (const l of linhas) {
      const u = (usinas as any[]).find((x) => x.usina_id === l.usina_id);
      const patch: any = { status_atual: l.status };
      if (u?.status_atual !== l.status) patch.status_desde = new Date().toISOString();
      await admin.from('usinas').update(patch).eq('id', l.usina_id);
    }
    await admin.from('config').upsert({ chave: 'usina_status_conferido_em', valor: carimbo });

    // ---- daqui para baixo e so aviso. A leitura acima sempre acontece. ----
    if ((C.usina_alerta_ativo || '0') !== '1' && !body.forcar_alerta) {
      return json({ ok: true, lidas, ruins, aviso: 'desligado — so leitura' });
    }

    // primeira leitura do dia nao dispara: o inversor pode estar acordando
    const hMinAlerta = parseInt(C.usina_hora_min_alerta || String(hIni + 3), 10);
    if (h < hMinAlerta && !body.forcar_alerta) {
      return json({ ok: true, lidas, ruins, aviso: `so a partir das ${hMinAlerta}h` });
    }

    const limite = parseFloat(C.usina_limite_geral || '0.5');
    if (ruins / lidas >= limite) {
      return json({ ok: true, lidas, ruins, silenciado: 'muitas ruins ao mesmo tempo' });
    }

    // dias em que o CLIENTE desliga a usina de proposito (usinas.desliga_dias_semana,
    // 0 = domingo). Usina desligada nesse dia nao e parada: nao avisa.
    const hojeDow = agora.getUTCDay();
    const { data: desl } = await admin.from('usinas').select('id,desliga_dias_semana')
      .not('desliga_dias_semana', 'is', null);
    const desligaHoje = new Set((desl || [])
      .filter((x: any) => (x.desliga_dias_semana || []).includes(hojeDow))
      .map((x: any) => x.id));

    const diasComm = parseInt(C.usina_alerta_comunicacao_dias || '2', 10);
    const candidatas: any[] = [];

    for (const l of linhas) {
      if (!RUINS.has(l.status_cod)) continue;
      const u = (usinas as any[]).find((x) => x.usina_id === l.usina_id);
      if (!u || u.optout_em) continue;
      if (desligaHoje.has(l.usina_id)) continue;

      // exige duas leituras ruins seguidas (evita oscilacao pontual)
      const { data: ant } = await admin.from('usina_leitura')
        .select('status_cod').eq('usina_id', l.usina_id)
        .order('lida_em', { ascending: false }).range(1, 1);
      if (!ant?.[0] || !RUINS.has(String(ant[0].status_cod))) continue;

      // nao repete o aviso do mesmo episodio
      if (u.alerta_parada_em && u.status_desde
          && new Date(u.alerta_parada_em) > new Date(u.status_desde)) continue;

      let tipo = FALHA.has(l.status_cod) ? 'falha' : 'comunicacao';

      if (tipo === 'comunicacao') {
        // perda de contato so vira aviso se ja durou alguns dias E a usina parou de gerar
        const { data: ultimo } = await admin.from('usina_dia')
          .select('dia').eq('usina_id', l.usina_id).gt('kwh', 0.5)
          .order('dia', { ascending: false }).limit(1).maybeSingle();
        const diasSemGerar = ultimo?.dia
          ? Math.floor((Date.now() - new Date(ultimo.dia + 'T12:00:00Z').getTime()) / 86400000)
          : 999;
        if (diasSemGerar < diasComm) continue;   // caiu agora: espera
        // e uma parada de verdade, nao so wi-fi instavel
        candidatas.push({ ...u, status: l.status, tipo, dias: diasSemGerar });
      } else {
        candidatas.push({ ...u, status: l.status, tipo, dias: null });
      }
    }
    if (!candidatas.length) return json({ ok: true, lidas, ruins, alertas: 0, desligadas_pelo_cliente: desligaHoje.size });

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    const { data: resp } = await admin.from('equipe').select('nome,telefone')
      .eq('resp_posvenda', true).eq('ativo', true).maybeSingle();

    if (body.simular === true) {
      return json({ ok: true, lidas, ruins, alertas: candidatas.length, desligadas_pelo_cliente: desligaHoje.size,
        detalhe: candidatas.map((c: any) => ({ cliente: c.cliente, tipo: c.tipo, status: c.status, dias: c.dias })) });
    }

    // 07/12: o aviso pode ir para o grupo do pós-venda, com menção (avisar_equipe.ts,
    // avisos_destino `usinas`). Fora da lista, vai no privado, como sempre foi.
    let enviado = false;
    let envio = null;
    if (ZI && ZT && ZC && resp?.telefone) {
      const falhas = candidatas.filter((c: any) => c.tipo === 'falha');
      const comms = candidatas.filter((c: any) => c.tipo === 'comunicacao');
      let msg = `⚠️ *${candidatas.length} usina${candidatas.length > 1 ? 's' : ''} para olhar*\n`;
      if (falhas.length) {
        msg += `\n*Equipamento parado* — a plataforma acusa falha:\n`;
        for (const c of falhas.slice(0, 8)) {
          msg += `• ${String(c.cliente).split(' ').slice(0, 2).join(' ')} (${c.contrato})`
               + (c.apelido ? ` — ${c.apelido}` : '') + `\n  ${c.status}\n`;
        }
      }
      if (comms.length) {
        msg += `\n*Sem comunicar e sem gerar*:\n`;
        for (const c of comms.slice(0, 8)) {
          msg += `• ${String(c.cliente).split(' ').slice(0, 2).join(' ')} (${c.contrato})`
               + ` — ${c.dias} dias sem gerar\n`;
        }
      }
      msg += `\n_Duas leituras seguidas, com sol._`;
      envio = await avisarEquipe({ C, tipo: 'usinas', texto: msg, privado: resp.telefone });
      enviado = envio.ok;
    }
    if (enviado) {
      await admin.from('usinas').update({ alerta_parada_em: new Date().toISOString() })
        .in('id', candidatas.map((c: any) => c.usina_id));
    }
    return json({ ok: true, lidas, ruins, alertas: candidatas.length, enviado, canais: envio?.canais });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
