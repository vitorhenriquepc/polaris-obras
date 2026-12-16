import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { avisarEquipe, semSegredo } from './avisar_equipe.ts';

// 12/12: a resposta passa pela semSegredo (avisar_equipe.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { 'Content-Type': 'application/json' } });
}

const MODELO: Record<string, string> = {
  wifi: 'usina_wifi',
  parada: 'usina_parada',
  queda: 'geracao_baixa',
  recorde: 'geracao_recorde',
  resumo_mensal: 'geracao_resumo',
};
const URGENTES = ['usina_wifi', 'usina_parada', 'geracao_baixa'];
// `resumo_mensal` e o resumo do cliente modelo (edge function resumo-mensal):
// conta como cortesia para o descanso entre mensagens
const CORTESIA = ['geracao_recorde', 'geracao_resumo', 'retorno_marco', 'resumo_mensal'];
// Quais estados pedem aviso ao cliente (internet, parada) e quando: o banco decide
// em usina_aviso_cliente (05/11) -- 48 h seguidas sem comunicar, um aviso por queda.

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if ((body.token || '') !== C.cron_token) return json({ erro: 'nao autorizado' }, 403);

    const simular = body.simular === true;
    const rodada = body.rodada || 'problemas';

    const ligadoProblema = (C.msg_ia_ativa || '0') === '1';
    const ligadoRecorde = (C.recorde_ativo || '0') === '1';
    const ligadoQueda = (C.ger_alerta_ativo || '0') === '1';
    const ligadoMensal = (C.pilula_mensal_ativa || '0') === '1';

    if (rodada === 'mensal' && !ligadoMensal && !body.forcar) return json({ ok: true, desligado: true });
    if (rodada === 'problemas' && !ligadoProblema && !ligadoRecorde && !ligadoQueda && !body.forcar) {
      return json({ ok: true, desligado: true });
    }

    const intervalo = parseInt(C.msg_ia_intervalo_dias || '20', 10);
    const intervaloUrgente = parseInt(C.msg_ia_intervalo_urgente || '7', 10);
    const maxDia = parseInt(
      rodada === 'mensal' ? (C.pilula_max_por_rodada || '25') : (C.msg_ia_max_por_dia || '5'), 10);

    // obras do cliente modelo recebem o resumo proprio (resumo-mensal, 9h do dia 5),
    // entao ficam fora do resumo mensal escrito pela IA — senao seriam dois resumos
    const modelo = new Set((C.resumo_mensal_obras || '').split(',').map((s) => s.trim()).filter(Boolean));

    const { data: usinas } = await admin.from('v_usinas_monitoradas').select('*');
    if (!usinas?.length) return json({ ok: true, usinas: 0 });

    const gerar: any[] = [];
    const pulados: any[] = [];

    for (const u of usinas as any[]) {
      if (gerar.length >= maxDia) break;
      if (!u.whatsapp_grupo_id || u.optout_em) continue;

      let tipo: string | null = null;
      let motivo: string | null = null;

      if (rodada === 'mensal') {
        if (modelo.has(u.obra_id)) {
          pulados.push({ cliente: u.cliente, motivo: 'cliente modelo: recebe o resumo proprio (resumo-mensal)' });
          continue;
        }
        tipo = 'resumo_mensal';
        motivo = 'resumo do mes fechado';
      } else {
        // Usina parada ou sem comunicar: quem decide é o banco (usina_aviso_cliente,
        // 05/11). Aviso de internet só com 48 h seguidas sem o SolarView falar com
        // o inversor, um por queda; "operando" e sem gerar não é internet; obra que
        // ainda não foi ligada não recebe aviso de usina. Medido de 06/09 a 04/11:
        // 92% das quedas voltam sozinhas em até 48 h, e 31 dos 49 avisos de
        // internet escritos até então eram dessas.
        const { data: av, error: eAv } = await admin.rpc('usina_aviso_cliente',
          { p_usina: u.usina_id, p_obra: u.obra_id });
        if (eAv || !av) {
          pulados.push({ cliente: u.cliente, motivo: 'usina_aviso_cliente: ' + (eAv?.message || 'sem resposta') });
          continue;
        }
        if (av.tipo === 'wifi' || av.tipo === 'parada') {
          if (!(ligadoProblema || body.forcar)) continue;
          tipo = av.tipo; motivo = av.motivo;
        } else if (!av.segue) {
          // usina com problema que ainda não pede aviso, ou obra não ligada:
          // não olha queda de geração nem recorde
          if (av.pula) pulados.push({ cliente: u.cliente, motivo: av.pula });
          continue;
        }
        if (!tipo && (ligadoQueda || body.forcar)) {
          const { data: qd } = await admin.rpc('queda_geracao', { p_usina: u.usina_id });
          const q = Array.isArray(qd) ? qd[0] : qd;
          if (q?.caiu) { tipo = 'queda'; motivo = q.motivo; }
        }
        if (!tipo && (ligadoRecorde || body.forcar)) {
          const { data: rec } = await admin.rpc('recorde_do_dia', { p_usina: u.usina_id });
          const r = Array.isArray(rec) ? rec[0] : rec;
          if (r?.elegivel) {
            tipo = 'recorde';
            motivo = `melhor dia dela: ${r.kwh_recorde} kWh, ${r.ganho_pct}% acima do anterior`;
          }
        }
      }
      if (!tipo) continue;

      const modeloReg = MODELO[tipo];
      const urgente = URGENTES.includes(modeloReg);
      const janela = urgente ? intervaloUrgente : intervalo;
      const olhar = urgente ? URGENTES : [...URGENTES, ...CORTESIA];
      const desde = new Date(Date.now() - janela * 86400000).toISOString().slice(0, 10);

      const { data: recente } = await admin.from('regua_contatos')
        .select('id, modelo').eq('obra_id', u.obra_id)
        .in('modelo', olhar).gte('data_programada', desde).limit(1);
      if (recente?.length) {
        pulados.push({ cliente: u.cliente, tipo,
                       motivo: `ja teve ${recente[0].modelo} nos ultimos ${janela} dias` });
        continue;
      }

      gerar.push({ usina_id: u.usina_id, obra_id: u.obra_id, cliente: u.cliente,
                   tipo, modelo: modeloReg, motivo, urgente });
    }

    if (simular) return json({ ok: true, rodada, geraria: gerar.length, gerar, pulados: pulados.slice(0, 8) });
    if (!gerar.length) return json({ ok: true, rodada, geradas: 0, pulados: pulados.length });

    let ok = 0; const erros: any[] = []; const recusados: any[] = [];
    for (const g of gerar) {
      try {
        const r = await fetch(`${Deno.env.get('SUPABASE_URL')}/functions/v1/mensagem-gerar`, {
          method: 'POST', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ token: C.cron_token, usina_id: g.usina_id, tipo: g.tipo,
                                 so_gerar: g.tipo === 'queda' ? false : true }),
        });
        const d = await r.json();

        if (g.tipo === 'queda') {
          if (d?.ok) ok++; else recusados.push({ cliente: g.cliente, motivo: d?.erro || 'recusado' });
          await new Promise((s) => setTimeout(s, 400));
          continue;
        }

        if (!d?.texto) { recusados.push({ cliente: g.cliente, motivo: d?.erro || 'sem texto' }); continue; }
        const hoje = new Date().toISOString().slice(0, 10);
        const limite = new Date(Date.now() + 7 * 86400000).toISOString().slice(0, 10);
        const { error } = await admin.from('regua_contatos').insert({
          obra_id: g.obra_id, usina_id: g.usina_id, modelo: g.modelo,
          data_programada: hoje, data_limite: limite,
          status: 'pendente', status_aprovacao: 'aguardando',
          texto_custom: d.texto,
          bloqueio_motivo: (d.avisos && d.avisos.length) ? d.avisos.join(' · ') : g.motivo,
        });
        if (error) { erros.push({ cliente: g.cliente, erro: error.message }); continue; }
        ok++;
      } catch (err) {
        erros.push({ cliente: g.cliente, erro: String(err).slice(0, 80) });
      }
      await new Promise((s) => setTimeout(s, 400));
    }

    // 07/12: o aviso pode ir para o grupo do pós-venda, com menção (avisar_equipe.ts,
    // avisos_destino `ia_aprovar`). Fora da lista, vai no privado, como sempre foi.
    // 16/12 (Vitor: "otimizar ao máximo as mensagens ... no grupo"): com a aprovação pelo grupo e a lista
    // automática das :35 ligadas, o "✍️ N mensagens esperando sua revisão" das 10h20 repetia o que a lista
    // das 10h35 mostra 15 minutos depois, já com o texto de cada uma. Aí ele não sai.
    const listaCuida = (C.aprovacao_grupo_ativa || '0') === '1' && (C.aprovacao_grupo_auto || '0') === '1';
    let envio = null;
    if (ok > 0 && (C.msg_ia_avisa || '1') === '1' && !listaCuida) {
      const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
      const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
      const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
      const { data: resp } = await admin.from('equipe').select('telefone')
        .eq('resp_posvenda', true).eq('ativo', true).maybeSingle();
      if (ZI && ZT && ZC && resp?.telefone) {
        const rotulo: Record<string, string> = {
          wifi: 'sem comunicar', parada: 'parada',
          queda: 'gerando pouco', recorde: 'recorde!', resumo_mensal: 'resumo do mes',
        };
        const titulo = rodada === 'mensal'
          ? `☀️ *${ok} resumo${ok > 1 ? 's' : ''} do mês esperando revisão*`
          // 15/12: "mensagem" + "s" dava "mensagems" (o aviso das 10h20 de 15/12: "4 mensagems")
          : `✍️ *${ok} ${ok > 1 ? 'mensagens' : 'mensagem'} esperando sua revisão*`;
        const msg = `${titulo}\n\n`
          + gerar.slice(0, 8).map((g: any) =>
              `• ${String(g.cliente).split(' ').slice(0, 2).join(' ')} — ${rotulo[g.tipo] || g.tipo}`).join('\n')
          // 09/12: com a aprovação pelo grupo ligada, a lista com o texto de cada uma vai ao grupo
          + ((C.aprovacao_grupo_ativa || '0') === '1'
            ? `\n\n_Mando cada uma no grupo do pós-venda, com o texto, para o ok (ou escreva *lista* lá). Nada sai sem confirmação._`
            : `\n\n_Abra o Pós-venda → Régua para ler e aprovar. Nada sai sem sua confirmação._`);
        envio = await avisarEquipe({ C, tipo: 'ia_aprovar', texto: msg, privado: resp.telefone });
      }
    }

    return json({ ok: true, rodada, geradas: ok, aviso_pela_lista: listaCuida && ok > 0, pulados: pulados.length,
                  recusadas: recusados.length, erros: erros.slice(0, 5),
                  detalhe_recusa: recusados.slice(0, 5), envio });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
