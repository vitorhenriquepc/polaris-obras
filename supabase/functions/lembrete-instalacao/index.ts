import { createClient } from '@supabase/supabase-js';
import { semSegredo } from './sem_segredo.ts';
import { fetchT } from './fetch_seguro.ts';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
// 12/12: a resposta passa pela semSegredo (sem_segredo.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
}
const BASE_URL = 'https://obras.polarisenergiasolar.com';

/* v12 (15/12, proposta das mensagens curtas; Vitor: "pode fazer todas as recomendações").
   O lembrete do cliente segue as regras novas: a notícia na primeira linha, com o primeiro nome
   (obra_chamar: o "chamar de" do cadastro, ou o primeiro nome em residencial e rural), um pedido,
   até uns 300 caracteres. Na instalação, o Wi-Fi: a rede já conferida ("tenha à mão a senha da rede
   *FamiliaRibeiro* ✅"), ou o nome que falta, ou a rede que não serve (wifi_vespera, no banco; com
   "responda só o nome", a marca que reabre a pergunta quando a cópia volta do grupo). A «Agenda de
   amanhã» da equipe ganha a linha da rede (wifi_linha_equipe). Os dados de cada obra vêm numa chamada
   só (lembrete_dados); se ela falhar, sai o lembrete sem o nome e sem o Wi-Fi, como antes.
   {"simular": true} monta os textos sem mandar nem marcar nada; com "obras": [ids], monta para
   essas obras como se a véspera fosse hoje (a prévia para aprovar os textos). O link do checklist
   sai sem o token na simulação. */

// Se o endereço contém coordenada, o link usa só os números.
// Texto junto (ex: "Fazenda solar") quebra o Google Maps.
function linkMaps(endereco?: string | null): string {
  if (!endereco) return '';
  const coord = String(endereco).match(/-?\d{1,3}\.\d+\s*,\s*-?\d{1,3}\.\d+/);
  const q = coord ? coord[0].replace(/\s+/g, '') : String(endereco);
  return `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(q)}`;
}
// Nome legível do local: sem os números da coordenada
function localLegivel(endereco?: string | null): string {
  if (!endereco) return '';
  const limpo = String(endereco)
    .replace(/-?\d{1,3}\.\d+\s*,\s*-?\d{1,3}\.\d+/, '')
    .replace(/[()]/g, '')
    .replace(/\s{2,}/g, ' ')
    .trim()
    .replace(/^[-,·\s]+|[-,·\s]+$/g, '');
  return limpo || String(endereco);
}
// Sem grupo, o lembrete vai para o telefone da obra -- que é gravado sem o 55
// (18999999999). A Z-API precisa do DDI; os telefones da equipe, que recebem
// todo dia, estão todos com 55 (05/10). Manutenção muitas vezes não tem grupo.
function com55(tel?: string | null): string {
  const d = String(tel || '').replace(/\D/g, '');
  if (d.length < 10) return '';
  return d.length <= 11 && !d.startsWith('55') ? '55' + d : d;
}

const DIAS = ['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'];
const fmt = (d: string) => String(d).split('-').reverse().join('/');
const ddmm = (d: string) => { const [, m, dd] = String(d).split('-'); return `${dd}/${m}`; };
const diaSem = (d: string) => DIAS[new Date(String(d) + 'T12:00:00Z').getUTCDay()];
// "04/11/2026" ou "04/11 a 05/11/2026" -- o ano só se repete quando muda (igual ao painel)
const periodo = (ini: string, fim?: string | null) => {
  if (!fim || fim <= ini) return fmt(ini);
  const [a, m, d] = String(ini).split('-');
  return (String(fim).slice(0, 4) === a ? `${d}/${m}` : fmt(ini)) + ' a ' + fmt(fim);
};
// "é amanhã, segunda (28/12)" ou "começa amanhã, segunda (28/12), e vai até terça (29/12)"
const quandoAmanha = (ini: string, fim?: string | null) =>
  (!fim || fim <= ini) ? `é amanhã, ${diaSem(ini)} (${ddmm(ini)})`
    : `começa amanhã, ${diaSem(ini)} (${ddmm(ini)}), e vai até ${diaSem(fim)} (${ddmm(fim)})`;

const ASSINATURA = '*Equipe Polaris Energia Solar* ☀️';
const TIPO: Record<string, string> = {
  preventiva: 'manutenção preventiva',
  corretiva: 'visita técnica',
  diagnostico: 'avaliação do sistema',
};

