-- ENSAIO ISOLADO, DADOS FICTÍCIOS; NÃO É UMA MIGRAÇÃO DE PRODUÇÃO.
-- BEGIN/ROLLBACK. Validar o script e executar num ambiente de ensaio.
begin;create schema fc1_copy_check_src;grant usage on schema fc1_copy_check_src to authenticated,anon;
create table fc1_copy_check_src.auth_users(id uuid primary key);insert into fc1_copy_check_src.auth_users values('10000000-0000-4000-8000-000000000099');
create table fc1_copy_check_src.clients(like public.clients including defaults including indexes);alter table fc1_copy_check_src.clients enable row level security;grant select,insert,update,delete on fc1_copy_check_src.clients to authenticated;create policy test_auth_permissive on fc1_copy_check_src.clients for all to authenticated using(true) with check(true);
create table fc1_copy_check_src.workouts(like public.workouts including defaults including indexes);alter table fc1_copy_check_src.workouts enable row level security;grant select,insert,update,delete on fc1_copy_check_src.workouts to authenticated;create policy test_auth_permissive on fc1_copy_check_src.workouts for all to authenticated using(true) with check(true);
create table fc1_copy_check_src.blocks(like public.blocks including defaults including indexes);alter table fc1_copy_check_src.blocks enable row level security;grant select,insert,update,delete on fc1_copy_check_src.blocks to authenticated;create policy test_auth_permissive on fc1_copy_check_src.blocks for all to authenticated using(true) with check(true);
create table fc1_copy_check_src.completions(like public.completions including defaults including indexes);alter table fc1_copy_check_src.completions enable row level security;grant select,insert,update,delete on fc1_copy_check_src.completions to authenticated;create policy test_auth_permissive on fc1_copy_check_src.completions for all to authenticated using(true) with check(true);
create table fc1_copy_check_src.scores(like public.scores including defaults including indexes);alter table fc1_copy_check_src.scores enable row level security;grant select,insert,update,delete on fc1_copy_check_src.scores to authenticated;create policy test_auth_permissive on fc1_copy_check_src.scores for all to authenticated using(true) with check(true);
create table fc1_copy_check_src.workout_templates(like public.workout_templates including defaults including indexes);alter table fc1_copy_check_src.workout_templates enable row level security;grant select,insert,update,delete on fc1_copy_check_src.workout_templates to authenticated;create policy test_auth_permissive on fc1_copy_check_src.workout_templates for all to authenticated using(true) with check(true);
create table fc1_copy_check_src.videos(like public.videos including defaults including indexes);alter table fc1_copy_check_src.videos enable row level security;grant select,insert,update,delete on fc1_copy_check_src.videos to authenticated;create policy test_auth_permissive on fc1_copy_check_src.videos for all to authenticated using(true) with check(true);
create table fc1_copy_check_src.exercise_library(like public.exercise_library including defaults including indexes);alter table fc1_copy_check_src.exercise_library enable row level security;grant select,insert,update,delete on fc1_copy_check_src.exercise_library to authenticated;create policy test_auth_permissive on fc1_copy_check_src.exercise_library for all to authenticated using(true) with check(true);insert into fc1_copy_check_src.workout_templates(owner_id,name) values('10000000-0000-4000-8000-000000000099','Seed');
insert into fc1_copy_check_src.clients(id,name,is_active) values('10000000-0000-4000-8000-000000000001','Alfa fictício',true),('10000000-0000-4000-8000-000000000002','Beta fictício',true),('10000000-0000-4000-8000-000000000003','Inativo fictício',false);
insert into fc1_copy_check_src.workouts(id,client_id,title,status,day,week,duration,notes) values('10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000001','Treino original','done','Segunda','1','30','Prescrição');
insert into fc1_copy_check_src.blocks(id,workout_id,name,content,timer_type,timer_duration,has_score,score_label) values('10000000-0000-4000-8000-000000000021','10000000-0000-4000-8000-000000000011','Bloco original','3 x 8 Push-Up','countdown','2',true,'Reps');
-- RELEASE CANDIDATE ONLY — do not apply before access migration and explicit production approval.
-- Francikallos update 01. Private tables, per-client capability, PT allowlist.
-- Needs isolated PostgreSQL/Supabase execution and negative authorization tests.
-- The old client token is intentionally NOT accepted by these APIs.

create schema fc1_copy_check_private;
revoke all on schema fc1_copy_check_private from public, anon, authenticated;
grant usage on schema fc1_copy_check_private to anon, authenticated;
create table if not exists fc1_copy_check_private.pt_accounts(
  user_id uuid primary key references fc1_copy_check_src.auth_users(id) on delete cascade
);
create table if not exists fc1_copy_check_private.client_keys(
  client_id uuid primary key references fc1_copy_check_src.clients(id) on delete cascade,
  key_hash bytea not null unique,
  issued_at timestamptz not null default now(),
  revoked_at timestamptz
);
create table if not exists fc1_copy_check_private.plans(
  block_id uuid primary key references fc1_copy_check_src.blocks(id) on delete restrict,
  workout_id uuid not null references fc1_copy_check_src.workouts(id) on delete restrict,
  client_id uuid not null references fc1_copy_check_src.clients(id) on delete restrict,
  locked_at timestamptz,
  plan jsonb not null check(jsonb_typeof(plan)='array'),
  updated_at timestamptz not null default now()
);
create table if not exists fc1_copy_check_private.set_logs(
  block_id uuid not null references fc1_copy_check_private.plans(block_id) on delete restrict,
  exercise_id uuid not null,
  set_no integer not null check(set_no between 1 and 50),
  vals jsonb not null check(jsonb_typeof(vals)='object'),
  recorded_at timestamptz not null default now(),
  primary key(block_id,exercise_id,set_no)
);
alter table fc1_copy_check_private.pt_accounts enable row level security;
alter table fc1_copy_check_private.client_keys enable row level security;
alter table fc1_copy_check_private.plans enable row level security;
alter table fc1_copy_check_private.set_logs enable row level security;
revoke all on all tables in schema fc1_copy_check_private from public, anon, authenticated;

-- Single-PT app: only a manually provisioned, verified fc1_copy_check_src.auth_users.id is authorized.
-- No automatic PT enrollment and no user-editable metadata authorization.
create or replace function fc1_copy_check_private.require_pt() returns void
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not exists(select 1 from fc1_copy_check_private.pt_accounts p where p.user_id=auth.uid()) then
    raise exception 'Acesso reservado ao PT.' using errcode='42501';
  end if;
end $$;

create or replace function fc1_copy_check_private.key_client(p_key text) returns uuid
language plpgsql security definer set search_path='' as $$
declare c uuid;
begin
  if p_key is null or p_key !~ '^[0-9a-f]{64}$' then
    raise exception 'Acesso inválido.' using errcode='42501';
  end if;
  select k.client_id into c from fc1_copy_check_private.client_keys k
  join fc1_copy_check_src.clients x on x.id=k.client_id
  where k.key_hash=extensions.digest(p_key,'sha256') and k.revoked_at is null and x.is_active=true for share of k,x;
  if c is null then raise exception 'Acesso inválido.' using errcode='42501';end if;
  return c;
end $$;

