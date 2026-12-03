// avisar_equipe.ts — para onde vai cada aviso fixo da equipe (03/12)
//
// O MESMO arquivo está em conferencia-diaria, alerta-pendencias, solarview-vincular e
// regua-resumo. Mudou um, copie para os outros quatro.
//
// Cada aviso tem um tipo: conferencia (7h30), pendencias (8h), vinculo (10h40) e
// regua_resumo (11h). A chave config.avisos_destino diz para onde vai cada um, em pares
// "tipo:destino" separados por vírgula, por exemplo
//   conferencia:grupo,pendencias:grupo,vinculo:grupo,regua_resumo:grupo
// O destino pode ser:
//   grupo   — o grupo do pós-venda (config.posvenda_grupo_id), com menção a quem age;
//   privado — o privado do responsável, como sempre foi (vale para o tipo fora da lista);
//   ambos   — os dois.
// Se o envio ao grupo falha (ou o grupo não está configurado), o aviso vai no privado:
// ninguém fica sem aviso por causa do grupo.
//
// A menção segue a Z-API ("Mencionar membro"): o texto leva "@<número>" e o corpo leva
// "mentioned": ["<número>"], só dígitos, com o 55.

export type Destino = 'grupo' | 'privado' | 'ambos';
export type Envio = { canal: 'grupo' | 'privado'; ok: boolean; reserva?: boolean; erro?: string };

const so = (t: unknown) => String(t ?? '').replace(/\D/g, '');

export function destinoDoAviso(C: Record<string, string>, tipo: string): Destino {
  for (const par of String(C.avisos_destino || '').split(',')) {
    const [t, d] = par.split(':').map((s) => s.trim());
    if (t === tipo && (d === 'grupo' || d === 'privado' || d === 'ambos')) return d;
  }
  return 'privado';
}

export async function avisarEquipe(o: {
  C: Record<string, string>;
  tipo: string;
  texto: string;
  privado: string | null | undefined;   // telefone do privado (o de sempre)
  mencionar?: string | null;            // quem é mencionado no grupo; padrão: o do privado
}): Promise<{ ok: boolean; destino: Destino; canais: Envio[] }> {
  const destino = destinoDoAviso(o.C, o.tipo);
  const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
  const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
  const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
  if (!ZI || !ZT || !ZC) {
    return { ok: false, destino, canais: [{ canal: 'privado', ok: false, erro: 'Z-API não configurada' }] };
  }
  const url = `https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`;
  const manda = async (corpo: Record<string, unknown>): Promise<{ ok: boolean; erro?: string }> => {
    try {
      const r = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
        body: JSON.stringify(corpo),
      });
      const j = await r.json().catch(() => ({}));
      if (r.ok && (j?.messageId || j?.zaapId || j?.id)) return { ok: true };
      return { ok: false, erro: `${r.status} ${JSON.stringify(j).slice(0, 120)}` };
    } catch (e) {
      return { ok: false, erro: String(e).slice(0, 120) };
    }
  };

  const canais: Envio[] = [];
  const grupo = String(o.C.posvenda_grupo_id || '').trim();
  let noGrupo = false;
  if (destino !== 'privado' && grupo) {
    const quem = so(o.mencionar ?? o.privado);
    const corpo: Record<string, unknown> = { phone: grupo, message: quem ? `${o.texto}\n\n@${quem}` : o.texto };
    if (quem) corpo.mentioned = [quem];
    const r = await manda(corpo);
    canais.push({ canal: 'grupo', ok: r.ok, erro: r.erro });
    noGrupo = r.ok;
  }
  if (destino !== 'grupo' || !noGrupo) {
    const fone = so(o.privado);
    if (fone) {
      const r = await manda({ phone: fone, message: o.texto });
      canais.push({ canal: 'privado', ok: r.ok, reserva: destino === 'grupo' ? true : undefined, erro: r.erro });
    } else {
      canais.push({ canal: 'privado', ok: false, erro: 'sem telefone do responsável' });
    }
  }
  return { ok: canais.some((c) => c.ok), destino, canais };
}
