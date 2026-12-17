import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { semSegredo } from './sem_segredo.ts';
import { mandarEnquete } from './enquete.ts';

const NOME_BRINDE: Record<string, string> = {
  copo: 'copo térmico',
  fone: 'fone Bluetooth',
};

// 16/12 (v4; Vitor: "otimizar melhor essa mensagem ... depois que avaliar, me fale aqui no grupo se já
// deu tudo certo com a avaliação, pra gente separar o nosso brinde para você ... sem um texto muito
// longo"): o convite ficou com 4 linhas, o mesmo texto do botão "⭐ Cobrar no grupo" da ficha
// (nps_cobranca_google, migrations/2026-12-16_google_pedido_curto.sql). O cliente que ainda não
// escolheu o brinde diz no grupo qual prefere ("Escolhe no grupo", a resposta do Vitor): sai o link
// da página do brinde, e a equipe registra a escolha na ficha. O nome vem da obra_chamar (o "chamar
// de" ou o primeiro nome, só em residencial e rural); empresa lê "⭐ Pode avaliar a Polaris no Google?".
// Antes: "💚 *Welton, 30 segundos e você ajuda uma família daqui.*", um parágrafo sobre confiança, o
// link, o brinde e o link da página do brinde.
//
// 16/12 (v5, à noite; Vitor: "a parte do brinde poderíamos fazer por enquete fone ou copo. E sempre perguntar pro
// cliente se ele já avaliou no Google para liberar o brinde"): o texto e a enquete vêm do banco
// (nps_convite_google_texto). Com config.enquete_brinde_ativa = 1, o pedido diz "vote na enquete aqui embaixo" e, logo
// depois, vai a enquete da situação do cliente (enquete_brinde_spec: "já avaliei · fone", "já avaliei · copo" ou "ainda
// não avaliei"), com o id guardado (enquete.ts). O pedido que veio do botão "⭐ Cobrar no grupo" da ficha
// (nps.google_agendado_por) fica com a origem 'cobranca'. Se o banco não responder, sai o texto daqui, sem enquete (o
// de antes, que é também o da enquete desligada). O textoConvite abaixo ficou só para isso.
function textoConvite(nome: string | null, link: string, brinde: string | null, entregue: boolean): string {
  const linha = entregue ? 'Depois de avaliar, avise aqui no grupo. 🙏'
    : brinde ? `Depois de avaliar, avise aqui no grupo que a gente separa seu ${brinde}. 🎁`
    : 'Depois de avaliar, avise aqui no grupo e diga qual brinde prefere, fone Bluetooth ou copo térmico, que a gente separa para você. 🎁';
  return `⭐ ${nome ? nome + ', pode' : 'Pode'} avaliar a Polaris no Google? Leva 30 segundos:\n${link}\n\n`
    + `${linha}\n\n*Equipe Polaris Energia Solar* ☀️`;
}

// 12/12: a resposta passa pela semSegredo (sem_segredo.ts): o erro de rede da Z-API traz o token na URL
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

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ erro: 'z-api nao configurada' }, 500);

    const linkGoogle = C.google_review_url || 'https://g.page/r/CUf-E27VPrELEBM/review';

    const { data: fila } = await admin.from('nps')
      .select('id, obra_id, brinde, entregue_em, google_agendado_por, obras!inner(whatsapp_grupo_id)')
      .not('google_agendado_para', 'is', null)
      .lte('google_agendado_para', new Date().toISOString())
      .is('avaliou_google_em', null)
      .limit(10);

    if (!fila || !fila.length) return json({ ok: true, enviados: 0 });

    let enviados = 0;
    const enquetes: unknown[] = [];
    for (const n of fila as any[]) {
      const o = n.obras;
      // marca ANTES de enviar: se falhar no meio, nao repete
      await admin.from('nps').update({
        google_agendado_para: null,
        lembrete_google_em: new Date().toISOString(),
      }).eq('id', n.id);

      if (!o?.whatsapp_grupo_id) continue;
      // v5: o texto e a enquete do banco; sem resposta dele, o texto daqui, sem enquete
      let msg: string | null = null;
      let spec: any = null;
      const { data: cv, error: eCv } = await admin.rpc('nps_convite_google_texto', { p_obra: n.obra_id });
      if (!eCv && cv && typeof cv.texto === 'string' && cv.texto.trim()) {
        msg = cv.texto;
        if (cv.enquete && Array.isArray(cv.enquete.opcoes) && cv.enquete.opcoes.length) spec = cv.enquete;
      } else {
        // sem o nome (empresa, ou a leitura falhou), o texto sai sem nome: nunca "Olá, IGREJA"
        const { data: chamar } = await admin.rpc('obra_chamar', { p_obra: n.obra_id });
        const nome = typeof chamar === 'string' && chamar.trim() ? chamar.trim() : null;
        msg = textoConvite(nome, linkGoogle, NOME_BRINDE[n.brinde] || null, !!n.entregue_em);
      }

      const r = await fetch(`https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`, {
        method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
        body: JSON.stringify({ phone: o.whatsapp_grupo_id, message: msg })
      });
      if (r.ok) {
        enviados++;
        // a enquete, embaixo do pedido (enquete.ts): só se o pedido saiu
        if (spec) {
          const e = await mandarEnquete({
            admin, z: { ZI, ZT, ZC }, obraId: n.obra_id, grupo: o.whatsapp_grupo_id, spec,
            origem: n.google_agendado_por ? 'cobranca' : 'convite',
          });
          enquetes.push({ obra_id: n.obra_id, ...e });
        }
      }
      await new Promise((res) => setTimeout(res, 1000));
    }
    return json({ ok: true, enviados, total: fila.length, enquetes });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
