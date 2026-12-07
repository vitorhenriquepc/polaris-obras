-- Ajustes de dados pedidos pelo Vitor em 07/12. Simulado antes (bloco que terminava em raise) e
-- gravado em seguida pelo execute_sql.
--
-- 1) Tays: "ela tem 2 usinas, está certo a contagem". Vale a contagem de módulos do cadastro da
--    obra (120 módulos de 585 W = 50 no açougue + 70 no rancho), não a potência do SolarView
--    (20 e 38,5 kWp, decisão de 28/09). Com 29,25 kWp, a saúde do açougue foi de "acima do
--    esperado" para 94% ("Antes da correção: 40%. Correção resolveu."); o rancho ficou em 85%.
--    O resumo dela deixa de ir para a equipe todo mês por passar de 130% (regra de 06/12).
-- 2) 4975 (ALINE VASQUE): 11,99 kWp (Vitor). O card dizia 1,10 kWp e 2 módulos para R$ 24.000.
--    A quantidade de módulos (2) e o inversor ("EXPANSÃO") continuam como estavam: falta confirmar.
-- 3) Obras sem km: "pode considerar Araçatuba". Ficam com 0 km as de Araçatuba e as sem cidade
--    (37). As 21 de outras cidades (Sabino, Promissão, Birigui, Bilac, Guarulhos...) continuam
--    sem km: zero ali seria errado. 3 cards de Araçatuba (4420, 4483 e 4563) não aceitam a
--    gravação porque falta o vendedor (trava_campos_obra).
-- 4) 3344 (Edilson): está correta, foi uma expansão de 3,72 kWp. Nada gravado.

do $grava$
declare r record;
begin
  for r in select id from obras
            where distancia_km is null and cancelada_em is null
              and (cidade ilike 'araçatuba' or nullif(trim(cidade), '') is null) loop
    begin
      update obras set distancia_km = 0 where id = r.id;
    exception when others then null;  -- card sem vendedor: fica para quem completar o card
    end;
  end loop;
  update obras set potencia_kwp = 11.99 where contrato = '4975' and potencia_kwp = 1.10;
  update usinas set potencia_kwp = case id
           when 'dd326367-17c2-4c25-97d3-6ac47fd1da9f'::uuid then 29.25   -- açougue
           when '2aae2387-3fad-4487-99d8-b512ef32c0b6'::uuid then 40.95 end -- rancho
   where id in ('dd326367-17c2-4c25-97d3-6ac47fd1da9f', '2aae2387-3fad-4487-99d8-b512ef32c0b6');
end $grava$;
