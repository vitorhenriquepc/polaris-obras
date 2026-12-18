-- 2026-12-18 — O aviso da conta de 2027 (Fio B de 75% e ECR): o envio, montado só em simulação.
--
-- Decisões do Vitor em 17/12 (CLAUDE.md §10, "Aviso aos clientes sobre a conta de 2027"): o texto padrão e os três
-- textos diferentes aprovados (Tays, ATA e obras em andamento), quem fica de fora, metade na segunda 04/01 e metade
-- na quarta 06/01, às 9h30, uma mensagem a cada 10 s, e quem tem régua no dia vai na outra metade.
-- ⚠️ "Não realiza nada antes da minha confirmação dos disparos" (Vitor, 17/12). Por isso há três travas:
--   1. a chave config.aviso2027_liberado nasce em 0, e só o "pode disparar" do Vitor a põe em 1;
--   2. a lista de envio (aviso_2027) nasce vazia: aviso2027_preparar(false) recusa com a chave em 0;
--   3. a edge function aviso-conta-2027 só manda em 04/01 e 06/01/2027, das 9h às 10h59, e só o que está na lista.
-- O agendamento (cron) não existe ainda: ele entra junto com o "pode disparar", na simulação de 30/12.
--
-- O que já existe aqui:
--   aviso_2027_modelo: os 4 textos aprovados, com {ola} ("Olá, *Maria*!" ou, sem nome, "Olá!"). Conferidos letra por
--     letra contra o que foi ao grupo do pós-venda em 17/12 (o md5 de cada um, com o nome do exemplo).
--   aviso_2027: a lista de envio, uma linha por grupo (vazia até o "pode disparar").
--   aviso2027_lista(): quem recebe, com o texto de cada um e o dia, e quem fica de fora e por quê. Só lê.
--   aviso2027_preparar(simular): grava a lista (com a chave em 1) ou só mostra.
--   aviso2027_marcar(id, status, envio, erro): o que a edge function grava depois de cada envio.
-- Tudo só do service_role.

create table if not exists public.aviso_2027_modelo (
  modelo text primary key check (modelo in ('padrao', 'tays', 'ata', 'andamento')),
  texto text not null check (position('{ola}' in texto) > 0),
  aprovado_em date not null,
  nota text
);
alter table public.aviso_2027_modelo enable row level security;
revoke all on public.aviso_2027_modelo from anon, authenticated;

