-- 11/12: a ferramenta "pendencias" da Isabela explica o que cada campo das usinas quer dizer.
--
-- Depois de corrigir a saúde e o "avisado há" (migrações 2026-12-11_isabela_pergunta_solta_e_saude_sem_dado
-- e 2026-12-11_pendencias_avisado_pela_regua), a mesma pergunta, em modo simular, saiu certa no
-- principal, mas com duas palavras erradas, tiradas do nome dos campos da lista das 8h:
--   · a DOLORES (4914), sem comunicação (o SolarView não fala com o inversor), virou "usina parada"
--     (a lista se chama usinas_paradas);
--   · as duas da fazenda do UNI AUTO POSTO, que geram mas não têm API (o número vem do app),
--     viraram "nunca geraram" (o campo nunca_gerou quer dizer: nenhum dia com geração recebido aqui).
-- Os campos ficam como estão (o aviso das 8h e a aba Hoje leem esses nomes); muda só a observação
-- que a ferramenta devolve junto, que a IA lê.

do $do$
declare
  d text := pg_get_functiondef('public.isabela_t_pendencias'::regproc);
  v text := $v$'observacao', 'o mesmo do aviso das 8h; listas cortadas em 12 itens (o total vem junto)'$v$;
begin
  if (length(d) - length(replace(d, v, ''))) / length(v) <> 1 then
    raise exception 'isabela_t_pendencias: a observação não foi achada exatamente uma vez';
  end if;
  d := replace(d, v, $n$'observacao', 'o mesmo do aviso das 8h; listas cortadas em 12 itens (o total vem junto). '
      || 'Em usinas_paradas, quem diz o que é cada uma é o campo estado: "sem comunicação" (o SolarView não fala com o '
      || 'inversor: é internet, não diga que a usina parou), "sem dado" (nenhuma leitura chega aqui: não quer dizer que '
      || 'ela não gera) ou "parada"/"nunca gerou"/"crítico" (comunicando e sem gerar). nunca_gerou = nenhum dia com '
      || 'geração recebido aqui; dias = dias desde o último dia com geração; avisado_ha = dias desde o último aviso ao '
      || 'cliente (régua ou marcação da equipe), nulo se não houve; avisos_enviados = avisos de usina que saíram nesta queda.'$n$);
  execute d;
end $do$;
