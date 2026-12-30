import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { avisarEquipe, semSegredo } from './avisar_equipe.ts';
import { fetchT } from './fetch_seguro.ts';

// O aviso da conta de 2027 (o Fio B de 75% e o ECR), decidido pelo Vitor em 17/12 (CLAUDE.md §10, "Aviso aos
// clientes sobre a conta de 2027"): o texto padrão e os três textos diferentes (Tays, ATA e obras em andamento),
// metade dos grupos na segunda 04/01 e metade na quarta 06/01, às 9h30, uma mensagem a cada 10 s.
//
// ⚠️ "Não realiza nada antes da minha confirmação dos disparos" (Vitor, 17/12). Três travas, no banco e aqui:
//   1. config.aviso2027_liberado = '1': nasce '0', e só o "pode disparar" do Vitor muda;
//   2. a lista aviso_2027: nasce vazia, e aviso2027_preparar(false) também exige a chave;
//   3. só em 04/01 e 06/01/2027, das 9h às 10h59 (Brasília).
// O agendamento entra junto com o "pode disparar": de 5 em 5 minutos, das 9h30 às 10h25, nos dois dias.
//
// {token, simular: true}: a lista, sem gravar nem mandar (aviso2027_lista): quantos por dia e por texto, quem fica de
//   fora e por quê, e um exemplo de cada texto.
// {token}: manda o que está na lista para hoje, uma mensagem a cada 10 s (variando 20%), até 110 s por chamada; o que
//   não coube sai na rodada seguinte. Cada envio passa pela reserva do notificar-grupo (envio_grupo_reservar): o
//   mesmo texto para o mesmo grupo em 24 h não sai de novo, o grupo de obra cancelada não recebe, e a conferência de
//   entrega (entrega-conferir) vê o envio. Sem conseguir conferir a reserva, para e deixa para a rodada seguinte.
//   No fim, um aviso no grupo do pós-venda (tipo regua_disparo): quantos saíram, o que falhou e quantos faltam.

function json(b: unknown, s = 200) {
  return new Response(semSegredo(JSON.stringify(b)), { status: s, headers: { 'Content-Type': 'application/json' } });
}
const DIAS = ['2027-01-04', '2027-01-06'];

