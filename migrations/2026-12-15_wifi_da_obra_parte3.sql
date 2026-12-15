-- O Wi-Fi na véspera da instalação (15/12, proposta das mensagens curtas; Vitor: "pode fazer todas
-- as recomendações"). Parte 3 de 3: o lembrete da véspera (edge function lembrete-instalacao v11)
-- diz a rede já conferida ou pede o nome que falta, e a «Agenda de amanhã» da equipe mostra a rede.
--
--   wifi_vespera(obra)     o pedaço do Wi-Fi no lembrete do cliente, só na trilha padrão:
--                          {sufixo} no fim da frase do preparo quando a rede foi conferida
--                          (", e tenha à mão a senha da rede *FamiliaRibeiro* ✅"), {linha} quando
--                          falta o nome ou a rede não serve (com "responda só o nome", a marca que
--                          reabre a pergunta quando a cópia volta do grupo), {} quando o cliente
--                          disse que não há internet no local. Nula fora da trilha padrão.
--   lembrete_dados(obras)  numa chamada, o que o lembrete precisa de cada obra: as colunas da
--                          obras_para_lembrete, o término, como chamar o cliente (obra_chamar), o
--                          pedaço do Wi-Fi e a linha da equipe (wifi_linha_equipe). A obras_para_lembrete
--                          não muda: mudar o retorno dela pede drop (armadilha 32).
--
-- A conferência é a da hora em que o nome entrou (obra_wifi.situacao): mudar o inversor no card não
-- refaz. Para refazer, a equipe salva o nome de novo no card.

create or replace function public.wifi_vespera(p_obra uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare o record; w record; r jsonb; v_frase text;
begin
  select * into o from obras where id = p_obra;
  if o is null or coalesce(o.trilha, 'padrao') <> 'padrao' then return null; end if;
  select * into w from obra_wifi where obra_id = p_obra;
  if w.situacao = 'ok' then
    return jsonb_build_object('sufixo', ', e tenha à mão a senha da rede *' || w.nome || '* ✅');
  elsif w.situacao = 'atencao' then
    return jsonb_build_object('sufixo', ', e tenha à mão a senha da rede *' || w.nome || '*.');
  elsif w.situacao = 'sem_internet' then
    return '{}'::jsonb;
  elsif w.situacao = 'nao_serve' and w.nome is not null then
    r := public.wifi_conferir(w.nome, public.inversor_marcas(o.inversor_descricao));
    if coalesce((r->>'so_5ghz')::boolean, false) then
      return jsonb_build_object('linha', '📶 A rede «' || w.nome || '» parece ser a de 5 GHz, e o inversor só conecta na de 2,4 GHz: responda só o nome da outra.');
    end if;
    v_frase := case when r->>'frase_cliente' is not null then 'o nome tem ' || (r->>'frase_cliente')
                    when 'longo' = any(array(select jsonb_array_elements_text(r->'problemas'))) then 'o nome é longo demais'
               end;
    return jsonb_build_object('linha', '📶 A rede «' || w.nome || '» não serve para o inversor'
      || coalesce(': ' || v_frase, '') || '. Se já criou outra, responda só o nome dela.');
  end if;
  return jsonb_build_object('linha', '📶 Falta o nome da rede Wi-Fi da casa: responda só o nome, do jeito que aparece no celular.');
end;
$$;

create or replace function public.lembrete_dados(p_obras uuid[])
returns table(id uuid, cliente text, slug text, data_instalacao date, data_fim date, whatsapp_grupo_id text,
  endereco text, instalador text, instalador_id uuid, instalador_grupo text, instalador_token text,
  contrato text, potencia_kwp numeric, trilha text, tipo_manutencao text, telefone text,
  chamar text, wifi jsonb, wifi_equipe text)
language sql stable security definer set search_path to 'public' as $$
  select o.id, o.cliente, o.slug, o.data_instalacao, o.data_fim, o.whatsapp_grupo_id, o.endereco,
         e.nome, o.instalador_id, public.equipe_destino(e.id), o.instalador_token,
         o.contrato::text, o.potencia_kwp, coalesce(o.trilha, 'padrao'), o.tipo_manutencao, o.telefone,
         public.obra_chamar(o.id), public.wifi_vespera(o.id), public.wifi_linha_equipe(o.id)
  from obras o
  left join equipe e on e.id = o.instalador_id
  where o.id = any(p_obras);
$$;

-- só o service_role (a edge function); armadilha 10: os dois revokes
revoke execute on function public.wifi_vespera(uuid) from public;
revoke execute on function public.wifi_vespera(uuid) from anon;
revoke execute on function public.wifi_vespera(uuid) from authenticated;
revoke execute on function public.lembrete_dados(uuid[]) from public;
revoke execute on function public.lembrete_dados(uuid[]) from anon;
revoke execute on function public.lembrete_dados(uuid[]) from authenticated;
