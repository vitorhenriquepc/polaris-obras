// enquete.ts — a enquete do brinde e do Google, logo depois do pedido (16/12)
//
// O MESMO arquivo está na nps-google-fila e na nps-lembretes: mudou um, copie para o outro.
//
// Manda a enquete pela Z-API (send-poll, que só funciona em grupo) e guarda o id que ela devolve (enquete_registrar).
// É esse id que volta em cada voto (pollVote.pollMessageId), e é por ele que o webhook (v22) acha a enquete: visto em
// 16/12 no grupo do pós-venda, o id devolvido pelo send-poll é o da cópia e o dos votos. Se a Z-API recusa a enquete
// duas vezes, vai uma linha dizendo como responder no grupo (textoSemEnquete): o pedido que já saiu diz "vote na enquete
// aqui embaixo".

export type Spec = { tipo: string; pergunta: string; opcoes: { nome: string; valor: string }[] };
export type ZApi = { ZI: string; ZT: string; ZC: string };

const ASSINATURA = '\n\n*Equipe Polaris Energia Solar* ☀️';
const espera = (ms: number) => new Promise((res) => setTimeout(res, ms));

// a linha que vai no lugar da enquete que não saiu
export function textoSemEnquete(tipo: string): string {
  if (tipo === 'google') return 'Se a enquete não abrir aí, é só avisar aqui no grupo quando avaliar. 🙏' + ASSINATURA;
  if (tipo === 'brinde') {
    return 'Se a enquete não abrir aí, é só responder aqui qual brinde prefere, fone Bluetooth ou copo térmico. 🎁' + ASSINATURA;
  }
  return 'Se a enquete não abrir aí, é só avisar aqui no grupo quando avaliar e dizer qual brinde prefere, fone Bluetooth ou '
    + 'copo térmico. 🎁' + ASSINATURA;
}

// o id da mensagem que a Z-API aceitou, ou nulo
async function zapi(z: ZApi, rota: string, corpo: Record<string, unknown>): Promise<string | null> {
  try {
    const r = await fetch(`https://api.z-api.io/instances/${z.ZI}/token/${z.ZT}/${rota}`, {
      method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': z.ZC }, body: JSON.stringify(corpo),
    });
    const j = await r.json().catch(() => ({}));
    return r.ok ? (j?.messageId || j?.id || null) : null;
  } catch (_) {
    return null;
  }
}

export async function mandarEnquete(o: {
  admin: any;
  z: ZApi;
  obraId: string;
  grupo: string;
  spec: Spec;
  origem: string;      // convite (automático), cobranca (botão da ficha), lembrete_brinde
  antesMs?: number;    // a espera depois do pedido, para a enquete chegar embaixo dele
}): Promise<{ ok: boolean; tipo: string; msg_id: string | null; enquete_id: number | null; sem_enquete?: boolean; erro?: string }> {
  const corpo = {
    phone: o.grupo, message: o.spec.pergunta, poll: o.spec.opcoes.map((x) => ({ name: x.nome })), pollMaxOptions: 1,
  };
  await espera(o.antesMs ?? 1500);
  let id = await zapi(o.z, 'send-poll', corpo);
  if (!id) {
    await espera(2000);
    id = await zapi(o.z, 'send-poll', corpo);
  }
  if (!id) {
    const r = await zapi(o.z, 'send-text', { phone: o.grupo, message: textoSemEnquete(o.spec.tipo) });
    return { ok: false, tipo: o.spec.tipo, msg_id: null, enquete_id: null, sem_enquete: !!r, erro: 'a Z-API recusou a enquete' };
  }
  const reg = {
    obra_id: o.obraId, grupo_id: o.grupo, tipo: o.spec.tipo, pergunta: o.spec.pergunta, opcoes: o.spec.opcoes,
    origem: o.origem, zapi_message_id: id,
  };
  let { data, error } = await o.admin.rpc('enquete_registrar', { p: reg });
  if (error) ({ data, error } = await o.admin.rpc('enquete_registrar', { p: reg }));
  return {
    ok: !error, tipo: o.spec.tipo, msg_id: id, enquete_id: typeof data === 'number' ? data : null,
    erro: error ? 'a enquete saiu, mas não foi guardada: ' + String(error.message || error) : undefined,
  };
}
