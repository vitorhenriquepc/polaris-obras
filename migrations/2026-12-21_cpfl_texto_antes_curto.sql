-- 21/12/2026 — Texto da vistoria antes da instalação: versão curta
--
-- O texto antigo do v_antes tinha 7 parágrafos e detalhes desnecessários
-- (portão destrancado, 5 dias úteis, "não precisa fazer nada").
-- O Vitor pediu para encurtar e trocar "ligamos o seu sistema" por
-- "você liga seu sistema".
--
-- Trecho trocado: só o elsif v_antes then ... (bloco do texto).
-- O resto da função fica igual.

create or replace function public.cpfl_texto(p_obra uuid)
returns json language plpgsql stable security definer
set search_path to 'public'
as $function$
declare
  o record; v_nome text; v_conc text; v_link text; v_corrige boolean; v_conta_de date;
  v_sem text[] := array['domingo','segunda','terça','quarta','quinta','sexta','sábado'];
  v_prazo text; v_texto text; v_curta boolean; v_da_conc boolean;
  v_antes boolean; v_fim date; v_inst text;
begin
  if not is_autorizado() then return null; end if;
  select cliente, slug, cpfl_solicitado_em, cpfl_prazo_em, cpfl_avisado_em, cpfl_avisado_prazo,
         whatsapp_grupo_id, concessionaria, etapa_numero, coalesce(trilha, 'padrao') as trilha,
         relatorio_enviado_em, data_instalacao, data_fim
    into o from obras where id = p_obra;
  if not found then
    return json_build_object('erro', 'Obra não encontrada');
  end if;
  if o.trilha <> 'padrao' then
    return json_build_object('erro', 'A vistoria da concessionária só tem aviso automático em obra de instalação');
  end if;
  if o.cpfl_solicitado_em is null then
    return json_build_object('erro', 'Preencha a data em que a vistoria foi solicitada');
  end if;

  v_conc  := coalesce(nullif(trim(o.concessionaria), ''), 'concessionária de energia');
  v_nome  := split_part(trim(o.cliente), ' ', 1);
  v_nome  := upper(substr(v_nome, 1, 1)) || lower(substr(v_nome, 2));
  v_link  := coalesce((select valor from config where chave = 'cliente_base_url'),
                      'https://obras.polarisenergiasolar.com/cliente.html') || '?id=' || o.slug;
  v_conta_de := soma_dias_uteis(o.cpfl_solicitado_em, 1);
  v_prazo := to_char(o.cpfl_prazo_em, 'DD/MM') || ' (' || v_sem[extract(dow from o.cpfl_prazo_em)::int + 1] || ')';
  v_corrige := o.cpfl_avisado_prazo is not null and o.cpfl_avisado_prazo is distinct from o.cpfl_prazo_em;
  v_curta := not v_corrige and o.relatorio_enviado_em > now() - interval '48 hours';
  v_da_conc := o.cpfl_prazo_em is distinct from soma_dias_uteis(o.cpfl_solicitado_em, 5);
  v_antes := public.instalacao_pendente(o.relatorio_enviado_em, o.data_instalacao, o.data_fim);
  v_fim := greatest(o.data_instalacao, o.data_fim);
  if v_antes then
    v_inst := to_char(o.data_instalacao, 'DD/MM') || ' (' || v_sem[extract(dow from o.data_instalacao)::int + 1] || ')'
      || case when v_fim > o.data_instalacao
              then ' a ' || to_char(v_fim, 'DD/MM') || ' (' || v_sem[extract(dow from v_fim)::int + 1] || ')'
              else '' end;
  end if;

  if v_da_conc then
    v_texto := case when o.cpfl_avisado_em is not null or o.cpfl_avisado_prazo is not null
                    then '📅 *Atualização da vistoria*' else '📅 *Vistoria da ' || v_conc || '*' end
      || chr(10) || chr(10)
      || 'Olá, ' || v_nome || '! A ' || v_conc || ' nos informou um novo prazo: '
      || 'a inspeção e a troca do medidor devem acontecer até *' || v_prazo || '*.' || chr(10) || chr(10)
      || 'Só precisa ter alguém no local para dar acesso ao padrão. '
      || case when v_antes then 'Com a instalação pronta e o medidor trocado, seu sistema é ligado e começa a gerar. 💚'
              else 'Assim que o medidor for trocado, seu sistema é ligado e começa a gerar. 💚' end
      || chr(10) || chr(10)
      || 'Acompanhe sua obra aqui:' || chr(10) || v_link || chr(10) || chr(10)
      || '*Equipe Polaris Energia Solar* ☀️';
  elsif v_corrige then
    v_texto := '📅 *Atualização da vistoria*' || chr(10) || chr(10)
      || 'Olá, ' || v_nome || '! A data da solicitação da vistoria da ' || v_conc || ' foi corrigida para *'
      || to_char(o.cpfl_solicitado_em, 'DD/MM') || '*.' || chr(10) || chr(10)
      || 'Os *5 dias úteis* contam a partir de ' || to_char(v_conta_de, 'DD/MM')
      || ', então a inspeção e a troca do medidor devem acontecer até *' || v_prazo || '*.' || chr(10) || chr(10)
      || 'Acompanhe sua obra aqui:' || chr(10) || v_link || chr(10) || chr(10)
      || '*Equipe Polaris Energia Solar* ☀️';
  elsif v_curta then
    v_texto := '📅 *Vistoria da ' || v_conc || ' solicitada, ' || v_nome || '!*' || chr(10) || chr(10)
      || 'A troca do medidor deve acontecer até *' || v_prazo || '* — são 5 dias úteis, contando de '
      || to_char(v_conta_de, 'DD/MM') || '.' || chr(10) || chr(10)
      || 'Só precisa ter alguém no local para dar acesso ao padrão. '
      || 'Depois disso o sistema é ligado e começa a gerar. 💚';
  elsif v_antes then
    -- 21/12: texto curto, aprovado pelo Vitor
    v_texto := '📋 *' || v_nome || ', já pedimos a vistoria da ' || v_conc || '!*' || chr(10) || chr(10)
      || '🔧 Instalação: *' || v_inst || '*' || chr(10)
      || '🔌 Vistoria e troca do medidor: até *' || v_prazo || '*' || chr(10) || chr(10)
      || 'Pedimos antes da instalação para ganhar tempo. Até lá, só precisa ter alguém para dar acesso ao local.' || chr(10) || chr(10)
      || 'Com o medidor trocado, você liga seu sistema e ele começa a gerar energia. 💚' || chr(10) || chr(10)
      || 'Acompanhe sua obra:' || chr(10) || v_link || chr(10) || chr(10)
      || '*Equipe Polaris Energia Solar* ☀️';
  else
    v_texto := 'Boa notícia, ' || v_nome || '! ☀️' || chr(10) || chr(10)
      || 'Sua instalação foi concluída e já solicitamos a *vistoria da ' || v_conc || '*.' || chr(10) || chr(10)
      || 'A concessionária tem até *5 dias úteis* para fazer a inspeção e a troca do medidor. '
      || 'Contando a partir de ' || to_char(v_conta_de, 'DD/MM') || ', isso deve acontecer até *' || v_prazo || '*.'
      || chr(10) || chr(10)
      || 'Não precisa fazer nada. Só é importante que alguém esteja no local para dar acesso ao padrão, '
      || 'e que o portão esteja destrancado se o medidor ficar dentro.' || chr(10) || chr(10)
      || 'Assim que o medidor for trocado, seu sistema é ligado e começa a gerar. Qualquer dúvida, é só chamar aqui. 💚'
      || chr(10) || chr(10)
      || 'Acompanhe sua obra aqui:' || chr(10) || v_link || chr(10) || chr(10)
      || '*Equipe Polaris Energia Solar* ☀️';
  end if;

  return json_build_object(
    'ok', true, 'cliente', o.cliente, 'solicitado', o.cpfl_solicitado_em, 'conta_de', v_conta_de,
    'prazo', o.cpfl_prazo_em, 'etapa', o.etapa_numero, 'grupo', o.whatsapp_grupo_id,
    'ja_avisado', o.cpfl_avisado_em,
    'mesmo_prazo', coalesce(o.cpfl_avisado_em is null and o.cpfl_avisado_prazo = o.cpfl_prazo_em, false),
    'correcao', v_corrige,
    'curta', v_curta and not v_da_conc,
    'prazo_da_concessionaria', v_da_conc,
    'instalacao_pendente', v_antes,
    'instalacao', o.data_instalacao,
    'instalacao_ate', v_fim,
    'prazo_antes_da_instalacao', coalesce(v_antes and o.cpfl_prazo_em < v_fim, false),
    'texto', v_texto);
end; $function$;

-- ACL
revoke all on function cpfl_texto(uuid) from public;
revoke all on function cpfl_texto(uuid) from anon;
grant  execute on function cpfl_texto(uuid) to authenticated;
grant  execute on function cpfl_texto(uuid) to service_role;
