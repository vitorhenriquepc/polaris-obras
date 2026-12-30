import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { avisarEquipe, semSegredo } from './avisar_equipe.ts';
import { fetchR } from './fetch_seguro.ts';

const BASE = 'https://api.solarview.com.br/v2';
const UA = 'POLARISENERGIASOLAR (polarisenergiasolar; engenharia@polarisenergiasolar.com)';

// 12/12: a resposta passa pela semSegredo (avisar_equipe.ts): o erro de rede da Z-API traz o token na URL
function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), {
    status: s,
    headers: {
      'Content-Type': 'application/json',
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
      'Access-Control-Allow-Methods': 'POST, OPTIONS',
    },
  });
}

async function pegarToken(admin: any, C: Record<string, string>) {
  const idade = C.solarview_token_em ? (Date.now() - new Date(C.solarview_token_em).getTime()) / 86400000 : 999;
  if (C.solarview_token && idade < 6) return C.solarview_token;
  const r = await fetchR(`${BASE}/authenticate`, {
    headers: {
      'solarview-apikey': C.solarview_apikey,
      'Authorization': 'Basic ' + btoa(`${C.solarview_user}:${C.solarview_senha}`),
      'User-Agent': UA,
    },
  });
  if (!r.ok) return null;
  const d = await r.json();
  const tk = d['solarview-token'];
  if (tk) {
    await admin.from('config').upsert([
      { chave: 'solarview_token', valor: tk },
      { chave: 'solarview_token_em', valor: new Date().toISOString() },
    ]);
  }
  return tk || null;
}

// Baixa o portfolio inteiro do SolarView. Usado pelo vinculador automatico e
// pelo modo `listar`, que a tela chama para oferecer as usinas por NOME em vez
// de pedir um id que ninguem sabe de cor.
async function baixarPortfolio(tk: string) {
  const lista: any[] = [];
  let pagina = 1, totalPaginas = 1;
  while (pagina <= totalPaginas && pagina <= 30) {
    const r = await fetchR(`${BASE}/portfolio/1/consumerUnit/${pagina}`, {
      headers: { 'solarview-token': tk, 'User-Agent': UA },
    });
    if (!r.ok) return { erro: 'portfolio', status: r.status, lista: [] as any[] };
    const d = await r.json();
    const p = d.PaginationOfConsumerUnit || d;
    const achatar = (v: any): any[] => !v ? [] : Array.isArray(v) ? v.flatMap(achatar) : [v];
    for (const u of achatar(p.content)) {
      const id = String(u?.consumerUnitEntityID || u?.consumerUnitId || '');
      if (!id) continue;
      lista.push({
        id, nome: String(u?.consumerUnitName || ''),
        kwp: parseFloat(u?.consumerUnitConfiguration?.systemSize || '0') || 0,
        instalada: String(u?.consumerUnitConfiguration?.installDate || '').slice(0, 10) || null,
        cidade: u?.consumerUnitLocation?.city || null,
      });
    }
    totalPaginas = parseInt(p.totalPages || '1', 10);
    pagina++;
  }
  return { lista };
}

