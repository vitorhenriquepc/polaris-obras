// fetch com timeout e retry — copiado nas pastas que usam (como sem_segredo.ts)
// fetchT: só timeout (para envios Z-API e Anthropic — sem retry para não duplicar)
// fetchR: timeout + retry com backoff (para leituras: SolarView, Open-Meteo, GitHub)
export function fetchT(url: string | URL, init?: RequestInit, ms = 30000): Promise<Response> {
  return fetch(url, { ...init, signal: AbortSignal.timeout(ms) });
}

export async function fetchR(
  url: string | URL,
  init?: RequestInit,
  opts?: { ms?: number; tentativas?: number },
): Promise<Response> {
  const { ms = 30000, tentativas = 3 } = opts || {};
  let ultimo!: Error;
  for (let i = 0; i < tentativas; i++) {
    try {
      const r = await fetch(url, { ...init, signal: AbortSignal.timeout(ms) });
      if (r.ok || r.status < 500) return r;
      ultimo = new Error(`HTTP ${r.status}`);
    } catch (e) {
      ultimo = e as Error;
    }
    if (i < tentativas - 1) await new Promise(ok => setTimeout(ok, 1000 * (i + 1)));
  }
  throw ultimo;
}