insert into public.aviso_2027_modelo (modelo, texto, aprovado_em, nota) values
  ('padrao', $m$⚡ *Sua conta de luz muda a partir de janeiro*

{ola} Um aviso antes de a mudança chegar na sua conta.

Desde 1º de janeiro, valem duas mudanças da lei:
1️⃣ o *Fio B*, a taxa de uso da rede, passou de 60% para *75%*;
2️⃣ entrou um encargo novo, o *ECR*, que diminui o crédito da energia que volta da rede.

📅 A conta lida em janeiro já vem mais alta, e a de fevereiro, com o mês inteiro na regra nova.

⚠️ Não é decisão da CPFL nem da Polaris. Vale para quem tem energia solar instalada de 2023 para cá.

✅ O que mais ajuda, sem custo: *usar a energia no horário do sol*. Ela vale quase o dobro da que vai para a rede.

👉 *Clique no link e veja quanto muda na sua conta.* É só ter a última conta de luz em mãos:
https://obras.polarisenergiasolar.com/conta-2027.html

Qualquer dúvida, é só responder aqui.

*Equipe Polaris Energia Solar* ☀️$m$,
   '2026-12-17', 'o texto padrão, aprovado pelo Vitor às 14h26 de 17/12'),
  ('tays', $m$⚡ *A conta de luz de vocês muda a partir de janeiro*

{ola} Um aviso antes de a mudança chegar nas contas do açougue e do rancho.

Desde 1º de janeiro, valem duas mudanças da lei:
1️⃣ o *Fio B*, a taxa de uso da rede, passou de 60% para *75%*;
2️⃣ entrou um encargo novo, o *ECR*, que diminui o crédito da energia que volta da rede.

🔁 No caso de vocês, pesa mais na energia do rancho que vai em crédito para o açougue, porque ela passa toda pela rede.

📅 A conta lida em janeiro já vem mais alta, e a de fevereiro, com o mês inteiro na regra nova.

⚠️ Não é decisão da CPFL nem da Polaris. Vale para quem tem energia solar instalada de 2023 para cá.

✅ O que mais ajuda, sem custo: *usar a energia no horário do sol*. Ela vale quase o dobro da que vai para a rede.

👉 Com o crédito do rancho, a calculadora da página não pega o caso de vocês. *Mande aqui a última conta do açougue e a do rancho* que a gente calcula com vocês quanto muda.

📖 Explicamos as mudanças aqui: https://obras.polarisenergiasolar.com/conta-2027.html

Qualquer dúvida, é só responder aqui.

*Equipe Polaris Energia Solar* ☀️$m$,
   '2026-12-17', 'a Tays: o crédito do rancho vai para o açougue (aprovado às 14h41 de 17/12)'),
  ('ata', $m$⚡ *A conta de luz da academia muda a partir de janeiro*

{ola} Um aviso antes de a mudança chegar na conta.

Desde 1º de janeiro, valem duas mudanças da lei:
1️⃣ o *Fio B*, a taxa de uso da rede, passou de 60% para *75%*;
2️⃣ entrou um encargo novo, o *ECR*, que diminui o crédito da energia que volta da rede.

🏋️ No seu caso, muda só a parte do sistema que instalamos em julho de 2026. O sistema de 2021 da academia e o da sua casa continuam na regra antiga, garantida até 2045.

📅 A conta lida em janeiro já vem mais alta, e a de fevereiro, com o mês inteiro na regra nova.

⚠️ Não é decisão da CPFL nem da Polaris.

✅ O que mais ajuda, sem custo: *usar a energia no horário do sol*. Ela vale quase o dobro da que vai para a rede.

👉 Com sistemas em regras diferentes, a calculadora da página não pega o seu caso. *Mande aqui a última conta da academia* que a gente calcula com você quanto muda.

📖 Explicamos as mudanças aqui: https://obras.polarisenergiasolar.com/conta-2027.html

Qualquer dúvida, é só responder aqui.

*Equipe Polaris Energia Solar* ☀️$m$,
   '2026-12-17', 'a ATA (o Renato): só o sistema de julho/2026 muda (aprovado às 14h41 de 17/12)'),
  ('andamento', $m$⚡ *A energia solar muda a partir de janeiro*

{ola} Um aviso sobre a sua usina, que ainda vai ser ligada.

Desde 1º de janeiro, valem duas mudanças da lei:
1️⃣ o *Fio B*, a taxa de uso da rede, passou de 60% para *75%*;
2️⃣ entrou um encargo novo, o *ECR*, que diminui o crédito da energia que volta da rede.

🔌 Elas valem também para o seu sistema, desde o primeiro dia ligado. A economia continua, só que menor na energia que passa pela rede.

⚠️ Não é decisão da CPFL nem da Polaris. Vale para todo sistema de energia solar pedido de 2023 para cá.

✅ O que mais ajuda, sem custo: *usar a energia no horário do sol*. Ela vale quase o dobro da que vai para a rede.

👉 *Clique no link e entenda o que muda:*
https://obras.polarisenergiasolar.com/conta-2027.html

Qualquer dúvida, é só responder aqui.

*Equipe Polaris Energia Solar* ☀️$m$,
   '2026-12-17', 'obras em andamento: a usina ainda vai ser ligada (aprovado às 14h41 de 17/12)')
on conflict (modelo) do nothing;

create table if not exists public.aviso_2027 (
  id bigserial primary key,
  grupo text not null unique,
  obra_id uuid not null references public.obras(id),
  contrato text,
  cliente text,
  modelo text not null references public.aviso_2027_modelo(modelo),
  nome text,
  texto text not null,
  dia date not null check (dia in ('2027-01-04', '2027-01-06')),
  status text not null default 'preparado' check (status in ('preparado', 'enviado', 'falhou', 'pulado')),
  motivo text,
  envio_id bigint,
  enviado_em timestamptz,
  erro text,
  criado_em timestamptz not null default now()
);
alter table public.aviso_2027 enable row level security;
revoke all on public.aviso_2027 from anon, authenticated;

insert into public.config (chave, valor)
select 'aviso2027_liberado', '0'
 where not exists (select 1 from public.config where chave = 'aviso2027_liberado');