// O lembrete do cliente. o.chamar e o.wifi vêm da lembrete_dados (nulos se ela falhou).
function textoCliente(o: any): string {
  const quando = quandoAmanha(o.data_instalacao, o.data_fim);
  const cab = (oque: string) => (o.chamar ? `${o.chamar}, ${oque}` : oque.charAt(0).toUpperCase() + oque.slice(1));
  const remarcar = 'Precisa remarcar? É só avisar.';
  if (o.trilha === 'manutencao') {
    if (o.tipo_manutencao === 'corretiva') {
      return `🔧 *${cab('a visita técnica')} ${quando}.*\n` +
        'Precisamos de alguém no local para liberar o acesso ao telhado, ao inversor e ao quadro de energia. ' +
        'Se o problema mudou ou parou, avise por aqui antes.\n' +
        'Se precisar de peça, o orçamento vem antes: nada é trocado sem a sua aprovação.\n' + ASSINATURA;
    }
    if (o.tipo_manutencao === 'diagnostico') {
      return `🔎 *${cab('a avaliação técnica')} ${quando}.*\n` +
        'Precisamos de alguém no local para liberar o acesso ao telhado, ao inversor e ao quadro de energia. ' +
        'Se tiver, separe uma conta de luz recente.\n' + remarcar + '\n' + ASSINATURA;
    }
    if (o.tipo_manutencao === 'preventiva') {
      return `🧽 *${cab('a manutenção preventiva')} ${quando}.*\n` +
        'Deixe livre o acesso ao telhado, ao inversor e ao quadro de energia e, se der, um ponto de água por perto.\n' +
        remarcar + '\n' + ASSINATURA;
    }
    // sem o tipo no card (o cadastro rápido não pede): sem pedir água, que é da limpeza
    return `🔧 *${cab('a visita técnica')} ${quando}.*\n` +
      'Precisamos de alguém no local para liberar o acesso ao telhado, ao inversor e ao quadro de energia.\n' +
      remarcar + '\n' + ASSINATURA;
  }
  if (o.trilha === 'eletroposto') {
    return `🔌 *${cab('a instalação do eletroposto')} ${quando}.*\n` +
      'Deixe livre o acesso ao local da instalação e ao quadro de energia.\n' + remarcar + '\n' + ASSINATURA;
  }
  const w = o.wifi || {};
  return `🔧 *${cab('a instalação')} ${quando}.*\n` +
    // o sufixo da rede fecha a frase ("... da rede *FamiliaRibeiro* ✅", como no texto aprovado)
    `Deixe livre o acesso ao telhado e ao quadro de energia e uma tomada por perto${w.sufixo || '.'}\n` +
    (w.linha ? w.linha + '\n' : '') +
    remarcar + '\n' + ASSINATURA;
}

