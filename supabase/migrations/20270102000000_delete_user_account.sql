-- Account deletion RPC for App Store Guideline 5.1.1(v) compliance.
-- Deletes the authenticated caller from auth.users; all public persistence tables
-- reference auth.users(id) with ON DELETE CASCADE.

create or replace function public.delete_user_account()
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
    caller_id uuid := auth.uid();
begin
    if caller_id is null then
        raise exception 'Not authenticated' using errcode = '42501';
    end if;

    delete from auth.users where id = caller_id;
end;
$$;

revoke all on function public.delete_user_account() from public;
revoke all on function public.delete_user_account() from anon;
grant execute on function public.delete_user_account() to authenticated;
