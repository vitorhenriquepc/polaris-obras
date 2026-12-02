import { createClient } from '@supabase/supabase-js';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
}

const TRIVIAIS = ['ok', 'okay', 'blz', 'beleza', 'obrigado', 'obrigada', 'obg', 'vlw', 'valeu',
  'bom dia', 'boa tarde', 'boa noite', 'oi', 'ola', 'ta bom', 'tá bom',
  'perfeito', 'show', 'top', 'joia', 'jóia', '👍', '🙏', '❤️', '😊'];
const ASSINATURA = 'equipe polaris energia solar';

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const url = new URL(req.url);
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    const { data: tk } = await admin.from('config').select('valor').eq('chave', 'webhook_token').maybeSingle();
    if (!tk || url.searchParams.get('t') !== tk.valor) return json({ error: 'Não autorizado.' }, 403);

    const body = await req.json().catch(() => ({}));
    const grupo: string = body.phone || body.chatId || body.groupId || '';
    if (!grupo || !grupo.includes('-group')) return json({ ok: true, ignorado: 'não é grupo' });

    const { data: obra } = await admin.from('obras')
      .select('id, cliente, vendedor_id, iptu_avisado_em, iptu_respondido_em, optin_pedido_em, optin_em, optout_em, aceite_em, aceite_pedido_em')
      .eq('whatsapp_grupo_id', grupo).maybeSingle();
    if (!obra) return json({ ok: true, ignorado: 'grupo interno' });

    let texto = '';
    let tipo = 'texto';
    if (body.text?.message) texto = body.text.message;
    else if (typeof body.text === 'string') texto = body.text;
    else if (body.message?.text) texto = body.message.text;
    else if (body.image) { tipo = 'imagem'; texto = body.image.caption || '[imagem]'; }
    else if (body.document) { tipo = 'documento'; texto = body.document.caption || '[documento]'; }
    else if (body.audio) { tipo = 'audio'; texto = '[áudio]'; }
    else if (body.video) { tipo = 'video'; texto = body.video.caption || '[vídeo]'; }

    const limpo = texto.trim();
    const remetenteFone = body.participantPhone || body.senderPhone || null;
    const remetenteNome = body.senderName || body.participantName || body.chatName || null;

    // ===== Mensagem da nossa equipe? =====
    let daEquipe = false;
    let quemRespondeu: string | null = null;
    if (body.fromMe === true) { daEquipe = true; quemRespondeu = 'Sistema/Polaris'; }
    if (!daEquipe && remetenteFone) {
      const { data: membro } = await admin.rpc('equipe_por_fone', { p_fone: remetenteFone });
      if (membro?.id) { daEquipe = true; quemRespondeu = membro.nome; }
    }

    if (daEquipe) {
      const automatica = limpo.toLowerCase().includes(ASSINATURA);
      await admin.from('mensagens_recebidas').insert({
        obra_id: obra.id, grupo_id: grupo, remetente_nome: quemRespondeu,
        remetente_fone: remetenteFone, texto: limpo.slice(0, 2000), tipo,
        contexto: automatica ? 'automatica' : 'resposta_equipe',
        da_equipe: true, lida_em: new Date().toISOString(), metodo: 'equipe',
      });
      let tratadas = 0;
      if (!automatica) {
        const { data: n } = await admin.rpc('tratar_por_resposta', {
          p_obra: obra.id, p_quem: quemRespondeu, p_ate: new Date().toISOString(),
        });
        tratadas = n || 0;
      }
      return json({ ok: true, da_equipe: true, por: quemRespondeu, tratadas });
    }

    // ===== Resposta ao pedido de autorização (prioridade) =====
    if (obra.optin_pedido_em && !obra.optin_em && !obra.optout_em) {
      const { data: res } = await admin.rpc('processar_resposta_optin', { p_obra: obra.id, p_texto: limpo });
      if (res?.acao === 'autorizado' || res?.acao === 'recusado') {
        await admin.from('mensagens_recebidas').insert({
          obra_id: obra.id, grupo_id: grupo, remetente_nome: remetenteNome,
          remetente_fone: remetenteFone, texto: limpo.slice(0, 2000), tipo,
          contexto: res.acao === 'autorizado' ? 'autorizacao' : 'sair',
          confianca: 9, metodo: 'optin', da_equipe: false,
          lida_em: new Date().toISOString(),
        });
        return json({ ok: true, optin: res.acao });
      }
    }

    // ===== Confirmação do relatório (o "OK" vale como aceite) =====
    // Precisa vir antes da classificação: "ok" é tratado como trivial e se perderia.
    if (obra.aceite_pedido_em && !obra.aceite_em && limpo) {
      const { data: m0, error: e0 } = await admin.from('mensagens_recebidas').insert({
        obra_id: obra.id, grupo_id: grupo, remetente_nome: remetenteNome,
        remetente_fone: remetenteFone, texto: limpo.slice(0, 2000), tipo,
        contexto: 'geral', metodo: 'aceite', da_equipe: false,
      }).select('id').single();
      if (!e0 && m0) {
        const { data: ac } = await admin.rpc('processar_aceite_whatsapp', { p_msg: m0.id });
        if (ac?.aceite === true) {
          return json({ ok: true, aceite: true, obra: obra.cliente, por: remetenteNome });
        }
        // não era confirmação: apaga o registro provisório e segue o fluxo normal
        await admin.from('mensagens_recebidas').delete().eq('id', m0.id);
      }
    }

    // ===== Classificar =====
    const min = limpo.toLowerCase().replace(/[.!?…]/g, '').trim();
    let contexto = 'geral', metodo = 'trivial', confianca = 0;
    let nomeIndicado: string | null = null, foneIndicado: string | null = null, resumo: string | null = null;

    const cfg = async (k: string, d: string) => {
      const { data } = await admin.from('config').select('valor').eq('chave', k).maybeSingle();
      return data?.valor ?? d;
    };
    const minChars = parseInt(await cfg('ia_min_caracteres', '12'), 10);
    const iaAtiva = (await cfg('ia_classificacao_ativa', '0')) === '1';
    const ehTrivial = TRIVIAIS.includes(min) || limpo.length < minChars;

    if (!ehTrivial) {
      if (iaAtiva) {
        try {
          const { data: k } = await admin.from('config').select('valor').eq('chave', 'anthropic_key').maybeSingle();
          if (k?.valor) {
            const { data: ex } = await admin.from('classificacoes_exemplo')
              .select('texto,contexto').order('criado_em', { ascending: false }).limit(25);
            const bloco = (ex || []).length
              ? '\n\nExemplos já corrigidos pela equipe:\n' + (ex || []).map((e: any) => `"${e.texto}" → ${e.contexto}`).join('\n') : '';
            const sistema = `Você classifica mensagens que clientes de uma empresa de energia solar (Polaris, interior de São Paulo) enviam no grupo de WhatsApp da obra.

Contextos: indicacao, iptu, tecnico, conta, reclamacao, elogio, sair, agendamento, geral.

- indicacao: indica alguém, menciona parente/amigo/vizinho interessado, passa contato de terceiro
- iptu: desconto de IPTU sustentável
- tecnico: problema no sistema, geração baixa, inversor, app, limpeza, infiltração
- conta: dúvida sobre conta de luz, compensação, fatura
- reclamacao: insatisfação, cobrança de retorno, ameaça de cancelamento
- elogio: agradecimento ou elogio relevante
- sair: pedido para parar de receber mensagens
- agendamento: remarcar, confirmar ou perguntar sobre data
- geral: sem ação necessária

No interior indicam de forma indireta ("minha irmã perguntou quanto custou o seu"). Isso é indicacao.${bloco}

Responda APENAS com JSON:
{"contexto":"...","confianca":0-10,"nome_indicado":null,"telefone_indicado":null,"resumo":"até 8 palavras"}`;
            const r = await fetch('https://api.anthropic.com/v1/messages', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json', 'x-api-key': k.valor, 'anthropic-version': '2023-06-01' },
              body: JSON.stringify({ model: 'claude-haiku-4-5-20251001', max_tokens: 300, system: sistema, messages: [{ role: 'user', content: limpo }] }),
            });
            if (r.ok) {
              const d = await r.json();
              const bruto = (d.content || []).filter((c: any) => c.type === 'text').map((c: any) => c.text).join('');
              const p = JSON.parse(bruto.replace(/```json|```/g, '').trim());
              contexto = p.contexto || 'geral'; confianca = p.confianca ?? 0;
              nomeIndicado = p.nome_indicado || null; foneIndicado = p.telefone_indicado || null;
              resumo = p.resumo || null; metodo = 'ia';
            }
          }
        } catch (_) { /* fallback */ }
      }
      if (metodo !== 'ia') {
        const { data: cls } = await admin.rpc('classificar_mensagem', { p_texto: limpo, p_obra: obra.id });
        contexto = cls?.contexto || 'geral'; confianca = cls?.confianca ?? 0; metodo = 'palavras';
      }
    }

    // Pedido de saída a qualquer momento
    if (contexto === 'sair') {
      await admin.rpc('registrar_optout', { p_obra: obra.id, p_origem: 'whatsapp' });
    }

    const { data: msg, error } = await admin.from('mensagens_recebidas').insert({
      obra_id: obra.id, grupo_id: grupo, remetente_nome: remetenteNome,
      remetente_fone: remetenteFone, texto: limpo.slice(0, 2000), tipo, contexto,
      confianca, metodo, resumo, nome_indicado: nomeIndicado, telefone_indicado: foneIndicado,
      da_equipe: false,
    }).select('id').single();
    if (error) return json({ error: error.message }, 500);

    const upd: Record<string, unknown> = { ultima_resposta_em: new Date().toISOString() };
    if (contexto === 'iptu' && !obra.iptu_respondido_em) upd.iptu_respondido_em = new Date().toISOString();
    await admin.from('obras').update(upd).eq('id', obra.id);

    if (contexto === 'indicacao') {
      try {
        const { data: ct } = await admin.from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
        await fetch(`${Deno.env.get('SUPABASE_URL')}/functions/v1/alerta-indicacao`, {
          method: 'POST', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ token: ct?.valor, mensagem_id: msg.id }),
        });
      } catch (_) { /* não bloqueia */ }
    }

    return json({ ok: true, obra: obra.cliente, contexto, metodo, confianca });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