create or replace function public.aviso2027_lista()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  d1 constant date := '2027-01-04';
  d2 constant date := '2027-01-06';
  -- o Júnior fica de fora (Vitor, 17/12): o posto, o eletroposto e a fazenda
  v_junior uuid[] := array(select distinct cliente_id from obras
                            where cliente_id is not null and (contrato = '4674' or slug = 'uni-auto-posto-de-aracatuba-ltda'));
  v_tays uuid := (select cliente_id from obras where cliente = 'TAYS VALESE DIAS DO PRADO' and cliente_id is not null limit 1);
  v_res jsonb;
begin
  with o as (
    select o.id, o.contrato, o.cliente, o.cliente_id, btrim(o.whatsapp_grupo_id) as grupo, o.criado_em,
           o.optout_em is not null as optout,
           coalesce(o.cliente_id = any(v_junior), false) as junior,
           coalesce(o.contrato, '') in ('3067', '3655') as manut_sem_data,
           coalesce(o.cliente_id = v_tays, false) as tays,
           coalesce(o.contrato, '') = '4563' as ata,
           public.obra_no_posvenda(o.id) as ligada,
           coalesce(o.trilha, 'padrao') = 'padrao' and not public.obra_ativa(o.id) as andamento
      from obras o
     where o.cancelada_em is null
       and nullif(btrim(o.whatsapp_grupo_id), '') is not null and o.whatsapp_grupo_id not like 'http%'),
  cls as (
    select o.*,
           case when o.manut_sem_data then null
                when o.tays then 'tays' when o.ata then 'ata'
                when o.ligada then 'padrao' when o.andamento then 'andamento' end as modelo,
           case when o.manut_sem_data then 1 when o.tays then 2 when o.ata then 3
                when o.ligada then 4 when o.andamento then 5 else 9 end as prio
      from o),
  -- o grupo inteiro sai quando uma obra dele saiu das mensagens ou é do Júnior
  g as (
    select c.grupo, bool_or(c.optout) as optout, bool_or(c.junior) as junior
      from cls c group by c.grupo),
  escolha as (
    select distinct on (c.grupo) c.*
      from cls c join g on g.grupo = c.grupo
     where not g.optout and not g.junior and c.modelo is not null
     order by c.grupo, c.prio, c.criado_em),
  regua as (
    select distinct btrim(o2.whatsapp_grupo_id) as grupo, coalesce(rc.adiado_para, rc.data_programada) as dia
      from regua_contatos rc join obras o2 on o2.id = rc.obra_id
     where rc.status = 'pendente' and coalesce(rc.adiado_para, rc.data_programada) in (d1, d2)),
  marca as (
    select e.*,
           exists (select 1 from regua r where r.grupo = e.grupo and r.dia = d1) as r1,
           exists (select 1 from regua r where r.grupo = e.grupo and r.dia = d2) as r2
      from escolha e),
  forcado as (
    select m.*, case when m.r1 and not m.r2 then d2 when m.r2 and not m.r1 then d1 end as dia_forcado
      from marca m),
  conta as (
    select count(*) as n, count(*) filter (where dia_forcado = d1) as f1 from forcado),
  livre as (
    select f.*, row_number() over (order by (f.contrato is null), f.contrato, f.grupo) as rn
      from forcado f where f.dia_forcado is null),
  dias as (
    select f.grupo, f.dia_forcado as dia from forcado f where f.dia_forcado is not null
    union all
    select l.grupo, case when l.rn <= greatest(0, ceil((select n from conta) / 2.0)::int - (select f1 from conta)) then d1 else d2 end
      from livre l),
  itens as (
    select m.grupo, m.id as obra_id, m.contrato, m.cliente, m.modelo, x.nome, dd.dia,
           (dd.dia = d1 and m.r1) or (dd.dia = d2 and m.r2) as regua_no_dia,
           replace(am.texto, '{ola}', case when x.nome is not null then 'Olá, *' || x.nome || '*!' else 'Olá!' end) as texto
      from marca m
      join dias dd on dd.grupo = m.grupo
      join aviso_2027_modelo am on am.modelo = m.modelo
      cross join lateral (select nullif(btrim(public.obra_chamar(m.id)), '') as nome) x),
  fora as (
    select distinct on (c.grupo) c.contrato, c.cliente,
           case when g.optout then 'saiu das mensagens'
                when g.junior then 'o Júnior (decisão do Vitor, 17/12)'
                when c.manut_sem_data then 'manutenção sem a data do sistema (Fatima e Bruno)'
                else 'sem sistema ligado nem obra em andamento' end as motivo
      from cls c join g on g.grupo = c.grupo
     where not exists (select 1 from escolha e where e.grupo = c.grupo)
     order by c.grupo, c.prio)
  select jsonb_build_object(
    'total', (select count(*) from itens),
    'por_dia', (select jsonb_object_agg(to_char(dia, 'DD/MM'), n) from (select dia, count(*) as n from itens group by dia) z),
    'por_modelo', (select jsonb_object_agg(modelo, n) from (select modelo, count(*) as n from itens group by modelo) z),
    'sem_nome', (select count(*) from itens where nome is null),
    'regua_no_mesmo_dia', (select count(*) from itens where regua_no_dia),
    'itens', (select coalesce(jsonb_agg(jsonb_build_object('grupo', grupo, 'obra_id', obra_id, 'contrato', contrato,
                       'cliente', cliente, 'modelo', modelo, 'nome', nome, 'dia', dia, 'regua_no_dia', regua_no_dia,
                       'texto', texto) order by dia, contrato nulls last, grupo), '[]'::jsonb) from itens),
    'fora', (select coalesce(jsonb_agg(jsonb_build_object('contrato', contrato, 'cliente', cliente, 'motivo', motivo)
                       order by motivo, contrato), '[]'::jsonb) from fora)
  ) into v_res;
  return v_res;