// A «Agenda de amanhã» de uma equipe (o grupo dela ou, sem grupo, o WhatsApp do telefone).
function textoEquipe(lista: any[], simular: boolean): string {
  const nome = lista[0].instalador || 'equipe';
  const dia = fmt(lista[0].data_instalacao);
  let msg = `📅 *Agenda de amanhã — ${dia}*\n\n` +
    `${nome}, vocês têm *${lista.length} serviço${lista.length > 1 ? 's' : ''}* programado${lista.length > 1 ? 's' : ''}:\n`;
  lista.forEach((o: any, i: number) => {
    const maps = linkMaps(o.endereco);
    const local = localLegivel(o.endereco);
    const tag = o.trilha === 'manutencao' ? ` — _${(TIPO[o.tipo_manutencao] || 'visita técnica').toUpperCase()}_` : '';
    msg += `\n*${i + 1}. ${o.cliente}*${o.contrato ? ` · #${o.contrato}` : ''}${tag}\n`;
    if (o.data_fim && o.data_fim > o.data_instalacao) msg += `📅 ${periodo(o.data_instalacao, o.data_fim)}\n`;
    if (o.potencia_kwp) msg += `⚡ ${String(o.potencia_kwp).replace('.', ',')} kWp\n`;
    if (local) msg += `📍 ${local}\n`;
    if (maps) msg += `🗺️ ${maps}\n`;
    if (o.wifi_equipe) msg += `${o.wifi_equipe}\n`;
    msg += `📋 ${BASE_URL}/instalador.html?id=${o.slug}&t=${simular ? '***' : o.instalador_token}\n`;
  });
  return msg + `\nBom trabalho, pessoal! 💪\n\n*Polaris Energia Solar* ☀️`;
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const body = await req.json().catch(() => ({}));
    const token = body?.token;
    const simular = body?.simular === true;
    const ids: string[] | null = Array.isArray(body?.obras) ? body.obras.map(String).slice(0, 30) : null;
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    const { data: tk } = await admin.from('config').select('valor').eq('chave', 'cron_token').maybeSingle();
    if (!tk || !token || token !== tk.valor) return json({ error: 'Não autorizado.' }, 403);
    if (ids && !simular) return json({ error: 'A lista de obras só vale com simular.' }, 400);

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!simular && (!ZI || !ZT || !ZC)) return json({ error: 'Z-API não configurada.' }, 500);

    // quem recebe: os de amanhã (obras_para_lembrete) ou, na prévia, as obras pedidas
    let obras: any[] = [];
    let avisos: string[] = [];
    if (ids) {
      const { data, error } = await admin.rpc('lembrete_dados', { p_obras: ids });
      if (error) return json({ error: 'lembrete_dados: ' + error.message }, 500);
      obras = data || [];
    } else {
      const { data } = await admin.rpc('obras_para_lembrete');
      obras = data || [];
      if (obras.length) {
        // o término, como chamar o cliente e o Wi-Fi, numa chamada; se falhar, sai sem o nome e sem o Wi-Fi
        const { data: extra, error } = await admin.rpc('lembrete_dados', { p_obras: obras.map((o: any) => o.id) });
        if (error) {
          avisos.push('lembrete_dados: ' + error.message);
          const { data: fins } = await admin.from('obras').select('id, data_fim').in('id', obras.map((o: any) => o.id));
          const fimDe = new Map<string, string | null>((fins || []).map((x: any) => [x.id, x.data_fim]));
          obras = obras.map((o: any) => ({ ...o, data_fim: fimDe.get(o.id) ?? null }));
        } else {
          const de = new Map<string, any>((extra || []).map((x: any) => [x.id, x]));
          obras = obras.map((o: any) => {
            const x = de.get(o.id) || {};
            return { ...o, data_fim: x.data_fim ?? null, chamar: x.chamar ?? null, wifi: x.wifi ?? null, wifi_equipe: x.wifi_equipe ?? null };
          });
        }
      }
    }
    if (!obras.length) return json({ ok: true, clientes: 0, equipes: 0, simular });

    const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
    const zH = { 'Content-Type': 'application/json', 'Client-Token': ZC };
    const enviar = async (phone: string, message: string) => {
      const r = await fetchT(`${base}/send-text`, { method: 'POST', headers: zH, body: JSON.stringify({ phone, message }) });
      return r.ok;
    };

    let clientes = 0;
    const previa: any[] = [];
    for (const o of obras) {
      const destino = o.whatsapp_grupo_id || com55(o.telefone);
      const msg = textoCliente(o);
      if (simular) {
        previa.push({ obra_id: o.id, contrato: o.contrato, cliente: o.cliente, canal: o.whatsapp_grupo_id ? 'grupo' : (destino ? 'pessoal' : 'nenhum'),
                      caracteres: [...msg].length, texto: msg });
        continue;
      }
      if (!destino) continue;
      if (await enviar(destino, msg)) {
        clientes++;
        await admin.from('obras').update({ instalacao_lembrete_em: o.data_instalacao }).eq('id', o.id);
      }
      await new Promise((res) => setTimeout(res, 1000));
    }

    // uma agenda por equipe e por dia (na prévia, as obras podem ser de dias diferentes)
    const porEquipe = new Map<string, any[]>();
    for (const o of obras) {
      if (!o.instalador_grupo) continue;
      const k = `${o.instalador_grupo}|${o.data_instalacao}`;
      const arr = porEquipe.get(k) || [];
      arr.push(o);
      porEquipe.set(k, arr);
    }

    let equipes = 0;
    const previaEquipe: any[] = [];
    for (const [k, lista] of porEquipe) {
      const msg = textoEquipe(lista, simular);
      if (simular) { previaEquipe.push({ equipe: lista[0].instalador, dia: lista[0].data_instalacao, texto: msg }); continue; }
      if (await enviar(k.split('|')[0], msg)) equipes++;
      await new Promise((res) => setTimeout(res, 1000));
    }

    if (simular) return json({ ok: true, simular: true, clientes: previa, equipes: previaEquipe, avisos });
    return json({ ok: true, clientes, equipes, avisos });
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
