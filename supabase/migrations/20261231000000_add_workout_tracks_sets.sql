-- NULL preserves the existing credit rules for legacy and non-set workouts.
alter table public.workouts add column if not exists tracks_sets boolean;
