import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { avisarEquipe } from './avisar_equipe.ts';

const SISTEMA = `Você lê mensagens que clientes de uma empresa de energia solar (Polaris, interior de São Paulo) mandam no grupo de WhatsApp da obra, LOGO DEPOIS de a empresa pedir uma nota de 0 a 10 sobre o serviço.

Sua tarefa: descobrir se a mensagem contém a NOTA e se o cliente está elogiando ou reclamando.

REGRAS DURAS:
- "tem_nota" só é true se o cliente disser explicitamente uma nota de 0 a 10 sobre o serviço da Polaris. Pode ser algarismo ("10", "nota 9") ou por extenso ("dez", "nove").
- Números que NÃO são nota: valores em reais, parcelas, horários, quantidades de telhas ou módulos, endereços, números de protocolo, datas. Exemplos que NÃO são nota: "Restante ficou 8.000", "Apartir das 7:00 hs", "3 cartório", "71.000 36x 2.707,61".
- Elogio sem número NÃO é nota. "Estão de parabéns, empresa de excelência" → tem_nota false, tipo elogio.
- Se o cliente dá a nota e junto aponta um problema, tipo = "misto" e descreva em "reclamacao". Exemplo: "Só não pude dar 10 pela quantidade de telhas quebradas: 50 telhas. Por isso dei 9" → nota 9, tipo misto, reclamacao "50 telhas quebradas".
- Mensagem de logística ou combinação ("ok", "já está ligado", "acabaram de trocar o relógio") → tipo neutro, tem_nota false.
- Dúvida técnica sem nota → tipo neutro, tem_nota false.
- Se ficar em dúvida, baixe a confiança. É melhor não registrar do que registrar errado.

tipo: "elogio" (satisfeito, sem ressalva) | "misto" (satisfeito mas com ressalva) | "reclamacao" (insatisfeito) | "neutro"

Responda APENAS com JSON, sem markdown:
{"tem_nota":true/false,"nota":0-10 ou null,"tipo":"...","reclamacao":"..." ou null,"resumo":"até 8 palavras","confianca":0-10}`;

function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { 'Content-Type': 'application/json' } });
}

