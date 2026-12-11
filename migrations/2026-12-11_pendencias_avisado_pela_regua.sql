-- 11/12: o "cliente avisado" da lista das 8h passa a contar os avisos de usina que a régua mandou.
--
-- Às 16h24 de 11/12 a Lívia perguntou à Isabela no grupo do pós-venda "algum cliente para
-- prestarmos mais atenção?", e ela respondeu que a SOLANGE (4390) estava "sem comunicação há 71
-- dias. Cliente ainda não avisado" e o JACIR (4143) "sem comunicação há 29 dias, sem aviso". Os
-- dois receberam o aviso automático de internet em 09/12 às 17h01 (o JACIR o 1º, a SOLANGE o 2º;
-- o 1º dela foi o da IA, em 02/10). A Isabela leu da pendencias_posvenda, que é a mesma lista do
-- aviso das 8h e da aba Hoje: o "avisado há N dias" (avisado_ha) vinha só da marcação à mão da aba
-- Usinas (usinas.cliente_avisado_em, pela salvar_causa). Nem o aviso da IA (usina_wifi) nem os três
-- automáticos de 07/12 (usina_wifi_1, _2 e _3) a preenchem.
--
-- Agora o avisado_ha é o dia mais recente entre a marcação à mão (quando vale nesta queda,
-- usina_causa_vigente) e o último aviso de usina enviado pela régua para esta usina (usina_wifi,
-- usina_wifi_1, _2, _3 e usina_parada) desde o último dia com geração. E cada item ganha
-- avisos_enviados: quantos desses avisos saíram nesta queda (a Isabela lê isso pela ferramenta
-- "pendencias"; o aviso das 8h e a aba Hoje não mudam o texto, só passam a mostrar o número certo).
--
-- Simulado antes de gravar, contra a função de antes, sem gravar: as mesmas 15 usinas na lista.
-- Mudam 9: JACIR, SOLANGE, ENI, Ismael, PONCIANO, OLIONI, LUZIA e SANDRA passam de "cliente ainda
-- não avisado" a "avisado há 2 dias" (avisos de 09/12; a SOLANGE com 2), e a LUCINEI de 92 a 71
-- dias (o último dos 3 avisos, 01/10; os 92 eram da marcação à mão, de 10/09). A DOLORES (4914)
-- continua sem aviso: o 1º dela entrou na fila em 11/12 e sai às 17h. As usinas sem dado (Birigui,
-- barracão da Igreja e as duas da fazenda do UNI AUTO POSTO) continuam sem aviso.

do $do$
declare
  d text := pg_get_functiondef('public.pendencias_posvenda'::regproc);
  p text := $p$\(select case when cv\.avisado_vigente then current_date - u\.cliente_avisado_em::date end\s+from usina_causa_vigente\(u\.id\) cv\)\s+as avisado_ha$p$;
begin
  if (select count(*) from regexp_matches(d, p, 'g')) <> 1 then
    raise exception 'pendencias_posvenda: trecho do avisado_ha não achado exatamente uma vez';
  end if;
  d := regexp_replace(d, p, $r$(select current_date - max(x.quando)
                from (select case when cv.avisado_vigente then u.cliente_avisado_em::date end as quando
                        from usina_causa_vigente(u.id) cv
                      union all
                      -- 11/12: o aviso de usina que a régua mandou (o da IA e os três automáticos de internet)
                      -- depois do último dia com geração também é "cliente avisado"; antes só valia a marcação à mão
                      select (r.enviado_em at time zone 'America/Sao_Paulo')::date
                        from regua_contatos r
                       where r.usina_id = u.id and r.status = 'enviado'
                         and r.modelo in ('usina_wifi', 'usina_wifi_1', 'usina_wifi_2', 'usina_wifi_3', 'usina_parada')
                         and (r.enviado_em at time zone 'America/Sao_Paulo')::date
                             >= coalesce(max(d.dia) filter (where d.kwh > 0.5), u.data_instalacao)) x) as avisado_ha,
             (select count(*) from regua_contatos r
               where r.usina_id = u.id and r.status = 'enviado'
                 and r.modelo in ('usina_wifi', 'usina_wifi_1', 'usina_wifi_2', 'usina_wifi_3', 'usina_parada')
                 and (r.enviado_em at time zone 'America/Sao_Paulo')::date
                     >= coalesce(max(d.dia) filter (where d.kwh > 0.5), u.data_instalacao)) as avisos_enviados$r$);
  execute d;
end $do$;