create or replace function fc1_copy_check_private.validate_plan(p_plan jsonb) returns void
language plpgsql set search_path='' as $$
declare e jsonb; k text; seen uuid[] := '{}'; eid uuid; fs jsonb;
begin
 if p_plan is null or jsonb_typeof(p_plan)<>'array' then raise exception 'Prescrição inválida.';end if;
 if jsonb_array_length(p_plan)>40 then raise exception 'Demasiados exercícios.';end if;
 for e in select value from jsonb_array_elements(p_plan) loop
  if jsonb_typeof(e)<>'object' or not (e ?& array['id','name','sets','rest','target','note','fields']) then raise exception 'Exercício inválido.';end if;
  if exists(select 1 from jsonb_object_keys(e) x where x not in ('id','library_id','name','sets','rest','target','note','fields')) then raise exception 'Campo não permitido.';end if;
  eid:=(e->>'id')::uuid;
  if eid is null or eid=any(seen) then raise exception 'Identificador duplicado.';end if;
  seen:=array_append(seen,eid);
  if jsonb_typeof(e->'name')<>'string' or length(btrim(e->>'name')) not between 1 and 150
    or jsonb_typeof(e->'target')<>'string' or length(e->>'target')>100
    or jsonb_typeof(e->'note')<>'string' or length(e->>'note')>250
    or jsonb_typeof(e->'sets')<>'number' or (e->>'sets') !~ '^[0-9]+$' or (e->>'sets')::integer not between 1 and 50
    or jsonb_typeof(e->'rest')<>'number' or (e->>'rest') !~ '^[0-9]+$' or (e->>'rest')::integer not between 0 and 3600 then
    raise exception 'Prescrição inválida.';
  end if;
  fs:=e->'fields';
  if jsonb_typeof(fs)<>'array' then raise exception 'Campos inválidos.'; end if;
  if jsonb_array_length(fs) not between 1 and 10
    or exists(select 1 from jsonb_array_elements(fs) x where jsonb_typeof(x)<>'string')
    or exists(select 1 from jsonb_array_elements_text(fs) x where x not in ('reps','load','seconds','distance','assist','height','rpe','rir','side','note'))
    or (select count(distinct x) from jsonb_array_elements_text(fs) x)<>jsonb_array_length(fs)
    or not (fs ?| array['reps','load','seconds','distance','assist','height'])
    then raise exception 'Campos inválidos.';end if;
 end loop;
end $$;

create or replace function fc1_copy_check_private.validate_values(e jsonb,p_vals jsonb) returns void
language plpgsql set search_path='' as $$
declare k text; v jsonb; n numeric; lo numeric; hi numeric; st numeric;
begin
 if p_vals is null or jsonb_typeof(p_vals)<>'object' then raise exception 'Resultados inválidos.';end if;
 if exists(select 1 from jsonb_object_keys(p_vals) x where not ((e->'fields') ? x)) then raise exception 'Campo não prescrito.';end if;
 for k in select jsonb_array_elements_text(e->'fields') loop
  v:=p_vals->k;
  if v is null then
   if k in ('rpe','rir','side','note') then continue;else raise exception 'Campo obrigatório em falta.';end if;
  end if;
  if k='side' then
   if jsonb_typeof(v)<>'string' or p_vals->>k not in ('Direito','Esquerdo','Ambos') then raise exception 'Lado inválido.';end if;
  elsif k in ('note','assist') then
   if jsonb_typeof(v)<>'string' or length(p_vals->>k)>(case when k='assist' then 100 else 250 end) or length(btrim(p_vals->>k))=0 then raise exception 'Texto inválido.';end if;
  else
   if jsonb_typeof(v)<>'number' then raise exception 'Valor numérico inválido.';end if;
   n:=(p_vals->>k)::numeric;lo:=case when k='rpe' then 1 else 0 end;
   hi:=case k when 'reps' then 10000 when 'load' then 1500 when 'seconds' then 86400 when 'distance' then 1000000 when 'height' then 300 when 'rpe' then 10 when 'rir' then 20 else -1 end;
   st:=case k when 'load' then .01 when 'distance' then .1 when 'seconds' then .1 when 'height' then .1 when 'rpe' then .5 else 1 end;
   if n<lo or n>hi or mod(n-lo,st)<>0 then raise exception 'Valor fora dos limites.';end if;
  end if;
 end loop;
end $$;

create or replace function fc1_copy_check_private.row_json(p_block uuid) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object('block_id',p.block_id,'workout_id',p.workout_id,'locked_at',p.locked_at,'plan',p.plan,'logs',
 coalesce((select jsonb_agg(jsonb_build_object('exercise_id',l.exercise_id,'set_no',l.set_no,'values',l.vals,'recorded_at',l.recorded_at) order by l.exercise_id,l.set_no)
 from fc1_copy_check_private.set_logs l where l.block_id=p.block_id),'[]'::jsonb))
 from fc1_copy_check_private.plans p where p.block_id=p_block
$$;

create or replace function fc1_copy_check_private.pt_get() returns jsonb
language plpgsql security definer set search_path='' as $$
begin perform fc1_copy_check_private.require_pt();
 return coalesce((select jsonb_agg(fc1_copy_check_private.row_json(p.block_id)) from fc1_copy_check_private.plans p),'[]'::jsonb);
end $$;

create or replace function fc1_copy_check_private.pt_issue_key(p_client uuid) returns text
language plpgsql security definer set search_path='' as $$
declare secret text;
begin
 perform fc1_copy_check_private.require_pt();
 if not exists(select 1 from fc1_copy_check_src.clients c where c.id=p_client and c.is_active=true) then raise exception 'Cliente indisponível.';end if;
 secret:=encode(extensions.gen_random_bytes(32),'hex');
 insert into fc1_copy_check_private.client_keys(client_id,key_hash,issued_at,revoked_at)
 values(p_client,extensions.digest(secret,'sha256'),now(),null)
 on conflict(client_id) do update set key_hash=excluded.key_hash,issued_at=excluded.issued_at,revoked_at=null;
 return secret;
end $$;

