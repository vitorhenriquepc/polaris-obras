-- 21/12: o brinde escolhido na página (nps.html) passa a ser confirmado no grupo do cliente, com o código, e a
-- pós-venda é avisada.
--
-- Vitor, 21/12: "tem como ela selecionar o brinde avisar no grupo falando que o brinde foi selecionado e que irá ser
-- separado ... para deixar registrado no grupo assim que ela escolher com o número do brinde". Aprovado com os textos
-- ("pode montar e mandar para Celia, ela avaliou no Google").
--
-- Antes, a salvar_brinde só gravava o brinde e o código: nada ia ao grupo do cliente nem ao do pós-venda (Celia de Jesus
-- #5049, fone, PLR-8083B, às 17h34 de 21/12). A escolha pela enquete já confirmava no grupo e avisava a pós-venda.
-- Agora:
--   * a salvar_brinde marca a escolha para confirmar (nps.brinde_confirmar_em);
--   * a nps-google-fila (v6, a cada 2 minutos) pega a marca, grava nps.brinde_confirmado_em ANTES de mandar (uma vez só
--     por escolha), manda no grupo do cliente o texto fixo com o código e a assinatura, e avisa a pós-venda (tipo
--     brinde); o que saiu fica em nps.brinde_confirmacao;
--   * o texto vem da brinde_pagina_confirmar(obra), como o da enquete vem da enquete_voto_confirmar. Obra cancelada,
--     brinde já entregue e obra sem grupo não recebem nada no grupo do cliente;
--   * se o cliente disse na página que avaliou DEPOIS de escolher, o agradecimento da página (nps-agradecer) já levou
--     o código ao grupo: a pós-venda é avisada, e o grupo do cliente não recebe outra mensagem;
--   * a confirmação da enquete passa a mostrar o código, e o nome no aviso à equipe deixa de sair "Celia De".
-- É exceção à regra 3.5, como a confirmação da enquete: texto fixo, decidido pelo Vitor.

alter table public.nps
  add column if not exists brinde_confirmar_em timestamptz,
  add column if not exists brinde_confirmado_em timestamptz,
  add column if not exists brinde_confirmacao text;

comment on column public.nps.brinde_confirmar_em is
  'quando o brinde foi escolhido na página e pede confirmação no grupo (salvar_brinde, 21/12)';
comment on column public.nps.brinde_confirmado_em is
  'quando a nps-google-fila pegou a confirmação do brinde da página (gravado antes de mandar)';
comment on column public.nps.brinde_confirmacao is
  'o que saiu da confirmação do brinde da página: o grupo do cliente e o aviso à pós-venda';

-- a mesma de antes (link do cliente, nota 9 ou 10, um código só), com a marca para a fila confirmar
create or replace function public.salvar_brinde(p_slug text, p_token text, p_brinde text)
returns json
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_obra uuid; v_nps record; v_code text;
begin
  if p_brinde not in ('copo','fone') then return json_build_object('erro','Brinde inválido'); end if;
  select id into v_obra from obras where slug = p_slug and nps_token = p_token;
  if v_obra is null then return json_build_object('erro','Link inválido'); end if;

  select * into v_nps from nps where obra_id = v_obra;
  if v_nps is null then return json_build_object('erro','Responda a pesquisa primeiro'); end if;
  if v_nps.nota < 9 then return json_build_object('erro','Brinde exclusivo para notas 9 e 10'); end if;

  if v_nps.voucher is not null then
    return json_build_object('ok', true, 'voucher', v_nps.voucher, 'brinde', v_nps.brinde, 'ja', true);
  end if;

  v_code := 'PLR-' || upper(substr(md5(random()::text || v_obra::text), 1, 5));
  -- 21/12: a nps-google-fila confirma no grupo do cliente e avisa a pós-venda
  update nps set brinde = p_brinde, voucher = v_code, brinde_em = now(), brinde_confirmar_em = now()
   where obra_id = v_obra;
  return json_build_object('ok', true, 'voucher', v_code, 'brinde', p_brinde);
end; $$;

-- os textos da confirmação do brinde escolhido na página. Só lê: quem escolhe a linha, marca e manda é a fila.
create or replace function public.brinde_pagina_confirmar(p_obra uuid)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $$
declare
  n record; o record;
  v_nome text; v_brinde text; v_cod text; v_w text[]; v_curto text; v_quem text;
  v_cli text; v_eq text; v_motivo text;
  v_assina constant text := E'\n\n*Equipe Polaris Energia Solar* ☀️';
begin
  select * into n from nps where obra_id = p_obra;
  if n.id is null or n.brinde is null or nullif(btrim(n.voucher), '') is null then
    return jsonb_build_object('mandar', false, 'motivo', 'sem brinde escolhido');
  end if;
  select cliente, contrato, whatsapp_grupo_id, cancelada_em into o from obras where id = p_obra;
  if o.cancelada_em is not null then return jsonb_build_object('mandar', false, 'motivo', 'obra cancelada'); end if;
  if n.entregue_em is not null then return jsonb_build_object('mandar', false, 'motivo', 'brinde já entregue'); end if;

  v_nome := nullif(btrim(public.obra_chamar(p_obra)), '');
  v_brinde := case n.brinde when 'fone' then 'fone Bluetooth' when 'copo' then 'copo térmico' else n.brinde end;
  v_cod := btrim(n.voucher);
  v_w := regexp_split_to_array(initcap(lower(btrim(coalesce(o.cliente, '')))), '\s+');
  v_curto := case
    when array_length(v_w, 1) >= 3 and lower(v_w[2]) in ('de', 'da', 'do', 'das', 'dos', 'e')
      then v_w[1] || ' ' || lower(v_w[2]) || ' ' || v_w[3]
    else array_to_string(v_w[1:2], ' ')
  end;
  v_quem := '*' || coalesce(nullif(v_curto, ''), 'Cliente') || coalesce(' #' || nullif(btrim(o.contrato), ''), '') || '*';

  if nullif(btrim(o.whatsapp_grupo_id), '') is null then
    v_motivo := 'obra sem grupo';
  elsif n.avaliou_google_em is not null and n.avaliou_origem = 'cliente' and n.avaliou_google_em >= n.brinde_em then
    -- o "já avaliei" da página depois da escolha: o agradecimento (nps-agradecer) já levou o código ao grupo
    v_motivo := 'o agradecimento da página já levou o código';
  elsif n.avaliou_google_em is not null then
    v_cli := '🎁 Anotado' || coalesce(', ' || v_nome, '') || ': ' || v_brinde || '! Seu código de retirada é *' || v_cod
      || '*. A equipe separa e combina a entrega com você por aqui.' || v_assina;
  else
    v_cli := '🎁 Anotado' || coalesce(', ' || v_nome, '') || ': ' || v_brinde || '! Seu código de retirada é *' || v_cod
      || '*. Depois de avaliar a Polaris no Google, avise aqui que a gente separa e combina a entrega.' || v_assina;
  end if;

  v_eq := '🎁 ' || v_quem || ' escolheu o *' || v_brinde || '* na página (código ' || v_cod || ').' || E'\n'
    || case
         when n.avaliou_google_em is null then 'Ainda não disse que avaliou no Google: confira antes de entregar.'
         when n.avaliou_origem in ('equipe', 'retroativo') then 'A avaliação no Google já está marcada: combine a entrega.'
         else 'Disse que avaliou no Google: confira antes de entregar.'
       end;

  return jsonb_build_object('mandar', true, 'grupo_id', nullif(btrim(o.whatsapp_grupo_id), ''),
    'texto_cliente', v_cli, 'motivo_cliente', v_motivo, 'texto_equipe', v_eq);
end;
$$;

-- a confirmação da enquete com o código (a mesma de 16/12, mais o código e o nome curto)
create or replace function public.enquete_voto_confirmar(p_voto bigint)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $$
declare
  v record; e record; n record; o record; ult record;
  v_nome text; v_curto text; v_w text[]; v_cod text; v_brinde_nome text; v_quem text; v_antes text := '';
  v_cli text; v_eq text;
  v_assina constant text := E'\n\n*Equipe Polaris Energia Solar* ☀️';
begin
  select * into v from enquete_voto where id = p_voto;
  if v.id is null then return jsonb_build_object('mandar', false, 'motivo', 'voto não encontrado'); end if;
  if v.da_equipe or v.valor is null then return jsonb_build_object('mandar', false, 'motivo', 'nada a confirmar'); end if;
  if v.confirmado_em is not null then return jsonb_build_object('mandar', false, 'motivo', 'já confirmado'); end if;
  if exists (select 1 from enquete_voto x where x.enquete_id = v.enquete_id and x.fone is not distinct from v.fone
               and x.id > v.id) then
    return jsonb_build_object('mandar', false, 'motivo', 'veio um voto mais novo');
  end if;
  select * into ult from enquete_voto x
   where x.enquete_id = v.enquete_id and x.fone is not distinct from v.fone and x.confirmado_em is not null
   order by x.id desc limit 1;
  if ult.id is not null and ult.valor is not distinct from v.valor then
    return jsonb_build_object('mandar', false, 'motivo', 'a mesma escolha já foi confirmada');
  end if;
  if ult.id is not null then v_antes := ' (antes: ' || public.enquete_valor_texto(ult.valor) || ')'; end if;

  select * into e from enquete where id = v.enquete_id;
  select * into n from nps where obra_id = e.obra_id;
  select cliente, contrato into o from obras where id = e.obra_id;
  v_nome := nullif(btrim(public.obra_chamar(e.obra_id)), '');
  v_brinde_nome := case n.brinde when 'fone' then 'fone Bluetooth' when 'copo' then 'copo térmico' end;
  v_cod := nullif(btrim(n.voucher), '');
  -- 21/12: "Celia de Jesus", não "Celia De"
  v_w := regexp_split_to_array(initcap(lower(btrim(coalesce(o.cliente, '')))), '\s+');
  v_curto := case
    when array_length(v_w, 1) >= 3 and lower(v_w[2]) in ('de', 'da', 'do', 'das', 'dos', 'e')
      then v_w[1] || ' ' || lower(v_w[2]) || ' ' || v_w[3]
    else array_to_string(v_w[1:2], ' ')
  end;
  v_quem := '*' || v_curto || coalesce(' #' || nullif(btrim(o.contrato), ''), '') || '*';

  v_cli := case
    when v.valor in ('google_fone', 'google_copo', 'fone', 'copo') and n.entregue_em is not null then
      '🎁 Anotado' || coalesce(', ' || v_nome, '') || '! Seu brinde já foi entregue: qualquer coisa, a equipe fala com você por aqui.'
    when v.valor in ('google_fone', 'fone') then
      '🎁 Anotado' || coalesce(', ' || v_nome, '') || ': fone Bluetooth!'
        || coalesce(' Seu código de retirada é *' || v_cod || '*.', '') || ' A equipe combina a entrega com você por aqui.'
    when v.valor in ('google_copo', 'copo') then
      '🎁 Anotado' || coalesce(', ' || v_nome, '') || ': copo térmico!'
        || coalesce(' Seu código de retirada é *' || v_cod || '*.', '') || ' A equipe combina a entrega com você por aqui.'
    when v.valor = 'google_sim' and v_brinde_nome is not null and n.entregue_em is null then
      '⭐ Obrigado pela avaliação' || coalesce(', ' || v_nome, '') || '! Seu ' || v_brinde_nome
        || ' está liberado' || coalesce(' (código *' || v_cod || '*)', '') || ': a equipe combina a entrega com você por aqui.'
    when v.valor = 'google_sim' then
      '⭐ Obrigado pela avaliação' || coalesce(', ' || v_nome, '') || '! 🙏'
    when v.valor = 'google_nao' then
      'Sem pressa' || coalesce(', ' || v_nome, '') || '! Depois de avaliar, é só mudar o voto aqui na enquete. 🙏'
  end;

  v_eq := case
    when v.valor in ('google_fone', 'google_copo') then
      '🎁 ' || v_quem || ' votou na enquete: já avaliou no Google e quer o *'
        || case v.valor when 'google_fone' then 'fone Bluetooth' else 'copo térmico' end || '*'
        || coalesce(' (código ' || v_cod || ')', '') || v_antes || '.'
        || E'\n' || case when n.entregue_em is not null then 'O brinde já consta como entregue.'
                         else 'Confira a avaliação no Google e combine a entrega.' end
    when v.valor in ('fone', 'copo') then
      '🎁 ' || v_quem || ' escolheu o *' || case v.valor when 'fone' then 'fone Bluetooth' else 'copo térmico' end
        || '* na enquete' || coalesce(' (código ' || v_cod || ')', '') || v_antes || '.'
        || E'\n' || case when n.entregue_em is not null then 'O brinde já consta como entregue.'
                         else 'Combine a entrega.' end
    when v.valor = 'google_sim' then
      '⭐ ' || v_quem || ' votou na enquete que já avaliou no Google' || v_antes || '.'
        || E'\n' || case when v_brinde_nome is not null and n.entregue_em is null
                           then 'O brinde é o *' || v_brinde_nome || '*: confira a avaliação no Google e combine a entrega.'
                         else 'Confira a avaliação no Google.' end
    when v.valor = 'google_nao' and ult.valor in ('google_fone', 'google_copo', 'google_sim') then
      'ℹ️ ' || v_quem || ' mudou o voto da enquete para *ainda não avaliei*' || v_antes || '.'
        || case when v.efeito ? 'desfez_avaliacao' then ' A avaliação dita na enquete saiu do sistema.' else '' end
    else null
  end;

  return jsonb_build_object('mandar', true, 'grupo_id', e.grupo_id, 'citar', e.zapi_message_id,
    'texto_cliente', v_cli || v_assina, 'texto_equipe', v_eq, 'valor', v.valor);
end;
$$;


revoke execute on function public.brinde_pagina_confirmar(uuid) from public;
revoke execute on function public.brinde_pagina_confirmar(uuid) from anon;
revoke execute on function public.brinde_pagina_confirmar(uuid) from authenticated;
grant execute on function public.brinde_pagina_confirmar(uuid) to service_role;
