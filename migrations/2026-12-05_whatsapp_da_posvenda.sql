-- 2026-12-05 — O "Falar no WhatsApp" das páginas do cliente segue quem está na pós-venda
--
-- Por quê: decisão 7 da revisão "Responsáveis e avisos" (02/12), com o ok do Vitor em 05/12.
-- O botão da página de acompanhamento (cliente.html) e o da pesquisa (nps.html) levavam ao
-- celular da Lívia escrito no código. Se outra pessoa assumir a pós-venda (👥 Equipe ›
-- Responsáveis), o cliente continuaria chamando o número antigo.
--
-- O que faz: get_acompanhamento e get_nps devolvem `whatsapp_posvenda`, o telefone de quem
-- está no papel (equipe.resp_posvenda), só com dígitos e o 55. As páginas usam esse número e
-- ficam com o do código como reserva, se a função não devolver nenhum. Hoje é o mesmo número:
-- a Lívia está no papel.
--
-- As duas funções são das páginas sem login: o anon tem de continuar alcançando (armadilha 26).
-- O `create or replace` mantém as permissões; a contato_posvenda_whatsapp só é chamada por
-- dentro delas e não fica exposta.

create or replace function public.contato_posvenda_whatsapp()
returns text
language sql
stable
security definer
set search_path to 'public'
as $$
  select case when d ~ '^55\d{10,11}$' then d
              when d ~ '^\d{10,11}$' then '55' || d end
    from (select regexp_replace(coalesce(e.telefone, ''), '\D', '', 'g') d
            from equipe e
           where e.resp_posvenda and coalesce(e.ativo, true)
           order by e.criado_em
           limit 1) x
$$;

revoke execute on function public.contato_posvenda_whatsapp() from public;
revoke execute on function public.contato_posvenda_whatsapp() from anon;
revoke execute on function public.contato_posvenda_whatsapp() from authenticated;
grant  execute on function public.contato_posvenda_whatsapp() to service_role;

create or replace function public.get_acompanhamento(p_slug text)
 returns json
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_obra record;
begin
  select * into v_obra from obras where slug = p_slug;
  if not found then return null; end if;
  -- obra cancelada: só o aviso neutro, sem etapa nem detalhe (02/12)
  if v_obra.cancelada_em is not null then
    return json_build_object('encerrado', true);
  end if;
  return json_build_object(
    'obra', json_build_object(
      'cliente', v_obra.cliente, 'contrato', v_obra.contrato,
      'potencia_kwp', v_obra.potencia_kwp, 'etapa_numero', v_obra.etapa_numero,
      'status', v_obra.status, 'trilha', v_obra.trilha,
      'data_fechamento', v_obra.data_fechamento, 'data_conclusao', v_obra.data_conclusao,
      'data_instalacao', v_obra.data_instalacao,
      'qtd_modulos', v_obra.qtd_modulos, 'modelo_modulo', v_obra.modelo_modulo,
      'inversor_descricao', v_obra.inversor_descricao,
      'aceite_em', v_obra.aceite_em,
      'tem_fotos', exists(select 1 from fotos f where f.obra_id = v_obra.id)
    ),
    'trilha_nome', (select t.nome from trilhas t where t.codigo = v_obra.trilha),
    'etapas', (select coalesce(json_agg(json_build_object(
        'numero', e.numero, 'nome', e.nome, 'icone', e.icone,
        'descricao', e.descricao, 'prazo_texto', e.prazo_texto
      ) order by e.ordem), '[]'::json) from etapas e where e.trilha = v_obra.trilha),
    'historico', (select coalesce(json_agg(json_build_object(
        'etapa_numero', h.etapa_numero, 'entrou_em', h.entrou_em
      ) order by h.entrou_em), '[]'::json) from etapas_historico h where h.obra_id = v_obra.id),
    'fotos_destaque', (select coalesce(json_agg(t.url), '[]'::json) from (
        select f.url from fotos f
        where f.obra_id = v_obra.id and f.tipo <> 'video' and f.apontamento_id is null
        order by f.item_id desc, f.criado_em limit 6) t),
    -- a última conferência do monitoramento, só de obra ligada com usina no SolarView (02/12)
    'monitoramento', case when coalesce(public.obra_ativa(v_obra.id), false)
                            and exists (select 1 from obra_usina ou
                                          join v_usinas_monitoradas m on m.usina_id = ou.usina_id
                                         where ou.obra_id = v_obra.id and ou.saiu_em is null
                                           and m.plataforma = 'solarview')
                       then json_build_object('conferido_em',
                              (select case when c.valor ~ '^\d{4}-\d{2}-\d{2}' then c.valor::timestamptz end
                                 from config c where c.chave = 'usina_status_conferido_em')) end,
    -- o "Falar no WhatsApp" segue quem está na pós-venda (05/12, decisão 7)
    'whatsapp_posvenda', public.contato_posvenda_whatsapp()
  );
end; $function$;

create or replace function public.get_nps(p_slug text, p_token text)
 returns json
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v record; v_nps record;
begin
  select * into v from obras where slug = p_slug and nps_token = p_token;
  if not found then return null; end if;
  select * into v_nps from nps where obra_id = v.id;
  return json_build_object(
    'cliente', v.cliente, 'contrato', v.contrato, 'potencia_kwp', v.potencia_kwp,
    'slug', v.slug,
    'ja_respondeu', v_nps.nota is not null,
    'nota_atual', v_nps.nota,
    'brinde', v_nps.brinde,
    'voucher', v_nps.voucher,
    'brinde_em', v_nps.brinde_em,
    'entregue_em', v_nps.entregue_em,
    'avaliou_google_em', v_nps.avaliou_google_em,
    'google_url', (select valor from config where chave='google_review_url'),
    'loja_endereco', (select valor from config where chave='loja_endereco'),
    'loja_horario', (select valor from config where chave='loja_horario'),
    -- o "Falar com nossa equipe" segue quem está na pós-venda (05/12, decisão 7)
    'whatsapp_posvenda', public.contato_posvenda_whatsapp()
  );
end; $function$;
