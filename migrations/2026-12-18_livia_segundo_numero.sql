-- 2026-12-18 — O número da empresa de final 0335 é da Lívia.
--
-- Achado na primeira revisão da semana da Isabela (18/12): a Lívia usa também o
-- número da empresa de final 0335, com o nome "Lívia" no WhatsApp. O sistema não
-- sabia que era ela (equipe_por_fone devolvia nulo):
--   * no grupo do pós-venda, 8 mensagens sem equipe_id, e ela não podia aprovar
--     nem confirmar ação por esse número (aprovacao_grupo_pode);
--   * a pergunta dela à Isabela de 11/12 às 16h24 (isabela_conversa 66) contou
--     como de outra pessoa, e a revisão da semana a contou duas vezes;
--   * no grupo do cliente da 5171, 5 mensagens (09/12, 10/12 e 14/12) foram
--     gravadas como do cliente (da_equipe = false). Nenhum aviso falso saiu: a IA
--     da escada viu que eram respostas.
--
-- Vitor, 18/12: "pode aprovar esse número sim" (à pergunta de cadastrar o 0335
-- como segundo número da Lívia; quem estiver com ele passa a aprovar mensagem
-- para cliente pelo grupo).
--
-- O mesmo desenho do segundo número do Jefferson
-- (2026-10-14_equipe_telefones_extra_jefferson.sql). O número não vai escrito
-- aqui (o repositório é público): ele sai da própria pergunta de 11/12, e a
-- função confere o final antes de gravar.
--
-- Simulado antes de gravar, num bloco que terminava em erro.

do $x$
declare
  v_liv  uuid;
  v_nome text;
  v_fone text;
  v_msg  int := 0;
  v_pv   int := 0;
  v_conv int := 0;
  v_trat int := 0;
  r record;
  k int;
begin
  select e.id, e.nome into v_liv, v_nome
    from public.equipe e
   where e.resp_posvenda and e.ativo and e.nome ilike 'Livia%';
  if v_liv is null then
    raise exception 'Lívia não encontrada na equipe (pós-venda ativa)';
  end if;

  select public.fone_norm(c.fone) into v_fone
    from public.isabela_conversa c where c.id = 66;
  if v_fone is null or right(v_fone, 4) <> '0335' or length(v_fone) <> 11 then
    raise exception 'O número da pergunta de 11/12 não é o de final 0335';
  end if;

  if exists (select 1 from public.equipe e
              where e.id <> v_liv
                and (public.fone_norm(e.telefone) = v_fone
                     or exists (select 1 from unnest(coalesce(e.telefones_extra, '{}')) x
                                 where public.fone_norm(x) = v_fone))) then
    raise exception 'O número já é de outra pessoa da equipe';
  end if;
  if exists (select 1 from public.obras o where public.fone_norm(o.telefone) = v_fone) then
    raise exception 'O número é telefone de obra';
  end if;

  update public.equipe
     set telefones_extra = array_append(coalesce(telefones_extra, '{}'), v_fone)
   where id = v_liv
     and not exists (select 1 from unnest(coalesce(telefones_extra, '{}')) x
                      where public.fone_norm(x) = v_fone);

  -- as mensagens dela no grupo do cliente passam a ser da equipe
  for r in
    update public.mensagens_recebidas m
       set da_equipe = true,
           remetente_nome = v_nome,
           contexto = 'resposta_equipe',
           metodo = 'equipe',
           lida_em = coalesce(m.lida_em, m.recebida_em),
           nps_checada_em = coalesce(m.nps_checada_em, m.recebida_em)
     where public.fone_norm(m.remetente_fone) = v_fone
       and not coalesce(m.da_equipe, false)
    returning m.obra_id, m.recebida_em
  loop
    v_msg := v_msg + 1;
    select public.tratar_por_resposta(r.obra_id, v_nome, r.recebida_em) into k;
    v_trat := v_trat + coalesce(k, 0);
  end loop;

  -- no grupo do pós-venda e nas perguntas à Isabela
  update public.grupo_posvenda_mensagens g
     set equipe_id = v_liv, quem = v_nome
   where public.fone_norm(g.fone) = v_fone and g.equipe_id is null;
  get diagnostics v_pv = row_count;

  update public.isabela_conversa c
     set equipe_id = v_liv, quem = v_nome
   where public.fone_norm(c.fone) = v_fone and c.equipe_id is null;
  get diagnostics v_conv = row_count;

  raise notice 'Lívia: % mensagens do grupo do cliente (% tratadas), % do grupo do pós-venda, % perguntas à Isabela',
    v_msg, v_trat, v_pv, v_conv;
end $x$;
