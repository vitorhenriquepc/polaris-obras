import { createClient } from '@supabase/supabase-js';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
}

const CONTEXTOS = ['indicacao', 'iptu', 'tecnico', 'conta', 'reclamacao', 'elogio', 'sair', 'agendamento', 'geral'];

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));

    // Autorização: token do agendador OU usuário da equipe
    let ok = false;
    const { data: tk } = await admin.from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
    if (tk && body.token === tk.valor) ok = true;
    if (!ok) {
      const auth = req.headers.get('Authorization') ?? '';
      if (auth) {
        const u = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, { global: { headers: { Authorization: auth } } });
        const { data: a } = await u.rpc('is_autorizado');
        ok = !!a;
      }
    }
    if (!ok) return json({ error: 'Não autorizado.' }, 403);

    const textos: string[] = body.textos || (body.texto ? [body.texto] : []);
    if (!textos.length) return json({ error: 'Envie "texto" ou "textos".' }, 400);

    const { data: k } = await admin.from('config').select('valor').eq('chave', 'anthropic_key').maybeSingle();
    if (!k?.valor) return json({ error: 'Chave da Anthropic não configurada.' }, 500);

    // Exemplos aprendidos com as correções da equipe
    const { data: exemplos } = await admin.from('classificacoes_exemplo')
      .select('texto,contexto').order('criado_em', { ascending: false }).limit(25);

    const blocoExemplos = (exemplos || []).length
      ? '\n\nExemplos já corrigidos pela equipe da Polaris:\n' +
        (exemplos || []).map((e: any) => `"${e.texto}" → ${e.contexto}`).join('\n')
      : '';

    const sistema = `Você classifica mensagens que clientes de uma empresa de energia solar (Polaris, interior de São Paulo) enviam no grupo de WhatsApp da obra deles.

Classifique cada mensagem em UM destes contextos:
- indicacao: o cliente está indicando alguém, mencionando parente/amigo/vizinho interessado, ou passando contato de terceiro
- iptu: assunto do desconto de IPTU sustentável
- tecnico: problema no sistema, geração baixa, inversor, app, limpeza, infiltração
- conta: dúvida sobre a conta de luz, compensação de créditos, fatura
- reclamacao: insatisfação, cobrança de retorno, ameaça de cancelamento
- elogio: agradecimento ou elogio relevante
- sair: pedido para parar de receber mensagens
- agendamento: remarcar, confirmar ou perguntar sobre data de visita
- geral: saudação curta, "ok", "obrigado" ou qualquer coisa sem ação necessária

Preste atenção especial a INDICAÇÃO: no interior as pessoas indicam de forma indireta, como "minha irmã perguntou quanto custou o seu" ou "meu vizinho viu as placas e se interessou". Isso é indicacao.${blocoExemplos}

Responda APENAS com um array JSON, um objeto por mensagem, nesta ordem, sem texto antes ou depois:
[{"contexto":"...","confianca":0-10,"nome_indicado":null,"telefone_indicado":null,"resumo":"até 8 palavras"}]`;

    const lista = textos.map((t, i) => `${i + 1}. ${t}`).join('\n');

    const r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'x-api-key': k.valor,
        'anthropic-version': '2023-06-01',
      },
      body: JSON.stringify({
        model: 'claude-haiku-4-5-20251001',
        max_tokens: 900,
        system: sistema,
        messages: [{ role: 'user', content: lista }],
      }),
    });

    const d = await r.json();
    if (!r.ok) return json({ error: 'Anthropic: ' + (d?.error?.message || r.status) }, 502);

    const bruto = (d.content || []).filter((c: any) => c.type === 'text').map((c: any) => c.text).join('');
    let resultado;
    try {
      resultado = JSON.parse(bruto.replace(/```json|```/g, '').trim());
    } catch {
      return json({ error: 'Resposta não interpretada', bruto: bruto.slice(0, 300) }, 500);
    }

    return json({
      ok: true,
      metodo: 'ia',
      modelo: 'claude-haiku-4-5',
      resultado,
      tokens: { entrada: d.usage?.input_tokens, saida: d.usage?.output_tokens },
      exemplos_usados: (exemplos || []).length,
    });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
