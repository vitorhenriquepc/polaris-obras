import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

function json(b: unknown, s = 200) {
  return new Response(JSON.stringify(b), { status: s, headers: { 'Content-Type': 'application/json' } });
}
const n0 = (v: any) => Math.round(Number(v) || 0).toLocaleString('pt-BR');

function chaveNumero(s: string) {
  let t = String(s).replace(/[^\d,.]/g, '');
  t = t.replace(/\.(?=\d{3}\b)/g, '');
  t = t.replace(/,(\d{1,2})$/, '.$1');
  const n = parseFloat(t);
  if (!isFinite(n)) return '';
  return String(Math.round(n));
}

// 08/12: .slice() corta em UTF-16 e pode partir um emoji ao meio; a meia letra faz a API
// da IA recusar o pedido com 400 (foi assim na escada da Isabela, com o resumo de 07/12).
const inteiro = (s: string) => String(s ?? '')
  .replace(/[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/g, '');

const MES = ['janeiro','fevereiro','março','abril','maio','junho',
             'julho','agosto','setembro','outubro','novembro','dezembro'];

async function chamarIA(C: Record<string, string>, prompt: string) {
  const r = await fetch('https://api.anthropic.com/v1/messages', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'x-api-key': C.anthropic_key,
      'anthropic-version': '2023-06-01',
    },
    body: JSON.stringify({
      model: C.ia_modelo || 'claude-haiku-4-5-20251001',
      max_tokens: 400,
      messages: [{ role: 'user', content: inteiro(prompt) }],
    }),
  });
  if (!r.ok) return { erro: 'ia recusou', corpo: (await r.text()).slice(0, 300) };
  const d = await r.json();
  const texto = (d?.content || []).filter((x: any) => x.type === 'text')
    .map((x: any) => x.text).join('').trim();
  return { texto };
}

function conferir(texto: string, fatos: Record<string, any>) {
  const permitidos = new Set<string>();
  Object.values(fatos).forEach((v) => { const k = chaveNumero(String(v)); if (k) permitidos.add(k); });
  permitidos.add(String(new Date().getFullYear()));
  return (texto.match(/\d[\d.,]*/g) || [])
    .map(chaveNumero)
    .filter((x: string) => x && x.length > 1 && !permitidos.has(x));
}

