// montar.ts — o texto das pendências das 8h no grupo do pós-venda (16/12)
//
// Pedido do Vitor (16/12): "quando tem vários clientes e a gente clica ali em mais, não consigo ver
// todos os clientes". Até a v14, cada seção parava em 5 a 8 nomes e escrevia "...e mais 3": na de
// 16/12 ficaram de fora 3 usinas, 4 promotores, 3 brindes e 4 pesquisas, e a mensagem tinha
// 56 linhas, quase todas iguais às do dia anterior. Agora:
//   * todo cliente aparece: nenhuma seção corta a lista;
//   * a mensagem do dia traz só o que pede ação hoje: a instalação sem o Wi-Fi conferido, a usina
//     sem internet ou parada, a indicação sem retorno e o cliente sem geração registrada;
//   * o que quase não muda de um dia para o outro (usina sem dado, conexão instável, Google,
//     brinde, pesquisa e aniversário) vem completo uma vez por semana, numa mensagem só dela, no
//     primeiro dia útil da semana. Nos outros dias, uma linha com as contas;
//   * o nome é curto (as duas primeiras palavras, sem "de"/"da"), com o contrato, e sem o kWp.
// Só monta o texto; quem manda é o index.ts. Sem nada para dizer, devolve null.

const NOME_BRINDE: Record<string, string> = { copo: 'copo térmico', fone: 'fone Bluetooth' };
const CTX: Record<string, string> = {
  indicacao: '🎁 indicação', iptu: '🏛️ IPTU', tecnico: '🔧 técnico',
  conta: '📄 conta de luz', reclamacao: '😠 reclamação', elogio: '💚 elogio',
  sair: '🚪 pediu para sair', agendamento: '📅 agendamento', geral: '💬 mensagem',
};
const PARTICULAS = new Set(['de', 'da', 'das', 'do', 'dos', 'e']);
const DIAS_SEMANA = ['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'];
export const LINK_HOJE = 'https://obras.polarisenergiasolar.com/posvenda.html';

// "LUCINEI BOMFIM DOS SANTOS" -> "Lucinei Bomfim"; "Patrick Weslley e Bruna" -> "Patrick Weslley".
// Só ajeita a caixa do nome que veio todo em maiúsculas.
export function nomeCurto(s: unknown): string {
  const out: string[] = [];
  for (const w of String(s ?? '').trim().split(/\s+/).filter(Boolean)) {
    if (out.length && PARTICULAS.has(w.toLowerCase())) continue;
    out.push(w);
    if (out.length === 2) break;
  }
  const t = out.join(' ');
  if (t && t === t.toLocaleUpperCase('pt-BR') && /\p{Lu}/u.test(t)) {
    return t.toLocaleLowerCase('pt-BR').replace(/(^|\s)(\p{L})/gu, (_m, a: string, b: string) => a + b.toLocaleUpperCase('pt-BR'));
  }
  return t;
}

// "#4791" quando tem contrato; obra de manutenção não tem, e "#null" seria pior que nada
const tag = (c: unknown) => (c ? ` #${c}` : '');
const dias = (n: unknown) => `${n} dia${Number(n) === 1 ? '' : 's'}`;
const plural = (n: number, um: string, varios: string) => `${n} ${n === 1 ? um : varios}`;
const cliente = (x: any) => `${nomeCurto(x.cliente)}${tag(x.contrato)}`;

// "quarta, 16/12" no dia de Brasília
export function diaBR(agora: Date = new Date()): string {
  const d = new Date(agora.getTime() - 3 * 3600000);
  const dd = String(d.getUTCDate()).padStart(2, '0');
  const mm = String(d.getUTCMonth() + 1).padStart(2, '0');
  return `${DIAS_SEMANA[d.getUTCDay()]}, ${dd}/${mm}`;
}

