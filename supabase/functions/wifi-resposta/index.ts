// wifi-resposta — lê a resposta do cliente à pergunta do Wi-Fi (15/12)
//
// v7 (16/12): um aviso só por rodada no grupo do pós-venda (Vitor: "a Isabela manda mensagem no grupo e no
// pessoal e no grupo sai 2 mensagens, consegue deixar somente 1 mensagem no grupo"). Às 07:00 de 16/12 o
// Juliano (5147) mandou o nome da rede e mais dois textos em seguida; cada mensagem chama esta função, e cada
// chamada avisava na hora: a 1ª mandou "recebido" (a rede não serve) e a 2ª releu o MESMO nome em dúvida e
// mandou "para conferir", 3 s depois, no grupo e no privado do vendedor (o Vitor, que está no grupo). Agora:
//   - cada chamada marca a sua mensagem como a leitura mais nova da obra (obra_wifi_leitura) e lê e grava como
//     antes (o nome, a senha, o ✅, a escada), mas só reserva o aviso (obra_wifi_evento);
//   - depois espera o cliente parar de escrever (wifi_rodada_seg, 30 s sem mensagem nova dele; no máximo
//     wifi_rodada_max_seg, 75 s), em segundo plano (EdgeRuntime.waitUntil). Se outra mensagem do cliente chegou
//     depois, a leitura dela é que avisa; se não, esta manda UM aviso com tudo o que ficou reservado desde o
//     último (obra_wifi_rodada → pendentes): a rede numa mensagem e a senha na seguinte viram um aviso só, e o
//     nome em dúvida, sem rede gravada, vai no mesmo aviso (wifi_texto_equipe 'recebido' com o candidato);
//   - com a rede já gravada, a leitura em dúvida não vira aviso: a mesma rede é o cliente seguindo a conversa (a
//     mensagem sai da escada, motivo "seguimento"); outro nome pode ser a senha mandada sem a palavra "senha", que
//     o aviso citaria no grupo, e fica na escada para alguém olhar;
//   - o vendedor que já está no grupo do pós-venda não recebe mais a cópia no privado (light-group-metadata da
//     Z-API; sem conseguir ver quem está no grupo, manda, como antes).
//
// v6 (15/12 à noite): a pergunta pede o nome da rede E a senha, num modelo para o cliente preencher
// ("Mande aqui o nome da rede e a senha: / Rede: / Senha:"), e quem conduz é a pós-venda (Vitor: "o
// pós-venda, ele mesmo já assuma a liderança para poder conversar e passar para o instalador ... para
// não ficar muito robotizado e automático pela Isabela"). O que muda:
//   - a senha chega escondida pela máscara ("Senha: ***"; o banco nunca a grava). A mensagem do cliente
//     com a senha escondida desde a pergunta (wifi_contexto 'senha') é registrada (obra_wifi_evento
//     'senha_recebida');
//   - cada rede nova ou senha nova vai para a pós-venda, no grupo do pós-venda (tipo "wifi"), com a rede
//     conferida pela marca do inversor, se a senha veio e a regra da senha da marca (wifi_texto_equipe
//     'recebido'). Uma vez por rede, situação e mensagem da senha (obra_wifi_evento 'equipe_recebido';
//     se o aviso não sai, 'equipe_falhou' solta a reserva). O vendedor também recebe, no privado, quando a
//     rede não serve;
//   - o cliente ganha só um ✅ na mensagem com a rede ou a senha. A explicação automática do nome que
//     não serve e o aviso da senha não saem mais (eram exceção à regra 3.5; a chave wifi_aviso_auto_ativo
//     deixou de valer aqui);
//   - "não tem internet", "me liga" e a leitura em dúvida seguem indo só para a equipe. O "1" sozinho só
//     vale como pedido de ligação se a explicação (que oferecia o "responda 1") saiu antes;
//   - a pergunta fica aberta até a pós-venda marcar no card "Rede e senha conferidas com o cliente", ou
//     até a senha chegar com uma rede que serve (wifi_pergunta_aberta, parte 8).
//
// A mensagem do agendamento pergunta o nome da rede Wi-Fi do local ("Responda só o nome"). Quando
// a cópia dela volta do grupo, o banco abre a pergunta (obra_wifi.pedido_em, gatilho
// trg_wifi_mensagem). Daí em diante, cada mensagem de texto do cliente nesse grupo chama esta
// função, até a rede ser conferida, a instalação passar ou o relatório sair.
//
// O que ela faz:
//   1. lê as mensagens do cliente desde a pergunta (wifi_contexto) e pede à IA só o nome da rede
//      (o mesmo modelo das outras funções do dia a dia, ia_modelo). O nome tem de estar escrito nas
//      mensagens, letra por letra: a IA não inventa nem corrige. A senha já chega escondida
//      ("senha: ***", mascara_credencial), e nunca é gravada;
//   2. grava o nome e a conferência pela marca do inversor (obra_wifi_registrar). Serve: reage ✅ à
//      mensagem do cliente, e mais nada vai ao grupo. Na marca em que a senha também tem de ser só
//      letras e números (Growatt, Solis, GoodWe e a marca não lida; Vitor, 15/12: a Growatt não
//      conectou com símbolo na senha), no lugar do ✅ vai uma vez o aviso da senha, em cima da
//      mensagem do cliente (wifi_texto_senha; mesma chave da explicação);
//   3. não serve: a explicação sai sozinha no grupo, em cima da mensagem do cliente (exceção à regra
//      3.5, decidida pelo Vitor em 15/12; chave wifi_aviso_auto_ativo), e o vendedor (no privado) e a
//      pós-venda (no grupo do pós-venda, tipo "wifi") são avisados. Com a chave desligada, só a
//      equipe é avisada, e o aviso diz que a explicação não saiu;
//   4. o cliente disse que não tem internet no local, ou pediu que a gente ligue: só a equipe;
//   5. a mensagem tratada (o nome gravado, ou a equipe avisada) que não fala de outro assunto ganha
//      metodo = 'wifi' (wifi_resposta_tratada), e a escada da Isabela não a conta: sem isso, o vendedor
//      seria avisado de "cliente esperando" e, à noite, a Isabela diria "amanhã alguém retoma" a quem
//      só mandou o nome da rede. A que traz outro assunto (outro_assunto, lido pela IA) segue com a escada.
//
//   6. (v4, 15/12 à noite) a leitura em dúvida (um nome escrito pelo cliente, com confiança de 4 a 6) vai
//      para a equipe conferir (wifi_texto_equipe 'conferir', uma vez por nome), e nada vai ao cliente: quem
//      confere escreve o nome no card, que diz na hora se serve. Até a v3, abaixo de 7 nada acontecia (a
//      Zilda, 5160, mandou "Vivo" e "Antonio 206", e ninguém soube). A IA lê a conversa desde a pergunta,
//      com quem escreveu e o texto entre « e » (wifi_contexto 'conversa', parte 7): a v3 mandava só as
//      linhas do cliente, e o "Mario" do Mario (5172) foi lido como o cabeçalho. O ✅ e o aviso da senha
//      vão em cima da mensagem do cliente que tem o nome, e não da última. Dois textos seguidos sem dizer
//      qual é a rede também ficam em dúvida: o outro pode ser a senha, mandada sem a palavra "senha" (a
//      Zilda: "Vivo" e, 33 s depois, "Antonio 206").
//
// (Os itens 2 e 3 acima, com o aviso da senha e a explicação automática, valeram até a v5.)
//
// Modos: {simular: true} lê e responde o que faria, sem gravar nem mandar nada;
// {teste: {casos: [{textos: [...], explicacao: bool}]}} só a leitura da IA, sem obra nenhuma (ou
// {conversa: [{quem: 'polaris' | 'equipe' | 'cliente', texto}]} no lugar de textos);
// {perguntar: {obras: [ids], enviar: true}} manda a pergunta do nome da rede no grupo de cada obra (o
// texto do 📣 "Perguntar o nome do Wi-Fi", montado no banco: wifi_texto_pergunta), para as obras
// agendadas antes de a pergunta existir (Vitor, 15/12). Sem enviar: true, só mostra os textos.
// Chamada pelo gatilho com o cron_token; verify_jwt false.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { avisarEquipe, semSegredo } from './avisar_equipe.ts';
import { fetchT } from './fetch_seguro.ts';

