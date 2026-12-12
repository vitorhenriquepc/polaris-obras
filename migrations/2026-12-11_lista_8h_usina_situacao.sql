-- 11/12 (noite): a lista das 8h diz o que cada usina é, numa frase que vem do banco.
--
-- Pedido do Vitor (11/12, "Sim em todas nesse caso"), depois que a lista das 8h de 11/12 chamou de
-- "não existe no SolarView" usinas que estão lá e só não mandam a geração (Luiz Carlos 4985, João Batista
-- 4631 e o barracão da Igreja 4810), e de "parada há N dias" as usinas sem internet. O aviso das 8h
-- (alerta-pendencias), a aba Hoje (posvenda.html) e a Isabela (ferramenta "pendencias") montavam cada um o
-- seu texto a partir de nunca_gerou e dias, e nenhum olhava o estado direito:
--   * estado "sem comunicação" (o SolarView não fala com o inversor) saía como "parada há 183 dias";
--   * estado "sem dado" com o SolarView dizendo "operando" saía como "não existe no SolarView";
--   * o "cliente ainda não avisado" saía também para "sem dado", em que o problema é do cadastro, não da
--     usina do cliente.
--
-- Agora cada item de usinas_paradas traz:
--   * situacao: a frase pronta ("sem comunicação · última geração há 18 dias", "está no SolarView, mas a
--     geração não chega", "não existe no SolarView", "parada há 7 dias", "nunca gerou");
--   * solarview: o status do SolarView agora (nulo: a usina não está no SolarView);
--   * avisar_cliente: false no "sem dado" (não há o que avisar ao cliente; é conferir o cadastro).
-- nunca_gerou e dias continuam, para quem já lê.
--
-- E a lista deixa de cortar 15 ao acaso: o "limit 15" vinha antes da ordem (a ordem só valia no json_agg),
-- então, com 16 usinas, uma qualquer sumia e o aviso dizia "15". Agora ordena antes de cortar, em 30.
--
-- A ferramenta "pendencias" da Isabela ganha a explicação dos três campos.
--
-- Simulado antes de gravar, num bloco que termina em erro (nada gravado): as 16 usinas de 11/12 saíram com
-- a frase certa (10 sem comunicação, 1 parada, 3 no SolarView sem a geração e 2 fora do SolarView).
-- Aplicada às 22h54 de 11/12; o aviso das 8h que usa a frase (alerta-pendencias v12) subiu às 23h16 e, simulado
-- (nada enviado), saiu com "16 usinas sem gerar ou sem comunicar" e cada linha com o que a usina é. A aba Hoje
-- (posvenda.html) usa a frase quando o arquivo novo for publicado.

do $do$
declare
  d text := pg_get_functiondef('public.pendencias_posvenda'::regproc);
  pares text[][] := array[
    array[$a$as nunca_gerou,$a$,
          $b$as nunca_gerou,
             u.status_atual                                                as solarview,
             case
               when e.estado = 'sem comunicação' then
                 coalesce('sem comunicação · última geração há '
                          || (current_date - max(d.dia) filter (where d.kwh > 0.5))
                          || case when (current_date - max(d.dia) filter (where d.kwh > 0.5)) = 1 then ' dia' else ' dias' end,
                          'sem comunicação, nenhuma geração recebida')
               when e.estado = 'sem dado' then
                 case when u.status_atual is null then 'não existe no SolarView'
                      when u.status_atual ilike '%offline%' then 'no SolarView, mas sem comunicação e nenhuma geração recebida'
                      else 'está no SolarView, mas a geração não chega'
                           || coalesce(' há ' || (current_date - max(d.dia) filter (where d.kwh > 0.5))
                                       || case when (current_date - max(d.dia) filter (where d.kwh > 0.5)) = 1 then ' dia' else ' dias' end, '')
                 end
               when max(d.dia) filter (where d.kwh > 0.5) is null then 'nunca gerou'
               else 'parada há ' || (current_date - max(d.dia) filter (where d.kwh > 0.5))
                    || case when (current_date - max(d.dia) filter (where d.kwh > 0.5)) = 1 then ' dia' else ' dias' end
             end                                                           as situacao,
             (e.estado is distinct from 'sem dado')                        as avisar_cliente,$b$],
    array[$a$u.data_instalacao, u.cliente_avisado_em, e.estado$a$,
          $b$u.data_instalacao, u.cliente_avisado_em, e.estado, u.status_atual$b$],
    array[$a$limit 15) t),$a$,
          $b$order by avisado_ha desc nulls last, dias desc nulls last
      limit 30) t),$b$]
  ];
  i int;
begin
  for i in 1 .. array_length(pares, 1) loop
    if (length(d) - length(replace(d, pares[i][1], ''))) / length(pares[i][1]) <> 1 then
      raise exception 'pendencias_posvenda: o trecho % não foi achado exatamente uma vez', i;
    end if;
    d := replace(d, pares[i][1], pares[i][2]);
  end loop;
  execute d;
end $do$;

do $do$
declare
  d text := pg_get_functiondef('public.isabela_t_pendencias'::regproc);
  v text := $v$O campo não diz de que tipo foram, então diga só "avisos".$v$;
begin
  if (length(d) - length(replace(d, v, ''))) / length(v) <> 1 then
    raise exception 'isabela_t_pendencias: o fim da observação não foi achado exatamente uma vez';
  end if;
  d := replace(d, v, v || $n$ situacao = a frase pronta do que é cada usina (use ela, é a mesma do aviso das 8h); solarview = o status do SolarView agora (vazio: a usina não está no SolarView); avisar_cliente = false quando o problema é do cadastro ("sem dado"): aí não fale em avisar o cliente.$n$);
  execute d;
end $do$;