// Nota abaixo de 9 ou ressalva: quem fica sabendo é a pós-venda (resp_posvenda), no
// privado. Até 02/12 este aviso ia para o notificar-grupo com os campos errados
// ({obra_id, titulo, texto} em vez de {grupo_id, message}) e sem login de usuário:
// nunca chegou a ninguém, e o erro era engolido. E pelo formulário (nps.html) não havia
// aviso nenhum: a DOLORES (4914) deu 8 em 24/11, com uma reclamação de venda, e a
// equipe não soube. O formulário chega aqui pelo gatilho trg_nps_nota_baixa
// ({avisar_nps: obra}).
// 07/12: o aviso (nota baixa, ressalva e resposta para conferir) pode ir para o grupo do
// pós-venda, com menção (avisar_equipe.ts, avisos_destino `nps`). Fora da lista, vai no
// privado, como sempre foi; se o grupo falha, também.
async function avisarPosvenda(admin: any, C: Record<string, string>, msg: string): Promise<boolean> {
  const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
  const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
  const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
  const { data: resp } = await admin.from('equipe').select('telefone')
    .eq('resp_posvenda', true).eq('ativo', true).maybeSingle();
  if (!ZI || !ZT || !ZC || !resp?.telefone) return false;
  const r = await avisarEquipe({ C, tipo: 'nps', texto: msg, privado: resp.telefone });
  return r.ok;
}

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));

    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });

    if ((body.token || '') !== C.cron_token) return json({ erro: 'nao autorizado' }, 403);

    // ---- nota baixa que entrou pelo formulário (gatilho trg_nps_nota_baixa) ----
    if (body.avisar_nps) {
      const { data: n } = await admin.from('nps').select('nota,comentario,origem').eq('obra_id', body.avisar_nps).maybeSingle();
      const { data: ob } = await admin.from('obras').select('cliente,contrato').eq('id', body.avisar_nps).maybeSingle();
      if (!n || !ob || n.nota == null || n.nota >= 9) return json({ acao: 'nada', motivo: 'sem nota abaixo de 9' });
      const com = String(n.comentario || '').trim();
      const msg = `😕 *Pesquisa com nota ${n.nota} — ${ob.cliente}*${ob.contrato ? ' #' + ob.contrato : ''}\n\n`
        + (com ? `Pelo formulário: "${com.length > 400 ? com.slice(0, 400) + '…' : com}"\n\n` : 'Pelo formulário, sem comentário.\n\n')
        + `_O formulário não responde nada ao cliente: alguém da equipe precisa entrar em contato._`;
      if (body.simular === true) return json({ acao: 'avisar_equipe', simular: true, mensagem: msg });
      return json({ acao: 'avisar_equipe', avisou: await avisarPosvenda(admin, C, msg) });
    }

    const obraId: string = body.obra_id;
    const texto: string = (body.texto || '').trim();
    const simular: boolean = body.simular === true;
    if (!obraId || !texto) return json({ erro: 'faltam dados' }, 400);

    // ---- lê a mensagem ----
    const r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-api-key': C.anthropic_key, 'anthropic-version': '2023-06-01' },
      body: JSON.stringify({ model: 'claude-haiku-4-5-20251001', max_tokens: 300, system: SISTEMA, messages: [{ role: 'user', content: texto }] })
    });
    if (!r.ok) return json({ acao: 'nada', motivo: 'ia indisponivel' });
    const d = await r.json();
    const bruto = (d.content || []).filter((c: any) => c.type === 'text').map((c: any) => c.text).join('');
    let p: any;
    try { p = JSON.parse(bruto.replace(/```json|```/g, '').trim()); }
    catch (_) { return json({ acao: 'nada', motivo: 'json invalido' }); }

    // Nota incerta (05/12, correção 1 da revisão de 02/12): nada é registrado e nada é
    // respondido ao cliente, como antes, mas a pós-venda fica sabendo, para registrar à mão
    // se for a nota. Até aqui a função devolvia "avisar_equipe" e não avisava ninguém. E a
    // resposta indecisa nem chegava aí: "9 ou 10 sei la" a IA lê como "sem nota" com
    // confiança 3 (ensaio de 05/12). Por isso conta também o texto com número que a IA leu
    // sem segurança. Com confiança alta, "ok", "8.000 de entrada" e "obrigado" seguem calados.
    const mencionaNumero = /(^|[^\d])(10|[0-9])([^\d]|$)|\b(zero|dois|duas|tr[eê]s|quatro|cinco|seis|sete|oito|nove|dez)\b/i.test(texto);
    const incerta = (p.confianca ?? 0) < 7 && (p.tem_nota && p.nota != null ? true : mencionaNumero);
    if (!incerta && (!p.tem_nota || p.nota == null)) return json({ acao: 'nada', motivo: 'sem nota', leitura: p });
    if (incerta) {
      const { data: jaTem } = await admin.from('nps').select('id').eq('obra_id', obraId).maybeSingle();
      if (jaTem) return json({ acao: 'nada', motivo: 'ja tinha nota', leitura: p });
      const { data: ob } = await admin.from('obras').select('cliente,contrato').eq('id', obraId).maybeSingle();
      const msg = `🤔 *Resposta da pesquisa para conferir — ${ob?.cliente || 'cliente'}*${ob?.contrato ? ' #' + ob.contrato : ''}\n\n`
        + `O que escreveu: "${texto.length > 300 ? texto.slice(0, 300) + '…' : texto}"\n\n`
        + (p.tem_nota && p.nota != null
            ? `A IA achou que pode ser a nota ${p.nota}, mas sem segurança.`
            : 'A IA não teve certeza se isso é a nota.')
        + ` Nada foi registrado e nada foi respondido ao cliente.\n\n`
        + `_Se for a nota, registre na ficha do cliente, no Pós-venda: "➕ Registrar resposta que veio por fora"._`;
      if (simular) return json({ acao: 'avisar_equipe', motivo: 'confianca baixa', simular: true, mensagem: msg, leitura: p });
      let avisou = false;
      try { avisou = await avisarPosvenda(admin, C, msg); } catch (_) { /* nao bloqueia */ }
      return json({ acao: 'avisar_equipe', motivo: 'confianca baixa', avisou, leitura: p });
    }

    // Decisão do Vitor (17/09): SER PROMOTOR JÁ LIBERA o convite do Google.
    // Antes exigia `nota >= 9 && elogio limpo`, e nota 10 com qualquer ressalva
    // junto ficava sem convite para sempre — o convite automático sai uma vez só.
    // As duas coisas agora são independentes: a ressalva continua acionando a
    // equipe, e deixou de calar o convite.
    const semRessalva = p.tipo === 'elogio';
    const pedeGoogle = p.nota >= 9;
    const avisaEquipe = !semRessalva || p.nota < 9;

    if (simular) return json({ acao: 'registrar', pede_google: pedeGoogle, avisa_equipe: avisaEquipe, leitura: p });

    // ---- não registra duas vezes ----
    const { data: existe } = await admin.from('nps').select('id').eq('obra_id', obraId).maybeSingle();
    if (existe) return json({ acao: 'nada', motivo: 'ja tinha nota' });

    const { data: obra } = await admin.from('obras')
      .select('id,cliente,contrato,whatsapp_grupo_id').eq('id', obraId).maybeSingle();
    if (!obra) return json({ erro: 'obra nao encontrada' }, 404);

    // ---- agenda o Google respeitando o horário ----
    const atraso = parseInt(C.google_atraso_minutos || '3', 10);
    const hMin = parseInt(C.google_hora_minima || '9', 10);
    const hMax = parseInt(C.google_hora_maxima || '21', 10);
    let quando: Date | null = null;
    if (pedeGoogle) {
      quando = new Date(Date.now() + atraso * 60000);
      const local = new Date(quando.getTime() - 3 * 3600000); // horário de Brasília
      const h = local.getUTCHours();
      if (h >= hMax) { local.setUTCDate(local.getUTCDate() + 1); local.setUTCHours(hMin, 5, 0, 0); quando = new Date(local.getTime() + 3 * 3600000); }
      else if (h < hMin) { local.setUTCHours(hMin, 5, 0, 0); quando = new Date(local.getTime() + 3 * 3600000); }
    }

    await admin.from('nps').insert({
      obra_id: obraId, nota: p.nota,
      comentario: texto.slice(0, 500),
      origem: 'whatsapp',
      agradecido_em: new Date().toISOString(),
      google_agendado_para: quando ? quando.toISOString() : null,
    });

    // ---- agradece na hora ----
    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    const primeiro = String(obra.cliente || '').split(' ')[0];
    let enviado = false;

    // O agradecimento continua seguindo a RESSALVA, não o convite: quem apontou
    // algo recebe "obrigado pela sinceridade", não a comemoração.
    if (ZI && ZT && ZC && obra.whatsapp_grupo_id) {
      const msg = semRessalva && p.nota >= 9
        ? `💚 *${primeiro}, nota ${p.nota}! Muito obrigado.*\n\nVou levar isso para a equipe que trabalhou na sua obra — eles vão ficar felizes. 🙏`
        : `💚 *${primeiro}, obrigado pela sinceridade.*\n\nAnotei sua nota ${p.nota} e o que você apontou. Vou passar para a equipe e alguém te procura por aqui. 🙏`;
      const rr = await fetch(`https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`, {
        method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
        body: JSON.stringify({ phone: obra.whatsapp_grupo_id, message: msg })
      });
      enviado = rr.ok;
    }

    // ---- avisa a pós-venda quando tem ressalva ou nota baixa ----
    // (o cliente acabou de ler "alguém te procura por aqui": tem de haver quem procure)
    let avisou = false;
    if (avisaEquipe) {
      try {
        avisou = await avisarPosvenda(admin, C,
          `😕 *Pesquisa com ${p.nota < 9 ? 'nota ' + p.nota : 'ressalva'} — ${obra.cliente}*${obra.contrato ? ' #' + obra.contrato : ''}\n\n`
          + `Nota ${p.nota}${p.reclamacao ? ': ' + p.reclamacao : (p.resumo ? ' (' + p.resumo + ')' : '')}\n`
          + `O que escreveu: "${texto.length > 300 ? texto.slice(0, 300) + '…' : texto}"\n\n`
          + `_No grupo, a resposta automática foi: "Anotei sua nota e o que você apontou. Vou passar para a equipe e alguém te procura por aqui." Responda por lá._`);
      } catch (_) { /* nao bloqueia */ }
    }

    return json({ ok: true, nota: p.nota, tipo: p.tipo, agradecido: enviado,
                  avisou_equipe: avisou,
                  google_para: quando ? quando.toISOString() : null });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