create or replace function fc1_copy_check_private.pt_save_plan(p_block uuid,p_plan jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare wid uuid; cid uuid; wstatus text; old_client uuid; old_workout uuid; locked timestamptz;
begin
 perform fc1_copy_check_private.require_pt();perform fc1_copy_check_private.validate_plan(p_plan);
 select b.workout_id into wid from fc1_copy_check_src.blocks b where b.id=p_block for update;
 if wid is null then raise exception 'Bloco indisponível.';end if;
 select w.status,w.client_id into wstatus,cid from fc1_copy_check_src.workouts w where w.id=wid for update;
 if wstatus is null or wstatus='done' or exists(select 1 from fc1_copy_check_src.completions c where c.workout_id=wid) then raise exception 'Prescrição protegida.';end if;
 select p.client_id,p.workout_id,p.locked_at into old_client,old_workout,locked from fc1_copy_check_private.plans p where p.block_id=p_block for update;
 if locked is not null or exists(select 1 from fc1_copy_check_private.set_logs l where l.block_id=p_block) then raise exception 'Prescrição protegida.';end if;
 if old_client is not null and (old_client is distinct from cid or old_workout is distinct from wid) then raise exception 'Associação do bloco protegida.';end if;
 if jsonb_array_length(p_plan)=0 then
  delete from fc1_copy_check_private.plans where block_id=p_block;
  return jsonb_build_object('block_id',p_block,'workout_id',wid,'plan','[]'::jsonb,'logs','[]'::jsonb);
 end if;
 if cid is null or not exists(select 1 from fc1_copy_check_src.clients c where c.id=cid and c.is_active) then raise exception 'Cliente indisponível.';end if;
 if wstatus is distinct from 'prep' and not exists(select 1 from fc1_copy_check_private.client_keys k where k.client_id=cid and k.revoked_at is null) then
  raise exception 'Gera primeiro o link seguro do cliente.';
 end if;
 insert into fc1_copy_check_private.plans(block_id,workout_id,client_id,plan) values(p_block,wid,cid,p_plan)
 on conflict(block_id) do update set plan=excluded.plan,updated_at=now();
 return fc1_copy_check_private.row_json(p_block);
end $$;

create or replace function fc1_copy_check_private.client_get(p_key text,p_client uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare cid uuid;
begin
 cid:=fc1_copy_check_private.key_client(p_key);
 if cid is distinct from p_client then raise exception 'Acesso inválido.' using errcode='42501';end if;
 return coalesce((select jsonb_agg(fc1_copy_check_private.row_json(p.block_id)) from fc1_copy_check_private.plans p
 join fc1_copy_check_src.blocks b on b.id=p.block_id join fc1_copy_check_src.workouts w on w.id=b.workout_id
 where p.client_id=cid and p.workout_id=w.id and w.client_id=cid and w.status in ('sent','done')),'[]'::jsonb);
end $$;

create or replace function fc1_copy_check_private.client_save_set(p_key text,p_client uuid,p_block uuid,p_exercise uuid,p_set integer,p_values jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare cid uuid; wid uuid; wstatus text; prescription jsonb; e jsonb; result jsonb;
begin
 cid:=fc1_copy_check_private.key_client(p_key);
 if cid is distinct from p_client then raise exception 'Acesso inválido.' using errcode='42501';end if;
 select b.workout_id into wid from fc1_copy_check_src.blocks b join fc1_copy_check_src.workouts w on w.id=b.workout_id
 where b.id=p_block and w.client_id=cid for update of b;
 if wid is null then raise exception 'Treino indisponível.' using errcode='42501';end if;
 select w.status into wstatus from fc1_copy_check_src.workouts w where w.id=wid for update;
 if wstatus is distinct from 'sent' or exists(select 1 from fc1_copy_check_src.completions c where c.workout_id=wid) then raise exception 'Treino indisponível.' using errcode='42501';end if;
 select p.plan into prescription from fc1_copy_check_private.plans p where p.block_id=p_block and p.workout_id=wid and p.client_id=cid and p.locked_at is null for update;
 select value into e from jsonb_array_elements(prescription) where value->>'id'=p_exercise::text;
 if e is null or p_set is null or p_set not between 1 and (e->>'sets')::integer then raise exception 'Série inválida.';end if;
 perform fc1_copy_check_private.validate_values(e,p_values);
 insert into fc1_copy_check_private.set_logs(block_id,exercise_id,set_no,vals)
 values(p_block,p_exercise,p_set,p_values)
 on conflict(block_id,exercise_id,set_no) do update set vals=excluded.vals,recorded_at=now()
 returning jsonb_build_object('exercise_id',exercise_id,'set_no',set_no,'values',vals,'recorded_at',recorded_at) into result;
 return result;
end $$;

-- The exposed functions are INVOKER wrappers; privileged code is private.
create or replace function fc1_copy_check_src.fc1_pt_get() returns jsonb language sql security invoker set search_path='' as $$select fc1_copy_check_private.pt_get()$$;
create or replace function fc1_copy_check_src.fc1_pt_issue_key(p_client uuid) returns text language sql security invoker set search_path='' as $$select fc1_copy_check_private.pt_issue_key(p_client)$$;
create or replace function fc1_copy_check_src.fc1_pt_save_plan(p_block uuid,p_plan jsonb) returns jsonb language sql security invoker set search_path='' as $$select fc1_copy_check_private.pt_save_plan(p_block,p_plan)$$;
create or replace function fc1_copy_check_src.fc1_client_get(p_key text,p_client uuid) returns jsonb language sql security invoker set search_path='' as $$select fc1_copy_check_private.client_get(p_key,p_client)$$;
create or replace function fc1_copy_check_src.fc1_client_save_set(p_key text,p_client uuid,p_block uuid,p_exercise uuid,p_set integer,p_values jsonb) returns jsonb language sql security invoker set search_path='' as $$select fc1_copy_check_private.client_save_set(p_key,p_client,p_block,p_exercise,p_set,p_values)$$;

revoke all on all functions in schema fc1_copy_check_private from public,anon,authenticated;
revoke all on function fc1_copy_check_src.fc1_pt_get(),fc1_copy_check_src.fc1_pt_issue_key(uuid),fc1_copy_check_src.fc1_pt_save_plan(uuid,jsonb),fc1_copy_check_src.fc1_client_get(text,uuid),fc1_copy_check_src.fc1_client_save_set(text,uuid,uuid,uuid,integer,jsonb) from public,anon,authenticated;
grant execute on function fc1_copy_check_private.pt_get(),fc1_copy_check_private.pt_issue_key(uuid),fc1_copy_check_private.pt_save_plan(uuid,jsonb),fc1_copy_check_src.fc1_pt_get(),fc1_copy_check_src.fc1_pt_issue_key(uuid),fc1_copy_check_src.fc1_pt_save_plan(uuid,jsonb) to authenticated;
grant execute on function fc1_copy_check_private.client_get(text,uuid),fc1_copy_check_private.client_save_set(text,uuid,uuid,uuid,integer,jsonb),fc1_copy_check_src.fc1_client_get(text,uuid),fc1_copy_check_src.fc1_client_save_set(text,uuid,uuid,uuid,integer,jsonb) to anon;

-- Plan ownership is frozen at first prescription; client_id and workout_id never derive authorization
-- solely from mutable legacy rows. Any reparented block fails closed.
create function fc1_copy_check_private.is_pt() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(select 1 from fc1_copy_check_private.pt_accounts where user_id=auth.uid())
$$;
-- Completion can be inserted directly by an old link only for an unstructured workout.
-- Acquire the workout lock so concurrent plan activation and legacy completion serialize.
create function fc1_copy_check_private.legacy_completion_allowed(p_workout uuid) returns boolean language plpgsql security definer set search_path='' as $$
begin
 perform 1 from fc1_copy_check_src.workouts where id=p_workout for update;
 if not found then return false;end if;
 return not exists(select 1 from fc1_copy_check_private.plans where workout_id=p_workout);
end $$;
create function fc1_copy_check_src.fc1_legacy_completion_allowed(p_workout uuid) returns boolean language sql security invoker set search_path='' as $$select fc1_copy_check_private.legacy_completion_allowed(p_workout)$$;
-- Existing completion row is written so PT notification and historical views stay intact.
create function fc1_copy_check_private.client_complete(p_key text,p_client uuid,p_workout uuid,p_feedback jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare cid uuid; st text; effort integer; inserted uuid;
begin
 cid:=fc1_copy_check_private.key_client(p_key);
 if cid is distinct from p_client then raise exception 'Acesso inválido.' using errcode='42501';end if;
 select w.status into st from fc1_copy_check_src.workouts w where w.id=p_workout and w.client_id=cid for update;
 if st is null then raise exception 'Treino indisponível.' using errcode='42501';end if;
 if exists(select 1 from fc1_copy_check_src.completions c where c.workout_id=p_workout) or st='done' then return jsonb_build_object('already_done',true);end if;
 if st<>'sent' then raise exception 'Treino indisponível.' using errcode='42501';end if;
 if jsonb_typeof(p_feedback) is distinct from 'object' or not(p_feedback ?& array['difficulty','effort','discomfort','movement_difficulty','feedback_comment'])
 or exists(select 1 from jsonb_object_keys(p_feedback) k where k not in ('difficulty','effort','discomfort','movement_difficulty','feedback_comment'))
 or jsonb_typeof(p_feedback->'difficulty') is distinct from 'string' or p_feedback->>'difficulty' not in ('easy','adequate','hard')
 or jsonb_typeof(p_feedback->'effort') is distinct from 'number' or (p_feedback->>'effort') !~ '^[0-9]+$'
 or jsonb_typeof(p_feedback->'discomfort') is distinct from 'boolean' or jsonb_typeof(p_feedback->'movement_difficulty') is distinct from 'boolean'
 or ((p_feedback->>'discomfort')::boolean and (p_feedback->>'movement_difficulty')::boolean)
 or jsonb_typeof(p_feedback->'feedback_comment') not in ('string','null')
 or coalesce(length(p_feedback->>'feedback_comment'),0)>2000 then raise exception 'Feedback inválido.'; end if;
 effort:=(p_feedback->>'effort')::integer;
 if effort not between 1 and 10 then raise exception 'Feedback inválido.';end if;
 insert into fc1_copy_check_src.completions(workout_id,difficulty,effort,discomfort,movement_difficulty,feedback_comment)
 values(p_workout,p_feedback->>'difficulty',effort,(p_feedback->>'discomfort')::boolean,(p_feedback->>'movement_difficulty')::boolean,p_feedback->>'feedback_comment') returning id into inserted;
 update fc1_copy_check_src.workouts set status='done' where id=p_workout;
 return jsonb_build_object('already_done',false,'id',inserted);
end $$;
create function fc1_copy_check_src.fc1_client_complete(p_key text,p_client uuid,p_workout uuid,p_feedback jsonb) returns jsonb language sql security invoker set search_path='' as $$select fc1_copy_check_private.client_complete(p_key,p_client,p_workout,p_feedback)$$;
-- Completion is irreversible for the structured prescription even if old completion rows
-- are later removed (e.g. legacy PT reopening). No history is deleted or overwritten.
create function fc1_copy_check_private.lock_completed() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_table_name='completions' then
  update fc1_copy_check_private.plans set locked_at=coalesce(locked_at,now()) where workout_id=new.workout_id;
 elsif new.status='done' then
  update fc1_copy_check_private.plans set locked_at=coalesce(locked_at,now()) where workout_id=new.id;
 end if;
 return new;
end $$;
create trigger fc1_lock_after_completion after insert on fc1_copy_check_src.completions for each row execute function fc1_copy_check_private.lock_completed();
create trigger fc1_lock_after_workout_done after update of status on fc1_copy_check_src.workouts for each row when (new.status='done') execute function fc1_copy_check_private.lock_completed();
-- Reject identity changes of legacy entities which have structured prescriptions.
create function fc1_copy_check_private.protect_identity() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_table_name='blocks' then
  if new.workout_id is distinct from old.workout_id and exists(select 1 from fc1_copy_check_private.plans where block_id=old.id) then raise exception 'Associação de bloco protegida.';end if;
 elsif new.client_id is distinct from old.client_id and exists(select 1 from fc1_copy_check_private.plans where workout_id=old.id) then raise exception 'Associação de treino protegida.';end if;
 return new;
end $$;
create trigger fc1_blocks_identity before update of workout_id on fc1_copy_check_src.blocks for each row execute function fc1_copy_check_private.protect_identity();
create trigger fc1_workouts_identity before update of client_id on fc1_copy_check_src.workouts for each row execute function fc1_copy_check_private.protect_identity();
revoke all on function fc1_copy_check_private.is_pt(),fc1_copy_check_private.legacy_completion_allowed(uuid),fc1_copy_check_src.fc1_legacy_completion_allowed(uuid),fc1_copy_check_private.client_complete(text,uuid,uuid,jsonb),fc1_copy_check_src.fc1_client_complete(text,uuid,uuid,jsonb),fc1_copy_check_private.lock_completed(),fc1_copy_check_private.protect_identity() from public,anon,authenticated;
grant execute on function fc1_copy_check_private.is_pt() to authenticated;
grant execute on function fc1_copy_check_private.legacy_completion_allowed(uuid),fc1_copy_check_src.fc1_legacy_completion_allowed(uuid),fc1_copy_check_private.client_complete(text,uuid,uuid,jsonb),fc1_copy_check_src.fc1_client_complete(text,uuid,uuid,jsonb) to anon;
-- Keep the existing anonymous simple-workout flow. Other authenticated users are
-- not trainers: restrict the existing broad authenticated policies on core entities.
create policy fc1_auth_pt_clients on fc1_copy_check_src.clients as restrictive for all to authenticated using(fc1_copy_check_private.is_pt()) with check(fc1_copy_check_private.is_pt());
create policy fc1_auth_pt_workouts on fc1_copy_check_src.workouts as restrictive for all to authenticated using(fc1_copy_check_private.is_pt()) with check(fc1_copy_check_private.is_pt());
create policy fc1_auth_pt_blocks on fc1_copy_check_src.blocks as restrictive for all to authenticated using(fc1_copy_check_private.is_pt()) with check(fc1_copy_check_private.is_pt());
create policy fc1_auth_pt_completions on fc1_copy_check_src.completions as restrictive for all to authenticated using(fc1_copy_check_private.is_pt()) with check(fc1_copy_check_private.is_pt());
create policy fc1_auth_pt_scores on fc1_copy_check_src.scores as restrictive for all to authenticated using(fc1_copy_check_private.is_pt()) with check(fc1_copy_check_private.is_pt());
create policy fc1_legacy_insert_guard on fc1_copy_check_src.completions as restrictive for insert to anon with check(fc1_copy_check_private.legacy_completion_allowed(workout_id));
-- Existing single-account owner is matched to the actual Auth account. Abort on ambiguity.
insert into fc1_copy_check_private.pt_accounts(user_id) select u.id from fc1_copy_check_src.auth_users u where u.id in(select distinct owner_id from fc1_copy_check_src.workout_templates);
do $$ begin if (select count(*) from fc1_copy_check_private.pt_accounts)<>1 then raise exception 'PT não confirmado.';end if;end $$;
-- No client credentials generated in migration. Issue only on explicit PT action.


-- STAGE 1 EXTENSION. Apply only after update01-release-candidate.sql and explicit approval.

-- Key lookup serializes same-client requests; prevents concurrent lock upgrade on last access.
create or replace function fc1_copy_check_private.key_client(p_key text) returns uuid
language plpgsql security definer set search_path='' as $$
declare c uuid;
begin
 if p_key is null or p_key !~ '^[0-9a-f]{64}$' then raise exception 'Acesso inválido.' using errcode='42501';end if;
 select k.client_id into c from fc1_copy_check_private.client_keys k join fc1_copy_check_src.clients x on x.id=k.client_id
 where k.key_hash=extensions.digest(p_key,'sha256') and k.revoked_at is null and x.is_active=true for share of k for update of x;
 if c is null then raise exception 'Acesso inválido.' using errcode='42501';end if;return c;
end $$;
create function fc1_copy_check_private.client_bundle(p_key text) returns jsonb language plpgsql security definer set search_path='' as $$
declare cid uuid; payload jsonb;
begin
 cid:=fc1_copy_check_private.key_client(p_key);
 update fc1_copy_check_src.clients set last_seen_at=now() where id=cid;
 select jsonb_build_object(
 'client',jsonb_build_object('id',c.id,'name',c.name,'level',c.level,'location',c.location,'frequency',c.frequency,'is_active',c.is_active),
 'workouts',coalesce((select jsonb_agg(jsonb_build_object('id',w.id,'client_id',w.client_id,'title',w.title,'day',w.day,'week',w.week,'notes',w.notes,'created_at',w.created_at,'duration',w.duration,'status',w.status) order by w.created_at,w.id) from fc1_copy_check_src.workouts w where w.client_id=cid and w.status in ('sent','done')),'[]'::jsonb),
 'blocks',coalesce((select jsonb_agg(jsonb_build_object('id',b.id,'workout_id',b.workout_id,'name',b.name,'duration',b.duration,'content',b.content,'video_url',b.video_url,'timer_type',b.timer_type,'timer_duration',b.timer_duration,'timer_interval',b.timer_interval,'timer_work',b.timer_work,'timer_rest',b.timer_rest,'timer_rounds',b.timer_rounds,'sort_order',b.sort_order,'created_at',b.created_at,'score_label',b.score_label,'has_score',b.has_score) order by b.sort_order,b.id) from fc1_copy_check_src.blocks b join fc1_copy_check_src.workouts w on w.id=b.workout_id where w.client_id=cid and w.status in ('sent','done')),'[]'::jsonb),
 'completions',coalesce((select jsonb_agg(jsonb_build_object('id',x.id,'workout_id',x.workout_id,'completed_at',x.completed_at,'difficulty',x.difficulty,'effort',x.effort,'discomfort',x.discomfort,'feedback_comment',x.feedback_comment,'movement_difficulty',x.movement_difficulty) order by x.completed_at,x.id) from fc1_copy_check_src.completions x join fc1_copy_check_src.workouts w on w.id=x.workout_id where w.client_id=cid and w.status in ('sent','done')),'[]'::jsonb),
 'scores',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'client_id',s.client_id,'workout_id',s.workout_id,'block_id',s.block_id,'label',s.label,'value',s.value,'recorded_at',s.recorded_at) order by s.recorded_at,s.id) from fc1_copy_check_src.scores s where s.client_id=cid and (s.workout_id is null or exists(select 1 from fc1_copy_check_src.workouts w where w.id=s.workout_id and w.client_id=cid and w.status in ('sent','done'))) and (s.block_id is null or exists(select 1 from fc1_copy_check_src.blocks b join fc1_copy_check_src.workouts w on w.id=b.workout_id where b.id=s.block_id and w.client_id=cid and w.status in ('sent','done') and (s.workout_id is null or s.workout_id=w.id)))),'[]'::jsonb),
 'videos',coalesce((select jsonb_agg(jsonb_build_object('id',v.id,'name',v.name,'type',v.type,'base_exercise',v.base_exercise,'url',v.url,'notes',v.notes) order by v.name,v.id) from fc1_copy_check_src.videos v),'[]'::jsonb),
 'exercise_library',coalesce((select jsonb_agg(jsonb_build_object('id',e.id,'name',e.name,'category',e.category,'level',e.level,'equipment',e.equipment,'video_url',e.video_url,'instructions',e.instructions,'common_errors',e.common_errors,'progressions',e.progressions,'regressions',e.regressions,'primary_muscles',e.primary_muscles,'secondary_muscles',e.secondary_muscles,'is_active',e.is_active,'gif_url',e.gif_url) order by e.name,e.id) from fc1_copy_check_src.exercise_library e where e.is_active=true),'[]'::jsonb)
 ) into payload from fc1_copy_check_src.clients c where c.id=cid;
 return payload;
