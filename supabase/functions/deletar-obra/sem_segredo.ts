// 12/12: semSegredo(), a mesma do avisar_equipe.ts, para as funções que falam com a Z-API sem ele.
// O erro de rede do fetch traz a URL da Z-API, com o id da instância e o token, e esse erro ia para a
// resposta da função: na tela (notificar-grupo, criar-grupo, resolver-grupo) ou, quando quem chama é
// o cron, no banco (net._http_response guarda a resposta por 6 horas). O json() de cada uma passa por ela.
// É o mesmo arquivo nas 19 pastas que o têm: mudou um, copie para os outros e para o avisar_equipe.ts.

// tira de um texto a URL da Z-API e os valores de acesso a ela
export function semSegredo(t: unknown): string {
  let s = String(t ?? '').replace(/https?:\/\/api\.z-api\.io[^\s"'\\)]*/gi, '[Z-API]');
  for (const k of ['ZAPI_INSTANCE_ID', 'ZAPI_TOKEN', 'ZAPI_INSTANCE_TOKEN', 'ZAPI_CLIENT_TOKEN']) {
    const v = (Deno.env.get(k) || '').trim();
    if (v.length >= 8) s = s.split(v).join('***');
  }
  return s;
}