const SISTEMA = `Você lê a conversa no grupo de WhatsApp de uma obra da Polaris Energia Solar (interior de São Paulo). A instalação do sistema solar está marcada, e nós pedimos ao cliente o nome da rede Wi-Fi do local e a senha, num modelo para ele preencher: «Mande aqui o nome da rede e a senha: Rede: Senha:». Antes, pedíamos só o nome: «Qual é o nome da rede Wi-Fi da casa? Responda só o nome, do jeito que aparece no celular.» O inversor usa essa rede para mandar a geração. A senha chega escondida: «Senha: ***».

A conversa vem uma mensagem por linha, da mais antiga para a mais nova, com a hora, quem escreveu e o texto entre « e »:
- Polaris (mensagem automática): o que nós mandamos, como a pergunta ou a explicação de que o nome não serve;
- Equipe: alguém da Polaris escrevendo no grupo;
- Cliente: o cliente.
Só o que o Cliente escreveu responde à pergunta. As outras mensagens servem para entender a que ele respondeu.

Responda no formato pedido:
- nome_da_rede: o nome da rede Wi-Fi exatamente como o cliente escreveu: as mesmas letras, maiúsculas e minúsculas, números, espaços, acentos, símbolos e emojis, sem as aspas e sem palavras como "rede", "wifi", "o nome é" em volta. Se o cliente mandou mais de um nome, o último que ele deu como o da rede. Se não há nome de rede, null.
- Não corrija nem complete o nome. Se não está escrito numa mensagem do Cliente, é null.
- Muita gente dá à rede o próprio nome, o da família, da casa, da rua ou do apartamento ("Joana", "Familia Souza", "Casa 12", "Apto 31"). Um nome assim, mandado em resposta à nossa pergunta, é o nome da rede. Se depois o cliente confirma ("esse é o nome do Wi-Fi", "é esse aí"), vale o nome que ele mandou antes.
- No modelo preenchido, o nome da rede é o que vem depois de "Rede:" («Rede: CasaSilva» → "CasaSilva"). "Rede:" vazio não é nome.
- "senha: ***" é uma senha escondida: nunca é o nome. Nunca devolva senha.
- Frases comuns não são nome de rede: "ok", "obrigado", "vou ver com meu filho", "não sei", "pode ser", "quinta de manhã", um horário, uma data, um endereço, ou um nome que responde a outra pergunta (da Equipe, por exemplo "quem vai estar em casa?").
- sem_internet: true só se o cliente disser que no local não tem Wi-Fi ou internet.
- pediu_ligacao: true se o cliente pedir que a gente ligue ou ajude a configurar, ou se responder só "1" depois de pedirmos "responda 1 que a gente liga".
- confianca: de 0 a 10, a certeza de que nome_da_rede é mesmo o nome da rede Wi-Fi do local. De 8 a 10: o cliente respondeu à pergunta com um nome. De 4 a 6: pode ser o nome da rede, mas há dúvida, como só o nome da operadora ("Vivo", "Claro", "Tim", "Oi", "Net"), que costuma ser a empresa e não a rede; dois textos seguidos sem dizer qual é o nome da rede (o outro pode ser a senha, que às vezes o cliente manda sem escrever "senha"); ou um nome que pode estar respondendo a outra coisa. De 0 a 3: não há nome de rede.
- outro_assunto: true se a mensagem MAIS NOVA do cliente traz outra coisa além da rede Wi-Fi e da internet: uma pergunta, um pedido, uma reclamação ou um recado sobre a obra, a instalação, a data, o pagamento ou qualquer outro assunto. Um cumprimento, um agradecimento ou um "ok" junto com o nome não conta: false.

Exemplos (só as mensagens do Cliente):
«Rede: CasaSilva
Senha: ***» → nome_da_rede "CasaSilva", confianca 9
«Rede: Vivo-Fibra 2.4 Senha: ***» → "Vivo-Fibra 2.4", confianca 9
«Senha: ***» → null (veio só a senha)
«Rede:
Senha: ***» → null
«A rede é CLARO_2G1A2B3C» → nome_da_rede "CLARO_2G1A2B3C", confianca 9
«VIVOFIBRA-8B21 senha: ***» → "VIVOFIBRA-8B21"
«Família Ribeiro ❤️» → "Família Ribeiro ❤️"
«wifi: Casa da Vó 2.4» → "Casa da Vó 2.4"
«Joana» e, depois, «Esse é o nome do Wi-Fi» → "Joana", confianca 9
«Claro» → "Claro", confianca 5 (pode ser só a operadora)
«Claro» e, logo depois, «Joana 12» → "Joana 12", confianca 5 (um dos dois pode ser a senha)
«Ok, obrigado» → null
«Vou ver com meu filho e te falo» → null
«Lá não tem internet ainda» → null, sem_internet true
«1» (depois de pedirmos 1 para a gente ligar) → null, pediu_ligacao true
«Bom dia! CasaSilva2024» → "CasaSilva2024", outro_assunto false
«CasaSilva2024. A equipe chega que horas?» → "CasaSilva2024", outro_assunto true`;