Deno.serve(async (req) => {
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const body = await req.json().catch(() => ({}));
    const { data: cfgRows } = await admin.from('config').select('chave,valor')
      .in('chave', ['cron_token', 'aviso2027_liberado', 'avisos_destino', 'posvenda_grupo_id']);
    const C: Record<string, string> = {};
    (cfgRows || []).forEach((c: any) => { C[c.chave] = c.valor; });
    if (!C.cron_token || (body.token || '') !== C.cron_token) return json({ erro: 'Não autorizado.' }, 403);

    const agora = new Date(Date.now() - 3 * 3600000);   // Brasília
    const hoje = agora.toISOString().slice(0, 10);
    const hora = agora.getUTCHours();

    if (body.simular === true) {
      const { data: v, error } = await admin.rpc('aviso2027_lista');
      if (error) return json({ erro: 'lista: ' + error.message }, 500);
      const itens = (v?.itens || []) as any[];
      const exemplo: Record<string, string> = {};
      for (const i of itens) if (!exemplo[i.modelo]) exemplo[i.modelo] = i.texto;
      return json({
        ok: true, simulado: true, liberado: C.aviso2027_liberado === '1',
        total: v?.total, por_dia: v?.por_dia, por_modelo: v?.por_modelo, sem_nome: v?.sem_nome,
        regua_no_mesmo_dia: v?.regua_no_mesmo_dia, fora: v?.fora,
        lista: itens.map((i) => ({ dia: i.dia, contrato: i.contrato, cliente: i.cliente, modelo: i.modelo, nome: i.nome })),
        exemplo,
      });
    }

    // o envio de verdade, com as três travas
    if (C.aviso2027_liberado !== '1') return json({ ok: true, travado: 'O aviso de 2027 está travado: só o Vitor libera.' });
    if (!DIAS.includes(hoje)) return json({ ok: true, travado: `Hoje (${hoje}) não é dia do aviso: só 04/01 e 06/01/2027.` });
    if (hora < 9 || hora > 10) return json({ ok: true, travado: `Fora do horário do aviso (9h às 10h59; agora ${hora}h).` });

    const { data: fila, error: ef } = await admin.from('aviso_2027')
      .select('id, grupo, texto, contrato, cliente').eq('status', 'preparado').eq('dia', hoje).order('id');
    if (ef) return json({ erro: 'fila: ' + ef.message }, 500);
    if (!fila?.length) return json({ ok: true, nada: 'nada na lista para hoje' });

    const ZI = (Deno.env.get('ZAPI_INSTANCE_ID') || '').trim();
    const ZT = (Deno.env.get('ZAPI_TOKEN') || Deno.env.get('ZAPI_INSTANCE_TOKEN') || '').trim();
    const ZC = (Deno.env.get('ZAPI_CLIENT_TOKEN') || '').trim();
    if (!ZI || !ZT || !ZC) return json({ erro: 'Z-API não configurada.' }, 500);
    const url = `https://api.z-api.io/instances/${ZI}/token/${ZT}/send-text`;

    const quem = (a: any) => String(a.cliente || '').split(' ').slice(0, 2).join(' ') + (a.contrato ? ` #${a.contrato}` : '');
    const marcar = (id: number, status: string, envio: number | null, erro: string | null) =>
      admin.rpc('aviso2027_marcar', { p_id: id, p_status: status, p_envio: envio, p_erro: erro });
    const enviados: string[] = [], falhas: string[] = [], pulados: string[] = [];
    let parou = '';
    const inicio = Date.now();
    for (let k = 0; k < fila.length; k++) {
      const a: any = fila[k];
      if (k > 0) {
        const espera = 10000 * (0.8 + Math.random() * 0.4);
        if (Date.now() - inicio + espera > 110000) break;
        await new Promise((r) => setTimeout(r, espera));
      }
      const { data: res, error: eRes } = await admin.rpc('envio_grupo_reservar', { p_grupo: a.grupo, p_texto: a.texto });
      if (res?.bloqueio) { await marcar(a.id, 'pulado', null, res.bloqueio); pulados.push(`${quem(a)} (${res.bloqueio})`); continue; }
      if (eRes || !res || res.erro || (!res.id && !res.ja_enviado)) { parou = 'não consegui conferir se a mensagem já tinha ido'; break; }
      if (res.ja_enviado) {
        await marcar(a.id, 'pulado', null, `o mesmo texto já foi para o grupo em ${res.quando}`);
        pulados.push(`${quem(a)} (já tinha ido)`); continue;
      }
      let ok = false, erro = '';
      try {
        const r = await fetchT(url, { method: 'POST', headers: { 'Content-Type': 'application/json', 'Client-Token': ZC },
          body: JSON.stringify({ phone: a.grupo, message: a.texto }) });
        const j = await r.json().catch(() => ({}));
        ok = r.ok && !!(j?.messageId || j?.zaapId || j?.id);
        if (!ok) erro = semSegredo(`${r.status} ${JSON.stringify(j)}`).slice(0, 200);
      } catch (e) {
        erro = semSegredo(e).slice(0, 200);
      }
      await admin.rpc('envio_grupo_concluir', { p_id: res.id, p_ok: ok });
      await marcar(a.id, ok ? 'enviado' : 'falhou', res.id, ok ? null : (erro || 'a Z-API recusou'));
      if (ok) enviados.push(quem(a)); else falhas.push(`${quem(a)} (${erro || 'a Z-API recusou'})`);
    }

    const { count: faltam } = await admin.from('aviso_2027').select('id', { count: 'exact', head: true })
      .eq('status', 'preparado').eq('dia', hoje);
    if (enviados.length || falhas.length || pulados.length || parou) {
      const { data: resp } = await admin.from('equipe').select('telefone').eq('resp_posvenda', true).eq('ativo', true).maybeSingle();
      const dia = `${hoje.slice(8, 10)}/${hoje.slice(5, 7)}`;
      const texto = `📢 *Aviso da conta de 2027 (${dia}):* ${enviados.length} enviado${enviados.length === 1 ? '' : 's'} agora`
        + (falhas.length ? `\n⚠️ Não saiu (${falhas.length}):\n` + falhas.map((x) => `• ${x}`).join('\n') : '')
        + (pulados.length ? `\n⏭️ Pulado (${pulados.length}):\n` + pulados.map((x) => `• ${x}`).join('\n') : '')
        + (parou ? `\n⛔ Parei: ${parou}. A rodada seguinte tenta de novo.` : '')
        + (faltam ? `\n_Faltam ${faltam} para hoje: a próxima leva sai em 5 minutos._` : '\n✅ Todos os de hoje saíram.');
      await avisarEquipe({ C, tipo: 'regua_disparo', texto, privado: resp?.telefone });
    }
    return json({ ok: true, enviados, falhas, pulados, parou: parou || null, faltam });
  } catch (e) {
    return json({ erro: String((e as Error)?.message || e) }, 500);
  }
});
