import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { fetchR } from './fetch_seguro.ts';

const REPO = 'vitorhenriquepc/polaris-obras';
const BRANCH = 'main';

function b64ToText(b64: string): string {
  const bin = atob(b64.replace(/\n/g, ''));
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return new TextDecoder('utf-8').decode(bytes);
}
function textToB64(txt: string): string {
  const bytes = new TextEncoder().encode(txt);
  let bin = '';
  for (let i = 0; i < bytes.length; i++) bin += String.fromCharCode(bytes[i]);
  return btoa(bin);
}

Deno.serve(async (req) => {
  try {
    const sb = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
    );

    const { data: cfg } = await sb.from('config').select('chave,valor')
      .in('chave', ['github_token', 'deploy_secret']);
    const mapa: Record<string, string> = {};
    (cfg || []).forEach((c: any) => { mapa[c.chave] = c.valor; });

    const segredo = req.headers.get('x-deploy-secret') || '';
    if (!mapa.deploy_secret || segredo !== mapa.deploy_secret) {
      return new Response(JSON.stringify({ erro: 'segredo invalido' }), { status: 403 });
    }
    const tk = mapa.github_token;
    if (!tk) return new Response(JSON.stringify({ erro: 'sem github_token' }), { status: 500 });

    const body = await req.json();
    const arquivo: string = body.arquivo;
    const mensagem: string = body.mensagem || 'atualizacao';
    const trocas: { de: string; para: string }[] = body.trocas || [];
    const linhas: { de: number; ate: number; para: string; confere?: string }[] = body.linhas || [];
    const conteudoB64: string | null = body.conteudo_b64 || null;
    const conteudoTxt: string | null = typeof body.conteudo === 'string' ? body.conteudo : null;
    const soLer: boolean = body.so_ler === true;
    const criar: boolean = body.criar === true;

    const H = {
      'Authorization': 'Bearer ' + tk,
      'Accept': 'application/vnd.github+json',
      'User-Agent': 'polaris-deploy'
    };

    const urlC = `https://api.github.com/repos/${REPO}/contents/${arquivo}?ref=${BRANCH}`;
    const atual = await fetchR(urlC, { headers: H });

    let sha: string | undefined;
    let original = '';
    const existe = atual.ok;
    const temConteudo = conteudoB64 !== null || conteudoTxt !== null;

    if (!existe) {
      if (!(criar && temConteudo)) {
        return new Response(JSON.stringify({
          erro: 'nao achei o arquivo', status: atual.status,
          dica: 'para criar, mande criar:true com conteudo (texto) ou conteudo_b64'
        }), { status: 400 });
      }
    } else {
      const info = await atual.json();
      sha = info.sha;
      original = b64ToText(info.content);
      if (criar) {
        return new Response(JSON.stringify({
          erro: 'esse arquivo ja existe — nada foi publicado',
          dica: 'tire o criar:true para editar'
        }), { status: 409 });
      }
    }

    if (soLer) {
      const todas = original.split('\n');
      const de = Math.max(1, parseInt(String(body.de || 1), 10));
      const ate = Math.min(todas.length, parseInt(String(body.ate || de + 40), 10));
      const trecho = todas.slice(de - 1, ate)
        .map((l, i) => String(de + i).padStart(5, ' ') + '  ' + l).join('\n');
      const acha = body.procurar
        ? todas.map((l, i) => ({ linha: i + 1, texto: l }))
            .filter((x) => x.texto.includes(String(body.procurar)))
            .slice(0, 20)
        : undefined;
      return new Response(JSON.stringify({
        ok: true, arquivo, total_linhas: todas.length, de, ate, trecho, achou: acha
      }), { headers: { 'Content-Type': 'application/json' } });
    }

    let novo: string;
    const relatorio: any[] = [];

    if (conteudoTxt !== null) {
      novo = conteudoTxt;
    } else if (conteudoB64 !== null) {
      novo = b64ToText(conteudoB64);
    } else if (linhas.length) {
      const todas = original.split('\n');
      const ordenadas = [...linhas].sort((a, b) => b.de - a.de);
      for (let i = 0; i < ordenadas.length - 1; i++) {
        if (ordenadas[i].de <= ordenadas[i + 1].ate) {
          return new Response(JSON.stringify({
            erro: 'intervalos de linha se sobrepoem — nada foi publicado', detalhe: ordenadas
          }), { status: 409 });
        }
      }
      for (const l of ordenadas) {
        const de = parseInt(String(l.de), 10);
        const ate = parseInt(String(l.ate ?? l.de), 10);
        if (!de || de < 1 || ate < de || ate > todas.length) {
          return new Response(JSON.stringify({
            erro: `intervalo invalido: ${de}-${ate} (arquivo tem ${todas.length} linhas) — nada foi publicado`
          }), { status: 409 });
        }
        if (l.confere !== undefined) {
          const atualLinha = todas[de - 1];
          if (!atualLinha.includes(l.confere)) {
            return new Response(JSON.stringify({
              erro: 'a linha nao confere — nada foi publicado',
              linha: de, esperado: l.confere, encontrado: atualLinha.slice(0, 120)
            }), { status: 409 });
          }
        }
        relatorio.push({ linhas: `${de}-${ate}`, trocadas: ate - de + 1 });
        const novasLinhas = String(l.para ?? '').split('\n');
        todas.splice(de - 1, ate - de + 1, ...(l.para === '' ? [] : novasLinhas));
      }
      novo = todas.join('\n');
    } else {
      novo = original;
      for (const t of trocas) {
        const n = novo.split(t.de).length - 1;
        relatorio.push({ ancora: t.de.slice(0, 45), ocorrencias: n });
        if (n !== 1) {
          return new Response(JSON.stringify({
            erro: 'ancora nao bateu exatamente 1 vez — nada foi publicado', detalhe: relatorio
          }), { status: 409 });
        }
        novo = novo.split(t.de).join(t.para);
      }
    }

    if (existe && novo === original) {
      return new Response(JSON.stringify({ ok: true, sem_mudanca: true, arquivo }),
        { headers: { 'Content-Type': 'application/json' } });
    }

    const corpo: Record<string, unknown> = {
      message: mensagem, content: textToB64(novo), branch: BRANCH
    };
    if (sha) corpo.sha = sha;

    const put = await fetchR(`https://api.github.com/repos/${REPO}/contents/${arquivo}`, {
      method: 'PUT',
      headers: { ...H, 'Content-Type': 'application/json' },
      body: JSON.stringify(corpo)
    });
    const res = await put.json();
    if (!put.ok) {
      return new Response(JSON.stringify({ erro: 'github recusou', status: put.status, res }), { status: 400 });
    }

    return new Response(JSON.stringify({
      ok: true, commit: res.commit?.sha?.slice(0, 8), arquivo, criado: !existe,
      bytes: novo.length, linhas_totais: novo.split('\n').length
    }), { headers: { 'Content-Type': 'application/json' } });
  } catch (e) {
    return new Response(JSON.stringify({ erro: String(e) }), { status: 500 });
  }
});