async function paraFila(admin: any, dados: any) {
  const hoje = new Date().toISOString().slice(0, 10);
  const limite = new Date(Date.now() + (dados.dias_limite || 7) * 86400000).toISOString().slice(0, 10);
  return await admin.from('regua_contatos').insert({
    obra_id: dados.obra_id, usina_id: dados.usina_id, modelo: dados.modelo,
    data_programada: hoje, data_limite: limite,
    status: 'pendente', status_aprovacao: 'aguardando',
    texto_custom: dados.texto, bloqueio_motivo: dados.motivo,
  });
}

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if ((body.token || '') !== C.cron_token) return json({ erro: 'nao autorizado' }, 403);
    if (!C.anthropic_key) return json({ erro: 'sem chave da IA' }, 500);
    if (!body.usina_id) return json({ erro: 'informe a usina' }, 400);

    const tipo = body.tipo || 'resumo_mensal';

    // ================= GERACAO ABAIXO DO PADRAO =================
    if (tipo === 'queda') {
      const { data: q, error: eQ } = await admin.rpc('get_queda_svc', { p_usina: body.usina_id });
      if (eQ) return json({ erro: eQ.message }, 500);
      if (!q || q.erro) return json({ erro: q?.erro || 'sem dados' }, 409);

      const fatos: Record<string, string> = {
        cliente: q.cliente,
        caiu_por_cento: String(q.queda_pct) + '%',
        dias_observados: String(q.dias_observados),
      };

      const prompt = `Voce escreve mensagens de WhatsApp para clientes de uma empresa de energia solar do interior de Sao Paulo.

COMO A EQUIPE FALA COM ESTE CLIENTE (imite o tom):
${q.exemplos || '(sem exemplos — use um tom simples, proximo e respeitoso)'}

DADOS REAIS (use SOMENTE se precisar, com o rotulo de cada um):
${Object.entries(fatos).map(([k, v]) => `- ${k}: ${v}`).join('\n')}

TAREFA: A geração da usina caiu em relação ao que ela costuma fazer, e a equipe JA VIU e vai investigar.
Avise o cliente de forma tranquila, sem alarmar. Diga que a equipe ja esta olhando.
Pergunte se ele notou alguma coisa diferente (obra, sombra nova, desligamento, limpeza).

REGRAS:
- Portugues do Brasil, natural, como uma pessoa escreve no WhatsApp.
- No maximo 4 linhas curtas.
- Comece pelo primeiro nome do cliente.
- NAO prometa prazo de visita nem solucao.
- NAO diga que a usina quebrou ou que tem defeito — ainda nao sabemos.
- Nao invente numero fora da lista. Pode ate nao citar numero nenhum.
- Nao use jargao tecnico.
- No maximo 1 emoji.
- Nao assine e nao abra com saudacao generica.

Responda APENAS com o texto da mensagem.`;

      const r = await chamarIA(C, prompt);
      if (!r.texto) return json({ erro: r.erro || 'ia devolveu vazio', corpo: r.corpo }, 400);
      const susp = conferir(r.texto, fatos);
      const avisos = susp.length ? ['conferir numeros: ' + susp.join(', ')] : [];
      if (body.so_gerar === true) return json({ ok: true, texto: r.texto, fatos, avisos });

      const { error } = await paraFila(admin, {
        obra_id: q.obra_id, usina_id: body.usina_id, modelo: 'geracao_baixa',
        texto: r.texto, dias_limite: 5,
        motivo: avisos.length ? avisos.join(' · ')
              : `gerando ${100 - q.queda_pct}% do padrao dela em ${q.dias_observados} dias de sol`,
      });
      if (error) return json({ erro: error.message }, 500);
      return json({ ok: true, texto: r.texto, avisos });
    }

    // ================= MARCO DE RETORNO =================
    if (tipo === 'marco') {
      const marco = parseInt(String(body.marco || '10'), 10);
      const { data: m, error: eM } = await admin.rpc('get_marco_svc', { p_usina: body.usina_id, p_marco: marco });
      if (eM) return json({ erro: eM.message }, 500);
      if (!m || m.erro) return json({ erro: m?.erro || 'sem dados de retorno' }, 409);

      const fatos: Record<string, string> = {
        cliente: m.cliente,
        ja_devolveu_por_cento: String(m.pct) + '%',
        ja_economizou_reais: n0(m.economizado),
        tempo_ativa_meses: String(m.meses_ativa),
      };
      if (m.meses_restantes && m.meses_ativa >= 4) {
        fatos.faltam_meses_no_ritmo_atual = String(m.meses_restantes);
      }

      const foco: Record<number, string> = {
        10: 'Primeiro marco: a usina começou a devolver o investimento. Tom de começo bom, sem exagero.',
        25: 'Um quarto do investimento ja voltou.',
        50: 'Metade do investimento ja voltou. Marco importante, comemore com sobriedade.',
        75: 'Tres quartos do investimento ja voltaram. A reta final.',
        100: 'O sistema se pagou por completo. A partir de agora e economia limpa.',
      };

      const prompt = `Voce escreve mensagens de WhatsApp para clientes de uma empresa de energia solar do interior de Sao Paulo.

COMO A EQUIPE FALA COM ESTE CLIENTE (imite o tom):
${m.exemplos || '(sem exemplos — use um tom simples, proximo e respeitoso)'}

DADOS REAIS (use SOMENTE estes numeros, com o rotulo de cada um):
${Object.entries(fatos).map(([k, v]) => `- ${k}: ${v}`).join('\n')}

TAREFA: ${foco[marco] || foco[10]}

REGRAS:
- Portugues do Brasil, natural, como uma pessoa escreve no WhatsApp.
- No maximo 4 linhas curtas.
- Comece pelo primeiro nome do cliente.
- Nao invente numero, prazo ou promessa fora da lista.
- NAO compare o valor com viagens, carros, ou qualquer coisa que soe exagerada.
- Nao use jargao tecnico.
- No maximo 2 emojis.
- Nao assine e nao abra com saudacao generica.

Responda APENAS com o texto da mensagem.`;

      const r = await chamarIA(C, prompt);
      if (!r.texto) return json({ erro: r.erro || 'ia devolveu vazio', corpo: r.corpo }, 400);
      const susp = conferir(r.texto, fatos);
      const avisos = susp.length ? ['conferir numeros: ' + susp.join(', ')] : [];
      if (body.so_gerar === true) return json({ ok: true, texto: r.texto, fatos, avisos });

      const { error } = await paraFila(admin, {
        obra_id: m.obra_id, usina_id: body.usina_id, modelo: 'retorno_marco',
        texto: r.texto, dias_limite: 10,
        motivo: avisos.length ? avisos.join(' · ') : `marco de ${marco}% do investimento`,
      });
      if (error) return json({ erro: error.message }, 500);
      await admin.from('usina_marco').update({ avisado_em: new Date().toISOString() })
        .eq('usina_id', body.usina_id).eq('marco', marco);
      return json({ ok: true, texto: r.texto, avisos });
    }

    // ================= DEMAIS TIPOS =================
    const tarifa = parseFloat(C.economia_por_kwh || '0.73');
    const { data: det, error: eDet } = await admin
      .rpc('get_usina_detalhe_svc', { p_usina: body.usina_id, p_dias: 30 });
    if (eDet) return json({ erro: eDet.message }, 500);
    if (!det) return json({ erro: 'usina nao encontrada' }, 404);

    const primeiro = (det.cliente?.nome || '').split(' ')[0];
    const obra = det.obra || {};
    const est = det.estado || {};
    const dias = det.dias_serie || [];
    const ultimoMes = (det.historico || []).find((h: any) => h.completo);

    const fatos: Record<string, string> = { cliente: primeiro };
    let periodo = '';

    if (tipo === 'resumo_mensal') {
      if (!ultimoMes) return json({ erro: 'ainda nao ha mes fechado para resumir' }, 400);
      const faixaBoa = parseFloat(C.ger_faixa_boa || '0.85') * 100;
      if (ultimoMes.pct != null && ultimoMes.pct < faixaBoa && body.ignorar_desempenho !== true) {
        return json({ erro: 'desempenho abaixo da faixa', pct: ultimoMes.pct }, 409);
      }
      const [mm, aaaa] = String(ultimoMes.ref).split('/');
      periodo = MES[parseInt(mm, 10) - 1] + (aaaa !== String(new Date().getFullYear()) ? ' de ' + aaaa : '');
      fatos.mes = periodo;
      fatos.kwh_do_mes = n0(ultimoMes.kwh);
      fatos.economia_do_mes = n0(Number(ultimoMes.kwh) * tarifa);
      const dChuva = dias.filter((d: any) => d.tempo === 'chuva').length;
      if (dChuva >= 3) fatos.dias_de_chuva_no_periodo = String(dChuva);
    } else {
      const R = det.resumo || {};
      fatos.periodo = 'nos ultimos 30 dias';
      fatos.kwh_do_periodo = n0(R.kwh);
      fatos.economia_do_periodo = n0(R.economia);
    }

    let exemplos = '';
    if (obra.id) {
      const { data: msgs } = await admin.from('mensagens_recebidas')
        .select('texto, transcricao').eq('obra_id', obra.id).eq('da_equipe', true)
        .order('recebida_em', { ascending: false }).limit(8);
      exemplos = (msgs || [])
        .map((m: any) => inteiro((m.transcricao || m.texto || '').slice(0, 220)))
        .filter((t: string) => t.length > 25 && !t.startsWith('['))
        .slice(0, 4).join('\n---\n');
    }

    const instrucao: Record<string, string> = {
      resumo_mensal: `Conte ao cliente quanto a usina gerou e economizou EM ${periodo.toUpperCase()}. `
        + 'Use apenas os numeros da lista. Tom de boa noticia, sem exagero. Nao cite percentual.',
      recorde: 'A usina bateu o melhor dia dela. Celebre de forma simples e curta.',
      wifi: 'A usina perdeu a conexao de internet e a equipe nao consegue acompanhar a geracao. '
        + 'Peca ajuda para reconectar, de forma leve e sem cobrar.',
    };

    const prompt = `Voce escreve mensagens de WhatsApp para clientes de uma empresa de energia solar do interior de Sao Paulo.

COMO A EQUIPE FALA COM ESTE CLIENTE (imite o tom):
${exemplos || '(sem exemplos — use um tom simples, proximo e respeitoso)'}

DADOS REAIS (use SOMENTE estes numeros, com o rotulo de cada um):
${Object.entries(fatos).filter(([, v]) => v).map(([k, v]) => `- ${k}: ${v}`).join('\n')}

SITUACAO DA USINA: ${est.estado || ''} — ${est.motivo || ''}

TAREFA: ${instrucao[tipo] || instrucao.resumo_mensal}

REGRAS:
- Portugues do Brasil, natural, como uma pessoa escreve no WhatsApp.
- No maximo 4 linhas curtas.
- Comece pelo primeiro nome do cliente.
- Nao invente numero, data, prazo, percentual ou promessa fora da lista.
- Nao use jargao tecnico.
- No maximo 2 emojis.
- Nao assine e nao abra com saudacao generica.

Responda APENAS com o texto da mensagem.`;

    const r = await chamarIA(C, prompt);
    if (!r.texto) return json({ erro: r.erro || 'ia devolveu vazio', corpo: r.corpo }, 400);

    const suspeitos = conferir(r.texto, fatos);
    const avisos: string[] = [];
    if (suspeitos.length) avisos.push('conferir numeros: ' + suspeitos.join(', '));
    if (tipo === 'resumo_mensal' && /%/.test(r.texto)) avisos.push('a mensagem cita percentual');
    if (tipo === 'resumo_mensal' && fatos.mes) {
      const outro = MES.find((x) => x !== fatos.mes.split(' ')[0] && r.texto.toLowerCase().includes(x));
      if (outro) avisos.push(`cita ${outro} mas os dados sao de ${fatos.mes}`);
    }

    if (body.so_gerar === true) return json({ ok: true, texto: r.texto, fatos, avisos });

    const { data: fila, error } = await admin.from('mensagem_aprovacao').insert({
      obra_id: obra.id || null, usina_id: body.usina_id, tipo, texto: r.texto,
      motivo: avisos.length ? avisos.join(' · ') : (est.motivo || null),
      situacao: 'aguardando',
    }).select('id').single();
    if (error) return json({ erro: error.message }, 500);
    return json({ ok: true, id: fila.id, texto: r.texto, avisos });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
