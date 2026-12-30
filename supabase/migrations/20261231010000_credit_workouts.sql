-- Deploy before enabling ID-based credit. Existing workout uploads omit this
-- column, so replacing an exercise payload does not erase the acknowledgement.
alter table public.workouts add column if not exists profile_credited boolean not null default false;

create or replace function public.credit_workouts(
    p_user_id uuid, p_workout_ids uuid[], p_profile_id uuid, p_username text,
    p_current_streak integer, p_longest_streak integer
) returns integer
language plpgsql security invoker set search_path = ''
as $$
declare
    owned uuid[];
    added integer;
    result integer;
begin
    if p_user_id is null or auth.uid() is distinct from p_user_id then
        raise exception 'Account mismatch' using errcode = '42501';
    end if;

    if coalesce(cardinality(p_workout_ids), 0) = 0 then
        raise exception 'Invalid workout batch' using errcode = '22023';
    end if;

    -- An acknowledged upload can be deleted before its credit is retried.
    -- Resolve the batch here under RLS, independent of partial client history.
    select array(
        select id from public.workouts
        where user_id = p_user_id and id = any(p_workout_ids)
        order by id for update
    ) into owned;
    if cardinality(owned) = 0 then
        select total_workouts into result from public.user_profiles where user_id = p_user_id;
        return coalesce(result, 0);
    end if;

    update public.workouts set profile_credited = true
        where user_id = p_user_id and id = any(owned) and not profile_credited;
    get diagnostics added = row_count;

    insert into public.user_profiles as existing
        (id, user_id, username, current_streak, longest_streak, total_workouts)
    values (p_profile_id, p_user_id, p_username, p_current_streak, p_longest_streak, added)
    on conflict (user_id) do update set
        total_workouts = existing.total_workouts + added,
        current_streak = excluded.current_streak,
        longest_streak = greatest(existing.longest_streak, excluded.longest_streak)
    returning total_workouts into result;
    return result;
end;
$$;

revoke execute on function public.credit_workouts(uuid, uuid[], uuid, text, integer, integer) from public, anon;
grant execute on function public.credit_workouts(uuid, uuid[], uuid, text, integer, integer) to authenticated;