end $$;
create function fc1_copy_check_private.client_poll(p_key text) returns jsonb language plpgsql security definer set search_path='' as $$
declare cid uuid; begin
 cid:=fc1_copy_check_private.key_client(p_key);
 return jsonb_build_object('client_id',cid,
 'workouts',coalesce((select jsonb_agg(jsonb_build_object('id',w.id,'status',w.status) order by w.id) from fc1_copy_check_src.workouts w where w.client_id=cid and w.status in ('sent','done')),'[]'::jsonb),
 'completions',coalesce((select jsonb_agg(jsonb_build_object('workout_id',x.workout_id) order by x.workout_id) from fc1_copy_check_src.completions x join fc1_copy_check_src.workouts w on w.id=x.workout_id where w.client_id=cid and w.status in ('sent','done')),'[]'::jsonb));
end $$;
create function fc1_copy_check_private.client_save_score(p_key text,p_workout uuid,p_block uuid,p_value text) returns uuid language plpgsql security definer set search_path='' as $$
declare cid uuid; lbl text; inserted uuid;
begin
 cid:=fc1_copy_check_private.key_client(p_key);
 if p_value is null or length(btrim(p_value)) not between 1 and 200 then raise exception 'Score inválido.';end if;
 select b.score_label into lbl from fc1_copy_check_src.blocks b join fc1_copy_check_src.workouts w on w.id=b.workout_id where b.id=p_block and w.id=p_workout and w.client_id=cid and w.status in ('sent','done') and b.has_score=true for share of b,w;
 if not found then raise exception 'Score indisponível.' using errcode='42501';end if;
 insert into fc1_copy_check_src.scores(client_id,workout_id,block_id,label,value) values(cid,p_workout,p_block,coalesce(nullif(lbl,''),'Score'),btrim(p_value)) returning id into inserted;return inserted;
