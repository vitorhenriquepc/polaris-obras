-- 2026-12-04 — Obra nova nasce com a concessionária CPFL
--
-- Por quê: o Vitor tirou do card o campo "Concessionária de energia" em 04/12 ("esse dado
-- não utiliza muito, pode tirar"). Na manhã de 04/12, 95 obras tinham CPFL e as outras
-- estavam em branco; nenhuma tinha outro valor. O nome vai no texto ao cliente: a vistoria
-- diz "já pedimos a vistoria da CPFL", e as mensagens de etapa, a régua e o relatório do
-- instalador usam o mesmo nome (cpfl_texto, nome_concessionaria, regua_texto, o nomeConc do
-- painel e o foto-obra). Sem o campo, a obra nova ficaria em branco e o cliente leria
-- "concessionária de energia" no lugar de "CPFL".
--
-- O que faz: a coluna obras.concessionaria passa a ter o padrão 'CPFL'. O painel deixa de
-- mandar o campo ao salvar, então a obra que já existe guarda o que tinha. As que estão em
-- branco continuam em branco (não se sabe a concessionária delas) e seguem lendo
-- "concessionária de energia". A obra nova nasce com CPFL, inclusive no cadastro rápido de
-- manutenção, que nunca mandou o campo.
--
-- Para voltar: alter table public.obras alter column concessionaria drop default;

alter table public.obras alter column concessionaria set default 'CPFL';
