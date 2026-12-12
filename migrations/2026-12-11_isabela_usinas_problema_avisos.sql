-- 11/12 (noite): a ferramenta "usinas_com_problema" da Isabela passa a dizer se o cliente já foi avisado nesta queda.
--
-- Na prova fixa de 11/12 às 21h34 (rodada 1, pergunta 16: "quais usinas estão sem internet há mais de uma semana?") ela
-- respondeu "SOLANGE ... Cliente ainda não avisado" e "LUCINEI ... Avisado há 92 dias". A ferramenta não diz nada
-- de aviso: ela tirou isso da conversa recente do grupo, da própria resposta errada das 16h24 de 11/12 (armadilha 61).
-- Os dois avisos da SOLANGE saíram pela régua (o 2º em 09/12), e os 92 dias da LUCINEI são da marcação à mão de 10/09.
--
-- Agora cada usina parada ou sem comunicação (nível alerta ou sem_sinal) traz aviso_ao_cliente_nesta_queda, pela
-- mesma conta da lista das 8h (pendencias_posvenda, 11/12): os avisos de usina que a régua mandou (usina_wifi,
-- usina_wifi_1, _2, _3 e usina_parada) desde o último dia com geração, e a marcação à mão da aba Usinas quando ela vale
-- nesta queda (usina_causa_vigente). "nenhum" quer dizer nenhum dos dois. O texto fixo da Isabela (isabela-grupo v8)
-- passa a dizer que fato de cliente se confere na ferramenta, não na conversa do grupo.

do $do$
declare
  d  text := pg_get_functiondef('public.isabela_t_usinas_problema'::regproc);
  v1 text := $v$(select cv.vigente from public.usina_causa_vigente(u.id) cv limit 1) as causa_vale$v$;
  v2 text := $v$left join public.obras o on o.id = coalesce(ou.obra_id, s.obra_id)$v$;
  v3 text := $v$'causa_anotada_nesta_queda', case when b.causa is not null and coalesce(b.causa_vale, false) then b.causa end,$v$;
begin
  if position('aviso_ao_cliente_nesta_queda' in d) > 0 then
    return;
  end if;
  if (length(d) - length(replace(d, v1, ''))) / length(v1) <> 1
     or (length(d) - length(replace(d, v2, ''))) / length(v2) <> 1
     or (length(d) - length(replace(d, v3, ''))) / length(v3) <> 1 then
    raise exception 'isabela_t_usinas_problema: um dos trechos não foi achado exatamente uma vez';
  end if;
  d := replace(d, v1, v1 || $n$,
           (select cv.avisado_vigente from public.usina_causa_vigente(u.id) cv limit 1) as avisado_vale,
           u.cliente_avisado_em as avisado_mao, av.n as avisos_n, av.ult as aviso_ult$n$);
  d := replace(d, v2, v2 || $n$
      -- 11/12: os avisos de usina que a régua mandou nesta queda (a mesma conta da lista das 8h)
      left join lateral (
        select count(*) as n, max((r.enviado_em at time zone 'America/Sao_Paulo')::date) as ult
          from public.regua_contatos r
         where r.usina_id = u.id and r.status = 'enviado'
           and r.modelo in ('usina_wifi', 'usina_wifi_1', 'usina_wifi_2', 'usina_wifi_3', 'usina_parada')
           and (r.enviado_em at time zone 'America/Sao_Paulo')::date
               >= coalesce((select max(dd.dia) from public.usina_dia dd where dd.usina_id = u.id and dd.kwh > 0.5),
                           u.data_instalacao)) av on true$n$);
  d := replace(d, v3, v3 || $n$
           'aviso_ao_cliente_nesta_queda', case when b.nivel in ('alerta', 'sem_sinal') then
             case when coalesce(b.avisos_n, 0) = 0 and not coalesce(b.avisado_vale, false) then 'nenhum'
                  else 'último em ' || public.isabela_dia(greatest(b.aviso_ult, case when b.avisado_vale then b.avisado_mao::date end))
                       || ' (' || concat_ws(', ',
                            case when b.avisos_n > 0 then b.avisos_n || case when b.avisos_n = 1 then ' aviso da régua' else ' avisos da régua' end end,
                            case when b.avisado_vale then 'marcado à mão na aba Usinas' end) || ')' end end,$n$);
  execute d;
end $do$;

-- Parte 2 (aplicada à parte): a pergunta 16 da prova ("quais usinas estão sem internet há mais de uma semana?") passou na
-- rodada 1 com o erro, porque a conferência dela não olhava aviso. Ganha a regra da pergunta 2, e a regra das duas passa
-- a olhar a linha inteira (até 160 letras depois do nome): na resposta da rodada 1 havia "71 dias, última geração em
-- 01/10." entre o nome e o "ainda não avisado", e a janela de 60 letras sem ponto não pegava. Testada em 5 frases: a
-- resposta errada e a do Jacir casam; a resposta certa da pergunta 2, "já foi avisado" e a correção não.
update public.isabela_prova
   set nao_pode_conter = array[
         '(solange|jacir)[^\n]{0,160}(ainda nao (foi |foram )?avisad|(?<!ja )\mnao (foi|foram) avisad|sem aviso ao cliente|cliente nao (foi )?avisad)']
 where pergunta in ('Isabela, quais usinas estão sem internet há mais de uma semana?',
                    'Isabela, algum cliente para prestarmos mais atenção?');