end $$;
create function fc1_copy_check_private.pt_link_status() returns jsonb language plpgsql security definer set search_path='' as $$
begin perform fc1_copy_check_private.require_pt();return coalesce((select jsonb_agg(jsonb_build_object('client_id',c.id,'issued_at',k.issued_at,'revoked_at',k.revoked_at,'is_active',c.is_active)) from fc1_copy_check_src.clients c left join fc1_copy_check_private.client_keys k on k.client_id=c.id),'[]'::jsonb);end $$;
create function fc1_copy_check_private.pt_revoke_key(p_client uuid) returns void language plpgsql security definer set search_path='' as $$
begin perform fc1_copy_check_private.require_pt();update fc1_copy_check_private.client_keys set revoked_at=now() where client_id=p_client and revoked_at is null;end $$;
create function fc1_copy_check_src.fc1_client_bundle(p_key text) returns jsonb language sql security invoker set search_path='' as $$select fc1_copy_check_private.client_bundle(p_key)$$;
create function fc1_copy_check_src.fc1_client_poll(p_key text) returns jsonb language sql security invoker set search_path='' as $$select fc1_copy_check_private.client_poll(p_key)$$;
create function fc1_copy_check_src.fc1_client_save_score(p_key text,p_workout uuid,p_block uuid,p_value text) returns uuid language sql security invoker set search_path='' as $$select fc1_copy_check_private.client_save_score(p_key,p_workout,p_block,p_value)$$;
create function fc1_copy_check_src.fc1_pt_link_status() returns jsonb language sql security invoker set search_path='' as $$select fc1_copy_check_private.pt_link_status()$$;
create function fc1_copy_check_src.fc1_pt_revoke_key(p_client uuid) returns void language sql security invoker set search_path='' as $$select fc1_copy_check_private.pt_revoke_key(p_client)$$;
revoke all on function fc1_copy_check_private.client_bundle(text),fc1_copy_check_private.client_poll(text),fc1_copy_check_private.client_save_score(text,uuid,uuid,text),fc1_copy_check_private.pt_link_status(),fc1_copy_check_private.pt_revoke_key(uuid),fc1_copy_check_src.fc1_client_bundle(text),fc1_copy_check_src.fc1_client_poll(text),fc1_copy_check_src.fc1_client_save_score(text,uuid,uuid,text),fc1_copy_check_src.fc1_pt_link_status(),fc1_copy_check_src.fc1_pt_revoke_key(uuid) from public,anon,authenticated;
grant execute on function fc1_copy_check_private.client_bundle(text),fc1_copy_check_private.client_poll(text),fc1_copy_check_private.client_save_score(text,uuid,uuid,text),fc1_copy_check_src.fc1_client_bundle(text),fc1_copy_check_src.fc1_client_poll(text),fc1_copy_check_src.fc1_client_save_score(text,uuid,uuid,text) to anon;
grant execute on function fc1_copy_check_private.pt_link_status(),fc1_copy_check_private.pt_revoke_key(uuid),fc1_copy_check_src.fc1_pt_link_status(),fc1_copy_check_src.fc1_pt_revoke_key(uuid) to authenticated;

