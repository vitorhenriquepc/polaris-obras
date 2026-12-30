import { createClient } from '@supabase/supabase-js';
import { semSegredo } from './sem_segredo.ts';
import { fetchT } from './fetch_seguro.ts';

// Aviso de vencimento do plano, D-30 e D-7.
//
// 15/09/2026: a mensagem passou a distinguir CORTESIA de renovação paga.
// A versão anterior dizia "se quiser renovar, é só avisar" para todo mundo --
// texto de quem já paga. Como os 53 contratos da carteira são TODOS cortesia,
// ela não dizia que era cortesia, não dizia que o monitoramento PARA, e não
// trazia preço. O cliente concluía que o acompanhamento é de graça para sempre.
//
// Números vêm todos do banco (regra 3.1): o preço é o do Completo do porte
// dele, e o adicional por endereço sai da config.
//
// 02/12/2026 (Vitor, item 16): o aviso NÃO sai mais direto para o cliente. Ele entra
// na régua como `aguardando` (modelo plano_vencimento, com o texto pronto em
// texto_custom), a pós-venda aprova no Pós-venda › Régua e o disparo das 17h manda no
// grupo (regra 3.5). Sem grupo, a régua não manda: a equipe é avisada para falar à
// mão. A assinatura virou "Equipe Polaris Energia Solar": sem ela o webhook lia o
// aviso como resposta de gente e fechava a espera do cliente.

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
// 12/12: a resposta passa pela semSegredo (sem_segredo.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
}

