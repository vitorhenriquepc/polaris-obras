import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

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

function decidir(p: any) {
  if (!p.tem_nota || p.nota == null) {
    return { acao: 'nada', motivo: 'sem nota explícita' };
  }
  if ((p.confianca ?? 0) < 7) {
    return { acao: 'avisar_equipe', motivo: 'confiança baixa — não registra sozinho' };
  }
  if (p.nota >= 9 && p.tipo === 'elogio') {
    return { acao: 'registrar_e_pedir_google', motivo: 'nota alta e sem ressalva' };
  }
  if (p.nota >= 9) {
    return { acao: 'registrar_e_avisar_equipe', motivo: 'nota alta mas com ressalva — não pede Google' };
  }
  return { acao: 'registrar_e_avisar_equipe', motivo: 'nota ' + p.nota + ' — trata antes de pedir Google' };
}

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json();

    const { data: cfg } = await admin.from('config').select('chave,valor')
      .in('chave', ['deploy_secret', 'anthropic_key']);
    const mapa: Record<string, string> = {};
    (cfg || []).forEach((c: any) => { mapa[c.chave] = c.valor; });
    if ((req.headers.get('x-deploy-secret') || '') !== mapa.deploy_secret) {
      return new Response(JSON.stringify({ erro: 'segredo invalido' }), { status: 401 });
    }

    const textos: { id: any; texto: string }[] = body.textos || [];
    const saida: any[] = [];

    for (const t of textos) {
      if (!t.texto || !t.texto.trim()) { saida.push({ id: t.id, texto: t.texto, pulado: 'vazio' }); continue; }
      const r = await fetch('https://api.anthropic.com/v1/messages', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'x-api-key': mapa.anthropic_key, 'anthropic-version': '2023-06-01' },
        body: JSON.stringify({
          model: 'claude-haiku-4-5-20251001', max_tokens: 300,
          system: SISTEMA, messages: [{ role: 'user', content: t.texto }]
        })
      });
      if (!r.ok) { saida.push({ id: t.id, erro: 'api ' + r.status }); continue; }
      const d = await r.json();
      const bruto = (d.content || []).filter((c: any) => c.type === 'text').map((c: any) => c.text).join('');
      let p: any;
      try { p = JSON.parse(bruto.replace(/```json|```/g, '').trim()); }
      catch (_) { saida.push({ id: t.id, erro: 'json invalido', bruto: bruto.slice(0, 120) }); continue; }
      saida.push({ id: t.id, texto: t.texto.slice(0, 70), leitura: p, decisao: decidir(p) });
      await new Promise((res) => setTimeout(res, 250));
    }

    return new Response(JSON.stringify({ ok: true, total: saida.length, resultados: saida }),
      { headers: { 'Content-Type': 'application/json' } });
  } catch (e) {
    return new Response(JSON.stringify({ erro: String(e) }), { status: 500 });
  }
});
