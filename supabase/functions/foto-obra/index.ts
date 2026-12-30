import { createClient } from '@supabase/supabase-js';
import { semSegredo } from './sem_segredo.ts';
import { fetchT } from './fetch_seguro.ts';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
// 12/12: a resposta passa pela semSegredo (sem_segredo.ts): o erro de rede da Z-API traz o token na URL
function json(body: unknown, status = 200) {
  return new Response(semSegredo(JSON.stringify(body)), { status, headers: { ...CORS, 'Content-Type': 'application/json' } });
}

// Até 17/09 aqui havia `const ETAPA_POS_INSTALACAO = 7`, chumbado. Na trilha
// `manutencao`, que vai só até a etapa 4, o trg_valida_etapa clampava o 7 para
// 4 em SILÊNCIO — e a mensagem, que buscava a etapa 7 *da trilha da obra*, não
// achava nada e saía com o nome vazio: "Sua obra avançou para a etapa *.*".
// Aconteceu com a Fatima Rino (3067) em 17/09. Agora o destino sai da trilha.
const ETAPA_POS_EXECUCAO = 7;

// "12/11 (quinta)" a partir da data pura do banco, sem passar por fuso: lida
// como instante, '2026-11-12' vira 21h do dia 11 em Brasília (armadilha 30)
const SEM = ['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'];
function diaBR(iso: string): string {
  const [a, m, d] = String(iso).slice(0, 10).split('-').map(Number);
  return `${String(d).padStart(2, '0')}/${String(m).padStart(2, '0')} (${SEM[new Date(Date.UTC(a, m - 1, d)).getUTCDay()]})`;
}
function hojeBR(): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Sao_Paulo' }).format(new Date());
}
// a vistoria foi pedida antes da instalação (05/11): o relatório lembra o prazo
// que o cliente já leu; prazo que passou não vira promessa
function lembreteVistoria(conc: string, solicitado: string, prazo: string | null): string {
  if (prazo && String(prazo).slice(0, 10) >= hojeBR()) {
    return `A vistoria da ${conc} já foi pedida: a troca do medidor deve acontecer até *${diaBR(prazo)}*.`;
  }
  return `A vistoria da ${conc} já foi pedida, em ${diaBR(solicitado).slice(0, 5)}.`;
}

