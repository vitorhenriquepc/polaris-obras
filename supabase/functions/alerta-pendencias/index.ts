import { createClient } from '@supabase/supabase-js';
import { avisarEquipe, destinoDoAviso, semSegredo } from './avisar_equipe.ts';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
// 12/12: a resposta passa pela semSegredo (avisar_equipe.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
}

const CTX: Record<string, string> = {
  indicacao: '🎁 indicação', iptu: '🏛️ IPTU', tecnico: '🔧 técnico',
  conta: '📄 conta de luz', reclamacao: '😠 reclamação', elogio: '💚 elogio',
  sair: '🚪 pediu para sair', agendamento: '📅 agendamento', geral: '💬 mensagem',
};
const NOME_BRINDE: Record<string, string> = { copo: 'copo térmico', fone: 'fone Bluetooth' };

// "#4791" quando tem contrato; obra de manutenção não tem, e imprimir
// "#null" seria pior do que não imprimir nada.
const tag = (c: string | null) => (c ? ` #${c}` : '');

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

    const resp = p.respostas || [];
    const ind = p.indicacoes_pendentes || [];
    const ger = p.geracao_faltando || [];
    const semNps = p.sem_nps_lista || [];
    const brindes = p.brindes_lista || [];
    const google = p.google_lista || [];
    const paradas = p.usinas_paradas || [];
    // Usina que cai e volta sozinha (05/11): o cliente não é avisado a cada queda
    // (usina_aviso_cliente); a equipe vê a lista uma vez por semana, na segunda.
    const instavel = p.conexao_instavel || [];
    const segunda = body.mostrar_instavel === true || new Date(Date.now() - 3 * 3600000).getUTCDay() === 1;
    const mostraInstavel = segunda && instavel.length > 0;
    // 15/12: a instalação dos próximos dias (config.wifi_aviso_dias_antes) com a rede Wi-Fi ainda não
    // conferida: o cliente não mandou o nome, mandou um que não serve ou disse que não há internet.
    // Não vai lembrete automático ao cliente; quem liga é a pós-venda (proposta das mensagens curtas).
    const wifi = p.wifi || [];

    const total = resp.length + ger.length + (p.sem_nps || 0)
      + (p.brindes_pendentes || 0) + (p.google_pendente || 0) + paradas.length
      + (mostraInstavel ? instavel.length : 0) + wifi.length;

    if (total === 0 && (p.sem_aniversario || 0) === 0) {
      return json({ ok: true, enviado: false, motivo: 'nada pendente' });
    }

    let msg = `☀️ *Bom dia! Pendências do pós-venda*\n`;

    if (paradas.length) {
      // 11/12: a lista tem usina parada, sem internet e sem dado; "sem gerar" só valia para a primeira.
      msg += `\n🛑 *${paradas.length} usina${paradas.length > 1 ? 's' : ''} sem gerar ou sem comunicar*\n`;
      for (const u of paradas.slice(0, 6)) {
        // 11/12: a frase vem do banco (pendencias_posvenda.situacao), a mesma da aba Hoje e da Isabela:
        // "sem comunicação · última geração há N dias", "está no SolarView, mas a geração não chega",
        // "não existe no SolarView", "parada há N dias". Antes, a usina sem internet saía como
        // "parada" e a que está no SolarView sem mandar a geração, como "não existe no SolarView".
        // Sem a frase (banco antigo), vale a conta de antes: `dias` nulo = nunca foi medida (armadilha 5).
        const quanto = u.situacao || (u.nunca_gerou
          ? (u.estado === 'sem dado' ? 'não existe no SolarView' : 'nunca gerou')
          : `parada há ${u.dias} dia${u.dias === 1 ? '' : 's'}`);
        msg += `• ${u.cliente}${tag(u.contrato)} — ${u.usina} ${String(u.kwp).replace('.', ',')} kWp · ${quanto}`;
        // "sem dado" é cadastro a conferir, não usina do cliente: não há o que avisar a ele.
        if (u.avisar_cliente === false) msg += `\n`;
        else msg += u.avisado_ha == null
          ? ` · _cliente ainda não avisado_\n`
          : ` · avisado há ${u.avisado_ha} dia${u.avisado_ha === 1 ? '' : 's'}\n`;
      }
      if (paradas.length > 6) msg += `• ...e mais ${paradas.length - 6}\n`;
      msg += `_Avisado e sem desfecho há dias é o que mais custa caro._\n`;
    }

    if (wifi.length) {
      msg += `\n📶 *${wifi.length} ${wifi.length > 1 ? 'instalações' : 'instalação'} sem o Wi-Fi conferido*\n`;
      for (const w of wifi.slice(0, 8)) msg += `• ${w.cliente}${tag(w.contrato)} — ${w.quando} · ${w.frase}\n`;
      if (wifi.length > 8) msg += `• ...e mais ${wifi.length - 8}\n`;
      msg += `_Vale ligar antes de a equipe sair: sem o Wi-Fi, o inversor não manda a geração._\n`;
    }

    if (mostraInstavel) {
      msg += `\n📶 *${instavel.length} usina${instavel.length > 1 ? 's' : ''} com conexão instável*\n`;
      for (const u of instavel.slice(0, 6)) {
        msg += `• ${u.cliente}${tag(u.contrato)} — ${u.usina} · ${u.quedas} quedas em 14 dias`;
        msg += u.sem_comunicar_agora ? ` · sem comunicar agora\n` : ` · voltou sozinha\n`;
      }
      if (instavel.length > 6) msg += `• ...e mais ${instavel.length - 6}\n`;
      msg += `_Caem e voltam sozinhas, e o cliente não é avisado a cada queda. Vale olhar a internet de lá._\n`;
    }

    if (ind.length) {
      msg += `\n🎁 *${ind.length} ${ind.length > 1 ? 'indicações' : 'indicação'} aguardando retorno*\n`;
      ind.slice(0, 5).forEach((i: any) => {
        msg += `• ${i.cliente}${i.indicado ? ' → ' + i.indicado : ''} (há ${i.horas}h)\n`;
      });
    }

    const outras = resp.filter((r: any) => r.contexto !== 'indicacao');
    if (outras.length) {
      msg += `\n💬 *${outras.length} ${outras.length > 1 ? 'mensagens' : 'mensagem'} sem resposta*\n`;
      outras.slice(0, 6).forEach((r: any) => {
        msg += `• ${r.cliente} — ${CTX[r.contexto] || r.contexto} (há ${r.horas}h)\n`;
      });
      if (outras.length > 6) msg += `• ...e mais ${outras.length - 6}\n`;
    }

    if (ger.length) {
      msg += `\n⚡ *${ger.length} cliente${ger.length > 1 ? 's' : ''} sem geração registrada*\n`;
      msg += `_A devolutiva da conta não pode ser enviada sem isso._\n`;
      ger.slice(0, 5).forEach((g: any) => {
        msg += `• ${g.cliente} (${g.dias} dias de ativo)\n`;
      });
    }

    // O que faltava: promotor que deu 9 ou 10 e não avaliou no Google.
    // Com nome, porque numero sozinho nao diz em quem falar.
    if (google.length) {
      msg += `\n⭐ *${google.length} promotor${google.length > 1 ? 'es' : ''} sem avaliação no Google*\n`;
      google.slice(0, 6).forEach((g: any) => {
        msg += `• ${g.cliente}${tag(g.contrato)} — nota ${g.nota}, respondeu há ${g.dias} dia${g.dias === 1 ? '' : 's'}`;
        msg += g.ja_convidado ? ` (já recebeu o convite)\n` : ` (ainda sem convite)\n`;
      });
      if (google.length > 6) msg += `• ...e mais ${google.length - 6}\n`;
      msg += `_O convite automático sai uma vez só. Daqui em diante é no grupo, na mão._\n`;
    }

    if (brindes.length) {
      msg += `\n🎁 *${brindes.length} brinde${brindes.length > 1 ? 's' : ''} para entregar*\n`;
      brindes.slice(0, 6).forEach((b: any) => {
        msg += `• ${b.cliente}${tag(b.contrato)} — ${NOME_BRINDE[b.brinde] || b.brinde} · ${b.voucher}`;
        msg += b.avaliou ? ` ✅ já avaliou\n` : ` ⏳ ainda não avaliou no Google\n`;
      });
      if (brindes.length > 6) msg += `• ...e mais ${brindes.length - 6}\n`;
    }

    if (semNps.length) {
      msg += `\n📋 *${semNps.length} cliente${semNps.length > 1 ? 's' : ''} sem pesquisa respondida*\n`;
      semNps.slice(0, 6).forEach((s: any) => {
        msg += `• ${s.cliente}${tag(s.contrato)} — ativo há ${s.dias} dias\n`;
      });
      if (semNps.length > 6) msg += `• ...e mais ${semNps.length - 6}\n`;
    }

    if (p.sem_aniversario) msg += `\n🎂 *${p.sem_aniversario}* cliente${p.sem_aniversario > 1 ? 's' : ''} sem data de aniversário\n`;

    msg += `\n📊 https://obras.polarisenergiasolar.com/posvenda.html\n\n*Polaris — Pós-venda* ☀️`;

    const { data: r } = await admin.from('equipe')
      .select('nome, telefone').eq('resp_posvenda', true).eq('ativo', true).maybeSingle();
    if (!r?.telefone) return json({ error: 'Sem responsável pelo pós-venda definido.' }, 500);

    // 03/12: o aviso pode ir para o grupo do pós-venda, com menção (avisar_equipe.ts).
    // Se o grupo falha, vai no privado, como sempre foi.
    const { data: cfgDest } = await admin.from('config').select('chave, valor')
      .in('chave', ['avisos_destino', 'posvenda_grupo_id']);
    const C: Record<string, string> = {};
    (cfgDest || []).forEach((c: any) => { C[c.chave] = c.valor; });

    // Simular nao envia nada: devolve a mensagem exata para conferir antes.
    if (simular) {
      return json({ ok: true, simulado: true, para: r.nome, itens: total,
                    destino: destinoDoAviso(C, 'pendencias'), mensagem: msg });
    }

    const envio = await avisarEquipe({ C, tipo: 'pendencias', texto: msg, privado: r.telefone });

    return json({ ok: true, enviado: envio.ok, para: r.nome, itens: total,
                  destino: envio.destino, canais: envio.canais });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
