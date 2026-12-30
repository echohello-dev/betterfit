-- Deploy before ID-based clients. NULL preserves unknown historical credit:
-- an aggregate cannot identify which old writes succeeded. Only an unattempted
-- legacy journal entry can claim such a row. New uploads default to false.
do $$
begin
    if not exists (
        select from information_schema.columns
        where table_schema = 'public' and table_name = 'workouts' and column_name = 'profile_credited'
    ) then
        alter table public.workouts add column profile_credited boolean;
        alter table public.workouts alter column profile_credited set default false;

        -- Preserve first credit for drafts and set-tracked rows without logged
        -- sets. Older schemas have no tracks_sets key. Never rewrite totals.
        update public.workouts w set profile_credited = false
        where not w.is_completed or (
            (to_jsonb(w)->>'tracks_sets' = 'true' or w.exercises @? '$[*].sets[*]')
            and not (w.exercises @? '$[*].sets[*] ? (@.isCompleted == true || @.is_completed == true)')
        );
    end if;
end;
$$;

create or replace function public.credit_workouts(
    p_user_id uuid, p_workout_ids uuid[], p_profile_id uuid, p_username text,
    p_current_streak integer, p_longest_streak integer,
    p_pending_ids uuid[] default '{}'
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
        where user_id = p_user_id and id = any(owned) and (
            profile_credited = false
            or (profile_credited is null and id = any(p_pending_ids))
        );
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

revoke execute on function public.credit_workouts(uuid, uuid[], uuid, text, integer, integer, uuid[]) from public, anon;
grant execute on function public.credit_workouts(uuid, uuid[], uuid, text, integer, integer, uuid[]) to authenticated;