// o que a régua já fez pela usina sem internet: a contagem vem do banco (pendencias_posvenda)
function avisos(u: any, maxAvisos: number): string {
  if (u.avisar_cliente === false) return '';
  const n = Number(u.avisos_enviados || 0);
  if (u.avisado_ha == null) return ' · _cliente ainda não avisado_';
  if (n <= 0) return ` · avisado há ${dias(u.avisado_ha)}`;
  const base = n === 1 ? ` · 1 aviso, há ${dias(u.avisado_ha)}` : ` · ${n} avisos, o último há ${dias(u.avisado_ha)}`;
  // depois do último aviso automático, quem liga é a equipe (usina_reconexao_max)
  return maxAvisos > 0 && n >= maxAvisos ? `${base} · ligar para o cliente` : base;
}

// "sem comunicação · última geração há 34 dias" -> "última geração há 34 dias" (a seção já diz)
function semPrefixo(situacao: unknown, prefixo: string): string {
  const s = String(situacao ?? '').trim();
  return s.toLowerCase().startsWith(prefixo) ? s.slice(prefixo.length).replace(/^\s*·\s*/, '') : s;
}

export type Pendencias = {
  diaria: string | null;   // o que pede ação hoje
  semanal: string | null;  // as listas lentas, completas
  contas: Record<string, number>;
};

