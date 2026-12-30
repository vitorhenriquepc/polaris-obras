// supabase/functions/transcrever/index.ts
//
// Transcreve áudio via OpenAI. Aceita três formatos de entrada:
//   1. multipart/form-data com campo "file"        -> upload direto do navegador
//   2. JSON { "url": "https://..." }                -> áudio hospedado (ex.: Z-API do WhatsApp)
//   3. JSON { "audio_base64": "...", "mime": "..." } -> base64
//
// Resposta: { "texto": "...", "duracao_ms": 1234, "modelo": "gpt-4o-mini-transcribe" }

import { fetchT } from './fetch_seguro.ts';
const OPENAI_API_KEY = Deno.env.get("OPENAI_API_KEY");
const MODELO = Deno.env.get("MODELO_TRANSCRICAO") ?? "gpt-4o-mini-transcribe";

// Limite duro do endpoint da OpenAI.
const LIMITE_BYTES = 25 * 1024 * 1024;

// O "prompt" é o equivalente ao speech adaptation do Google: ele condiciona o
// modelo ao vocabulário do domínio. Faz diferença real em "kWp", "CPFL" e nomes
// próprios. Ajuste esta lista conforme os erros que você for vendo na prática.
const VOCABULARIO = [
  "Áudio de uma empresa de energia solar no interior de São Paulo.",
  "Termos frequentes: kWp, kWh, Polaris Energia Solar, CPFL Paulista,",
  "inversor, microinversor, string box, padrão de entrada, disjuntor,",
  "unidade consumidora, UC, parecer de acesso, homologação, vistoria,",
  "geração distribuída, módulo fotovoltaico, estrutura de fixação,",
  "telhado colonial, fibrocimento, Araçatuba, Birigui, Penápolis.",
].join(" ");

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });
}

/** Extrai o áudio da requisição, seja qual for o formato de entrada. */
async function lerAudio(req: Request): Promise<{ blob: Blob; nome: string }> {
  const tipo = req.headers.get("content-type") ?? "";

  if (tipo.includes("multipart/form-data")) {
    const form = await req.formData();
    const arquivo = form.get("file");
    if (!(arquivo instanceof File)) {
      throw new Error("Envie o áudio no campo 'file' do formulário.");
    }
    return { blob: arquivo, nome: arquivo.name || "audio.webm" };
  }

  const corpo = await req.json().catch(() => null);
  if (!corpo) throw new Error("Corpo da requisição inválido.");

  if (corpo.url) {
    const r = await fetchT(corpo.url);
    if (!r.ok) throw new Error(`Não consegui baixar o áudio (HTTP ${r.status}).`);
    const blob = await r.blob();
    const ext = (corpo.url.split("?")[0].split(".").pop() ?? "ogg").slice(0, 5);
    return { blob, nome: `audio.${ext}` };
  }

  if (corpo.audio_base64) {
    const bin = Uint8Array.from(atob(corpo.audio_base64), (c) => c.charCodeAt(0));
    const mime = corpo.mime ?? "audio/ogg";
    const ext = mime.split("/")[1]?.split(";")[0] ?? "ogg";
    return { blob: new Blob([bin], { type: mime }), nome: `audio.${ext}` };
  }

  throw new Error("Informe 'file', 'url' ou 'audio_base64'.");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ erro: "Use POST." }, 405);

  if (!OPENAI_API_KEY) {
    return json({ erro: "OPENAI_API_KEY não configurada nos secrets." }, 500);
  }

  const inicio = Date.now();

  try {
    const { blob, nome } = await lerAudio(req);

    if (blob.size === 0) return json({ erro: "Áudio vazio." }, 400);
    if (blob.size > LIMITE_BYTES) {
      const mb = (blob.size / 1024 / 1024).toFixed(1);
      return json(
        { erro: `Áudio de ${mb} MB excede o limite de 25 MB da OpenAI.` },
        413,
      );
    }

    const form = new FormData();
    form.append("file", blob, nome);
    form.append("model", MODELO);
    form.append("language", "pt");
    form.append("prompt", VOCABULARIO);
    form.append("response_format", "json");

    const resposta = await fetchT(
      "https://api.openai.com/v1/audio/transcriptions",
      {
        method: "POST",
        headers: { Authorization: `Bearer ${OPENAI_API_KEY}` },
        body: form,
      },
      60000,
    );

    if (!resposta.ok) {
      const detalhe = await resposta.text();
      console.error("OpenAI respondeu", resposta.status, detalhe);
      return json(
        { erro: "A transcrição falhou na OpenAI.", status: resposta.status },
        502,
      );
    }

    const dados = await resposta.json();

    return json({
      texto: dados.text ?? "",
      duracao_ms: Date.now() - inicio,
      modelo: MODELO,
      tamanho_bytes: blob.size,
    });
  } catch (e) {
    console.error(e);
    return json({ erro: (e as Error).message }, 400);
  }
});