end $function$;

create or replace function public.aviso2027_preparar(p_simular boolean default true)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v jsonb := public.aviso2027_lista(); v_n int;
begin
  if p_simular then
    return jsonb_build_object('simulado', true, 'total', v->'total', 'por_dia', v->'por_dia', 'por_modelo', v->'por_modelo',
                              'sem_nome', v->'sem_nome', 'regua_no_mesmo_dia', v->'regua_no_mesmo_dia', 'fora', v->'fora');
  end if;
  if coalesce((select valor from config where chave = 'aviso2027_liberado'), '0') <> '1' then
    raise exception 'O aviso de 2027 está travado: só o Vitor libera (config.aviso2027_liberado = 1).';
  end if;
  if exists (select 1 from aviso_2027) then
    raise exception 'A lista do aviso de 2027 já foi preparada (%).', (select count(*) from aviso_2027);
  end if;
  if exists (select 1 from jsonb_array_elements(v->'itens') i
              where position('{' in i->>'texto') > 0 or public.mascarar_credenciais(i->>'texto', true) <> i->>'texto') then
    raise exception 'Um texto saiu com marca sobrando ou mudaria na máscara de senha: confira antes.';
  end if;
  insert into aviso_2027 (grupo, obra_id, contrato, cliente, modelo, nome, texto, dia)
  select i->>'grupo', (i->>'obra_id')::uuid, i->>'contrato', i->>'cliente', i->>'modelo', i->>'nome', i->>'texto', (i->>'dia')::date
    from jsonb_array_elements(v->'itens') i;
  get diagnostics v_n = row_count;
  return jsonb_build_object('preparado', v_n, 'por_dia', v->'por_dia', 'por_modelo', v->'por_modelo');
end $function$;

create or replace function public.aviso2027_marcar(p_id bigint, p_status text, p_envio bigint default null, p_erro text default null)
 returns void
 language sql
 security definer
 set search_path to 'public'
as $function$
  update aviso_2027
     set status = p_status, envio_id = coalesce(p_envio, envio_id),
         enviado_em = case when p_status = 'enviado' then now() else enviado_em end,
         erro = case when p_status in ('falhou', 'pulado') then left(p_erro, 300) else erro end,
         motivo = case when p_status = 'pulado' then left(p_erro, 300) else motivo end
   where id = p_id and status = 'preparado';
$function$;

revoke execute on function public.aviso2027_lista() from public;
revoke execute on function public.aviso2027_lista() from anon;
revoke execute on function public.aviso2027_lista() from authenticated;
grant execute on function public.aviso2027_lista() to service_role;
revoke execute on function public.aviso2027_preparar(boolean) from public;
revoke execute on function public.aviso2027_preparar(boolean) from anon;
revoke execute on function public.aviso2027_preparar(boolean) from authenticated;
grant execute on function public.aviso2027_preparar(boolean) to service_role;
revoke execute on function public.aviso2027_marcar(bigint, text, bigint, text) from public;
revoke execute on function public.aviso2027_marcar(bigint, text, bigint, text) from anon;
revoke execute on function public.aviso2027_marcar(bigint, text, bigint, text) from authenticated;
grant execute on function public.aviso2027_marcar(bigint, text, bigint, text) to service_role;