-- Update 1 copy/edit extension. Candidate only; apply after base and stage1 extension, before activation.


-- A draft may be programmed before a secure link exists. It cannot be sent
-- with an individual prescription until the client's new key is issued.
create function fc1_copy_check_private.require_key_on_send() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.status='sent' and old.status is distinct from 'sent'
    and exists(select 1 from fc1_copy_check_private.plans p where p.workout_id=new.id)
    and not exists(select 1 from fc1_copy_check_private.client_keys k join fc1_copy_check_src.clients c on c.id=k.client_id
       where k.client_id=new.client_id and k.revoked_at is null and c.is_active) then
  raise exception 'Gera primeiro o link seguro do cliente para enviar este treino.';
 end if;
 return new;
end $$;
create trigger fc1_require_key_on_send before update of status on fc1_copy_check_src.workouts
 for each row execute function fc1_copy_check_private.require_key_on_send();

-- Only explicit prescription fields, never results, client identity, timestamps or completion state.
create function fc1_copy_check_private.block_snapshot(p_block uuid) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object(
   'name',b.name,'duration',b.duration,'content',b.content,'video_url',b.video_url,
   'timer_type',coalesce(b.timer_type,'none'),'timer_duration',b.timer_duration,
   'timer_interval',b.timer_interval,'timer_work',b.timer_work,'timer_rest',b.timer_rest,'timer_rounds',b.timer_rounds,
   'has_score',coalesce(b.has_score,false),'score_label',b.score_label,'sort_order',coalesce(b.sort_order,0),
   'fc1_plan',coalesce((select p.plan from fc1_copy_check_private.plans p where p.block_id=b.id and p.workout_id=b.workout_id),'[]'::jsonb))
 from fc1_copy_check_src.blocks b where b.id=p_block
$$;
create function fc1_copy_check_private.workout_snapshot(p_workout uuid) returns jsonb
language sql stable set search_path='' as $$
 select coalesce(jsonb_agg(fc1_copy_check_private.block_snapshot(b.id) order by b.sort_order nulls last,b.id),'[]'::jsonb)
 from fc1_copy_check_src.blocks b where b.workout_id=p_workout
$$;

-- Reissue every exercise id. Store a new, unlocked plan only; never copy set_logs.
create function fc1_copy_check_private.install_copied_plan(p_block uuid,p_plan jsonb) returns void
language plpgsql set search_path='' as $$
declare wid uuid; cid uuid; st text; fresh jsonb;
begin
 perform fc1_copy_check_private.validate_plan(p_plan);
 if jsonb_array_length(p_plan)=0 then return;end if;
 select w.id,w.client_id,w.status into wid,cid,st from fc1_copy_check_src.blocks b join fc1_copy_check_src.workouts w on w.id=b.workout_id
 where b.id=p_block for update of w;
 if wid is null or st is distinct from 'prep' or exists(select 1 from fc1_copy_check_src.completions c where c.workout_id=wid) then
  raise exception 'As prescrições copiadas só podem ser adicionadas a treinos em preparação.';
 end if;
 if not exists(select 1 from fc1_copy_check_src.clients c where c.id=cid and c.is_active) then raise exception 'Cliente indisponível.';end if;
 select jsonb_agg(jsonb_set(e.value,'{id}',to_jsonb(gen_random_uuid()),false) order by e.ord)
 into fresh from jsonb_array_elements(p_plan) with ordinality as e(value,ord);
 perform fc1_copy_check_private.validate_plan(fresh);
 insert into fc1_copy_check_private.plans(block_id,workout_id,client_id,plan) values(p_block,wid,cid,fresh);
end $$;