// R$ 1.990,00 e não "R$ 1990,00". Separador de milhar é o que diferencia um
// preço escrito por gente de um número cuspido por código.
function brl(v: number) {
  return 'R$ ' + Number(v || 0).toLocaleString('pt-BR', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
}
// "GILBERTO" gritando fica agressivo; o banco guarda o nome em caixa alta.
function primeiroNome(s: string) {
  const p = String(s || '').trim().split(/\s+/)[0] || '';
  return p ? p.charAt(0).toUpperCase() + p.slice(1).toLowerCase() : '';
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const body = await req.json().catch(() => ({}));
    const { token } = body;
    const simular = body.simular === true;
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    const { data: tk } = await admin.from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
    if (!tk || !token || token !== tk.valor) return json({ error: 'Não autorizado.' }, 403);

    const { data: lista, error } = await admin.rpc('contratos_para_avisar');
    if (error) return json({ error: error.message }, 500);
    if (!lista || !lista.length) return json({ ok: true, clientes: 0, equipe: 0 });

    const fmt = (d: string) => String(d).split('-').reverse().join('/');

    // Cortesia e renovação paga são conversas diferentes.
    const montar = (c: Record<string, unknown>) => {
      const nome = primeiroNome(String(c.cliente || ''));
      const d7 = c.tipo_aviso === 'd7';
      const dias = Number(c.dias);
      const cortesia = c.forma === 'cortesia';

      if (!cortesia) {
        let m = d7
          ? `⏰ *${nome}, seu plano vence em ${dias} dia${dias === 1 ? '' : 's'}*\n\n`
          : `📅 *${nome}, seu plano de acompanhamento está próximo do fim*\n\n`;
        m += `Plano: *${c.plano_nome}*\nVálido até *${fmt(String(c.fim))}*\n\n`;
        m += d7
          ? `Para o seu sistema seguir monitorado sem interrupção, é só confirmar a renovação por aqui.\n\n`
          : `Faltam ${dias} dias. Se quiser renovar, é só avisar por aqui que a gente cuida de tudo.\n\n`;
        m += `Lembrando que o acompanhamento é o que mantém a *garantia do inversor válida* — o fabricante não cobre falha por falta de manutenção.\n\n`;
        return m + `*Equipe Polaris Energia Solar* ☀️`;
      }

      // ---- cortesia: tem de ficar claro que era cortesia e que ACABA ----
      const nEnd = Math.max(1, Number(c.enderecos) || 1);
      const adic = Number(c.endereco_adicional || 0) * (nEnd - 1);
      const temPreco = c.completo_anual != null && c.completo_mensal != null;
      const anual = temPreco ? Number(c.completo_anual) + adic : null;
      const mensal = temPreco ? Number(c.completo_mensal) + adic / 12 : null;

      let m = d7
        ? `⏰ *${nome}, sua cortesia de acompanhamento acaba em ${dias} dia${dias === 1 ? '' : 's'}*\n\n`
        : `📅 *${nome}, seu primeiro ano de acompanhamento está acabando*\n\n`;

      m += `Desde a instalação, o acompanhamento do seu sistema foi *cortesia da Polaris* — sem custo nenhum. Ele vale até *${fmt(String(c.fim))}*.\n\n`;
      m += `*A partir dessa data, o que deixa de acontecer:*\n`;
      m += `• paramos de acompanhar a geração do seu sistema\n`;
      m += `• você deixa de receber aviso se ele parar de gerar\n`;
      m += `• o relatório de desempenho deixa de ser enviado\n\n`;
      m += `O sistema continua funcionando — o que para é a nossa vigilância sobre ele. E uma falha sem ninguém olhando costuma só aparecer na conta de luz, dois ou três meses depois.\n\n`;

      if (temPreco) {
        m += `*Para continuar, o plano Completo do seu sistema* fica em ${brl(mensal!)}/mês, ou ${brl(anual!)} no ano`;
        m += nEnd > 1 ? ` — já incluindo os seus ${nEnd} endereços.\n\n` : `.\n\n`;
        m += `Nele você mantém o monitoramento e ganha *uma visita técnica anual${nEnd > 1 ? ' em cada endereço' : ''}*, com limpeza, inspeção elétrica e *laudo assinado*.\n\n`;
      } else {
        m += `*Para continuar*, preparamos uma proposta para o porte do seu sistema — é só pedir por aqui.\n\n`;
      }

      m += `O laudo é o documento que o fabricante pede quando há acionamento de garantia: o manual do inversor não cobre falha por falta de manutenção.\n\n`;
      m += `Qualquer dúvida é só chamar aqui. 💚\n\n*Equipe Polaris Energia Solar* ☀️`;
      return m;
    };

    if (simular) {
      return json({ ok: true, simulado: true, seriam: lista.length,
        previa: lista.map((c: Record<string, unknown>) => ({
          cliente: c.cliente, tipo: c.tipo_aviso, forma: c.forma,
          destino: c.grupo ? 'régua, no grupo, depois de aprovado' : 'SEM GRUPO — avisar à mão',
          texto: montar(c) })) });
    }

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zH = { 'Content-Type': 'application/json', 'Client-Token': ZC };

    // data pura, sem fuso (armadilha 30): '2027-04-17' menos N dias
    const menosDias = (iso: string, n: number) => {
      const [a, m, d] = String(iso).slice(0, 10).split('-').map(Number);
      return new Date(Date.UTC(a, m - 1, d - n)).toISOString().slice(0, 10);
    };
    const hoje = new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Sao_Paulo' }).format(new Date());

    let clientes = 0;
    const paraEquipe: string[] = [];

    for (const c of lista) {
      if (!c.grupo) { paraEquipe.push(`• ${c.cliente} — sem grupo no WhatsApp: avisar à mão`); continue; }
      const texto = montar(c);
      // o D-30 vale até uma semana antes do fim (depois disso é a vez do D-7); o D-7, até o fim
      const fimStr = String(c.fim).slice(0, 10);
      let limite = c.tipo_aviso === 'd7' ? fimStr : menosDias(fimStr, 8);
      if (limite < hoje) limite = hoje;

      // um por contrato e por aviso: não enfileira de novo o mesmo texto
      const { data: ja } = await admin.from('regua_contatos').select('id')
        .eq('obra_id', c.obra_id).eq('modelo', 'plano_vencimento').eq('texto_custom', texto).limit(1);
      if (!ja || !ja.length) {
        const { error: eIns } = await admin.from('regua_contatos').insert({
          obra_id: c.obra_id, modelo: 'plano_vencimento', data_programada: hoje, data_limite: limite,
          status: 'pendente', status_aprovacao: 'aguardando', texto_custom: texto,
          bloqueio_motivo: `Aviso de ${c.forma === 'cortesia' ? 'fim da cortesia' : 'vencimento do plano'} (${c.tipo_aviso === 'd7' ? 'D-7' : 'D-30'}) · sai às 17h depois de aprovado`,
        });
        if (eIns) { paraEquipe.push(`• ${c.cliente} — NÃO entrou na régua: ${eIns.message}`); continue; }
      }
      clientes++;
      await admin.rpc('marcar_aviso_contrato', { p_id: c.id, p_tipo: c.tipo_aviso });
      paraEquipe.push(`• ${c.cliente} — ${c.forma === 'cortesia' ? 'CORTESIA acaba' : c.plano_nome + ' vence'} ${fmt(String(c.fim))} (${c.dias}d)`
        + (c.completo_anual ? ' → ' + brl(Number(c.completo_anual)) + '/ano' : ''));
    }

    let equipe = 0;
    if (paraEquipe.length) {
      const { data: resp } = await admin.from('equipe')
        .select('telefone,whatsapp_grupo_id').eq('resp_alertas', true).eq('ativo', true).limit(1).maybeSingle();
      const dest = resp?.whatsapp_grupo_id || resp?.telefone;
      if (dest) {
        const msg = `🔔 *Planos vencendo*\n\n${paraEquipe.join('\n')}\n\n_O aviso ao cliente está na régua esperando aprovação (Pós-venda › Régua); aprovado, sai às 17h no grupo. Vale também um contato pessoal para fechar a renovação — e marcar no painel se fidelizou ou não._`;
        if (ZI && ZT && ZC) {
          const r = await fetchT(`${base}/send-text`, { method: 'POST', headers: zH, body: JSON.stringify({ phone: dest, message: msg }) });
          if (r.ok) equipe = 1;
        }
      }
    }

    return json({ ok: true, na_regua: clientes, equipe });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
