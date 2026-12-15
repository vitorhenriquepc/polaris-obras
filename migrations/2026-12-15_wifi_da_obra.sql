-- 2026-12-15_wifi_da_obra.sql
--
-- A rede Wi-Fi do local, perguntada no agendamento da instalação.
--
-- Vitor, 15/12: "a gente marca a instalação, tem alguns Wi-Fi que tem caractere especial no nome,
-- que a gente não consegue conectar o inversor ... quando a gente marcasse a instalação ... já
-- perguntasse a respeito do Wi-Fi". Proposta de 15/12 (https://claude.ai/artifact/Q26oE7UM8HuF6iUgd6hRjC),
-- e a resposta: "Pode começar pelo agendamento com o Wi-Fi e a véspera, pode fazer todas as
-- recomendações". As recomendações: pedir o nome em texto, que a Isabela lê; conferir pela marca do
-- inversor; nome que não serve, a explicação sai sozinha ao cliente (exceção à regra 3.5, com chave
-- própria) e vendedor e pós-venda são avisados; sem resposta até 3 dias antes, a pós-venda liga; a
-- véspera e a agenda da equipe dizem a rede; e o checklist pergunta se conectou.
--
-- O que tem aqui:
--   obra_wifi        a rede de cada obra (uma linha por obra): o nome, a conferência, quando foi
--                    perguntada, quem informou, os avisos e o que o instalador respondeu.
--   obra_wifi_hist   cada passo, para medir (regra 3.6: nada se apaga).
--   inversor_marcas  a marca do inversor, lida da descrição do card.
--   wifi_conferir    a regra do nome, a mesma do conferidor da proposta.
--   trg_wifi_mensagem  a nossa pergunta voltou do grupo: abre a pergunta; o cliente respondeu com a
--                    pergunta aberta: chama a edge function wifi-resposta.
--   textos           o que o cliente lê (wifi_texto_cliente), o que a equipe lê (wifi_texto_equipe) e a
--                    linha da agenda (wifi_linha_equipe).
--
-- Por que uma tabela à parte e não colunas em obras: a trava de campos obrigatórios
-- (trava_campos_obra) roda em todo update de obra da trilha padrão e recusa a gravação da obra com
-- o card incompleto (4420, 4483, 4563: sem vendedor). A resposta do cliente não pode depender disso.
--
-- A pergunta é aberta pela CÓPIA da nossa mensagem que volta do grupo (Sistema/Polaris), e não pelo
-- envio: quem prova que chegou é a cópia (armadilha 47). A marca é a frase de config.wifi_pergunta_marca
-- ("Responda só o nome"), que o agendamento, a véspera e a explicação têm. Mudou o texto, mude a marca.

-- ---------------------------------------------------------------------------------------------
-- 1. As tabelas

create table if not exists public.obra_wifi (
  obra_id uuid primary key references public.obras(id) on delete cascade,
  nome text,
  situacao text check (situacao in ('ok', 'atencao', 'nao_serve', 'sem_internet')),
  motivo text,                    -- a frase do que está errado (ou da atenção), para a equipe
  problemas text[],               -- os códigos da conferência
  marcas text[],                  -- as marcas lidas na hora da conferência
  informado_em timestamptz,
  informado_por text,             -- 'cliente', ou o e-mail de quem digitou no card
  mensagem_id bigint,             -- a mensagem do cliente com o nome
  pedido_em timestamptz,          -- quando a pergunta chegou ao grupo (a cópia que voltou)
  cliente_avisado_em timestamptz, -- a explicação automática (o nome não serve)
  cliente_avisado_nome text,      -- para que nome a explicação saiu
  equipe_avisada_em timestamptz,
  ligacao_pedida_em timestamptz,
  sem_internet_em timestamptz,
  instalacao_conectou boolean,    -- o que o instalador respondeu no checklist
  instalacao_motivo text,
  instalacao_sinal text,
  instalacao_em timestamptz,
  atualizado_em timestamptz not null default now()
);

create table if not exists public.obra_wifi_hist (
  id bigserial primary key,
  obra_id uuid not null references public.obras(id) on delete cascade,
  evento text not null,   -- pergunta, nome, explicacao, aviso_equipe, sem_internet, ligacao, instalacao
  nome text,
  situacao text,
  motivo text,
  origem text,            -- cliente, equipe, sistema, instalador
  mensagem_id bigint,
  detalhe jsonb,
  criado_em timestamptz not null default now(),
  criado_por text
);
create index if not exists obra_wifi_hist_obra on public.obra_wifi_hist (obra_id, criado_em);

