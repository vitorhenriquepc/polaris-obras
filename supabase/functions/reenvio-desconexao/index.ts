import { createClient } from '@supabase/supabase-js';
import { semSegredo } from './sem_segredo.ts';
import { fetchT } from './fetch_seguro.ts';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function json(body: unknown, status = 200) {
  return new Response(semSegredo(JSON.stringify(body)), {
    status,
    headers: { ...CORS, 'Content-Type': 'application/json' },
  });
}

const SITE = 'https://obras.polarisenergiasolar.com';
const CLIENT_URL = `${SITE}/cliente.html`;
const PRAZO_CONTRATUAL = 60;

const SEM = ['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'];

function hojeBR(): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Sao_Paulo' }).format(new Date());
}

function diaBR(iso: string): string {
  const [a, m, d] = String(iso).slice(0, 10).split('-').map(Number);
  const dt = new Date(Date.UTC(a, m - 1, d));
  const anoAtual = hojeBR().slice(0, 4);
  return SEM[dt.getUTCDay()] + ', ' + String(d).padStart(2, '0') + '/' + String(m).padStart(2, '0')
    + (String(a) !== anoAtual ? '/' + a : '');
}

function quandoBR(ini: string, fim: string | null): string {
  return (!fim || fim <= ini) ? diaBR(ini) : 'de ' + diaBR(ini) + ' a ' + diaBR(fim);
}

function diffDaysPure(a: string, b: string): number {
  const [ya, ma, da] = String(a).slice(0, 10).split('-').map(Number);
  const [yb, mb, db] = String(b).slice(0, 10).split('-').map(Number);
  const ta = Date.UTC(ya, ma - 1, da);
  const tb = Date.UTC(yb, mb - 1, db);
  return Math.round((tb - ta) / 86400000);
}

function sleep(ms: number): Promise<void> {
  return new Promise((r) => setTimeout(r, ms));
}

const FOTOS_CLIENTE = 3;
function escolherFotos(imagens: any[], ids: number[]): any[] {
  if (ids.length < 2) return imagens.slice(0, FOTOS_CLIENTE);
  const a = imagens.filter((f: any) => f.item_id === ids[0]);
  const b = imagens.filter((f: any) => f.item_id === ids[1]);
  let sel = [...a.slice(0, 2), ...b.slice(0, 1)];
  if (sel.length < FOTOS_CLIENTE) {
    sel = sel.concat([...a.slice(2), ...b.slice(1)].slice(0, FOTOS_CLIENTE - sel.length));
  }
  return sel.length ? sel : imagens.slice(0, FOTOS_CLIENTE);
}

function blocoRelatorio(slug: string, aceite_em: string | null, aceite_pedido_em: string | null): string {
  const lnk = `\n\n📄 *Seu relatório de instalação está pronto*\n${SITE}/relatorio.html?id=${slug}`;
  if (aceite_em || aceite_pedido_em) return lnk;
  return lnk + '\n\n'
    + 'Dá uma olhada com calma nas fotos e nos dados do seu sistema. '
    + 'Se estiver tudo certo, *responda OK aqui no grupo* — assim registramos que você conferiu e aprovou. ✅';
}

