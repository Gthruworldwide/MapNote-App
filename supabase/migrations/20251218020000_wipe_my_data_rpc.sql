-- Global Data Reset: erase every row owned by the authenticated user.
--
-- Runs as the function owner so it can delete across all user-owned tables in
-- one transaction, while resolving the caller exclusively from auth.uid() so a
-- client can never ask for another user's rows. Tables that are not part of a
-- deployment's schema are tolerated.
create or replace function public.wipe_my_data()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;

  delete from public.quick_notes where user_id = uid;
  delete from public.places where user_id = uid;
  delete from public.backup_metadata where user_id = uid;

  if to_regclass('public.user_settings') is not null then
    if exists (
      select 1
      from pg_catalog.pg_attribute
      where attrelid = 'public.user_settings'::regclass
        and attname = 'user_id'
        and not attisdropped
    ) then
      execute 'delete from public.user_settings where user_id = $1' using uid;
    elsif exists (
      select 1
      from pg_catalog.pg_attribute
      where attrelid = 'public.user_settings'::regclass
        and attname = 'id'
        and not attisdropped
    ) then
      execute 'delete from public.user_settings where id = $1' using uid;
    end if;
  end if;

  delete from public.profiles where id = uid;
end;
$$;

revoke all on function public.wipe_my_data() from public;
revoke all on function public.wipe_my_data() from anon;
grant execute on function public.wipe_my_data() to authenticated;