alter table public.obra_wifi enable row level security;
alter table public.obra_wifi_hist enable row level security;
-- a tela lê; quem grava são as funções abaixo (security definer)
do $$ begin
  if not exists (select 1 from pg_policies where tablename = 'obra_wifi' and policyname = 'ler_equipe') then
    create policy ler_equipe on public.obra_wifi for select to authenticated using (public.is_autorizado());
  end if;
  if not exists (select 1 from pg_policies where tablename = 'obra_wifi_hist' and policyname = 'ler_equipe') then
    create policy ler_equipe on public.obra_wifi_hist for select to authenticated using (public.is_autorizado());
  end if;
end $$;
revoke all on public.obra_wifi, public.obra_wifi_hist from anon;
grant select on public.obra_wifi, public.obra_wifi_hist to authenticated;

-- ---------------------------------------------------------------------------------------------
-- 2. A marca do inversor e a regra do nome

-- As marcas que aparecem na descrição do card ("1x MARCA HUAWEI 5kW", "9 MICRO INVERSOR HOMLYS 2.2").
-- Mais de uma marca vale como as duas; nenhuma, a regra mais rígida.
create or replace function public.inversor_marcas(p text)
returns text[] language sql immutable set search_path to 'public' as $$
  select coalesce(array_agg(m order by m), '{}'::text[]) from (
    select 'huawei' as m where coalesce(p, '') ~* 'huawei'
    union all select 'sungrow' where coalesce(p, '') ~* 'sungrow'
    union all select 'growatt' where coalesce(p, '') ~* 'growatt'
    union all select 'goodwe' where coalesce(p, '') ~* 'good ?we'
    union all select 'solis' where coalesce(p, '') ~* 'solis'
    union all select 'hoymiles' where coalesce(p, '') ~* 'hoymile|homlys'
  ) t;
$$;

create or replace function public.inversor_marcas_texto(p_marcas text[])
returns text language sql immutable set search_path to 'public' as $$
  select case when coalesce(array_length(p_marcas, 1), 0) = 0 then 'marca não lida'
    else array_to_string(array(select case m when 'huawei' then 'Huawei' when 'sungrow' then 'Sungrow'
      when 'growatt' then 'Growatt' when 'goodwe' then 'GoodWe' when 'solis' then 'Solis'
      when 'hoymiles' then 'Hoymiles' else m end from unnest(p_marcas) m), ' e ') end;
$$;

-- "a", "a e b", "a, b e c"
create or replace function public.lista_pt(p text[])
returns text language sql immutable set search_path to 'public' as $$
  select case coalesce(array_length(p, 1), 0)
    when 0 then null when 1 then p[1]
    else array_to_string(p[1:array_length(p, 1) - 1], ', ') || ' e ' || p[array_length(p, 1)] end;
$$;

-- A regra do nome (a mesma do conferidor da proposta de 15/12):
--   todas as marcas: até 32 bytes; sem acento, ç, emoji ou símbolo; e não a rede de 5 GHz;
--   Growatt, Hoymiles e marca não lida (a regra mais rígida): também sem espaço, hífen ou sublinhado;
--   as outras: o espaço é só atenção para a equipe (a marca não proíbe; a regra segura é sem).
-- Diferente do conferidor da página: letra de outro alfabeto (grega, cirílica) conta como símbolo.
create or replace function public.wifi_conferir(p_nome text, p_marcas text[])
returns jsonb language plpgsql immutable set search_path to 'public' as $$
declare
  v text := btrim(coalesce(p_nome, ''));
  rig boolean := coalesce(array_length(p_marcas, 1), 0) = 0 or p_marcas && array['growatt', 'hoymiles'];
  -- emoji e pictogramas, pelo número de cada caractere (U+1F000–1FAFF, setas, símbolos técnicos,
  -- círculos, formas e dingbats, setas suplementares, U+2B00–2BFF, 〰 〽 ㊗ ㊙, o seletor de emoji,
  -- o ZWJ, o keycap e © ® ™). chr() e não \u: o \u com 4 dígitos vira o caractere no envio (armadilha 64)
  emo constant text := '[' || chr(126976) || '-' || chr(129791) || chr(8592) || '-' || chr(8703)
    || chr(8960) || '-' || chr(9215) || chr(9312) || '-' || chr(9471) || chr(9632) || '-' || chr(10175)
    || chr(10496) || '-' || chr(10623) || chr(11008) || '-' || chr(11263) || chr(12336) || chr(12349)
    || chr(12951) || chr(12953) || chr(65039) || chr(8205) || chr(8419) || chr(169) || chr(174) || chr(8482) || ']';
  prob text[] := '{}'; aten text[] := '{}';
  sobra text; simbolos text := ''; c text; sug text;
  eq text[] := '{}'; cli text[] := '{}';
