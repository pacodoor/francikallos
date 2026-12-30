-- STAGE 2 ONLY AFTER COORDINATED CUTOVER AND EXPLICIT APPROVAL.
-- Disables legacy client access; no data deletion or token rewrite.
begin;
revoke all on table public.blocks, public.client_intakes, public.clients, public.completions, public.exercise_library, public.exercises, public.integration_secrets, public.pending_client_intakes, public.scores, public.videos, public.workout_templates, public.workouts from public,anon,authenticated;
grant select,insert,update,delete on table public.blocks, public.client_intakes, public.clients, public.completions, public.exercise_library, public.exercises, public.scores, public.videos, public.workout_templates, public.workouts to authenticated;
grant select,update on table public.pending_client_intakes to authenticated;
create policy fc1_auth_pt_client_intakes on public.client_intakes as restrictive for all to authenticated using(fc1_private.is_pt()) with check(fc1_private.is_pt());
create policy fc1_auth_pt_pending_client_intakes on public.pending_client_intakes as restrictive for all to authenticated using(fc1_private.is_pt()) with check(fc1_private.is_pt());
create policy fc1_auth_pt_exercise_library on public.exercise_library as restrictive for all to authenticated using(fc1_private.is_pt()) with check(fc1_private.is_pt());
create policy fc1_auth_pt_exercises on public.exercises as restrictive for all to authenticated using(fc1_private.is_pt()) with check(fc1_private.is_pt());
create policy fc1_auth_pt_videos on public.videos as restrictive for all to authenticated using(fc1_private.is_pt()) with check(fc1_private.is_pt());
create policy fc1_auth_pt_workout_templates on public.workout_templates as restrictive for all to authenticated using(fc1_private.is_pt()) with check(fc1_private.is_pt());
revoke execute on function public.touch_client_access(text) from public,anon,authenticated;
revoke execute on function public.fc1_legacy_completion_allowed(uuid),fc1_private.legacy_completion_allowed(uuid) from public,anon,authenticated;
drop policy "public read blocks" on public.blocks;
drop policy "public read clients by token" on public.clients;
drop policy "public insert completions" on public.completions;
drop policy "public read completions" on public.completions;
drop policy "public read active exercise library" on public.exercise_library;
drop policy "public read exercise library" on public.exercise_library;
drop policy "public read exercises" on public.exercises;
drop policy "public insert scores" on public.scores;
drop policy "public read scores" on public.scores;
drop policy "public read videos" on public.videos;
drop policy "public read workouts" on public.workouts;
drop policy fc1_legacy_insert_guard on public.completions;
-- Retire the obsolete synthetic-demo RPCs, if present; never delete demo/history rows.
-- No effect on a fresh isolated database. The old demo must not remain a public API after cutover.
do $$ declare f record; begin
 for f in select p.proname,pg_get_function_identity_arguments(p.oid) as args
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public' and p.proname in (
 'fc1test_client_complete','fc1test_client_get','fc1test_client_save_set',
 'fc1test_pt_get','fc1test_pt_issue_key','fc1test_pt_reset_demo','fc1test_pt_save_plan')
 loop execute format('revoke execute on function public.%I(%s) from public,anon,authenticated',f.proname,f.args); end loop;
end $$;
commit;