-- Within one transaction: create/update workout and blocks. Existing identities and
-- historical structured prescriptions remain intact. Any failure reverts the entire request.
create function fc1_copy_check_private.pt_save_workout(p_workout uuid,p_client uuid,p_meta jsonb,p_blocks jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare wid uuid; cid uuid; st text; b jsonb; bid uuid; kept uuid[]:='{}'; plan jsonb; i int:=0;
begin
 perform fc1_copy_check_private.require_pt();
 if jsonb_typeof(p_meta) is distinct from 'object' or length(btrim(coalesce(p_meta->>'title',''))) not between 1 and 250
 or exists(select 1 from jsonb_object_keys(p_meta) k where k not in ('title','day','week','duration','notes')) then
  raise exception 'Dados de treino inválidos.';
 end if;
 if jsonb_typeof(p_blocks) is distinct from 'array' or jsonb_array_length(p_blocks)>100 then
  raise exception 'Blocos inválidos.';
 end if;
 if p_workout is null then
  if not exists(select 1 from fc1_copy_check_src.clients where id=p_client and is_active) then raise exception 'Cliente indisponível.';end if;
  insert into fc1_copy_check_src.workouts(client_id,title,day,week,duration,notes,status)
  values(p_client,btrim(p_meta->>'title'),p_meta->>'day',p_meta->>'week',p_meta->>'duration',coalesce(p_meta->>'notes',''),'prep')
  returning id into wid;
  st:='prep';
 else
  select w.id,w.client_id,w.status into wid,cid,st from fc1_copy_check_src.workouts w where w.id=p_workout for update;
  if wid is null or cid is distinct from p_client then raise exception 'Treino indisponível.' using errcode='42501';end if;
  update fc1_copy_check_src.workouts set title=btrim(p_meta->>'title'),day=p_meta->>'day',week=p_meta->>'week',
  duration=p_meta->>'duration',notes=coalesce(p_meta->>'notes','') where id=wid;
 end if;
 for b in select value from jsonb_array_elements(p_blocks) loop
  if jsonb_typeof(b) is distinct from 'object' or length(btrim(coalesce(b->>'name',''))) not between 1 and 250
   or exists(select 1 from jsonb_object_keys(b) k where k not in ('id','name','duration','content','video_url','timer_type','timer_duration','timer_interval','timer_work','timer_rest','timer_rounds','has_score','score_label','sort_order','fc1_plan'))
   then raise exception 'Bloco inválido.';end if;
  bid:=nullif(b->>'id','')::uuid;
  plan:=coalesce(b->'fc1_plan','[]'::jsonb);
  perform fc1_copy_check_private.validate_plan(plan);
  if bid is null then
   insert into fc1_copy_check_src.blocks(workout_id,name,duration,content,video_url,timer_type,timer_duration,timer_interval,timer_work,timer_rest,timer_rounds,has_score,score_label,sort_order)
   values(wid,b->>'name',b->>'duration',b->>'content',b->>'video_url',coalesce(b->>'timer_type','none'),b->>'timer_duration',b->>'timer_interval',b->>'timer_work',b->>'timer_rest',b->>'timer_rounds',coalesce((b->>'has_score')::boolean,false),b->>'score_label',i)
   returning id into bid;
   perform fc1_copy_check_private.install_copied_plan(bid,plan);
  else
   if bid=any(kept) or not exists(select 1 from fc1_copy_check_src.blocks x where x.id=bid and x.workout_id=wid) then
    raise exception 'Identificador de bloco inválido.' using errcode='42501';
   end if;
   if jsonb_array_length(plan)>0 then raise exception 'Não é permitido substituir uma prescrição existente nesta operação.';end if;
   update fc1_copy_check_src.blocks set name=b->>'name',duration=b->>'duration',content=b->>'content',video_url=b->>'video_url',
   timer_type=coalesce(b->>'timer_type','none'),timer_duration=b->>'timer_duration',timer_interval=b->>'timer_interval',
   timer_work=b->>'timer_work',timer_rest=b->>'timer_rest',timer_rounds=b->>'timer_rounds',
   has_score=coalesce((b->>'has_score')::boolean,false),score_label=b->>'score_label',sort_order=i
   where id=bid and workout_id=wid;
  end if;
  kept:=array_append(kept,bid);i:=i+1;
 end loop;
 if exists(select 1 from fc1_copy_check_src.blocks b join fc1_copy_check_private.plans p on p.block_id=b.id where b.workout_id=wid and not(b.id=any(kept))) then
  raise exception 'Remove primeiro a prescrição individual do bloco; se já houver resultados, mantém o bloco.';
 end if;
 if exists(select 1 from fc1_copy_check_src.blocks b join fc1_copy_check_src.scores s on s.block_id=b.id where b.workout_id=wid and not(b.id=any(kept))) then
  raise exception 'O bloco tem resultados anteriores e não pode ser removido.';
 end if;
 delete from fc1_copy_check_src.blocks b where b.workout_id=wid and not(b.id=any(kept));
 return wid;
end $$;

create function fc1_copy_check_private.pt_copy_workout(p_source uuid,p_client uuid,p_title text) returns uuid
language plpgsql security definer set search_path='' as $$
declare w fc1_copy_check_src.workouts%rowtype;
begin
 perform fc1_copy_check_private.require_pt();
 select * into w from fc1_copy_check_src.workouts where id=p_source;
 if not found then raise exception 'Treino indisponível.';end if;
 return fc1_copy_check_private.pt_save_workout(null,p_client,jsonb_build_object('title',coalesce(nullif(btrim(p_title),''),w.title||' (cópia)'),'day',w.day,'week',w.week,'duration',w.duration,'notes',w.notes),fc1_copy_check_private.workout_snapshot(p_source));
end $$;

create function fc1_copy_check_private.pt_copy_block(p_source uuid,p_client uuid,p_target uuid,p_title text) returns uuid
language plpgsql security definer set search_path='' as $$
declare b jsonb; cid uuid; st text; bid uuid; n integer;
begin
 perform fc1_copy_check_private.require_pt();
 b:=fc1_copy_check_private.block_snapshot(p_source);
 if b is null then raise exception 'Bloco indisponível.';end if;
 if p_target is null then
  return fc1_copy_check_private.pt_save_workout(null,p_client,jsonb_build_object('title',coalesce(nullif(btrim(p_title),''),'Treino com bloco copiado'),'notes',''),jsonb_build_array(b));
 end if;
 select w.client_id,w.status into cid,st from fc1_copy_check_src.workouts w where w.id=p_target for update;
 if cid is distinct from p_client or st is distinct from 'prep' or exists(select 1 from fc1_copy_check_src.completions c where c.workout_id=p_target) then
  raise exception 'Seleciona um treino em preparação do cliente destino.' using errcode='42501';
 end if;
 if not exists(select 1 from fc1_copy_check_src.clients where id=cid and is_active) then raise exception 'Cliente indisponível.';end if;
 select coalesce(max(sort_order),-1)+1 into n from fc1_copy_check_src.blocks where workout_id=p_target;
 insert into fc1_copy_check_src.blocks(workout_id,name,duration,content,video_url,timer_type,timer_duration,timer_interval,timer_work,timer_rest,timer_rounds,has_score,score_label,sort_order)
 values(p_target,b->>'name',b->>'duration',b->>'content',b->>'video_url',b->>'timer_type',b->>'timer_duration',b->>'timer_interval',b->>'timer_work',b->>'timer_rest',b->>'timer_rounds',(b->>'has_score')::boolean,b->>'score_label',n)
 returning id into bid;
 perform fc1_copy_check_private.install_copied_plan(bid,b->'fc1_plan');
 return p_target;
end $$;

create function fc1_copy_check_private.pt_save_template(p_source uuid,p_name text) returns uuid
language plpgsql security definer set search_path='' as $$
declare w fc1_copy_check_src.workouts%rowtype; tid uuid;
begin
 perform fc1_copy_check_private.require_pt();
 if length(btrim(coalesce(p_name,''))) not between 1 and 250 then raise exception 'Nome inválido.';end if;
 select * into w from fc1_copy_check_src.workouts where id=p_source;
 if not found then raise exception 'Treino indisponível.';end if;
 insert into fc1_copy_check_src.workout_templates(owner_id,name,day,week,duration,notes,blocks)
 values(auth.uid(),btrim(p_name),w.day,w.week,w.duration,coalesce(w.notes,''),fc1_copy_check_private.workout_snapshot(p_source)) returning id into tid;
 return tid;
end $$;

create function fc1_copy_check_src.fc1_pt_save_workout(p_workout uuid,p_client uuid,p_meta jsonb,p_blocks jsonb) returns uuid language sql security invoker set search_path='' as $$select fc1_copy_check_private.pt_save_workout(p_workout,p_client,p_meta,p_blocks)$$;
create function fc1_copy_check_src.fc1_pt_copy_workout(p_source uuid,p_client uuid,p_title text) returns uuid language sql security invoker set search_path='' as $$select fc1_copy_check_private.pt_copy_workout(p_source,p_client,p_title)$$;
create function fc1_copy_check_src.fc1_pt_copy_block(p_source uuid,p_client uuid,p_target uuid,p_title text) returns uuid language sql security invoker set search_path='' as $$select fc1_copy_check_private.pt_copy_block(p_source,p_client,p_target,p_title)$$;
create function fc1_copy_check_src.fc1_pt_save_template(p_source uuid,p_name text) returns uuid language sql security invoker set search_path='' as $$select fc1_copy_check_private.pt_save_template(p_source,p_name)$$;
revoke all on function fc1_copy_check_private.require_key_on_send(),fc1_copy_check_private.block_snapshot(uuid),fc1_copy_check_private.workout_snapshot(uuid),fc1_copy_check_private.install_copied_plan(uuid,jsonb),
fc1_copy_check_private.pt_save_workout(uuid,uuid,jsonb,jsonb),fc1_copy_check_private.pt_copy_workout(uuid,uuid,text),fc1_copy_check_private.pt_copy_block(uuid,uuid,uuid,text),fc1_copy_check_private.pt_save_template(uuid,text),
fc1_copy_check_src.fc1_pt_save_workout(uuid,uuid,jsonb,jsonb),fc1_copy_check_src.fc1_pt_copy_workout(uuid,uuid,text),fc1_copy_check_src.fc1_pt_copy_block(uuid,uuid,uuid,text),fc1_copy_check_src.fc1_pt_save_template(uuid,text) from public,anon,authenticated;
grant execute on function fc1_copy_check_private.pt_save_workout(uuid,uuid,jsonb,jsonb),fc1_copy_check_private.pt_copy_workout(uuid,uuid,text),fc1_copy_check_private.pt_copy_block(uuid,uuid,uuid,text),fc1_copy_check_private.pt_save_template(uuid,text),
fc1_copy_check_src.fc1_pt_save_workout(uuid,uuid,jsonb,jsonb),fc1_copy_check_src.fc1_pt_copy_workout(uuid,uuid,text),fc1_copy_check_src.fc1_pt_copy_block(uuid,uuid,uuid,text),fc1_copy_check_src.fc1_pt_save_template(uuid,text) to authenticated;


insert into fc1_copy_check_private.plans(block_id,workout_id,client_id,locked_at,plan) values('10000000-0000-4000-8000-000000000021','10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000001',now(),'[{"id":"10000000-0000-4000-8000-000000000041","name":"Push-Up","sets":2,"rest":60,"target":"8 reps","note":"Controlar","fields":["reps","load"]}]');
insert into fc1_copy_check_private.set_logs(block_id,exercise_id,set_no,vals) values('10000000-0000-4000-8000-000000000021','10000000-0000-4000-8000-000000000041',1,'{"reps":8,"load":10}');
insert into fc1_copy_check_src.completions(workout_id,difficulty,effort) values('10000000-0000-4000-8000-000000000011','adequate',7);
insert into fc1_copy_check_src.scores(client_id,workout_id,block_id,label,value) values('10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000021','Reps','8');
set local role authenticated;select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000099',true);
do $$declare a uuid;b uuid;t uuid;nb uuid;cp jsonb;plans jsonb;tpl jsonb;srcplan jsonb;count0 int;
begin
 a:=fc1_copy_check_src.fc1_pt_copy_workout('10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000001','Mesmo cliente');
 b:=fc1_copy_check_src.fc1_pt_copy_workout('10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000002','Outro cliente');
 if (select count(*) from fc1_copy_check_src.workouts where id in(a,b) and status='prep')<>2 then raise exception 'draft state';end if;
 if exists(select 1 from fc1_copy_check_src.scores where workout_id in(a,b)) or exists(select 1 from fc1_copy_check_src.completions where workout_id in(a,b)) then raise exception 'history copied';end if;
 plans:=fc1_copy_check_src.fc1_pt_get();srcplan:=(select value from jsonb_array_elements(plans) where value->>'block_id'='10000000-0000-4000-8000-000000000021');
 if jsonb_array_length(srcplan->'logs')<>1 then raise exception 'source changed';end if;
 cp:=(select value from jsonb_array_elements(plans) where value->>'workout_id'=b::text);
 if cp is null or jsonb_array_length(cp->'logs')<>0 or cp->>'locked_at' is not null or cp->'plan'->0->>'id'='10000000-0000-4000-8000-000000000041' or cp->'plan'->0->>'name'<>'Push-Up' or cp->'plan'->0->>'rest'<>'60' or cp->'plan'->0->'fields'<>'["reps","load"]'::jsonb then raise exception 'copied plan';end if;
 if not exists(select 1 from fc1_copy_check_src.blocks where workout_id=b and timer_duration='2' and has_score) then raise exception 'block fields lost';end if;
 perform fc1_copy_check_src.fc1_pt_save_plan((cp->>'block_id')::uuid,cp->'plan');
 perform fc1_copy_check_src.fc1_pt_copy_block('10000000-0000-4000-8000-000000000021','10000000-0000-4000-8000-000000000002',b,null);
 if (select count(*) from fc1_copy_check_src.blocks where workout_id=b)<>2 then raise exception 'append';end if;
 t:=fc1_copy_check_src.fc1_pt_save_template('10000000-0000-4000-8000-000000000011','Modelo teste');
 select blocks into tpl from fc1_copy_check_src.workout_templates where id=t;
 if tpl->0->'fc1_plan'->0->>'name'<>'Push-Up' or tpl->0?'logs' or tpl->0?'id' or tpl->0?'client_id' then raise exception 'template data';end if;
 nb:=fc1_copy_check_src.fc1_pt_save_workout(null,'10000000-0000-4000-8000-000000000002','{"title":"Modelo aplicado"}',tpl);
 if not exists(select 1 from fc1_copy_check_src.workouts where id=nb and status='prep') then raise exception 'apply template';end if;
 select count(*) into count0 from fc1_copy_check_src.workouts;
 begin perform fc1_copy_check_src.fc1_pt_save_workout(null,'10000000-0000-4000-8000-000000000002','{"title":"Falha"}',tpl||'[{"name":"Inválido","fc1_plan":[{"id":"bad"}]}]'::jsonb);raise exception 'invalid accepted' using errcode='XX000';exception when others then if sqlstate='XX000' then raise;end if;end;
 if (select count(*) from fc1_copy_check_src.workouts)<>count0 then raise exception 'atomic rollback';end if;
 begin perform fc1_copy_check_src.fc1_pt_copy_block('10000000-0000-4000-8000-000000000021','10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000011',null);raise exception 'done target accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform fc1_copy_check_src.fc1_pt_copy_workout('10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000003','Inactive');raise exception 'inactive accepted' using errcode='XX000';exception when others then if sqlstate='XX000' then raise;end if;end;
 begin update fc1_copy_check_src.workouts set status='sent' where id=b;raise exception 'sent before key' using errcode='XX000';exception when others then if sqlstate='XX000' then raise;end if;end;
 perform fc1_copy_check_src.fc1_pt_issue_key('10000000-0000-4000-8000-000000000002');update fc1_copy_check_src.workouts set status='sent' where id=b;
 if (select status from fc1_copy_check_src.workouts where id=b)<>'sent' then raise exception 'send blocked after key';end if;
end$$;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000088',true);
do $$begin begin perform fc1_copy_check_src.fc1_pt_copy_workout('10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000002','Unauthorized');raise exception 'non PT accepted' using errcode='XX000';exception when insufficient_privilege then null;end;end$$;
reset role;set local role anon;do $$begin begin perform fc1_copy_check_src.fc1_pt_copy_workout('10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000002','Unauthorized');raise exception 'anon accepted' using errcode='XX000';exception when insufficient_privilege then null;end;end$$;reset role;
rollback;select 'PASS' result,(select count(*) from pg_namespace where nspname like 'fc1_copy_check_%') persisted;