export function montarPendencias(p: any, o: { semanal: boolean; maxAvisos?: number; agora?: Date }): Pendencias {
  const maxAvisos = o.maxAvisos ?? 3;
  const wifi = p.wifi || [];
  const usinas = p.usinas_paradas || [];
  const ind = p.indicacoes_pendentes || [];
  const resp = (p.respostas || []).filter((r: any) => r.contexto !== 'indicacao');
  const ger = p.geracao_faltando || [];
  const google = p.google_lista || [];
  const brindes = p.brindes_lista || [];
  const semNps = p.sem_nps_lista || [];
  const instavel = p.conexao_instavel || [];
  const aniv = Number(p.sem_aniversario || 0);

  // usina sem dado é cadastro a conferir (não há o que avisar ao cliente): vai na lista da semana
  const semInternet = usinas.filter((u: any) => u.estado === 'sem comunicação');
  const semDado = usinas.filter((u: any) => u.estado === 'sem dado');
  const outras = usinas.filter((u: any) => u.estado !== 'sem comunicação' && u.estado !== 'sem dado');

  const contas = {
    wifi: wifi.length, sem_internet: semInternet.length, paradas: outras.length, indicacoes: ind.length,
    respostas: resp.length, geracao: ger.length, sem_dado: semDado.length, instavel: instavel.length,
    google: google.length, brindes: brindes.length, sem_nps: semNps.length, aniversario: aniv,
  };

  // ---------- a mensagem do dia ----------
  const d: string[] = [];
  if (wifi.length) {
    d.push(`📶 *${plural(wifi.length, 'instalação', 'instalações')} sem o Wi-Fi conferido* (ligar antes de a equipe sair)`);
    for (const w of wifi) d.push(`• ${cliente(w)} · ${w.quando} · ${w.frase}`);
    d.push('');
  }
  if (semInternet.length) {
    d.push(`🛑 *${plural(semInternet.length, 'usina sem internet', 'usinas sem internet')}*`);
    for (const u of semInternet) {
      d.push(`• ${cliente(u)} (${u.usina}) · ${semPrefixo(u.situacao, 'sem comunicação')}${avisos(u, maxAvisos)}`);
    }
    d.push('');
  }
  if (outras.length) {
    d.push(`⚠️ *${plural(outras.length, 'usina parada', 'usinas paradas')}* (comunicando e sem gerar)`);
    for (const u of outras) d.push(`• ${cliente(u)} (${u.usina}) · ${u.situacao || u.estado}${avisos(u, maxAvisos)}`);
    d.push('');
  }
  if (ind.length) {
    d.push(`🎁 *${plural(ind.length, 'indicação aguardando retorno', 'indicações aguardando retorno')}*`);
    for (const i of ind) d.push(`• ${nomeCurto(i.cliente)}${i.indicado ? ' → ' + i.indicado : ''} · há ${i.horas}h`);
    d.push('');
  }
  if (resp.length) {
    d.push(`💬 *${plural(resp.length, 'mensagem sem resposta', 'mensagens sem resposta')}*`);
    for (const r of resp) d.push(`• ${nomeCurto(r.cliente)} · ${CTX[r.contexto] || r.contexto} · há ${r.horas}h`);
    d.push('');
  }
  if (ger.length) {
    d.push(`⚡ *${plural(ger.length, 'cliente sem geração registrada', 'clientes sem geração registrada')}* (sem isso, a devolutiva da conta não sai)`);
    for (const g of ger) d.push(`• ${nomeCurto(g.cliente)} · ativo há ${dias(g.dias)}`);
    d.push('');
  }

  const lentas: string[] = [];
  if (semDado.length) lentas.push(plural(semDado.length, 'usina sem dado', 'usinas sem dado'));
  if (instavel.length) lentas.push(plural(instavel.length, 'usina instável', 'usinas instáveis'));
  if (google.length) lentas.push(`${google.length} sem Google`);
  if (brindes.length) lentas.push(plural(brindes.length, 'brinde', 'brindes'));
  if (semNps.length) lentas.push(`${semNps.length} sem pesquisa`);
  if (aniv) lentas.push(`${aniv} sem aniversário`);

  let diaria: string | null = null;
  if (d.length) {
    const corpo = d.join('\n').trim();
    let fim = '';
    if (lentas.length) {
      fim = o.semanal
        ? `\n\n📌 A lista da semana vem logo abaixo.`
        : `\n\n📌 Na segunda vem a lista completa de: ${lentas.join(' · ')}. Sempre na aba Hoje: ${LINK_HOJE}`;
    }
    diaria = `☀️ *Bom dia! Pendências de hoje (${diaBR(o.agora)})*\n\n${corpo}${fim}`;
  }

  // ---------- a lista da semana ----------
  let semanal: string | null = null;
  if (o.semanal && lentas.length) {
    const s: string[] = [];
    if (semDado.length) {
      s.push(`🔌 *${plural(semDado.length, 'usina sem dado', 'usinas sem dado')}* (cadastro a conferir, nada a avisar ao cliente)`);
      for (const u of semDado) s.push(`• ${cliente(u)} (${u.usina}) · ${u.situacao || 'sem dado'}`);
      s.push('');
    }
    if (instavel.length) {
      s.push(`📶 *${plural(instavel.length, 'usina com conexão instável', 'usinas com conexão instável')}* (caem e voltam sozinhas; vale olhar a internet de lá)`);
      for (const u of instavel) {
        s.push(`• ${cliente(u)} (${u.usina}) · ${u.quedas} quedas em 14 dias · ${u.sem_comunicar_agora ? 'sem comunicar agora' : 'voltou sozinha'}`);
      }
      s.push('');
    }
    if (google.length) {
      s.push(`⭐ *${plural(google.length, 'promotor sem avaliação no Google', 'promotores sem avaliação no Google')}* (nota 9 ou 10; o convite automático sai uma vez só, daqui em diante é no grupo, na mão)`);
      for (const g of google) {
        s.push(`• ${cliente(g)} · respondeu há ${dias(g.dias)}${Number(g.nota) !== 10 ? ` · nota ${g.nota}` : ''}${g.ja_convidado ? '' : ' · ainda sem o convite'}`);
      }
      s.push('');
    }
    if (brindes.length) {
      s.push(`🎁 *${plural(brindes.length, 'brinde para entregar', 'brindes para entregar')}*`);
      for (const b of brindes) {
        s.push(`• ${cliente(b)} · ${NOME_BRINDE[b.brinde] || b.brinde} · ${b.voucher}${b.avaliou ? ' · já avaliou no Google' : ''}`);
      }
      s.push('');
    }
    if (semNps.length) {
      s.push(`📋 *${plural(semNps.length, 'cliente sem pesquisa respondida', 'clientes sem pesquisa respondida')}*`);
      for (const n of semNps) s.push(`• ${cliente(n)} · ativo há ${dias(n.dias)}`);
      s.push('');
    }
    if (aniv) s.push(`🎂 *${plural(aniv, 'cliente sem data de aniversário', 'clientes sem data de aniversário')}* (cadastre na ficha, aba Clientes)`);
    semanal = `🗓️ *Lista da semana do pós-venda (${diaBR(o.agora)})*\n\n${s.join('\n').trim()}\n\n${LINK_HOJE}`;
  }

  return { diaria, semanal, contas };
}
