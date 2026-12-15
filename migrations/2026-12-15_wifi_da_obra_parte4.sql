-- O Wi-Fi da obra, parte 4 (15/12): sem a marca do inversor no card, o texto ao cliente não afirma.
-- Quando a descrição do inversor não diz a marca ("8x MICROINVERSOR DE 2,25KW", da 4950), a
-- conferência usa a regra mais rígida (só letras e números, sem espaço, hífen ou sublinhado), como a
-- proposta aprovada diz. Mas o texto dizia "o inversor não conecta na rede «Casa Sumida»", e isso
-- ninguém sabe sem a marca. Agora, sem a marca e com um problema que só a regra mais rígida acusa
-- (espaço, hífen, sublinhado): "o inversor pode não conectar" (a explicação) e "pode não servir para o
-- inversor" (a véspera). Acento, emoji, símbolo, nome longo e 5 GHz não servem em marca nenhuma, e aí o
-- texto continua afirmando (a conta: a mesma rede conferida como se fosse Huawei, que só tem as regras
-- de todas as marcas, ainda não serve). Com a marca lida, o texto é o de antes, byte a byte.

create or replace function public.wifi_texto_cliente(p_obra uuid, p_nome text default null)
returns text language plpgsql stable security definer set search_path to 'public' as $$
declare o record; w record; r jsonb; v_nome text; v_chamar text; v_ate text; v_t text; v_marcas text[]; v_pode boolean;
begin
  select * into o from obras where id = p_obra;
  if o is null then return null; end if;
  select * into w from obra_wifi where obra_id = p_obra;
  v_nome := coalesce(p_nome, w.nome);
  if v_nome is null then return null; end if;
  v_marcas := public.inversor_marcas(o.inversor_descricao);
  r := public.wifi_conferir(v_nome, v_marcas);
  if r->>'situacao' <> 'nao_serve' then return null; end if;
  v_chamar := public.obra_chamar(p_obra);
  -- sem a marca, e o problema é só da regra mais rígida: "pode não conectar"
  v_pode := coalesce(array_length(v_marcas, 1), 0) = 0
            and coalesce(public.wifi_conferir(v_nome, array['huawei'])->>'situacao', '') <> 'nao_serve';
  v_ate := case when o.data_instalacao is null then null
                when o.data_instalacao <= (now() at time zone 'America/Sao_Paulo')::date then 'Antes da instalação'
                else 'Até ' || public.dia_em_texto(o.data_instalacao) end;
  if (r->>'so_5ghz')::boolean then
    v_t := '📶 *' || coalesce(v_chamar || ', a', 'A') || ' rede «' || v_nome || '» parece ser a de 5 GHz, e o inversor só conecta na de 2,4 GHz.*' || E'\n'
        || 'O roteador costuma ter as duas: responda só o nome da outra (muitas vezes com «2G» no nome). '
        || 'Se não tiver, a operadora separa por telefone, ou responda *1* que a gente liga.';
  else
    v_t := '📶 *' || coalesce(v_chamar || ', o', 'O') || ' inversor '
        || case when v_pode then 'pode não conectar' else 'não conecta' end
        || ' na rede «' || v_nome || '»: '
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

create or replace function public.wifi_vespera(p_obra uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare o record; w record; r jsonb; v_frase text; v_marcas text[];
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
    v_marcas := public.inversor_marcas(o.inversor_descricao);
    r := public.wifi_conferir(w.nome, v_marcas);
    if coalesce((r->>'so_5ghz')::boolean, false) then
      return jsonb_build_object('linha', '📶 A rede «' || w.nome || '» parece ser a de 5 GHz, e o inversor só conecta na de 2,4 GHz: responda só o nome da outra.');
    end if;
    v_frase := case when r->>'frase_cliente' is not null then 'o nome tem ' || (r->>'frase_cliente')
                    when 'longo' = any(array(select jsonb_array_elements_text(r->'problemas'))) then 'o nome é longo demais'
               end;
    return jsonb_build_object('linha', '📶 A rede «' || w.nome || '» '
      || case when coalesce(array_length(v_marcas, 1), 0) = 0
                   and coalesce(public.wifi_conferir(w.nome, array['huawei'])->>'situacao', '') <> 'nao_serve'
              then 'pode não servir' else 'não serve' end
      || ' para o inversor' || coalesce(': ' || v_frase, '') || '. Se já criou outra, responda só o nome dela.');
  end if;
  return jsonb_build_object('linha', '📶 Falta o nome da rede Wi-Fi da casa: responda só o nome, do jeito que aparece no celular.');
end;
$$;

-- create or replace mantém a ACL; os revokes de novo, por garantia (armadilha 10)
revoke execute on function public.wifi_texto_cliente(uuid, text) from public;
revoke execute on function public.wifi_texto_cliente(uuid, text) from anon;
revoke execute on function public.wifi_texto_cliente(uuid, text) from authenticated;
revoke execute on function public.wifi_vespera(uuid) from public;
revoke execute on function public.wifi_vespera(uuid) from anon;
revoke execute on function public.wifi_vespera(uuid) from authenticated;
