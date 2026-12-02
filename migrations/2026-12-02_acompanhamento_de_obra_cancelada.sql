-- 02/12 (item 18): a página do cliente (cliente.html) de obra cancelada não mostra mais
-- a etapa. A BARBARA EDEN BINE (4756), cancelada em 23/10, ainda lia "Execução da Obra"
-- no link "acompanhe sua obra". O Vitor decidiu tirar.
--
-- O get_acompanhamento devolve só {encerrado: true} para obra cancelada — nem nome, nem
-- etapa, nem foto —, e a página mostra "Este acompanhamento não está mais disponível.
-- Qualquer dúvida, fale com a equipe da Polaris Energia Solar". Não diz "cancelada": a
-- negociação com a cliente ainda estava aberta, e o texto é neutro de propósito.
-- A página sobe ANTES desta migração (a versão antiga da página não conhece o
-- `encerrado` e mostraria uma tela quebrada).
--
-- create or replace mantém as permissões: o anon PRECISA continuar alcançando esta
-- função (armadilha 26). Conferido depois pela ACL.

do $do$
declare
  v_def text := pg_get_functiondef('public.get_acompanhamento'::regproc);
  v_velho text := E'  if not found then return null; end if;\n';
  v_novo  text := E'  if not found then return null; end if;\n'
               || E'  -- obra cancelada: só o aviso neutro, sem etapa nem detalhe (02/12)\n'
               || E'  if v_obra.cancelada_em is not null then\n'
               || E'    return json_build_object(''encerrado'', true);\n'
               || E'  end if;\n';
begin
  if (length(v_def) - length(replace(v_def, v_velho, ''))) / length(v_velho) <> 1 then
    raise exception 'get_acompanhamento: o trecho do not found não está como esperado';
  end if;
  execute replace(v_def, v_velho, v_novo);
end $do$;

-- Item 21 (02/12): a "última atualização" na página do cliente (proposta 1 da pesquisa de
-- 14/11). Para obra ligada e com usina no SolarView, o get_acompanhamento devolve a última
-- vez que a equipe conferiu o sistema (config.usina_status_conferido_em: a leitura completa
-- ou o "voltou?" de hora em hora). Só a hora, nunca o estado da usina: queda de
-- comunicação que volta sozinha (92% em até 48 h) não é para alarmar o cliente, e o aviso
-- de usina passa pela régua e pela aprovação (regra 3.5). A página antiga ignora a chave
-- nova; esta parte pode subir antes ou depois da página.
do $do$
declare
  v_def text := pg_get_functiondef('public.get_acompanhamento'::regproc);
  v_velho text := $v$        order by f.item_id desc, f.criado_em limit 6) t)
  );$v$;
  v_novo text := $v$        order by f.item_id desc, f.criado_em limit 6) t),
    -- a última conferência do monitoramento, só de obra ligada com usina no SolarView (02/12)
    'monitoramento', case when coalesce(public.obra_ativa(v_obra.id), false)
                            and exists (select 1 from obra_usina ou
                                          join v_usinas_monitoradas m on m.usina_id = ou.usina_id
                                         where ou.obra_id = v_obra.id and ou.saiu_em is null
                                           and m.plataforma = 'solarview')
                       then json_build_object('conferido_em',
                              (select case when c.valor ~ '^\d{4}-\d{2}-\d{2}' then c.valor::timestamptz end
                                 from config c where c.chave = 'usina_status_conferido_em')) end
  );$v$;
begin
  if position('''monitoramento''' in v_def) > 0 then return; end if;
  if (length(v_def) - length(replace(v_def, v_velho, ''))) / length(v_velho) <> 1 then
    raise exception 'get_acompanhamento: o fim do json_build_object não está como esperado';
  end if;
  execute replace(v_def, v_velho, v_novo);
end $do$;
