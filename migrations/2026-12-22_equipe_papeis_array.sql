-- 2026-12-22 — Papéis múltiplos por membro da equipe
--
-- Hoje equipe.papel é text (um papel só). Vitor quer permitir mais de um
-- (ex: Diretor + Vendedor, Financeiro + Vendedor). Coluna nova papeis text[].
-- O trigger mantém papel = papeis[1] e vende = 'Vendedor' em papeis,
-- para que todo código que lê equipe.papel ou equipe.vende continue funcionando.

-- 1. coluna nova
alter table public.equipe add column if not exists papeis text[] default '{}';

-- 2. popula a partir do papel + vende
update public.equipe
set papeis = case
  when vende and papel <> 'Vendedor' then array[papel, 'Vendedor']
  else array[papel]
end
where coalesce(array_length(papeis, 1), 0) = 0;

-- 3. trigger bidirecional: papeis ↔ papel/vende
create or replace function trg_equipe_papeis_sync() returns trigger
language plpgsql as $$
begin
  if TG_OP = 'INSERT' then
    if coalesce(array_length(new.papeis, 1), 0) > 0 then
      new.papel := new.papeis[1];
      new.vende := 'Vendedor' = any(new.papeis);
    else
      new.papeis := array[new.papel];
      if new.vende and new.papel <> 'Vendedor' then
        new.papeis := new.papeis || 'Vendedor';
      end if;
    end if;
  elsif TG_OP = 'UPDATE' then
    if new.papeis is distinct from old.papeis then
      if coalesce(array_length(new.papeis, 1), 0) > 0 then
        new.papel := new.papeis[1];
        new.vende := 'Vendedor' = any(new.papeis);
      end if;
    elsif (new.papel is distinct from old.papel) or (new.vende is distinct from old.vende) then
      new.papeis := array[new.papel];
      if new.vende and new.papel <> 'Vendedor' then
        new.papeis := new.papeis || 'Vendedor';
      end if;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_equipe_papeis_sync on public.equipe;
create trigger trg_equipe_papeis_sync
  before insert or update on public.equipe
  for each row execute function trg_equipe_papeis_sync();

-- 4. grant/revoke
revoke all on function trg_equipe_papeis_sync() from public;
revoke all on function trg_equipe_papeis_sync() from anon;
grant execute on function trg_equipe_papeis_sync() to authenticated;