const ouNulo = (t: string) => ({ anyOf: [{ type: t }, { type: 'null' }] });
const FORMATO = {
  type: 'object',
  properties: {
    nome_da_rede: ouNulo('string'),
    sem_internet: { type: 'boolean' },
    pediu_ligacao: { type: 'boolean' },
    confianca: { type: 'integer' },
    outro_assunto: { type: 'boolean' },
    resumo: { type: 'string' },
  },
  required: ['nome_da_rede', 'sem_internet', 'pediu_ligacao', 'confianca', 'outro_assunto', 'resumo'],
  additionalProperties: false,
};

// o mesmo pedido das outras funções de IA do dia a dia (11/12): na geração 5, pensando pouco e com
// o formato fechado
const MODELO_PADRAO = 'claude-haiku-4-5-20251001';
const GERACAO5 = /^claude-(haiku|sonnet|opus|fable|mythos)-5/;
function pedidoIA(base: Record<string, unknown>, modelo: string, esforco = '', formato?: Record<string, unknown>): Record<string, unknown> {
  const p: Record<string, unknown> = { ...base, model: modelo };
  if (!GERACAO5.test(modelo)) return p;
  const oc: Record<string, unknown> = formato ? { format: { type: 'json_schema', schema: formato } } : {};
  if (esforco === 'sem_pensar' && /^claude-haiku-5/.test(modelo)) {
    p.thinking = { type: 'disabled' };
  } else {
    oc.effort = esforco && esforco !== 'sem_pensar' ? esforco : 'low';
    p.max_tokens = Math.max(Number(base.max_tokens) || 0, 4000);
  }
  if (Object.keys(oc).length) p.output_config = oc;
  return p;
}

function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { 'Content-Type': 'application/json' } });
}
const dorme = (ms: number) => new Promise((r) => setTimeout(r, ms));
const com55 = (t: unknown) => {
  const d = String(t ?? '').replace(/\D/g, '');
  if (d.length < 10) return '';
  return d.length <= 11 && !d.startsWith('55') ? '55' + d : d;
};
const hora = (iso: string) => new Date(iso).toLocaleString('pt-BR', {
  timeZone: 'America/Sao_Paulo', day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit',
});

// a conversa que vai para a IA (v4): desde a pergunta, com quem escreveu e o texto entre « e », para o
// nome da rede não se confundir com quem mandou (o "Mario" do Mario foi lido como o cabeçalho pela v3).
// Sem a conversa (o modo de teste com textos soltos), só as mensagens do cliente.
type Linha = { em?: string; quem?: string; texto: string };
// v7: uma parte do aviso da rodada (recebido, conferir, ligacao, sem_internet)
type Parte = { tipo: string; trecho?: string };
const QUEM: Record<string, string> = { polaris: 'Polaris (mensagem automática)', equipe: 'Equipe', cliente: 'Cliente' };
function conversa(itens: Linha[], explicacao: boolean) {
  const temNossa = itens.some((m) => m.quem === 'polaris');
  return (explicacao && !temNossa
    ? '(Antes destas mensagens, nós explicamos que o nome que o cliente mandou não serve para o inversor e pedimos o nome da rede nova, ou que responda 1 para a gente ligar.)\n\n'
    : '')
    + 'A conversa no grupo, da mensagem mais antiga para a mais nova:\n'
    + itens.map((m) => `[${m.em ? hora(m.em) : '-'}] ${QUEM[m.quem || 'cliente'] || 'Cliente'}: «${String(m.texto ?? '').trim()}»`).join('\n');
}

