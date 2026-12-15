-- O Wi-Fi da obra, parte 6 (15/12): a pergunta do nome da rede, montada no banco.
--
-- As obras agendadas antes de 15/12 não leram a pergunta no agendamento. Vitor, 15/12, à pergunta
-- "posso mandar a pergunta do Wi-Fi no grupo das 8 obras já agendadas?": "pode seguir isso". No painel,
-- a pergunta sozinha é o 📣 "Perguntar o nome do Wi-Fi" (msgWifiPergunta, um clique por obra). Para a
-- mandar sem a tela, a wifi-resposta ganhou o modo {perguntar: {obras, enviar}} (cron_token), e o
-- texto mora aqui, no mesmo formato do 📣: o nome do cliente, "Responda só o nome" (a marca que abre a
-- pergunta quando a cópia volta do grupo, config.wifi_pergunta_marca) e o dia da instalação.
--
-- Recusa (ok = false, com o motivo): obra que não é da trilha padrão, cancelada, sem grupo, com o
-- relatório da instalação já enviado, com a instalação no passado, ou com a rede já conferida (ou o
-- cliente já disse que não tem internet). Só o service_role chama.

create or replace function public.wifi_texto_pergunta(p_obra uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare o record; w record; v_chamar text; v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
begin
  select * into o from obras where id = p_obra;
  if o.id is null then return jsonb_build_object('ok', false, 'motivo', 'obra não encontrada'); end if;
  if coalesce(o.trilha, 'padrao') <> 'padrao' then return jsonb_build_object('ok', false, 'motivo', 'não é da trilha padrão'); end if;
  if o.cancelada_em is not null then return jsonb_build_object('ok', false, 'motivo', 'obra cancelada'); end if;
  if nullif(btrim(coalesce(o.whatsapp_grupo_id, '')), '') is null then return jsonb_build_object('ok', false, 'motivo', 'sem grupo'); end if;
  if o.relatorio_enviado_em is not null then return jsonb_build_object('ok', false, 'motivo', 'o relatório da instalação já saiu'); end if;
  if o.data_instalacao is not null and o.data_instalacao < v_hoje then
    return jsonb_build_object('ok', false, 'motivo', 'a instalação já passou');
  end if;
  select * into w from obra_wifi where obra_id = p_obra;
  if w.situacao in ('ok', 'atencao') then return jsonb_build_object('ok', false, 'motivo', 'a rede já foi conferida'); end if;
  if w.situacao = 'sem_internet' then return jsonb_build_object('ok', false, 'motivo', 'o cliente disse que não tem internet'); end if;
  v_chamar := public.obra_chamar(p_obra);
  return jsonb_build_object('ok', true, 'grupo', o.whatsapp_grupo_id, 'contrato', o.contrato, 'texto',
    '📶 *' || coalesce(v_chamar || ', qual', 'Qual') || ' é o nome da rede Wi-Fi da casa?*' || E'\n'
    || 'Responda só o nome, do jeito que aparece no celular. É por ela que a usina manda a geração'
    || case when o.data_instalacao >= v_hoje then ', e a instalação é ' || public.dia_em_texto(o.data_instalacao) || '.' else '.' end
    || E'\n' || '*Equipe Polaris Energia Solar* ☀️');
end;
$$;

revoke execute on function public.wifi_texto_pergunta(uuid) from public;
revoke execute on function public.wifi_texto_pergunta(uuid) from anon;
revoke execute on function public.wifi_texto_pergunta(uuid) from authenticated;