// os acentos soltos depois do NFD (U+0300 a U+036F), montados pelo número: o \u com quatro dígitos vira o
// próprio caractere no envio pelo MCP, e o código publicado deixa de ser o do repositório (armadilha 64)
const ACENTOS = new RegExp('[' + String.fromCharCode(0x300) + '-' + String.fromCharCode(0x36f) + ']', 'g');
function palavras(s: string): string[] {
  return String(s || '').toLowerCase()
    .normalize('NFD').replace(ACENTOS, '')
    .replace(/[^a-z0-9 ]/g, ' ').split(/\s+/)
    .filter((w) => w.length > 2 && !['dos','das','ltda','mei','epp','eireli','outro'].includes(w));
}
function sobrenomes(s: string): Set<string> {
  return new Set(palavras(s).slice(1));
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' } });
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cfgRows } = await admin.from('config').select('chave,valor');
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });

    // Duas portas, e elas NAO valem o mesmo:
    //  · cron_token  -> tudo, inclusive gravar vinculo (e o que o cron usa)
    //  · usuario logado -> SO o modo `listar`, que nao grava nada
    // A tela nao tem (nem pode ter) o cron_token: a RLS da config so expoe
    // quatro chaves, e nenhuma e essa.
    const porToken = (body.token || '') === C.cron_token;
    let porUsuario = false;
    if (!porToken) {
      const authHeader = req.headers.get('Authorization') ?? '';
      if (authHeader) {
        const u = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, { global: { headers: { Authorization: authHeader } } });
        const { data: ok } = await u.rpc('is_autorizado');
        porUsuario = !!ok;
      }
    }
    if (!porToken && !porUsuario) return json({ erro: 'nao autorizado' }, 403);
    if (!porToken && body.listar !== true) {
      return json({ erro: 'usuario logado so pode listar; vincular em lote e do cron' }, 403);
    }

    // ── modo LISTAR: devolve o portfolio para a tela escolher pelo nome ─────
    if (body.listar === true) {
      const tk = await pegarToken(admin, C);
      if (!tk) return json({ erro: 'sem token do solarview' }, 400);
      const p = await baixarPortfolio(tk);
      if ((p as any).erro) return json(p, 400);
      const { data: usados } = await admin.from('usina_monitoramento')
        .select('id_externo, usina_id, usinas(apelido)').eq('plataforma', 'solarview').eq('ativo', true);
      const dono = new Map<string, string>();
      (usados || []).forEach((x: any) => dono.set(String(x.id_externo), x.usinas?.apelido || 'outra usina'));
      const lista = p.lista
        .map((u: any) => ({ ...u, vinculada_a: dono.get(u.id) || null }))
        .sort((a: any, b: any) => String(a.nome).localeCompare(String(b.nome), 'pt-BR'));
      return json({ ok: true, total: lista.length, lista });
    }

    if ((C.solarview_vincular_ativo || '0') !== '1' && !body.forcar) return json({ ok: true, desligado: true });

    const etapaMin = parseInt(C.solarview_etapa_minima || '7', 10);
    // 15/12 (Vitor): a usina entra no monitoramento só depois da ATIVAÇÃO. Na Vistoria (etapa 7) o
    // inversor ainda espera a concessionária, e o aviso das 10h40 de 15/12 dizia "sem usina no
    // monitoramento" do Wilson Neves (5034) e do Humberto Keller (4970), os dois na Vistoria. Procurar
    // usina e avisar, só para a obra ativa: a que chegou à última etapa da trilha padrão (a mesma conta
    // da obra_ativa: a 8). A solarview_etapa_minima (7) continua escolhendo as obras da conta das
    // palavras comuns, para a regra do nome não mudar para as outras.
    const { data: ult } = await admin.from('etapas').select('numero').eq('trilha', 'padrao')
      .order('numero', { ascending: false }).limit(1);
    const etapaAtiva = Number((ult as any)?.[0]?.numero) || 8;
    const limiteComum = parseInt(C.vinculo_palavra_comum || '3', 10);
    const minIguais = parseInt(C.vinculo_min_palavras_iguais || '2', 10);

    // Eletroposto nao gera energia: procurar usina para ele so acha a usina
    // SOLAR do mesmo cliente. Em 24/09 o 4674 (eletroposto do Bassetto) seria
    // ligado a usina da Rua dos Fundadores, que e outra obra.
    const { data: obras } = await admin.from('obras')
      .select('id, cliente, contrato, potencia_kwp, cidade, cliente_id, data_conclusao, data_instalacao, etapa_numero, trilha, sem_monitoramento')
      .gte('etapa_numero', etapaMin)
      .is('cancelada_em', null)   // o status 'Cancelado' não existe (armadilha 40)
      .or('trilha.is.null,trilha.neq.eletroposto');
    if (!obras?.length) return json({ ok: true, pendentes: 0 });

    const freq = new Map<string, number>();
    for (const o of obras as any[]) {
      for (const w of new Set(palavras(o.cliente))) freq.set(w, (freq.get(w) || 0) + 1);
    }
    const comuns = new Set([...freq.entries()].filter(([, n]) => n >= limiteComum).map(([w]) => w));

    const { data: ligadas } = await admin.from('obra_usina').select('obra_id');
    const jaTem = new Set((ligadas || []).map((x: any) => x.obra_id));
    // 10/12: obra que não deve ter usina no monitoramento (obras.sem_monitoramento, ex. 4975: expansão
    // de um sistema que a Polaris não instalou) não é procurada nem entra no aviso. Ela continua na
    // conta das palavras comuns acima, para a regra do nome não mudar para as outras obras.
    const pendentes = (obras as any[]).filter((o) => !jaTem.has(o.id) && !o.sem_monitoramento
      && (o.trilha || 'padrao') === 'padrao' && Number(o.etapa_numero) >= etapaAtiva);
    if (!pendentes.length) return json({ ok: true, pendentes: 0 });

    const tk = await pegarToken(admin, C);
    if (!tk) return json({ erro: 'sem token do solarview' }, 400);

    const { data: usados } = await admin.from('usina_monitoramento').select('id_externo').eq('plataforma', 'solarview');
    const ocupados = new Set((usados || []).map((x: any) => String(x.id_externo)));

    const p = await baixarPortfolio(tk);
    if ((p as any).erro) return json(p, 400);
    const lista = p.lista.filter((u: any) => !ocupados.has(u.id));

    const ligados: any[] = [], duvidosos: any[] = [];

    for (const o of pendentes) {
      const palObra = new Set(palavras(o.cliente));
      const sobObra = sobrenomes(o.cliente);
      let melhor: any = null, nota = -1, detalhe = '';

      for (const u of lista) {
        if (ocupados.has(u.id)) continue;
        // O contrato grudado no nome também vale: o THALES (4695) está no SolarView como
        // "Thales Mariano de Araújo4695", e o \b não vê fronteira entre o "o" e o "4"
        // (02/12). A fronteira é qualquer coisa que não seja dígito. E só contrato de 3
        // dígitos ou mais: o "0" de obra sem contrato casaria com qualquer "0" solto.
        const temAlgumContrato = /(^|\D)4\d{3}(\D|$)/.test(u.nome);
        const temEsteContrato = !!(o.contrato && /^\d{3,}$/.test(o.contrato)
          && new RegExp('(^|\\D)' + o.contrato + '(\\D|$)').test(u.nome));
        if (temAlgumContrato && !temEsteContrato) continue;

        const palUsina = new Set(palavras(u.nome));
        const sobUsina = sobrenomes(u.nome);

        let raras = 0, comunsIguais = 0;
        for (const w of palObra) {
          if (!palUsina.has(w)) continue;
          if (comuns.has(w)) comunsIguais++; else raras++;
        }
        const totalIguais = raras + comunsIguais;
        let sobrenomeIgual = false;
        for (const w of sobObra) if (sobUsina.has(w)) { sobrenomeIgual = true; break; }
        const kwpBate = u.kwp > 0 && o.potencia_kwp && Math.abs(u.kwp - parseFloat(o.potencia_kwp)) <= 0.05;
        // Nome parecido em OUTRA cidade e outra pessoa. Foi assim que, em 06/09,
        // o PONCIANO (Sabino) ficou com a usina de um "José Antônio" de Sao
        // Paulo e o JULIO CESAR (Araçatuba) com a de um "Julio Cesar" de Bilac.
        // So vale quando as duas cidades sao conhecidas; o contrato no nome
        // continua resolvendo sozinho.
        const cidadeObra = palavras(o.cidade || '').join(' ');
        const cidadeUsina = palavras(u.cidade || '').join(' ');
        const outraCidade = !!(cidadeObra && cidadeUsina && cidadeObra !== cidadeUsina);

        // regra: o contrato no nome resolve tudo. Sem ele, exige varias palavras
        // iguais E que pelo menos uma seja sobrenome E que pelo menos uma seja rara.
        let n = -1, why = '';
        if (temEsteContrato) { n = 4; why = 'contrato no nome'; }
        else if (outraCidade && totalIguais >= 1) { n = 0.5; why = 'nome parecido, mas em ' + u.cidade; }
        else if (totalIguais >= 3 && raras >= 1 && sobrenomeIgual) {
          n = 3; why = totalIguais + ' palavras iguais, com sobrenome';
        } else if (totalIguais >= minIguais && raras >= 1 && sobrenomeIgual && kwpBate) {
          n = 2.5; why = totalIguais + ' palavras iguais + potencia exata';
        } else if (totalIguais >= 1) {
          n = 0.5;
          why = totalIguais === 1
            ? (sobrenomeIgual ? 'so um sobrenome em comum' : 'so o primeiro nome em comum')
            : (sobrenomeIgual ? 'poucas palavras em comum' : 'nenhum sobrenome bate');
        }
        if (n > nota) { nota = n; melhor = u; detalhe = why; }
      }

      if (!melhor || nota < 2) {
        duvidosos.push({ contrato: o.contrato, cliente: o.cliente, etapa: o.etapa_numero,
                         sugestao: melhor?.nome || null, motivo: melhor ? detalhe : 'nada parecido' });
        continue;
      }
      if (body.simular === true) {
        ligados.push({ contrato: o.contrato, cliente: o.cliente, etapa: o.etapa_numero,
                       usina: melhor.nome, nota, por: detalhe, simulado: true });
        ocupados.add(melhor.id);
        continue;
      }

      const { data: nova, error: e1 } = await admin.from('usinas').insert({
        cliente_id: o.cliente_id,
        apelido: o.cidade || 'Usina principal',
        potencia_kwp: o.potencia_kwp,
        data_instalacao: o.data_instalacao || melhor.instalada || o.data_conclusao,
        data_estimada: !o.data_instalacao,
        cidade: o.cidade || melhor.cidade,
        ativa: true,
      }).select('id').single();
      if (e1 || !nova) { duvidosos.push({ contrato: o.contrato, erro: e1?.message }); continue; }

      await admin.from('obra_usina').insert({
        obra_id: o.id, usina_id: nova.id, papel: 'propria', medicao: 'inversor_proprio',
        entrou_em: o.data_instalacao || o.data_conclusao, principal: true,
      });
      await admin.from('usina_monitoramento').insert({
        usina_id: nova.id, plataforma: 'solarview', id_externo: melhor.id, ativo: true,
      });
      ocupados.add(melhor.id);
      ligados.push({ contrato: o.contrato, cliente: o.cliente, etapa: o.etapa_numero,
                     usina: melhor.nome, nota, por: detalhe });
    }

    // 03/12: o aviso pode ir para o grupo do pós-venda (avisar_equipe.ts). Se o grupo falha, vai no
    // privado, como sempre foi.
    // 16/12 (v15; Vitor: "otimizar ao máximo as mensagens ... no grupo"): até a v14 o aviso saía todo
    // dia, inclusive no fim de semana, com a mesma lista (de 11 a 15/12, três listas para cinco dias), e
    // cortava em 8 nomes sem dizer. Agora ele sai quando a lista muda (entrou ou saiu uma obra), quando
    // uma usina foi ligada sozinha, ou na segunda, para lembrar; e vem com todos os nomes. Sem menção:
    // quem age é quem cadastra no SolarView. A última lista avisada fica em config.vinculo_aviso_ultimo.
    let envio = null;
    let aviso: any = null;
    if ((duvidosos.length || ligados.length) && (C.solarview_avisa_pendente || '1') === '1') {
      const chave = (x: any) => String(x.contrato || x.cliente || '');
      const agora = duvidosos.map(chave).filter(Boolean).sort();
      const antes = String(C.vinculo_aviso_ultimo || '').split('|')[0].split(',').filter(Boolean);
      const novas = new Set(agora.filter((k) => !antes.includes(k)));
      const sairam = antes.filter((k) => !agora.includes(k)).length;
      const segunda = new Date(Date.now() - 3 * 3600000).getUTCDay() === 1;
      const mudou = novas.size > 0 || sairam > 0;
      const motivo = ligados.length ? 'ligou' : mudou ? 'mudou' : segunda ? 'segunda' : null;
      const nome = (x: any) => {
        const n = String(x.cliente || '').trim().split(/\s+/).slice(0, 2).join(' ');
        return n === n.toUpperCase() ? n.toLowerCase().replace(/(^|\s)(\S)/g, (_m: string, a: string, b: string) => a + b.toUpperCase()) : n;
      };
      let msg = '';
      if (duvidosos.length) {
        msg += `🔌 *${duvidosos.length} obra${duvidosos.length > 1 ? 's' : ''} sem usina no monitoramento* (cadastre no SolarView com o contrato no nome, que eu conecto sozinha)\n`;
        for (const d of duvidosos) msg += `• ${nome(d)}${d.contrato ? ' #' + d.contrato : ' (sem contrato)'}${novas.has(chave(d)) && antes.length ? ' 🆕' : ''}\n`;
      }
      if (ligados.length) {
        msg += `${msg ? '\n' : ''}✅ *Liguei sozinha:*\n`;
        for (const l of ligados) msg += `• ${nome(l)}${l.contrato ? ' #' + l.contrato : ''} → ${l.usina}\n`;
      }
      msg = msg.trimEnd();
      aviso = { motivo, novas: [...novas], sairam, texto: msg };
      if (motivo && !body.simular) {
        const { data: resp } = await admin.from('equipe').select('telefone')
          .eq('resp_posvenda', true).eq('ativo', true).maybeSingle();
        if (resp?.telefone) {
          envio = await avisarEquipe({ C, tipo: 'vinculo', texto: msg, privado: resp.telefone, mencionar: '' });
          if (envio.ok) {
            await admin.from('config').upsert([{ chave: 'vinculo_aviso_ultimo', valor: `${agora.join(',')}|${new Date().toISOString()}` }]);
          }
        }
      }
    }

    return json({ ok: true, pendentes: pendentes.length, ligados: ligados.length,
                  sem_certeza: duvidosos.length, aviso, envio, detalhe: { ligados, duvidosos } });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