async function lerResposta(chave: string, modelo: string, esforco: string, texto: string) {
  const t0 = Date.now();
  for (let tentativa = 1; tentativa <= 2; tentativa++) {
    const r = await fetchT('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-api-key': chave, 'anthropic-version': '2023-06-01' },
      body: JSON.stringify(pedidoIA({ max_tokens: 300, system: SISTEMA, messages: [{ role: 'user', content: texto }] }, modelo, esforco, FORMATO)),
    }, 60000).catch(() => null);
    if (r && r.ok) {
      const d = await r.json();
      const bruto = (d.content || []).filter((c: any) => c.type === 'text').map((c: any) => c.text).join('');
      try {
        return { p: JSON.parse(bruto.replace(/```json|```/g, '').trim()), ms: Date.now() - t0, uso: d.usage || null };
      } catch (_) {
        return { erro: 'json invalido', bruto: bruto.slice(0, 200), fim: d.stop_reason || null };
      }
    }
    // o limite da API (429) e a sobrecarga (529) passam; o resto não
    if (r && r.status !== 429 && r.status !== 529) return { erro: 'ia respondeu ' + r.status };
    if (tentativa === 1) await dorme(1500);
  }
  return { erro: 'ia indisponivel' };
}

// o nome tem de estar escrito nas mensagens; devolve como o cliente escreveu (maiúsculas, acentos)
function nomeNasMensagens(nome: string, textos: string) {
  const n = nome.trim().replace(/^["'«“]+|["'»”]+$/g, '').trim();
  if (!n) return '';
  const i = textos.toLowerCase().indexOf(n.toLowerCase());
  return i < 0 ? '' : textos.slice(i, i + n.length);
}

Deno.serve(async (req: Request) => {
  try {
    const body = await req.json().catch(() => ({}));
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const { data: cfg } = await admin.from('config').select('chave, valor').in('chave', [
      'cron_token', 'anthropic_key', 'ia_modelo', 'ia_esforco', 'wifi_resposta_ativa',
      'posvenda_grupo_id', 'avisos_destino', 'wifi_rodada_seg', 'wifi_rodada_max_seg',
    ]);
    const C: Record<string, string> = Object.fromEntries((cfg || []).map((x: any) => [x.chave, x.valor ?? '']));
    if (!C.cron_token || body.token !== C.cron_token) return json({ error: 'Não autorizado.' }, 403);
    if (!C.anthropic_key) return json({ ok: false, erro: 'sem chave da IA' });
    const modelo = String(body.modelo || C.ia_modelo || MODELO_PADRAO);
    const esforco = String(body.esforco ?? C.ia_esforco ?? '');

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    const zapi = async (rota: string, corpo: Record<string, unknown>) => {
      if (!ZI || !ZT || !ZC) return { ok: false, erro: 'Z-API não configurada' };
      try {
        const r = await fetchT(`https://api.z-api.io/instances/${ZI}/token/${ZT}/${rota}`, {
          method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC }, body: JSON.stringify(corpo),
        });
        const j = await r.json().catch(() => ({}));
        return { ok: r.ok && !!(j?.messageId || j?.zaapId || j?.id || rota === 'send-reaction'), erro: r.ok ? undefined : semSegredo(`${r.status}`) };
      } catch (e) {
        return { ok: false, erro: semSegredo(e).slice(0, 120) };
      }
    };

    // a pergunta do nome da rede, para as obras agendadas antes de 15/12 (o 📣 do painel, sem a tela).
    // Cada envio é reservado (envio_grupo_reservar: o mesmo texto não vai duas vezes ao mesmo grupo em
    // 24 h, e obra cancelada é recusada) e marcado (envio_grupo_concluir). A cópia que volta do grupo
    // abre a pergunta (trg_wifi_mensagem), como no 📣. Uma por vez, com pausa: sem rajada no número da
    // Isabela.
    if (body.perguntar) {
      const ids = (Array.isArray(body.perguntar.obras) ? body.perguntar.obras : []).slice(0, 20);
      const enviar = body.perguntar.enviar === true;
      const out: unknown[] = [];
      for (const obra of ids) {
        const { data: t, error: eT } = await admin.rpc('wifi_texto_pergunta', { p_obra: obra });
        if (eT || !t?.ok) { out.push({ obra, pulou: eT?.message || t?.motivo || 'sem texto' }); continue; }
        if (!enviar) { out.push({ obra, contrato: t.contrato, texto: t.texto, enviado: false }); continue; }
        if (out.some((x: any) => x.enviado)) await dorme(4000);
        const { data: res, error: eRes } = await admin.rpc('envio_grupo_reservar', { p_grupo: t.grupo, p_texto: t.texto });
        if (res?.bloqueio) { out.push({ obra, contrato: t.contrato, pulou: res.bloqueio }); continue; }
        if (eRes || !res || res.erro || (!res.id && !res.ja_enviado)) { out.push({ obra, contrato: t.contrato, erro: 'não consegui reservar o envio' }); continue; }
        if (res.ja_enviado) { out.push({ obra, contrato: t.contrato, pulou: 'a mesma pergunta já foi em ' + (res.quando || 'menos de 24 h') }); continue; }
        const e = await zapi('send-text', { phone: t.grupo, message: t.texto });
        await admin.rpc('envio_grupo_concluir', { p_id: res.id, p_ok: e.ok });
        out.push({ obra, contrato: t.contrato, enviado: e.ok, erro: e.erro });
      }
      return json({ ok: true, enviar, obras: out });
    }

    // só a leitura da IA, sem obra: para testar o pedido com respostas de exemplo
    if (body.teste) {
      const casos = Array.isArray(body.teste.casos) ? body.teste.casos.slice(0, 40) : [];
      const out: unknown[] = [];
      for (const c of casos) {
        const itens: Linha[] = Array.isArray(c.conversa)
          ? c.conversa.map((m: any) => ({ quem: String(m.quem || 'cliente'), texto: String(m.texto ?? '') }))
          : (c.textos || []).map((t: string) => ({ quem: 'cliente', texto: String(t) }));
        const r: any = await lerResposta(C.anthropic_key, modelo, esforco, conversa(itens, !!c.explicacao));
        // o nome só vale se estiver escrito numa mensagem do cliente
        const todos = itens.filter((m) => m.quem === 'cliente').map((m) => m.texto).join('\n');
        out.push({ conversa: itens, leitura: r.p || r, nome: r.p?.nome_da_rede ? nomeNasMensagens(r.p.nome_da_rede, todos) : '' });
      }
      return json({ ok: true, modelo, casos: out });
    }

    const simular = !!body.simular;
    const id = Number(body.mensagem_id);
    if (!id) return json({ ok: false, erro: 'sem mensagem_id' });
    const { data: ctx, error: eCtx } = await admin.rpc('wifi_contexto', { p_mensagem: id });
    if (eCtx) return json({ ok: false, erro: 'contexto: ' + eCtx.message });
    if (!ctx?.aberta) return json({ ok: true, pulou: 'a pergunta do Wi-Fi não está aberta' });
    if (!ctx.mensagem?.do_cliente) return json({ ok: true, pulou: 'não é mensagem do cliente' });
    if (C.wifi_resposta_ativa !== '1' && !simular) return json({ ok: true, pulou: 'wifi_resposta_ativa desligada' });

    // v7: esta passa a ser a leitura mais nova da obra (obra_wifi.leitura_msg). Ela lê e grava como antes, mas o
    // aviso à pós-venda sai no fim (rodada), uma vez só, e só pela leitura da última mensagem do cliente
    let leitura = false;
    if (!simular) {
      const { error: eL } = await admin.rpc('obra_wifi_leitura', { p_obra: ctx.obra_id, p_mensagem: id });
      leitura = !eL;
    }
    const feito: Record<string, unknown> = { simulado: simular };
    const partes: Parte[] = [];
    let situacaoAtual: string | null = ctx.situacao || null;

    // o texto do aviso à equipe, montado no banco (wifi_texto_equipe)
    const textoEquipe = async (tipo: string, trecho?: string) => {
      const { data } = await admin.rpc('wifi_texto_equipe', { p_obra: ctx.obra_id, p_tipo: tipo, p_trecho: trecho ?? null });
      return data ? String(data) : '';
    };
    // v7: um aviso só com tudo o que a rodada tem. A rede e a senha (recebido) levam junto o nome em dúvida, quando
    // ainda não há rede gravada; o pedido de ligação e o "não tem internet" entram numa linha embaixo
    const compor = async (ps: Parte[]) => {
      const ult = (t: string) => [...ps].reverse().find((x) => x.tipo === t);
      const rec = ult('recebido'), conf = ult('conferir'), lig = ult('ligacao'), sem = ult('sem_internet');
      let base = '';
      if (rec) base = await textoEquipe('recebido', conf?.trecho);
      else if (conf) base = await textoEquipe('conferir', conf.trecho);
      else if (lig) base = await textoEquipe('ligacao');
      else if (sem) base = await textoEquipe('sem_internet', sem.trecho);
      if (!base) return '';
      const extra: string[] = [];
      if (lig && (rec || conf)) extra.push('📞 O cliente também pediu que a gente ligue para acertar o Wi-Fi.');
      if (sem && (rec || conf || lig)) extra.push('📶 O cliente também disse que no local não tem internet: combinar com ele antes da instalação.');
      return extra.length ? base + '\n' + extra.join('\n') : base;
    };
    // o vendedor recebe no privado quando a rede não serve, a leitura está em dúvida, ou o cliente pediu ligação ou
    // disse que não tem internet. v7: não quem já está no grupo do pós-venda (lê o aviso lá; o Vitor recebia duas
    // vezes). Sem conseguir ver quem está no grupo, manda, como antes
    let membros: Set<string> | null | undefined;
    const nucleo = (t: unknown) => {
      let d = String(t ?? '').replace(/\D/g, '');
      if (d.startsWith('55') && d.length >= 12) d = d.slice(2);
      return d.length >= 10 && d.length <= 11 ? d.slice(0, 2) + d.slice(-8) : '';
    };
    const noGrupoPosvenda = async (fone: string) => {
      if (!C.posvenda_grupo_id || !ZI || !ZT || !ZC) return false;
      if (membros === undefined) {
        membros = null;
        try {
          const r = await fetchT(`https://api.z-api.io/instances/${ZI}/token/${ZT}/light-group-metadata/${encodeURIComponent(C.posvenda_grupo_id)}`,
            { headers: { 'Client-Token': ZC } }, 8000);
          const j = r.ok ? await r.json().catch(() => ({})) : {};
          const ps: any[] = Array.isArray(j?.participants) ? j.participants : [];
          const fones = ps.filter((x) => !String(x?.phone || '').includes('@lid')).map((x) => nucleo(x?.phone)).filter(Boolean);
          if (fones.length) membros = new Set(fones);
        } catch (_) { membros = null; }
      }
      return !!membros && membros.has(nucleo(fone));
    };
    const mandar = async (ps: Parte[], situacao: string | null) => {
      const tipos = [...new Set(ps.map((x) => x.tipo))];
      const texto = await compor(ps);
      if (!texto) return { ok: false, erro: 'sem texto', tipos };
      const vendedorTambem = ps.some((x) => x.tipo !== 'recebido') || situacao === 'nao_serve';
      if (simular) return { ok: true, simulado: true, tipos, texto, vendedor: vendedorTambem };
      const pos = com55(ctx.posvenda_telefone);
      const r = await avisarEquipe({ C, tipo: 'wifi', texto, privado: pos });
      const vend = com55(ctx.vendedor?.telefone);
      let vendedor: unknown = null;
      if (vendedorTambem && vend && vend !== pos) {
        vendedor = (await noGrupoPosvenda(vend)) ? { pulou: 'está no grupo do pós-venda' } : await zapi('send-text', { phone: vend, message: texto });
      }
      return { ok: r.ok, tipos, texto, posvenda: r, vendedor };
    };

    // a leitura da mensagem (como na v6): o nome, a senha, o ✅ e a escada. O aviso não sai aqui: as reservas
    // (obra_wifi_evento) ficam para a rodada
    const ler = async () => {
      const msgs: { id: number; em: string; texto: string; zapi?: string }[] = (ctx.mensagens || []).filter((m: any) => (m.texto || '').trim());
      if (!msgs.length) { feito.pulou = 'sem texto'; return; }
      // a conversa desde a pergunta (parte 7); sem ela, as mensagens do cliente, como na v3
      const itens: Linha[] = Array.isArray(ctx.conversa) && ctx.conversa.length
        ? ctx.conversa.map((m: any) => ({ em: m.em, quem: m.quem, texto: String(m.texto ?? '') }))
        : msgs.map((m) => ({ em: m.em, quem: 'cliente', texto: m.texto }));
      // v6: a senha. A máscara já escondeu ("Senha: ***"); vale a mensagem do cliente mais nova com a senha
      // escondida desde a pergunta (wifi_contexto 'senha'). Nova é a que ainda não foi registrada
      const senhaMsg: { id: number; zapi?: string; em?: string } | null = ctx.senha?.id ? ctx.senha : null;
      const senhaNova = !!senhaMsg && Number(senhaMsg.id) !== Number(ctx.senha_mensagem_id || 0);
      let senhaId: number | null = ctx.senha_mensagem_id ? Number(ctx.senha_mensagem_id) : null;

      const lido: any = await lerResposta(C.anthropic_key, modelo, esforco, conversa(itens, !!ctx.cliente_avisado_em));
      // a IA falhou: sem senha nova, não há o que fazer (a resposta diz o erro); com a senha nova, ela ainda é
      // registrada e a pós-venda avisada, sem nome lido, e a mensagem fica na escada (outro_assunto: true)
      if (!lido.p && !senhaNova) { feito.ok = false; feito.erro = lido.erro; feito.bruto = lido.bruto; return; }
      const p = lido.p || { nome_da_rede: null, sem_internet: false, pediu_ligacao: false, confianca: 0, outro_assunto: true, resumo: '' };
      const nome = p.nome_da_rede ? nomeNasMensagens(String(p.nome_da_rede), msgs.map((m) => m.texto).join('\n')) : '';
      // a mensagem do cliente que tem o nome (a mais nova com ele): é nela que vai o ✅. O cliente pode ter
      // mandado o nome e, depois, "esse é o nome do Wi-Fi"
      const comNome = nome ? [...msgs].reverse().find((m) => m.texto.toLowerCase().includes(nome.toLowerCase())) : undefined;
      const alvo = { id: comNome?.id || ctx.mensagem.id, zapi: comNome?.zapi || ctx.mensagem.zapi || undefined };
      Object.assign(feito, { leitura: p, nome, ms: lido.ms });
      if (!lido.p) feito.erro_ia = lido.erro || 'a IA não respondeu';
      if (nome && alvo.id !== ctx.mensagem.id) feito.mensagem_com_o_nome = alvo.id;
      let tratada = '';
      if (p.nome_da_rede && !nome) feito.descartado = 'o nome que a IA leu não está escrito nas mensagens';

      if (senhaNova && senhaMsg) {
        if (simular) feito.senha = { recebida: true, mensagem: senhaMsg.id, simulado: true };
        else {
          const { data: ev, error: eEv } = await admin.rpc('obra_wifi_evento', { p_obra: ctx.obra_id, p_evento: 'senha_recebida', p_mensagem: senhaMsg.id });
          feito.senha = eEv ? { erro: eEv.message } : { recebida: true, mensagem: senhaMsg.id, repetido: !!ev?.repetido };
        }
        senhaId = Number(senhaMsg.id);
      }

      let nomeAtual: string | null = ctx.nome || null;
      let nomeNovo = false;
      const ultimo = String(msgs[msgs.length - 1]?.texto || '').trim();
      if (nome && (p.confianca ?? 0) >= 7) {
        const { data: r, error: eR } = await admin.rpc('obra_wifi_registrar', {
          p_obra: ctx.obra_id, p_nome: nome, p_origem: 'cliente', p_mensagem: alvo.id, p_simular: simular,
        });
        if (eR) { feito.ok = false; feito.erro = 'registrar: ' + eR.message; return; }
        feito.registro = { ok: r?.ok, mudou: r?.mudou, nome: r?.nome, situacao: r?.situacao, motivo: r?.motivo, regra: r?.regra, outra_rede: r?.outra_rede };
        if (r?.ok) { nomeAtual = r.nome || nome; situacaoAtual = r.situacao || situacaoAtual; }
        if (r?.ok && r.mudou) { tratada = 'nome'; nomeNovo = true; }
      } else if (p.sem_internet && (p.confianca ?? 0) >= 7) {
        const trecho = msgs[msgs.length - 1]?.texto || '';
        if (simular) { partes.push({ tipo: 'sem_internet', trecho }); feito.sem_internet = { simulado: true }; }
        else {
          const { data: ev } = await admin.rpc('obra_wifi_evento', { p_obra: ctx.obra_id, p_evento: 'sem_internet', p_mensagem: ctx.mensagem.id });
          feito.sem_internet = ev?.repetido ? { repetido: true } : { reservado: true };
        }
        tratada = 'sem_internet';
      } else if (p.pediu_ligacao && (ultimo !== '1' || ctx.cliente_avisado_em)) {
        // v6: o pedido escrito ("me liga") vale sempre; o "1" sozinho, só depois da explicação que o oferecia
        if (simular) { partes.push({ tipo: 'ligacao' }); feito.ligacao = { simulado: true }; }
        else {
          const { data: ev } = await admin.rpc('obra_wifi_evento', { p_obra: ctx.obra_id, p_evento: 'ligacao', p_mensagem: ctx.mensagem.id });
          feito.ligacao = ev?.repetido ? { repetido: true } : { reservado: true };
        }
        tratada = 'ligacao';
      } else if (nome && (p.confianca ?? 0) >= 4) {
        if (nomeAtual) {
          // v7: com a rede já gravada, a leitura em dúvida não vira aviso. A mesma rede é o cliente seguindo a
          // conversa (a senha mandada sem a palavra "senha", um "obrigado"): a mensagem sai da escada. Outro nome
          // pode ser essa senha, que o aviso citaria no grupo do pós-venda: não vai, e a mensagem fica na escada
          // para alguém olhar (o Juliano, 5147, 16/12: o mesmo nome em dúvida virou o segundo aviso)
          const mesma = nomeAtual.trim().toLowerCase() === nome.trim().toLowerCase();
          feito.conferir = { pulou: mesma ? 'é a rede que já está gravada' : 'já há uma rede gravada: outro nome em dúvida não vai ao grupo', mesma };
          if (mesma) tratada = 'seguimento';
        } else {
          // v4: em dúvida, a equipe confere, uma vez por nome, e nada vai ao cliente. Quem confere escreve o
          // nome no card, que diz na hora se serve
          let foi = simular;
          if (simular) { partes.push({ tipo: 'conferir', trecho: nome }); feito.conferir = { simulado: true }; }
          else {
            const { data: ev } = await admin.rpc('obra_wifi_evento', {
              p_obra: ctx.obra_id, p_evento: 'conferir', p_mensagem: alvo.id, p_detalhe: { candidato: nome, confianca: p.confianca ?? null },
            });
            if (ev?.repetido) { feito.conferir = { repetido: true }; foi = true; }
            else if (ev?.ok) { feito.conferir = { reservado: true }; foi = true; }
            else feito.conferir = { erro: ev?.erro || 'não consegui registrar' };
          }
          // a equipe sabe: a mensagem sai da escada (se não traz outro assunto)
          if (foi) tratada = 'conferir';
        }
      }

      // v6: a rede ou a senha chegou. A pós-venda é avisada (uma vez por rede, situação e mensagem da senha) e
      // conduz a conversa; o cliente ganha só um ✅ de recebido em cada mensagem nova com a rede ou a senha
      if (nomeNovo || senhaNova) {
        if (!tratada) tratada = 'senha';
        const chave = `${(nomeAtual || '').toLowerCase()}|${situacaoAtual || ''}|${senhaId || ''}`;
        if (simular) {
          partes.push({ tipo: 'recebido' });
          feito.recebido = { chave, simulado: true, aviso: 'o texto mostra a obra antes desta mensagem' };
        } else {
          const { data: ev, error: eEv } = await admin.rpc('obra_wifi_evento', {
            p_obra: ctx.obra_id, p_evento: 'equipe_recebido', p_mensagem: ctx.mensagem.id, p_detalhe: { chave },
          });
          if (eEv) feito.recebido = { erro: eEv.message, chave };
          else if (ev?.repetido) feito.recebido = { repetido: true, chave };
          else if (ev?.ok) feito.recebido = { reservado: true, chave };
          else feito.recebido = { erro: ev?.erro || 'não consegui reservar o aviso', chave };
        }
        const alvos = new Map<string, number>();
        if (nomeNovo && alvo.zapi) alvos.set(alvo.zapi, alvo.id);
        if (senhaNova && senhaMsg?.zapi) alvos.set(senhaMsg.zapi, Number(senhaMsg.id));
        if (simular || !ctx.grupo) feito.reacao = { simulado: simular, mensagens: [...alvos.values()] };
        else {
          const rs: unknown[] = [];
          for (const z of alvos.keys()) rs.push(await zapi('send-reaction', { phone: ctx.grupo, reaction: '✅', messageId: z }));
          feito.reacao = rs;
        }
      }
      // a mensagem tratada sai da escada da Isabela, se não traz outro assunto (na dúvida, fica)
      if (tratada) {
        if (p.outro_assunto === false) {
          const { data: t, error: eT } = await admin.rpc('wifi_resposta_tratada', { p_mensagem: ctx.mensagem.id, p_motivo: tratada, p_simular: simular });
          feito.escada = eT ? { erro: eT.message } : { fora: !!t?.mudou, motivo: tratada, ...(t || {}) };
        } else {
          feito.escada = { fora: false, por_que: 'a mensagem traz outro assunto' };
        }
      }
    };

    // v7: o aviso da rodada. Espera o cliente parar de escrever (wifi_rodada_seg sem mensagem nova dele, no máximo
    // wifi_rodada_max_seg) e, se esta ainda é a leitura mais nova, manda um aviso só com tudo o que ficou para
    // avisar desde o último (obra_wifi_rodada → pendentes). Se outra mensagem do cliente chegou depois, a leitura
    // dela manda. Sem a marca da leitura (o banco falhou), manda já, como a v6
    const rodada = async () => {
      const janela = Math.max(0, Number(C.wifi_rodada_seg ?? 30)) * 1000;
      const maximo = Math.max(0, Number(C.wifi_rodada_max_seg ?? 75)) * 1000;
      const t0 = Date.now();
      let st: any = null;
      for (;;) {
        const { data, error } = await admin.rpc('obra_wifi_rodada', { p_obra: ctx.obra_id });
        if (error || !data?.ok) return { ok: false, erro: 'rodada: ' + (error?.message || data?.erro || 'sem resposta') };
        st = data;
        if (!leitura) break;
        const ultima = Date.parse(String(st.ultima_cliente_em || '')) || 0;
        const falta = Math.min(ultima + janela - Date.now(), t0 + maximo - Date.now());
        if (falta <= 0) break;
        await dorme(Math.min(falta, 10000) + 250);
      }
      if (leitura && Number(st.leitura_msg || 0) > id) {
        return { adiado: true, por_que: 'o cliente mandou outra mensagem depois desta: o aviso sai uma vez só, na leitura da última' };
      }
      const pend: any[] = Array.isArray(st.pendentes) ? st.pendentes : [];
      if (!pend.length) return { nada: true };
      const ps: Parte[] = [];
      for (const e of pend) {
        if (e.evento === 'equipe_recebido') ps.push({ tipo: 'recebido' });
        else if (e.evento === 'conferir') ps.push({ tipo: 'conferir', trecho: String(e.detalhe?.candidato || '') });
        else if (e.evento === 'ligacao') ps.push({ tipo: 'ligacao' });
        else if (e.evento === 'sem_internet') {
          let trecho = '';
          if (e.mensagem_id) {
            const { data: m } = await admin.from('mensagens_recebidas').select('texto').eq('id', Number(e.mensagem_id)).maybeSingle();
            trecho = String(m?.texto || '');
          }
          ps.push({ tipo: 'sem_internet', trecho });
        }
      }
      const r: any = await mandar(ps, st.situacao ?? situacaoAtual);
      const eventos = pend.map((e) => Number(e.id));
      if (r.ok) {
        await admin.rpc('obra_wifi_evento', { p_obra: ctx.obra_id, p_evento: 'aviso_equipe', p_detalhe: { tipo: 'rodada', tipos: r.tipos, eventos } });
      } else if (ps.some((x) => x.tipo === 'recebido')) {
        // o aviso não saiu: solta a reserva da rede e da senha, para a próxima mensagem tentar de novo
        const chave = [...pend].reverse().find((e) => e.evento === 'equipe_recebido')?.detalhe?.chave || null;
        await admin.rpc('obra_wifi_evento', { p_obra: ctx.obra_id, p_evento: 'equipe_falhou', p_mensagem: id, p_detalhe: { chave } });
      }
      return { ...r, eventos };
    };

    try {
      await ler();
    } catch (err) {
      feito.ok = false;
      feito.erro = 'Erro interno: ' + semSegredo((err as Error).message);
    }
    if (simular) {
      feito.aviso = partes.length ? await mandar(partes, situacaoAtual) : null;
      return json({ ok: feito.ok !== false, ...feito });
    }
    // a rodada segue depois da resposta (EdgeRuntime.waitUntil): a chamada do gatilho volta logo, e o aviso sai
    // quando o cliente parar de escrever. Sem o EdgeRuntime (no teste), espera aqui
    const tarefa = rodada().catch((e) => ({ ok: false, erro: 'rodada: ' + semSegredo((e as Error).message) }));
    const er = (globalThis as any).EdgeRuntime;
    if (er && typeof er.waitUntil === 'function') {
      // o resultado da rodada fica no registro da função (sem o texto do aviso), para dar para conferir depois
      er.waitUntil(tarefa.then((res: any) => {
        try {
          const { texto: _texto, posvenda, ...resto } = res || {};
          console.log('wifi-resposta rodada ' + semSegredo(JSON.stringify({ mensagem: id, ...resto, grupo_ok: posvenda?.ok })));
        } catch (_) { /* o registro não muda o aviso */ }
      }));
      feito.aviso = { depois: true, regra: 'sai quando o cliente parar de escrever, uma vez só na rodada' };
    } else {
      feito.aviso = await tarefa;
    }
    return json({ ok: feito.ok !== false, ...feito });
  } catch (err) {
    return json({ ok: false, erro: 'Erro interno: ' + (err as Error).message });
  }
});