// As fotos que vão ao grupo do cliente (v20, 16/12): 2 do primeiro item (os módulos; no eletroposto, o
// carport) e 1 do segundo (o inversor; no eletroposto, o eletroposto). Faltando um dos dois, completa
// com o outro; sem nenhum dos dois, ou na manutenção, que tem a checklist dela, as 3 primeiras fotos.
// Até a v19 iam até 8, cortadas pela ordem do item: com 16 fotos dos módulos, o 5034 (14/12) recebeu
// 8 dos módulos e nenhuma do inversor.
const FOTOS_CLIENTE = 3;
function escolherFotos(imagens: any[], ids: number[]): any[] {
  if (ids.length < 2) return imagens.slice(0, FOTOS_CLIENTE);
  const a = imagens.filter((f) => f.item_id === ids[0]);
  const b = imagens.filter((f) => f.item_id === ids[1]);
  let sel = [...a.slice(0, 2), ...b.slice(0, 1)];
  if (sel.length < FOTOS_CLIENTE) sel = sel.concat([...a.slice(2), ...b.slice(1)].slice(0, FOTOS_CLIENTE - sel.length));
  return sel.length ? sel : imagens.slice(0, FOTOS_CLIENTE);
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  try {
    const body = await req.json();
    const { acao, slug, token } = body;
    if (!acao || !slug || !token) return json({ error: 'Parâmetros incompletos.' }, 400);

    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const { data: obra } = await admin.from('obras').select('*').eq('slug', slug).eq('instalador_token', token).maybeSingle();
    if (!obra) return json({ error: 'Link inválido ou expirado.' }, 403);

    if (acao === 'upload') {
      const { item_id, foto_base64, mime, apontamento_id } = body;
      if (!foto_base64) return json({ error: 'Foto faltando.' }, 400);
      const bytes = Uint8Array.from(atob(foto_base64), (c) => c.charCodeAt(0));
      if (bytes.length > 9_000_000) return json({ error: 'Foto muito grande (máx 9MB).' }, 400);
      const ext = (mime || 'image/jpeg').includes('png') ? 'png' : 'jpg';
      const path = `${obra.id}/item${item_id || 'ap'}-${Date.now()}.${ext}`;
      const { error: eUp } = await admin.storage.from('fotos-obras').upload(path, bytes, { contentType: mime || 'image/jpeg' });
      if (eUp) return json({ error: 'Erro no upload: ' + eUp.message }, 500);
      const { data: pub } = admin.storage.from('fotos-obras').getPublicUrl(path);
      const { data: foto, error: eIns } = await admin.from('fotos').insert({
        obra_id: obra.id, item_id: item_id || null, url: pub.publicUrl,
        etapa_numero: obra.etapa_numero, tipo: 'foto', apontamento_id: apontamento_id || null,
      }).select().single();
      if (eIns) return json({ error: 'Erro ao registrar: ' + eIns.message }, 500);
      return json({ ok: true, foto: { id: foto.id, item_id: foto.item_id, url: pub.publicUrl, tipo: 'foto', apontamento_id: foto.apontamento_id } });
    }

    if (acao === 'video-url') {
      const e = (body.ext || 'mp4').replace(/[^a-z0-9]/gi, '').slice(0, 5) || 'mp4';
      const path = `${obra.id}/video-${Date.now()}.${e}`;
      const { data, error } = await admin.storage.from('fotos-obras').createSignedUploadUrl(path);
      if (error) return json({ error: 'Erro ao preparar envio: ' + error.message }, 500);
      return json({ ok: true, path, token: data.token, signedUrl: data.signedUrl });
    }

    if (acao === 'video-registrar') {
      const { path, item_id, apontamento_id } = body;
      if (!path || !String(path).startsWith(`${obra.id}/`)) return json({ error: 'Caminho inválido.' }, 400);
      const { data: pub } = admin.storage.from('fotos-obras').getPublicUrl(path);
      const { data: mid, error } = await admin.from('fotos').insert({
        obra_id: obra.id, item_id: item_id || null, url: pub.publicUrl,
        etapa_numero: obra.etapa_numero, tipo: 'video', apontamento_id: apontamento_id || null,
      }).select().single();
      if (error) return json({ error: 'Erro ao registrar vídeo: ' + error.message }, 500);
      return json({ ok: true, foto: { id: mid.id, item_id: mid.item_id, url: pub.publicUrl, tipo: 'video', apontamento_id: mid.apontamento_id } });
    }

    if (acao === 'apontamento-criar') {
      const { descricao } = body;
      if (!descricao || !String(descricao).trim()) return json({ error: 'Descreva o apontamento.' }, 400);
      const { data, error } = await admin.from('apontamentos').insert({ obra_id: obra.id, descricao: String(descricao).trim() }).select().single();
      if (error) return json({ error: 'Erro ao salvar: ' + error.message }, 500);
      return json({ ok: true, apontamento: data });
    }
    if (acao === 'apontamento-excluir') {
      const { apontamento_id } = body;
      const { data: ap } = await admin.from('apontamentos').select('id').eq('id', apontamento_id).eq('obra_id', obra.id).maybeSingle();
      if (!ap) return json({ error: 'Apontamento não encontrado.' }, 404);
      const { data: mids } = await admin.from('fotos').select('url').eq('apontamento_id', apontamento_id);
      const marker = '/fotos-obras/';
      const paths = (mids || []).map((m: any) => { const i = m.url.indexOf(marker); return i > -1 ? decodeURIComponent(m.url.substring(i + marker.length)) : null; }).filter(Boolean) as string[];
      if (paths.length) await admin.storage.from('fotos-obras').remove(paths);
      await admin.from('apontamentos').delete().eq('id', apontamento_id);
      return json({ ok: true });
    }

    if (acao === 'excluir') {
      const { foto_id } = body;
      const { data: foto } = await admin.from('fotos').select('*').eq('id', foto_id).eq('obra_id', obra.id).maybeSingle();
      if (!foto) return json({ error: 'Arquivo não encontrado.' }, 404);
      const marker = '/fotos-obras/';
      const idx = foto.url.indexOf(marker);
      if (idx > -1) await admin.storage.from('fotos-obras').remove([decodeURIComponent(foto.url.substring(idx + marker.length))]);
      await admin.from('fotos').delete().eq('id', foto_id);
      return json({ ok: true });
    }

    // ---------- TERMO DE ACEITE (com opt-in LGPD) ----------
    if (acao === 'aceite') {
      const { assinatura_base64, nome, documento, optin } = body;
      if (!assinatura_base64 || !nome) return json({ error: 'Assinatura e nome são obrigatórios.' }, 400);
      // O termo é assinado UMA vez. Uma segunda assinatura (outro celular, ou a
      // página aberta de antes) trocava a do cliente e mandava de novo o "Termo
      // de conclusão assinado" no grupo (29/10, junto da trava do relatório).
      if (obra.aceite_em) return json({ ja_assinado: true, aceite_em: obra.aceite_em, aceite_nome: obra.aceite_nome, error: 'O termo desta obra já foi assinado.' }, 409);
      const bytes = Uint8Array.from(atob(assinatura_base64), (c) => c.charCodeAt(0));
      const path = `${obra.id}/assinatura-${Date.now()}.png`;
      const { error: eUp } = await admin.storage.from('fotos-obras').upload(path, bytes, { contentType: 'image/png' });
      if (eUp) return json({ error: 'Erro ao salvar assinatura: ' + eUp.message }, 500);
      const { data: pub } = admin.storage.from('fotos-obras').getPublicUrl(path);

      const agora = new Date().toISOString();
      const upd: Record<string, unknown> = {
        aceite_assinatura: pub.publicUrl, aceite_nome: nome,
        aceite_documento: documento || null, aceite_em: agora,
      };

      // Consentimento LGPD — só registra se o cliente marcou
      let consentiu = false;
      let txtOptin: string | null = null;
      if (optin === true) {
        const { data: txt } = await admin.from('config').select('valor').eq('chave', 'optin_texto').maybeSingle();
        txtOptin = txt?.valor || null;
        upd.optin_em = agora;
        upd.optin_texto = txtOptin;
        upd.optin_origem = 'termo';
        upd.optout_em = null;
        upd.optout_origem = null;
        consentiu = true;
      }

      // só grava se ninguém assinou entre a leitura lá de cima e aqui
      const { data: gravou, error: eGrav } = await admin.from('obras').update(upd)
        .eq('id', obra.id).is('aceite_em', null).select('id');
      if (eGrav || !gravou || !gravou.length) {
        await admin.storage.from('fotos-obras').remove([path]);
        if (eGrav) return json({ error: 'Erro ao registrar o aceite: ' + eGrav.message }, 500);
        const { data: atual } = await admin.from('obras').select('aceite_em, aceite_nome').eq('id', obra.id).maybeSingle();
        return json({ ja_assinado: true, aceite_em: atual?.aceite_em, aceite_nome: atual?.aceite_nome, error: 'O termo desta obra já foi assinado.' }, 409);
      }
      if (consentiu) {
        await admin.from('consentimentos').insert({
          obra_id: obra.id, acao: 'optin', texto: txtOptin,
          origem: 'termo', nome, documento: documento || null,
        });
      }

      if (obra.whatsapp_grupo_id) {
        const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
        const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
        const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
        if (ZI && ZT && ZC) {
          const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
          const hoje = new Date().toLocaleDateString('pt-BR');
          const linkRel = `https://obras.polarisenergiasolar.com/relatorio.html?id=${obra.slug}`;
          // o termo também segue a trilha: numa manutenção não se conclui instalação
          const oQue = (obra.trilha === 'manutencao') ? 'o atendimento' : 'a instalação';
          await fetchT(`${base}/send-text`, {
            method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
            body: JSON.stringify({ phone: obra.whatsapp_grupo_id,
              message: `✅ *Termo de conclusão assinado!*\n\nRecebemos o aceite de *${nome}* em ${hoje}, confirmando a conclusão d${oQue}. 🎉\n\n📄 O termo assinado já consta no relatório oficial da obra:\n${linkRel}\n\nObrigado pela confiança! ☀️\n\n*Equipe Polaris Energia Solar*` }),
          });
        }
      }
      return json({ ok: true, optin: consentiu });
    }

    // ---------- ENVIAR RELATÓRIO ----------
    if (acao === 'enviar') {
      if (!obra.whatsapp_grupo_id) return json({ error: 'Esta obra ainda não tem grupo de WhatsApp. Peça ao escritório para criar pelo painel.' }, 400);

      // O relatório vai ao cliente UMA vez. Até 29/10 havia o "enviar novamente"
      // (force), que pulava esta trava: a TANAKA (4745) recebeu o pacote inteiro
      // duas vezes em 20/10, com 23 s de diferença. Foto nova entra sozinha no
      // relatório, e o link que o cliente recebeu é o mesmo. `force` é ignorado.
      const { data: lock } = await admin.from('obras')
        .update({ relatorio_enviado_em: new Date().toISOString() })
        .eq('id', obra.id).is('relatorio_enviado_em', null).select('id');
      if (!lock || !lock.length) {
        return json({ ja_enviado: true, enviado_em: obra.relatorio_enviado_em, error: 'O relatório desta obra já foi enviado no grupo.' }, 409);
      }
      // nada chegou ao cliente: solta a trava para poder tentar de novo
      const soltar = () => admin.from('obras').update({ relatorio_enviado_em: null }).eq('id', obra.id);

      const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
      const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
      const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
      if (!ZI || !ZT || !ZC) {
        await soltar();
        return json({ error: 'Z-API não configurada.' }, 500);
      }

      const { data: fotos } = await admin.from('fotos').select('*, checklist_itens(titulo)').eq('obra_id', obra.id).order('item_id').order('criado_em');
      if (!fotos || !fotos.length) {
        await soltar();
        return json({ error: 'Nenhuma foto enviada ainda.' }, 400);
      }

      const trilha = obra.trilha || 'padrao';
      const ehManut = trilha === 'manutencao';
      const elet = trilha === 'eletroposto';

      const imagens = fotos.filter((f: any) => f.tipo !== 'video');
      const nVid = fotos.length - imagens.length;
      // os ids de destaque são da checklist de instalação; a manutenção tem a
      // dela, então ali vale o começo da sequência mesmo
      const idsDestaque = elet ? [24, 30] : [3, 5];
      // `destaque` (até 8) continua só para o grupo da equipe, lá embaixo (até 4)
      let destaque = ehManut ? [] : imagens.filter((f: any) => idsDestaque.includes(f.item_id));
      if (!destaque.length) destaque = imagens.slice(0, 3);
      destaque = destaque.slice(0, 8);

      // O relatório ao cliente em 5 mensagens (v20, 16/12; proposta das mensagens curtas, aprovada pelo
      // Vitor em 15/12: "pode fazer todas as recomendações"): a abertura com o primeiro nome, 3 fotos e
      // uma mensagem com o link do relatório, o pedido do OK e o próximo passo. Até a v19 eram até 11 no
      // mesmo minuto: a abertura com o nome completo e o contrato, até 8 fotos, o "Relatório oficial"
      // (com a etapa e o link de acompanhamento) e o pedido do OK à parte. O 5049 recebeu 10 em 16/12.
      // O texto segue a TRILHA, como o relatorio.html já faz: numa manutenção não se conclui instalação.
      const fotosCliente = escolherFotos(imagens, ehManut ? [] : idsDestaque);
      // o nome é o do resto das mensagens: o "chamar de" do cadastro ou o primeiro nome, só em
      // residencial e rural (obra_chamar); sem ele, a frase fica sem nome
      const { data: chamar } = await admin.rpc('obra_chamar', { p_obra: obra.id });
      const nome = String(chamar || '').trim();
      const titulo = ehManut
        ? (nome ? `${nome}, a manutenção do seu sistema está concluída!` : 'A manutenção do seu sistema está concluída!')
        : (nome ? `${nome}, sua instalação está pronta!` : 'Sua instalação está pronta!');
      const veja = fotosCliente.length ? ` Veja ${fotosCliente.length === 1 ? 'uma foto' : 'algumas fotos'} 👇` : '';
      const abertura = `${ehManut ? '🔧' : '☀️'} *${titulo}*${veja}`;

      const base = `https://api.z-api.io/instances/${ZI}/token/${ZT}`;
      const zH = { 'Content-Type': 'application/json', 'Client-Token': ZC };
      const gid = obra.whatsapp_grupo_id;
      const linkRel = `https://obras.polarisenergiasolar.com/relatorio.html?id=${obra.slug}`;

      // a abertura é a primeira coisa que o cliente vê: se ela não sair, nada saiu
      const r0 = await fetchT(`${base}/send-text`, { method: 'POST', headers: zH, body: JSON.stringify({
        phone: gid, message: abertura,
      })}).catch(() => null);
      if (!r0 || !r0.ok) {
        await soltar();
        return json({ error: 'O WhatsApp não aceitou a mensagem agora. Nada chegou ao cliente: tente enviar de novo em alguns minutos.' }, 502);
      }

      let enviadas = 0;
      for (const f of fotosCliente) {
        const cap = f.checklist_itens?.titulo || '';
        const r = await fetchT(`${base}/send-image`, { method: 'POST', headers: zH, body: JSON.stringify({ phone: gid, image: f.url, caption: cap }) }).catch(() => null);
        if (r && r.ok) enviadas++;
        await new Promise((res) => setTimeout(res, 900));
      }

      // A etapa de destino sai da TRILHA: 7 na padrão ("Vistoria e Conexão") e
      // no eletroposto ("Comissionamento"), 4 na manutenção ("Concluída").
      // Com o número chumbado o banco clampava e o nome da etapa saía vazio.
      const { data: etapasTrilha } = await admin.from('etapas')
        .select('numero,nome,icone,prazo_texto').eq('trilha', trilha).order('numero');
      const maxEtapa = (etapasTrilha || []).reduce((m: number, e: any) => Math.max(m, e.numero), 0);
      const etapaDestino = maxEtapa ? Math.min(ETAPA_POS_EXECUCAO, maxEtapa) : ETAPA_POS_EXECUCAO;

      let avancou = false; let proxNome = ''; let proxPrazo = '';
      if (obra.etapa_numero < etapaDestino) {
        const { error: eEt } = await admin.from('obras').update({ etapa_numero: etapaDestino }).eq('id', obra.id);
        if (!eEt) {
          avancou = true;
          const et = (etapasTrilha || []).find((e: any) => e.numero === etapaDestino);
          proxNome = `${et?.icone || ''} ${(et?.nome || '').replace('!', '')}`.trim();
          proxPrazo = et?.prazo_texto || '';
        }
      }

      // o que o relatório tem: "as 23 fotos, o vídeo e o termo de conclusão"
      const itensRel: string[] = [];
      if (imagens.length) itensRel.push(imagens.length === 1 ? 'a foto' : `as ${imagens.length} fotos`);
      if (nVid) itensRel.push(nVid === 1 ? 'o vídeo' : `os ${nVid} vídeos`);
      itensRel.push('o termo de conclusão');
      const listaRel = itensRel.length === 1 ? itensRel[0]
        : `${itensRel.slice(0, -1).join(', ')} e ${itensRel[itensRel.length - 1]}`;

      const linhas: string[] = [];
      // O pedido do OK sai UMA vez, junto do relatório, quando o termo não foi
      // assinado na obra (decisão do Vitor em 17/10, no ar em 02/12). É ele que abre a
      // janela do OK: aceite_pedido_em, que o processar_aceite_whatsapp aceita por 30
      // dias. Antes a janela abria na etapa 8, com ou sem relatório, e um "ok"
      // qualquer no grupo viraria aceite de relatório que não existia (armadilha 21).
      // Sem lembrete depois. Desde a v20 vai na mesma mensagem do link do relatório.
      if (!obra.aceite_em) linhas.push('Está tudo certo? *Responda OK* e registramos a sua aprovação.');
      // O próximo passo só sai quando a obra avançou agora, e só se a etapa tiver
      // nome -- sem nome a frase ficava "avançou para a etapa *.*", que foi o que o
      // cliente leu em 17/09. Na manutenção a etapa é "Concluída", e a abertura já disse.
      if (avancou && proxNome) {
        if (trilha === 'padrao' && etapaDestino === 7) {
          // Na etapa da vistoria (7 da padrão) o prazo genérico da tabela ("1 a 5
          // dias úteis") prometia um prazo que ainda nem começou: a vistoria só é
          // pedida depois, e quem avisa com a DATA certa é o painel, numa mensagem
          // só (cpfl_texto, Vitor 30/09). Aqui fica só o que vem a seguir.
          const conc = String(obra.concessionaria || '').trim() || 'concessionária de energia';
          linhas.push(obra.cpfl_solicitado_em
            // vistoria pedida ANTES da instalação (Vitor, 05/11): a obra ficou na
            // Execução e o cliente leu o prazo no aviso da vistoria. Aqui só lembra.
            ? lembreteVistoria(conc, obra.cpfl_solicitado_em, obra.cpfl_prazo_em)
            : `Próximo passo: pedir a vistoria da ${conc}. Avisamos aqui com a data.`);
        } else if (!ehManut) {
          const prazo = String(proxPrazo || '').trim().replace(/\.+$/, '');
          linhas.push(`Próximo passo: *${proxNome}*.${prazo ? ` ${prazo}.` : ''}`);
        }
      }
      // Leva a assinatura: é automática e não fecha pendência. O link de
      // acompanhamento (cliente.html) saiu daqui: ele vai em toda mensagem de etapa.
      const msgFinal = `📄 *O relatório tem ${listaRel}:*\n${linkRel}`
        + (linhas.length ? `\n\n${linhas.join('\n')}\n` : '\n\n')
        + '*Equipe Polaris Energia Solar* ☀️';
      const rF = await fetchT(`${base}/send-text`, { method: 'POST', headers: zH,
        body: JSON.stringify({ phone: gid, message: msgFinal }) }).catch(() => null);
      const relatorioOk = !!(rF && rF.ok);

      let pediuOk = false;
      if (!obra.aceite_em && relatorioOk) {
        pediuOk = true;
        await admin.from('obras').update({ aceite_pedido_em: hojeBR() }).eq('id', obra.id).is('aceite_em', null);
      }

      let avisoParceiro = false;
      const { data: info } = await admin.rpc('obra_para_instalador_grupo', { p_obra: obra.id });
      if (info?.instalador_grupo) {
        const fmtData = (d: string | null) => d ? String(d).split('-').reverse().join('/') : '—';
        const ficha = [
          `👤 Cliente: *${obra.cliente}*${obra.contrato ? ` · #${obra.contrato}` : ''}`,
          obra.endereco ? `📍 ${obra.endereco}` : null,
          obra.potencia_kwp ? `⚡ ${String(obra.potencia_kwp).replace('.', ',')} kWp` : null,
          obra.qtd_modulos ? `🔋 ${obra.qtd_modulos} módulos${obra.modelo_modulo ? ' · ' + obra.modelo_modulo : ''}` : null,
          obra.inversor_descricao ? `🔌 ${obra.inversor_descricao}` : null,
          obra.data_instalacao ? `📅 ${ehManut ? 'Atendimento' : 'Instalação'}: ${fmtData(obra.data_instalacao)}` : null,
        ].filter(Boolean).join('\n');
        const msgP = `✅ *Checklist concluído — obra registrada*\n\n${ficha}\n\n📸 ${imagens.length} foto${imagens.length > 1 ? 's' : ''}${nVid ? ` e ${nVid} vídeo${nVid > 1 ? 's' : ''}` : ''} no relatório\n📄 Relatório completo:\n${linkRel}\n\nO relatório foi enviado ao cliente. Valeu pelo trabalho, equipe! 💪\n\n*Polaris Energia Solar* ☀️`;
        const rp = await fetchT(`${base}/send-text`, { method: 'POST', headers: zH, body: JSON.stringify({ phone: info.instalador_grupo, message: msgP }) });
        avisoParceiro = rp.ok;
        for (const f of destaque.slice(0, 4)) {
          await fetchT(`${base}/send-image`, { method: 'POST', headers: zH, body: JSON.stringify({ phone: info.instalador_grupo, image: f.url, caption: f.checklist_itens?.titulo || '' }) });
          await new Promise((res) => setTimeout(res, 900));
        }
      }

      return json({ ok: true, enviadas, mensagens: 1 + enviadas + (relatorioOk ? 1 : 0), relatorio_ok: relatorioOk, total_fotos: imagens.length, videos: nVid, trilha, etapa_destino: etapaDestino, etapa_avancada: avancou, etapa_nome: proxNome, aviso_parceiro: avisoParceiro, pediu_ok: pediuOk });
    }

    return json({ error: 'Ação desconhecida.' }, 400);
  } catch (err) {
    return json({ error: 'Erro interno: ' + (err as Error).message }, 500);
  }
});