begin
  if v = '' then return jsonb_build_object('situacao', null); end if;
  if octet_length(v) > 32 then prob := prob || 'longo'::text; end if;
  if v ~ '[çÇ]' then prob := prob || 'cedilha'::text; end if;
  if regexp_replace(v, '[çÇ]', '', 'g') ~ '[À-ÖØ-öø-ÿĀ-ſ]' then prob := prob || 'acento'::text; end if;
  if v ~ emo then prob := prob || 'emoji'::text; end if;
  -- o que sobra depois das letras sem acento, números, espaço, _ e -, acentos e emoji é símbolo
  sobra := regexp_replace(regexp_replace(v, emo, '', 'g'), '[A-Za-z0-9 _çÇÀ-ÖØ-öø-ÿĀ-ſ-]', '', 'g');
  if sobra <> '' then
    prob := prob || 'simbolo'::text;
    for c in select distinct ch from regexp_split_to_table(sobra, '') ch loop
      if length(simbolos) < 12 then simbolos := simbolos || case when simbolos = '' then '' else ' ' end || c; end if;
    end loop;
  end if;
  if v ~* '(^|[^0-9])5 ?g(hz)?([^a-z]|$)' then prob := prob || '5ghz'::text; end if;
  if rig then
    if v ~ '\s' then prob := prob || 'espaco'::text; end if;
    if v ~ '-' then prob := prob || 'hifen'::text; end if;
    if v ~ '_' then prob := prob || 'sublinhado'::text; end if;
  elsif v ~ '\s' then
    aten := aten || 'espaco'::text;
  end if;

  -- as frases: a do cliente ("o nome tem acento e emoji") e a da equipe ("tem acento e emoji, e
  -- parece a rede de 5 GHz")
  if 'acento' = any(prob) then cli := cli || 'acento'::text; end if;
  if 'cedilha' = any(prob) then cli := cli || 'ç'::text; end if;
  if 'emoji' = any(prob) then cli := cli || 'emoji'::text; end if;
  if 'simbolo' = any(prob) then cli := cli || ('símbolo (' || simbolos || ')'); end if;
  if 'espaco' = any(prob) then cli := cli || 'espaço'::text; end if;
  if 'hifen' = any(prob) then cli := cli || 'hífen'::text; end if;
  if 'sublinhado' = any(prob) then cli := cli || 'sublinhado (_)'::text; end if;
  if array_length(cli, 1) > 0 then eq := eq || ('tem ' || public.lista_pt(cli)); end if;
  if 'longo' = any(prob) then eq := eq || 'passa de 32 bytes'::text; end if;
  if '5ghz' = any(prob) then eq := eq || 'parece a rede de 5 GHz'::text; end if;

  -- um nome que serve: o mesmo, só com letras sem acento e números
  sug := regexp_replace(translate(v, 'áàâãäåéèêëíìîïóòôõöúùûüçñýÿÁÀÂÃÄÅÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑÝ',
                                     'aaaaaaeeeeiiiiooooouuuucnyyAAAAAAEEEEIIIIOOOOOUUUUCNY'), '[^A-Za-z0-9]', '', 'g');
  sug := left(sug, 24);
  if length(sug) < 4 then sug := 'Casa2026'; end if;

  return jsonb_build_object(
    'situacao', case when array_length(prob, 1) > 0 then 'nao_serve' when array_length(aten, 1) > 0 then 'atencao' else 'ok' end,
    'problemas', to_jsonb(prob),
    'atencoes', to_jsonb(aten),
    'rigida', rig,
    'regra', case when coalesce(array_length(p_marcas, 1), 0) = 0 then 'marca não lida: a regra mais rígida'
                  else 'a regra da ' || public.inversor_marcas_texto(p_marcas) end,
    'motivo', case when array_length(prob, 1) > 0 then public.lista_pt(eq)
                   when array_length(aten, 1) > 0 then
                     'tem espaço (a ' || public.inversor_marcas_texto(p_marcas) || ' aceita, mas a regra segura é sem; se não conectar, é isso)'
              end,
    'frase_cliente', case when array_length(cli, 1) > 0 then public.lista_pt(cli) end,
    'so_5ghz', prob = array['5ghz'],
    'sugestao', case when prob = array['5ghz'] then null else sug end,
    'regra_senha', p_marcas && array['solis', 'goodwe']
  );
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- 3. Ajudas de texto

-- como o cliente é chamado: clientes.chamar_de; sem isso, o primeiro nome, só em residencial e
-- rural (a regra do resumo do mês: empresa e igreja não viram "Igreja")
create or replace function public.obra_chamar(p_obra uuid)
returns text language sql stable security definer set search_path to 'public' as $$
  select coalesce(nullif(btrim(c.chamar_de), ''),
           case when coalesce(o.categoria, 'residencial') in ('residencial', 'rural')
                then initcap(split_part(btrim(o.cliente), ' ', 1)) end)
  from obras o left join clientes c on c.id = o.cliente_id
  where o.id = p_obra;
$$;

-- "segunda (28/12)", "amanhã (28/12)", "hoje (28/12)"; o ano só quando não é o deste ano
create or replace function public.dia_em_texto(p date, p_relativo boolean default true)
returns text language sql stable set search_path to 'public' as $$
  select case
    when p is null then null
    when p_relativo and p = (now() at time zone 'America/Sao_Paulo')::date then 'hoje'
    when p_relativo and p = (now() at time zone 'America/Sao_Paulo')::date + 1 then 'amanhã'
    else (array['domingo','segunda','terça','quarta','quinta','sexta','sábado'])[extract(dow from p)::int + 1]
  end || ' (' || to_char(p, case when extract(year from p) = extract(year from (now() at time zone 'America/Sao_Paulo')) then 'DD/MM' else 'DD/MM/YYYY' end) || ')';
$$;

-- ---------------------------------------------------------------------------------------------
-- 4. A pergunta aberta e o gatilho nas mensagens

create or replace function public.wifi_pergunta_aberta(p_obra uuid)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select coalesce((
    select w.pedido_em is not null
       and w.pedido_em > now() - interval '45 days'
       and coalesce(w.situacao, '') not in ('ok', 'atencao')
       and o.cancelada_em is null and o.relatorio_enviado_em is null
       and coalesce(o.trilha, 'padrao') = 'padrao'
       and (o.data_instalacao is null or o.data_instalacao >= (now() at time zone 'America/Sao_Paulo')::date)
    from obra_wifi w join obras o on o.id = w.obra_id
    where w.obra_id = p_obra), false);
$$;

create or replace function public.wifi_na_mensagem()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare v_marca text; v_ativa text;
begin
  begin
    if new.obra_id is null or coalesce(new.tipo, '') <> 'texto' then return null; end if;
    -- a nossa mensagem com a pergunta voltou do grupo: a pergunta está aberta desde ela
    if new.remetente_nome = 'Sistema/Polaris' then
      select valor into v_marca from config where chave = 'wifi_pergunta_marca';
      if coalesce(v_marca, '') <> '' and position(lower(v_marca) in lower(coalesce(new.texto, ''))) > 0
         and exists (select 1 from obras o where o.id = new.obra_id and coalesce(o.trilha, 'padrao') = 'padrao'
                       and o.cancelada_em is null and o.relatorio_enviado_em is null) then
        insert into obra_wifi (obra_id, pedido_em) values (new.obra_id, new.recebida_em)
          on conflict (obra_id) do update set pedido_em = greatest(obra_wifi.pedido_em, excluded.pedido_em),
                                             atualizado_em = now();
        insert into obra_wifi_hist (obra_id, evento, origem, mensagem_id, criado_por)
          values (new.obra_id, 'pergunta', 'sistema', new.id, 'grupo');
      end if;
      return null;
    end if;
    if coalesce(new.da_equipe, false) or coalesce(new.via_api, false) then return null; end if;
    if not public.wifi_pergunta_aberta(new.obra_id) then return null; end if;
    select valor into v_ativa from config where chave = 'wifi_resposta_ativa';
    if coalesce(v_ativa, '0') <> '1' then return null; end if;
    perform net.http_post(
      url := 'https://dakubhcgohiwzyqiegqf.supabase.co/functions/v1/wifi-resposta',
      headers := jsonb_build_object('Content-Type', 'application/json'),
      body := jsonb_build_object('token', (select valor from config where chave = 'cron_token'),
                                 'mensagem_id', new.id),
      timeout_milliseconds := 60000);
  exception when others then
    -- a mensagem do cliente nunca deixa de ser gravada por causa disto
    raise warning 'wifi_na_mensagem: %', sqlerrm;
  end;
  return null;
end;
$$;

create or replace trigger trg_wifi_mensagem
  after insert on public.mensagens_recebidas
  for each row execute function public.wifi_na_mensagem();

-- ---------------------------------------------------------------------------------------------
-- 5. Os textos

-- a explicação ao cliente quando o nome não serve (sai sozinha: exceção à regra 3.5, decidida
-- pelo Vitor em 15/12, com a chave wifi_aviso_auto_ativo)
create or replace function public.wifi_texto_cliente(p_obra uuid, p_nome text default null)
returns text language plpgsql stable security definer set search_path to 'public' as $$
declare o record; w record; r jsonb; v_nome text; v_chamar text; v_ate text; v_t text;
begin
  select * into o from obras where id = p_obra;
  if o is null then return null; end if;
  select * into w from obra_wifi where obra_id = p_obra;
  v_nome := coalesce(p_nome, w.nome);
  if v_nome is null then return null; end if;
  r := public.wifi_conferir(v_nome, public.inversor_marcas(o.inversor_descricao));
  if r->>'situacao' <> 'nao_serve' then return null; end if;
  v_chamar := public.obra_chamar(p_obra);
  v_ate := case when o.data_instalacao is null then null
                when o.data_instalacao <= (now() at time zone 'America/Sao_Paulo')::date then 'Antes da instalação'
                else 'Até ' || public.dia_em_texto(o.data_instalacao) end;
  if (r->>'so_5ghz')::boolean then
    v_t := '📶 *' || coalesce(v_chamar || ', a', 'A') || ' rede «' || v_nome || '» parece ser a de 5 GHz, e o inversor só conecta na de 2,4 GHz.*' || E'\n'
        || 'O roteador costuma ter as duas: responda só o nome da outra (muitas vezes com «2G» no nome). '
        || 'Se não tiver, a operadora separa por telefone, ou responda *1* que a gente liga.';
  else
    v_t := '📶 *' || coalesce(v_chamar || ', o', 'O') || ' inversor não conecta na rede «' || v_nome || '»: '
        || case when 'longo' = any(array(select jsonb_array_elements_text(r->'problemas'))) and r->>'frase_cliente' is null
                then 'o nome é longo demais.*'
                else 'o nome tem ' || coalesce(r->>'frase_cliente', 'o que o inversor não aceita') || '.*' end || E'\n'
        || coalesce(v_ate || ', crie', 'Crie') || ' uma rede só para ele, de 2,4 GHz e '
        || case when (r->>'regra_senha')::boolean then 'nome e senha' else 'nome' end
        || ' só com letras e números (ex.: ' || (r->>'sugestao') || '). A operadora faz isso por telefone. '
        || 'Depois, responda só o nome da rede nova, ou *1* que a gente liga.';
  end if;
  return v_t || E'\n' || '*Equipe Polaris Energia Solar* ☀️';
end;
$$;

-- o aviso à equipe (vendedor no privado, pós-venda no grupo): tipo nao_serve, sem_internet, ligacao
create or replace function public.wifi_texto_equipe(p_obra uuid, p_tipo text, p_trecho text default null)
returns text language plpgsql stable security definer set search_path to 'public' as $$
declare o record; w record; v_inst text; v_quem text; v_auto text;
begin
  select o2.*, e.nome as inst_nome into o from obras o2 left join equipe e on e.id = o2.instalador_id where o2.id = p_obra;
  if o is null then return null; end if;
  select * into w from obra_wifi where obra_id = p_obra;
  select valor into v_auto from config where chave = 'wifi_aviso_auto_ativo';
  v_quem := o.cliente || coalesce(' #' || nullif(btrim(o.contrato::text), ''), '');
  v_inst := case when o.data_instalacao is null then 'Instalação sem data.'
                 else 'Instalação ' || public.dia_em_texto(o.data_instalacao)
                      || coalesce(', equipe ' || o.inst_nome, '') || '.' end;
  if p_tipo = 'nao_serve' then
    return '📶 *Wi-Fi que não serve: ' || v_quem || '*' || E'\n' || v_inst || E'\n'
      || 'Rede informada: «' || coalesce(w.nome, '?') || '», ' || coalesce(w.motivo, 'não serve') || ' (' || coalesce(public.inversor_marcas_texto(w.marcas), '') || ').' || E'\n'
      || case when coalesce(v_auto, '0') = '1' then 'O cliente já recebeu no grupo como acertar. Se pedir ajuda, é ligar.'
              else 'A explicação automática está desligada: avise o cliente você.' end;
  elsif p_tipo = 'sem_internet' then
    return '📶 *Sem internet no local: ' || v_quem || '*' || E'\n' || v_inst || E'\n'
      || coalesce('No grupo: “' || left(p_trecho, 160) || '”' || E'\n', '')
      || 'Sem Wi-Fi o inversor não manda a geração: combinar com o cliente antes da instalação.';
  elsif p_tipo = 'ligacao' then
    return '📞 *' || v_quem || ' pediu que a gente ligue para acertar o Wi-Fi*' || E'\n' || v_inst || E'\n'
      || coalesce('Rede informada: «' || w.nome || '», ' || coalesce(w.motivo, '') || '.', '');
  end if;
  return null;
end;
$$;

-- a linha da rede na agenda da equipe, no aviso de agendamento e na página do instalador
create or replace function public.wifi_linha_equipe(p_obra uuid)
returns text language sql stable security definer set search_path to 'public' as $$
  select case
    when w.situacao = 'ok' then '📶 Wi-Fi: ' || w.nome || ' ✅'
    when w.situacao = 'atencao' then '📶 Wi-Fi: ' || w.nome || ' ⚠️ ' || coalesce(w.motivo, '')
    when w.situacao = 'nao_serve' then '📶 Wi-Fi: «' || w.nome || '» ❌ ' || coalesce(w.motivo, 'não serve')
                                     || case when w.cliente_avisado_em is not null then ' (o cliente foi avisado)' else '' end
    when w.situacao = 'sem_internet' then '📶 Wi-Fi: o cliente disse que não tem internet no local'
    when w.pedido_em is not null then '📶 Wi-Fi: o cliente não mandou o nome'
    else '📶 Wi-Fi: não perguntado ao cliente'
  end
  from obras o left join obra_wifi w on w.obra_id = o.id
  where o.id = p_obra and coalesce(o.trilha, 'padrao') = 'padrao';
$$;

-- ---------------------------------------------------------------------------------------------
-- 6. Gravar

-- O nome da rede (do cliente, pela wifi-resposta; ou da equipe, pelo card). Trava a linha da obra:
-- duas mensagens ao mesmo tempo não mandam duas explicações. explicar = true só quando este
-- chamado trocou o nome para um que não serve, veio do cliente e a explicação ainda não saiu para
-- este nome.
create or replace function public.obra_wifi_registrar(p_obra uuid, p_nome text, p_origem text,
  p_mensagem bigint default null, p_por text default null, p_simular boolean default false)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare o record; w record; r jsonb; v_nome text := btrim(coalesce(p_nome, '')); v_marcas text[];
  v_mudou boolean; v_explicar boolean;
begin
  select * into o from obras where id = p_obra;
  if o is null then return jsonb_build_object('ok', false, 'erro', 'obra não encontrada'); end if;
  if v_nome = '' then return jsonb_build_object('ok', false, 'erro', 'nome vazio'); end if;
  if length(v_nome) > 64 then return jsonb_build_object('ok', false, 'erro', 'nome longo demais para ser de rede'); end if;
  v_marcas := public.inversor_marcas(o.inversor_descricao);
  r := public.wifi_conferir(v_nome, v_marcas);
  if not p_simular then
    insert into obra_wifi (obra_id) values (p_obra) on conflict (obra_id) do nothing;
  end if;
  select * into w from obra_wifi where obra_id = p_obra for update;
  v_mudou := w.nome is distinct from v_nome or w.situacao is distinct from r->>'situacao';
  v_explicar := v_mudou and r->>'situacao' = 'nao_serve' and p_origem = 'cliente'
                and w.cliente_avisado_nome is distinct from v_nome;
  if not p_simular and v_mudou then
    update obra_wifi set nome = v_nome, situacao = r->>'situacao', motivo = r->>'motivo',
      problemas = array(select jsonb_array_elements_text(r->'problemas')), marcas = v_marcas,
      informado_em = now(), informado_por = coalesce(p_por, p_origem), mensagem_id = p_mensagem,
      sem_internet_em = null, atualizado_em = now()
    where obra_id = p_obra;
    insert into obra_wifi_hist (obra_id, evento, nome, situacao, motivo, origem, mensagem_id, detalhe, criado_por)
      values (p_obra, 'nome', v_nome, r->>'situacao', r->>'motivo', p_origem, p_mensagem, r, coalesce(p_por, p_origem));
  end if;
  return jsonb_build_object('ok', true, 'mudou', v_mudou, 'simulado', p_simular,
    'nome', v_nome, 'situacao', r->>'situacao', 'motivo', r->>'motivo', 'regra', r->>'regra',
    'marcas', to_jsonb(v_marcas), 'sugestao', r->>'sugestao', 'explicar', v_explicar,
    'texto_cliente', case when r->>'situacao' = 'nao_serve' then public.wifi_texto_cliente(p_obra, v_nome) end);
end;
$$;

-- os eventos: explicacao, aviso_equipe, ligacao, sem_internet (com o trecho)
create or replace function public.obra_wifi_evento(p_obra uuid, p_evento text, p_mensagem bigint default null,
  p_detalhe jsonb default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare w record;
begin
  insert into obra_wifi (obra_id) values (p_obra) on conflict (obra_id) do nothing;
  select * into w from obra_wifi where obra_id = p_obra for update;
  if p_evento = 'explicacao' then
    update obra_wifi set cliente_avisado_em = now(), cliente_avisado_nome = w.nome, atualizado_em = now() where obra_id = p_obra;
  elsif p_evento = 'aviso_equipe' then
    update obra_wifi set equipe_avisada_em = now(), atualizado_em = now() where obra_id = p_obra;
  elsif p_evento = 'ligacao' then
    if w.ligacao_pedida_em > now() - interval '20 hours' then
      return jsonb_build_object('ok', true, 'repetido', true);
    end if;
    update obra_wifi set ligacao_pedida_em = now(), atualizado_em = now() where obra_id = p_obra;
  elsif p_evento = 'sem_internet' then
    if w.situacao = 'sem_internet' then return jsonb_build_object('ok', true, 'repetido', true); end if;
    update obra_wifi set situacao = 'sem_internet', motivo = 'o cliente disse que não tem internet no local',
      sem_internet_em = now(), informado_em = now(), informado_por = 'cliente', mensagem_id = p_mensagem,
      atualizado_em = now() where obra_id = p_obra;
  else
    return jsonb_build_object('ok', false, 'erro', 'evento desconhecido');
  end if;
  insert into obra_wifi_hist (obra_id, evento, nome, situacao, origem, mensagem_id, detalhe, criado_por)
    values (p_obra, p_evento, w.nome, case when p_evento = 'sem_internet' then 'sem_internet' else w.situacao end,
            'sistema', p_mensagem, p_detalhe, 'wifi-resposta');
  return jsonb_build_object('ok', true, 'repetido', false);
end;
$$;

-- o contexto que a wifi-resposta lê: a obra, a rede, o vendedor, e as mensagens de texto do cliente
-- desde que a pergunta chegou ao grupo (a última vez que ela voltou, que pode ser a explicação)
create or replace function public.wifi_contexto(p_mensagem bigint)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare m record; o record; w record; v_vend record;
begin
  select * into m from mensagens_recebidas where id = p_mensagem;
  if m is null or m.obra_id is null then return jsonb_build_object('aberta', false, 'por_que', 'mensagem sem obra'); end if;
  select * into o from obras where id = m.obra_id;
  select * into w from obra_wifi where obra_id = m.obra_id;
  select e.nome, e.telefone into v_vend from equipe e where e.id = o.vendedor_id;
  return jsonb_build_object(
    'aberta', public.wifi_pergunta_aberta(m.obra_id) and m.recebida_em >= w.pedido_em,
    'obra_id', o.id, 'cliente', o.cliente, 'contrato', o.contrato, 'grupo', o.whatsapp_grupo_id,
    'data_instalacao', o.data_instalacao, 'marcas', to_jsonb(public.inversor_marcas(o.inversor_descricao)),
    'situacao', w.situacao, 'nome', w.nome, 'pedido_em', w.pedido_em,
    'cliente_avisado_em', w.cliente_avisado_em, 'ligacao_pedida_em', w.ligacao_pedida_em,
    'mensagem', jsonb_build_object('id', m.id, 'texto', m.texto, 'zapi', m.zapi_message_id, 'em', m.recebida_em,
                                   'do_cliente', not coalesce(m.da_equipe, false) and m.remetente_nome <> 'Sistema/Polaris'),
    'vendedor', case when v_vend.nome is not null then jsonb_build_object('nome', v_vend.nome, 'telefone', v_vend.telefone) end,
    'posvenda_telefone', (select e.telefone from equipe e where e.resp_posvenda and coalesce(e.ativo, true) limit 1),
    'mensagens', coalesce((
      select jsonb_agg(jsonb_build_object('id', x.id, 'em', x.recebida_em, 'texto', x.texto) order by x.recebida_em)
      from (select mr.id, mr.recebida_em, mr.texto from mensagens_recebidas mr
            where mr.obra_id = m.obra_id and mr.grupo_id = m.grupo_id
              and mr.recebida_em >= w.pedido_em and mr.recebida_em <= m.recebida_em
              and mr.tipo = 'texto' and not coalesce(mr.da_equipe, false) and not coalesce(mr.via_api, false)
              and mr.remetente_nome <> 'Sistema/Polaris'
            order by mr.recebida_em desc limit 8) x), '[]'::jsonb)
  );
end;
$$;

-- a equipe digita a rede no card (o nome dito por telefone, ou a correção)
create or replace function public.obra_wifi_definir(p_obra uuid, p_nome text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_email text := coalesce(auth.jwt() ->> 'email', 'equipe'); w record;
begin
  if not public.is_autorizado() then raise exception 'Sem permissão.'; end if;
  if btrim(coalesce(p_nome, '')) = '' then
    -- apagar o nome: a rede volta a "não informada"; o que havia fica no histórico
    select * into w from obra_wifi where obra_id = p_obra;
    if w.nome is null and w.situacao is null then return jsonb_build_object('ok', true, 'mudou', false); end if;
    update obra_wifi set nome = null, situacao = null, motivo = null, problemas = null,
      informado_em = now(), informado_por = v_email, atualizado_em = now() where obra_id = p_obra;
    insert into obra_wifi_hist (obra_id, evento, nome, origem, criado_por)
      values (p_obra, 'nome', null, 'equipe', v_email);
    return jsonb_build_object('ok', true, 'mudou', true, 'situacao', null);
  end if;
  return public.obra_wifi_registrar(p_obra, p_nome, 'equipe', null, v_email, false);
end;
$$;

-- a conferência sem gravar, para o card dizer na hora (a regra fica num lugar só)
create or replace function public.obra_wifi_conferir(p_obra uuid, p_nome text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare o record;
begin
  if not public.is_autorizado() then raise exception 'Sem permissão.'; end if;
  select * into o from obras where id = p_obra;
  return public.wifi_conferir(p_nome, public.inversor_marcas(o.inversor_descricao))
         || jsonb_build_object('marcas_texto', public.inversor_marcas_texto(public.inversor_marcas(o.inversor_descricao)));
end;
$$;

-- o instalador responde no checklist: conectou? se não, por quê; e o sinal ao lado do inversor
create or replace function public.instalador_wifi(p_slug text, p_token text, p_conectou boolean,
  p_motivo text default null, p_sinal text default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare o record;
begin
  select * into o from obras where slug = p_slug and instalador_token = p_token and cancelada_em is null;
  if o is null then return jsonb_build_object('ok', false, 'erro', 'link inválido'); end if;
  if p_conectou is null then return jsonb_build_object('ok', false, 'erro', 'responda sim ou não'); end if;
  insert into obra_wifi (obra_id) values (o.id) on conflict (obra_id) do nothing;
  update obra_wifi set instalacao_conectou = p_conectou,
    instalacao_motivo = case when p_conectou then null else left(nullif(btrim(p_motivo), ''), 300) end,
    instalacao_sinal = left(nullif(btrim(p_sinal), ''), 40), instalacao_em = now(), atualizado_em = now()
  where obra_id = o.id;
  insert into obra_wifi_hist (obra_id, evento, origem, detalhe, criado_por)
    values (o.id, 'instalacao', 'instalador',
            jsonb_build_object('conectou', p_conectou, 'motivo', p_motivo, 'sinal', p_sinal), 'instalador');
  return jsonb_build_object('ok', true);
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- 7. Quem chama o quê (armadilha 10: os dois revokes)

do $$
declare f text;
begin
  foreach f in array array[
    'public.lista_pt(text[])', 'public.inversor_marcas(text)', 'public.inversor_marcas_texto(text[])', 'public.wifi_conferir(text, text[])',
    'public.obra_chamar(uuid)', 'public.dia_em_texto(date, boolean)', 'public.wifi_pergunta_aberta(uuid)',
    'public.wifi_na_mensagem()', 'public.wifi_texto_cliente(uuid, text)', 'public.wifi_texto_equipe(uuid, text, text)',
    'public.wifi_linha_equipe(uuid)', 'public.obra_wifi_registrar(uuid, text, text, bigint, text, boolean)',
    'public.obra_wifi_evento(uuid, text, bigint, jsonb)', 'public.wifi_contexto(bigint)',
    'public.obra_wifi_definir(uuid, text)', 'public.obra_wifi_conferir(uuid, text)',
    'public.instalador_wifi(text, text, boolean, text, text)']
  loop
    execute format('revoke execute on function %s from public', f);
    execute format('revoke execute on function %s from anon', f);
    execute format('revoke execute on function %s from authenticated', f);
  end loop;
end $$;
-- a tela (equipe logada)
grant execute on function public.obra_wifi_definir(uuid, text) to authenticated;
grant execute on function public.obra_wifi_conferir(uuid, text) to authenticated;
-- a página do instalador, sem login (o token da obra é a senha; armadilha 26)
grant execute on function public.instalador_wifi(text, text, boolean, text, text) to anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- 8. Config

insert into public.config (chave, valor) values
  ('wifi_pergunta_marca', 'Responda só o nome'),
  ('wifi_resposta_ativa', '1'),
  ('wifi_aviso_auto_ativo', '0'),
  ('wifi_aviso_dias_antes', '3')
on conflict (chave) do nothing;

update public.config set valor = valor || ',wifi:grupo'
 where chave = 'avisos_destino' and valor not like '%wifi:%';