function reconstruirMensagem(e: any): string | null {
  const p = String(e.previa || '');
  const nome = String(e.chamar || '').trim();
  const slug = e.slug;

  if (p.startsWith('☀️') && p.includes('sistema solar foi ativado')) {
    let dias: number | null = null;
    let antes: number | null = null;
    if (e.data_fechamento && e.data_conclusao) {
      dias = diffDaysPure(e.data_fechamento, e.data_conclusao);
      antes = PRAZO_CONTRATUAL - dias;
    }
    const entrega = (dias !== null && antes !== null && antes > 0)
      ? `Entregamos em ${dias} dias, ${antes} ${antes === 1 ? 'dia' : 'dias'} antes do prazo do contrato. `
      : (dias !== null && antes !== null && antes === 0)
        ? `Entregamos em ${dias} dias, dentro do prazo do contrato. `
        : '';
    const cabeca = nome ? `${nome}, seu sistema solar foi ativado!` : 'Seu sistema solar foi ativado!';
    let msg = `☀️ *${cabeca}* 🚀\n`
      + entrega + 'Ele já está gerando energia e reduzindo sua conta. 🌱';
    if (e.relatorio_enviado_em) {
      msg += blocoRelatorio(slug, e.aceite_em, null);
    }
    msg += '\n\n*Equipe Polaris Energia Solar* ☀️';
    return msg;
  }

  if (p.startsWith('📅') && (p.includes('sua instalação') || p.includes('sua visita'))) {
    if (!e.data_instalacao) return null;
    const quando = quandoBR(e.data_instalacao, e.data_fim);
    const cabeca = nome ? `${nome}, sua instalação` : 'Sua instalação';
    let msg = `📅 *${cabeca}: ${quando}*\n`;
    if (e.endereco) msg += `📍 ${e.endereco}\n`;
    msg += '\nSe a data não for boa, é só avisar.\n';
    msg += `Acompanhe: ${CLIENT_URL}?id=${slug}\n`;
    msg += '*Equipe Polaris Energia Solar* ☀️';
    return msg;
  }

  if (p.startsWith('📦')) {
    const curta = nome
      ? `${nome}, os equipamentos da sua usina estão a caminho.`
      : 'Os equipamentos da sua usina estão a caminho.';
    return `📦 *${curta}*\n`
      + 'Prazo: 1 a 20 dias úteis. Avisamos aqui a data da instalação.\n'
      + `\nAcompanhe: ${CLIENT_URL}?id=${slug}\n`
      + '*Equipe Polaris Energia Solar* ☀️';
  }

  if (p.startsWith('🔨')) {
    const curta = nome
      ? `${nome}, a instalação está em andamento no seu imóvel.`
      : 'A instalação está em andamento no seu imóvel.';
    return `🔨 *${curta}*\n`
      + 'Prazo: 1 a 7 dias úteis. Ao terminar, mandamos aqui as fotos e o relatório.\n'
      + `\nAcompanhe: ${CLIENT_URL}?id=${slug}\n`
      + '*Equipe Polaris Energia Solar* ☀️';
  }

  return null;
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const body = await req.json().catch(() => ({}));
    const { token, simular = true } = body;

    const admin = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );

    const { data: cfg } = await admin
      .from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
    if (!cfg || token !== cfg.valor) {
      return json({ error: 'Token inválido.' }, 403);
    }

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) {
      return json({ error: 'Secrets da Z-API faltando.' }, 500);
    }

    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zH: Record<string, string> = { 'Content-Type': 'application/json', 'Client-Token': ZC };

    const { data: lista, error: eLista } = await admin.rpc('reenvio_desconexao_lista');
    if (eLista) return json({ error: 'Erro ao listar: ' + eLista.message }, 500);

    const rels = lista?.relatorios || [];
    const envs = lista?.envios || [];

    if (simular) {
      return json({
        simular: true,
        desconexao: lista?.desconexao,
        relatorios: rels.map((r: any) => ({
          obra_id: r.obra_id, cliente: r.cliente, grupo: r.grupo,
          chamar: r.chamar,
          fotos: r.n_fotos, videos: r.n_videos,
          mensagens: 2 + Math.min(FOTOS_CLIENTE, r.n_fotos),
        })),
        envios: envs.map((e: any) => {
          const msg = reconstruirMensagem(e);
          return {
            envio_id: e.envio_id, cliente: e.cliente, grupo: e.grupo,
            chamar: e.chamar,
            previa_original: (e.previa || '').slice(0, 60),
            reconstruida: msg ? msg.slice(0, 80) : 'NAO RECONHECIDA',
          };
        }),
        total_mensagens:
          rels.reduce((s: number, r: any) => s + 2 + Math.min(FOTOS_CLIENTE, r.n_fotos), 0)
          + envs.filter((e: any) => reconstruirMensagem(e)).length,
      });
    }

    const statusR = await fetchT(`${base}/status`, { headers: zH }).catch(() => null);
    const statusJ = statusR ? await statusR.json().catch(() => ({})) : {};
    const conectada = statusJ?.connected === true || statusJ?.status === 'CONNECTED';
    if (!conectada) {
      return json({
        error: 'Z-API ainda não está conectada. Reconecte e tente de novo.',
        status_zapi: statusJ,
      }, 503);
    }

    const resultados: any[] = [];

    for (const r of rels) {
      try {
        const { data: fotos } = await admin.from('fotos')
          .select('*, checklist_itens(titulo)')
          .eq('obra_id', r.obra_id)
          .order('item_id').order('criado_em');

        const imagens = (fotos || []).filter((f: any) => f.tipo !== 'video');
        const nVid = (fotos || []).length - imagens.length;
        const fotosCliente = escolherFotos(imagens, [3, 5]);

        const nome = String(r.chamar || '').trim();
        const titulo = nome
          ? `${nome}, sua instalação está pronta!`
          : 'Sua instalação está pronta!';
        const veja = fotosCliente.length
          ? ` Veja ${fotosCliente.length === 1 ? 'uma foto' : 'algumas fotos'} 👇`
          : '';
        const abertura = `☀️ *${titulo}*${veja}`;

        const r0 = await fetchT(`${base}/send-text`, {
          method: 'POST', headers: zH,
          body: JSON.stringify({ phone: r.grupo, message: abertura }),
        }).catch(() => null);
        if (!r0 || !r0.ok) {
          resultados.push({ tipo: 'relatorio', obra: r.cliente, ok: false, erro: 'Abertura falhou' });
          continue;
        }
        await sleep(900);

        let enviadas = 0;
        for (const f of fotosCliente) {
          const cap = f.checklist_itens?.titulo || '';
          const rp = await fetchT(`${base}/send-image`, {
            method: 'POST', headers: zH,
            body: JSON.stringify({ phone: r.grupo, image: f.url, caption: cap }),
          }).catch(() => null);
          if (rp && rp.ok) enviadas++;
          await sleep(900);
        }

        const itensRel: string[] = [];
        if (imagens.length) itensRel.push(imagens.length === 1 ? 'a foto' : `as ${imagens.length} fotos`);
        if (nVid) itensRel.push(nVid === 1 ? 'o vídeo' : `os ${nVid} vídeos`);
        itensRel.push('o termo de conclusão');
        const listaRel = itensRel.length === 1
          ? itensRel[0]
          : `${itensRel.slice(0, -1).join(', ')} e ${itensRel[itensRel.length - 1]}`;

        const linkRel = `${SITE}/relatorio.html?id=${r.slug}`;
        const linhas: string[] = [];
        if (!r.aceite_em) {
          linhas.push('Está tudo certo? *Responda OK* e registramos a sua aprovação.');
        }
        const conc = String(r.concessionaria || '').trim() || 'concessionária de energia';
        if (r.cpfl_solicitado_em) {
          if (r.cpfl_prazo_em && String(r.cpfl_prazo_em).slice(0, 10) >= hojeBR()) {
            linhas.push(`A vistoria da ${conc} já foi pedida: a troca do medidor deve acontecer até *${diaBR(r.cpfl_prazo_em)}*.`);
          } else {
            linhas.push(`A vistoria da ${conc} já foi pedida.`);
          }
        } else {
          linhas.push(`Próximo passo: pedir a vistoria da ${conc}. Avisamos aqui com a data.`);
        }

        const msgFinal = `📄 *O relatório tem ${listaRel}:*\n${linkRel}`
          + (linhas.length ? `\n\n${linhas.join('\n')}` : '')
          + '\n*Equipe Polaris Energia Solar* ☀️';

        const rF = await fetchT(`${base}/send-text`, {
          method: 'POST', headers: zH,
          body: JSON.stringify({ phone: r.grupo, message: msgFinal }),
        }).catch(() => null);

        if (!r.aceite_em && rF && rF.ok) {
          await admin.from('obras')
            .update({ aceite_pedido_em: hojeBR() })
            .eq('id', r.obra_id).is('aceite_em', null);
        }

        resultados.push({
          tipo: 'relatorio', obra: r.cliente, ok: true,
          fotos_enviadas: enviadas, final_ok: !!(rF && rF.ok),
        });
      } catch (err) {
        resultados.push({ tipo: 'relatorio', obra: r.cliente, ok: false, erro: semSegredo((err as Error).message) });
      }
      await sleep(2000);
    }

    for (const e of envs) {
      try {
        const msg = reconstruirMensagem(e);
        if (!msg) {
          resultados.push({
            tipo: 'envio', obra: e.cliente, envio_id: e.envio_id,
            ok: false, erro: 'Mensagem não reconhecida: ' + (e.previa || '').slice(0, 30),
          });
          continue;
        }
        const r = await fetchT(`${base}/send-text`, {
          method: 'POST', headers: zH,
          body: JSON.stringify({ phone: e.grupo, message: msg }),
        }).catch(() => null);
        resultados.push({
          tipo: 'envio', obra: e.cliente, envio_id: e.envio_id,
          ok: !!(r && r.ok), previa: msg.slice(0, 60),
        });
      } catch (err) {
        resultados.push({
          tipo: 'envio', obra: e.cliente, envio_id: e.envio_id,
          ok: false, erro: semSegredo((err as Error).message),
        });
      }
      await sleep(1000);
    }

    return json({
      ok: true, resultados,
      total: resultados.length,
      sucesso: resultados.filter((r: any) => r.ok).length,
    });
  } catch (err) {
    return json({ error: 'Erro interno: ' + semSegredo((err as Error).message) }, 500);
  }
});
