# Update 1 — Base de teste isolada

Aplicado apenas no esquema `fc1_test_private` e funções `public.fc1test_*` do projeto Supabase. Dados sintéticos; única leitura de produção: confirmação da conta PT já associada aos modelos de treino. Nenhuma alteração às tabelas de clientes/treinos reais. Não aplicar novamente sem verificar o esquema. Não promover esta branch para produção.

## Migração de teste (já aplicada)

```sql
-- TEST ONLY: isolated synthetic data, not a production migration.
-- Francikallos update 01. Private tables, per-client capability, PT allowlist.
-- Needs isolated PostgreSQL/Supabase execution and negative authorization tests.
-- The old client token is intentionally NOT accepted by these APIs.
begin;
create schema if not exists fc1_test_private;
revoke all on schema fc1_test_private from public, anon, authenticated;
grant usage on schema fc1_test_private to anon, authenticated;
create table fc1_test_private.clients(id uuid primary key,is_active boolean not null default true);
create table fc1_test_private.workouts(id uuid primary key,client_id uuid not null references fc1_test_private.clients(id),status text not null check(status in ('draft','sent','done')));
create table fc1_test_private.blocks(id uuid primary key,workout_id uuid not null references fc1_test_private.workouts(id));
create table fc1_test_private.completions(workout_id uuid primary key references fc1_test_private.workouts(id),completed_at timestamptz not null default now(),feedback jsonb not null default '{}');
alter table fc1_test_private.clients enable row level security;
alter table fc1_test_private.workouts enable row level security;
alter table fc1_test_private.blocks enable row level security;
alter table fc1_test_private.completions enable row level security;
create table if not exists fc1_test_private.pt_accounts(
  user_id uuid primary key references auth.users(id) on delete cascade
);
create table if not exists fc1_test_private.client_keys(
  client_id uuid primary key references fc1_test_private.clients(id) on delete cascade,
  key_hash bytea not null unique,
  issued_at timestamptz not null default now(),
  revoked_at timestamptz
);
create table if not exists fc1_test_private.plans(
  block_id uuid primary key references fc1_test_private.blocks(id) on delete cascade,
  plan jsonb not null check(jsonb_typeof(plan)='array'),
  updated_at timestamptz not null default now()
);
create table if not exists fc1_test_private.set_logs(
  block_id uuid not null references fc1_test_private.plans(block_id) on delete cascade,
  exercise_id uuid not null,
  set_no integer not null check(set_no between 1 and 50),
  vals jsonb not null check(jsonb_typeof(vals)='object'),
  recorded_at timestamptz not null default now(),
  primary key(block_id,exercise_id,set_no)
);
alter table fc1_test_private.pt_accounts enable row level security;
alter table fc1_test_private.client_keys enable row level security;
alter table fc1_test_private.plans enable row level security;
alter table fc1_test_private.set_logs enable row level security;
revoke all on all tables in schema fc1_test_private from public, anon, authenticated;

-- Single-PT app: only a manually provisioned, verified auth.users.id is authorized.
-- No automatic PT enrollment and no user-editable metadata authorization.
create or replace function fc1_test_private.require_pt() returns void
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not exists(select 1 from fc1_test_private.pt_accounts p where p.user_id=auth.uid()) then
    raise exception 'Acesso reservado ao PT.' using errcode='42501';
  end if;
end $$;

create or replace function fc1_test_private.key_client(p_key text) returns uuid
language plpgsql security definer set search_path='' as $$
declare c uuid;
begin
  if p_key is null or p_key !~ '^[0-9a-f]{64}$' then
    raise exception 'Acesso inválido.' using errcode='42501';
  end if;
  select k.client_id into c from fc1_test_private.client_keys k
  join fc1_test_private.clients x on x.id=k.client_id
  where k.key_hash=extensions.digest(p_key,'sha256') and k.revoked_at is null and x.is_active=true;
  if c is null then raise exception 'Acesso inválido.' using errcode='42501';end if;
  return c;
end $$;

create or replace function fc1_test_private.validate_plan(p_plan jsonb) returns void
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

create or replace function fc1_test_private.validate_values(e jsonb,p_vals jsonb) returns void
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

create or replace function fc1_test_private.row_json(p_block uuid) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object('block_id',p.block_id,'workout_id',b.workout_id,'status',w.status,'completion',(select jsonb_build_object('workout_id',c.workout_id,'completed_at',c.completed_at)||c.feedback from fc1_test_private.completions c where c.workout_id=w.id),'plan',p.plan,'logs',
 coalesce((select jsonb_agg(jsonb_build_object('exercise_id',l.exercise_id,'set_no',l.set_no,'values',l.vals,'recorded_at',l.recorded_at) order by l.exercise_id,l.set_no)
 from fc1_test_private.set_logs l where l.block_id=p.block_id),'[]'::jsonb))
 from fc1_test_private.plans p join fc1_test_private.blocks b on b.id=p.block_id join fc1_test_private.workouts w on w.id=b.workout_id where p.block_id=p_block
$$;

create or replace function fc1_test_private.pt_get() returns jsonb
language plpgsql security definer set search_path='' as $$
begin perform fc1_test_private.require_pt();
 return coalesce((select jsonb_agg(fc1_test_private.row_json(p.block_id)) from fc1_test_private.plans p),'[]'::jsonb);
end $$;

create or replace function fc1_test_private.pt_issue_key(p_client uuid) returns text
language plpgsql security definer set search_path='' as $$
declare secret text;
begin
 perform fc1_test_private.require_pt();
 if not exists(select 1 from fc1_test_private.clients c where c.id=p_client and c.is_active=true) then raise exception 'Cliente indisponível.';end if;
 secret:=encode(extensions.gen_random_bytes(32),'hex');
 insert into fc1_test_private.client_keys(client_id,key_hash,issued_at,revoked_at)
 values(p_client,extensions.digest(secret,'sha256'),now(),null)
 on conflict(client_id) do update set key_hash=excluded.key_hash,issued_at=excluded.issued_at,revoked_at=null;
 return secret;
end $$;

create or replace function fc1_test_private.pt_save_plan(p_block uuid,p_plan jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare wid uuid; wstatus text;
begin
 perform fc1_test_private.require_pt();perform fc1_test_private.validate_plan(p_plan);
 select b.workout_id into wid from fc1_test_private.blocks b where b.id=p_block for update;
 if wid is null then raise exception 'Bloco indisponível.';end if;
 select w.status into wstatus from fc1_test_private.workouts w where w.id=wid for update;
 if wstatus is null or wstatus='done' or exists(select 1 from fc1_test_private.completions c where c.workout_id=wid) then raise exception 'Prescrição protegida.';end if;
 perform 1 from fc1_test_private.plans p where p.block_id=p_block for update;
 if exists(select 1 from fc1_test_private.set_logs l where l.block_id=p_block) then raise exception 'Prescrição protegida.';end if;
 insert into fc1_test_private.plans(block_id,plan) values(p_block,p_plan)
 on conflict(block_id) do update set plan=excluded.plan,updated_at=now();
 return fc1_test_private.row_json(p_block);
end $$;

create or replace function fc1_test_private.client_get(p_key text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare cid uuid;
begin
 cid:=fc1_test_private.key_client(p_key);
 return coalesce((select jsonb_agg(fc1_test_private.row_json(p.block_id)) from fc1_test_private.plans p
 join fc1_test_private.blocks b on b.id=p.block_id join fc1_test_private.workouts w on w.id=b.workout_id
 where w.client_id=cid and w.status in ('sent','done')),'[]'::jsonb);
end $$;

create or replace function fc1_test_private.client_save_set(p_key text,p_block uuid,p_exercise uuid,p_set integer,p_values jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare cid uuid; wid uuid; wstatus text; prescription jsonb; e jsonb; result jsonb;
begin
 cid:=fc1_test_private.key_client(p_key);
 select b.workout_id into wid from fc1_test_private.blocks b join fc1_test_private.workouts w on w.id=b.workout_id
 where b.id=p_block and w.client_id=cid for update of b;
 if wid is null then raise exception 'Treino indisponível.' using errcode='42501';end if;
 select w.status into wstatus from fc1_test_private.workouts w where w.id=wid for update;
 if wstatus is distinct from 'sent' or exists(select 1 from fc1_test_private.completions c where c.workout_id=wid) then raise exception 'Treino indisponível.' using errcode='42501';end if;
 select p.plan into prescription from fc1_test_private.plans p where p.block_id=p_block for update;
 select value into e from jsonb_array_elements(prescription) where value->>'id'=p_exercise::text;
 if e is null or p_set is null or p_set not between 1 and (e->>'sets')::integer then raise exception 'Série inválida.';end if;
 perform fc1_test_private.validate_values(e,p_values);
 insert into fc1_test_private.set_logs(block_id,exercise_id,set_no,vals)
 values(p_block,p_exercise,p_set,p_values)
 on conflict(block_id,exercise_id,set_no) do update set vals=excluded.vals,recorded_at=now()
 returning jsonb_build_object('exercise_id',exercise_id,'set_no',set_no,'values',vals,'recorded_at',recorded_at) into result;
 return result;
end $$;

-- The exposed functions are INVOKER wrappers; privileged code is private.
create or replace function public.fc1test_pt_get() returns jsonb language sql security invoker set search_path='' as $$select fc1_test_private.pt_get()$$;
create or replace function public.fc1test_pt_issue_key(p_client uuid) returns text language sql security invoker set search_path='' as $$select fc1_test_private.pt_issue_key(p_client)$$;
create or replace function public.fc1test_pt_save_plan(p_block uuid,p_plan jsonb) returns jsonb language sql security invoker set search_path='' as $$select fc1_test_private.pt_save_plan(p_block,p_plan)$$;
create or replace function public.fc1test_client_get(p_key text) returns jsonb language sql security invoker set search_path='' as $$select fc1_test_private.client_get(p_key)$$;
create or replace function public.fc1test_client_save_set(p_key text,p_block uuid,p_exercise uuid,p_set integer,p_values jsonb) returns jsonb language sql security invoker set search_path='' as $$select fc1_test_private.client_save_set(p_key,p_block,p_exercise,p_set,p_values)$$;

revoke all on all functions in schema fc1_test_private from public,anon,authenticated;
revoke all on function public.fc1test_pt_get(),public.fc1test_pt_issue_key(uuid),public.fc1test_pt_save_plan(uuid,jsonb),public.fc1test_client_get(text),public.fc1test_client_save_set(text,uuid,uuid,integer,jsonb) from public,anon,authenticated;
grant execute on function fc1_test_private.pt_get(),fc1_test_private.pt_issue_key(uuid),fc1_test_private.pt_save_plan(uuid,jsonb),public.fc1test_pt_get(),public.fc1test_pt_issue_key(uuid),public.fc1test_pt_save_plan(uuid,jsonb) to authenticated;
grant execute on function fc1_test_private.client_get(text),fc1_test_private.client_save_set(text,uuid,uuid,integer,jsonb),public.fc1test_client_get(text),public.fc1test_client_save_set(text,uuid,uuid,integer,jsonb) to anon;
-- Test-only completion and reset; no access to real workouts.
create function fc1_test_private.client_complete(p_key text,p_workout uuid,p_feedback jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare cid uuid; st text; result jsonb;
begin
 cid:=fc1_test_private.key_client(p_key);
 select status into st from fc1_test_private.workouts where id=p_workout and client_id=cid for update;
 if st is distinct from 'sent' then raise exception 'Treino indisponível.' using errcode='42501';end if;
 if jsonb_typeof(p_feedback) is distinct from 'object' or length(p_feedback::text)>3000 or
 exists(select 1 from jsonb_object_keys(p_feedback) k where k not in ('difficulty','effort','discomfort','movement_difficulty','feedback_comment')) then raise exception 'Feedback inválido.';end if;
 insert into fc1_test_private.completions(workout_id,feedback) values(p_workout,p_feedback)
 returning jsonb_build_object('workout_id',workout_id,'completed_at',completed_at)||feedback into result;
 update fc1_test_private.workouts set status='done' where id=p_workout;
 return result;
end $$;
create function fc1_test_private.pt_reset_demo() returns void
language plpgsql security definer set search_path='' as $$
begin
 perform fc1_test_private.require_pt();
 -- Same locking order as the series update: blocks, then workout.
 perform 1 from fc1_test_private.blocks where workout_id='22222222-2222-4222-8222-222222222222' order by id for update;
 perform 1 from fc1_test_private.workouts where id='22222222-2222-4222-8222-222222222222' for update;
 delete from fc1_test_private.set_logs where block_id in(select id from fc1_test_private.blocks where workout_id='22222222-2222-4222-8222-222222222222');
 delete from fc1_test_private.completions where workout_id='22222222-2222-4222-8222-222222222222';
 update fc1_test_private.workouts set status='sent' where id='22222222-2222-4222-8222-222222222222';
end $$;
create function public.fc1test_client_complete(p_key text,p_workout uuid,p_feedback jsonb) returns jsonb language sql security invoker set search_path='' as $$select fc1_test_private.client_complete(p_key,p_workout,p_feedback)$$;
create function public.fc1test_pt_reset_demo() returns void language sql security invoker set search_path='' as $$ select fc1_test_private.pt_reset_demo() $$;
revoke all on function fc1_test_private.client_complete(text,uuid,jsonb),public.fc1test_client_complete(text,uuid,jsonb),fc1_test_private.pt_reset_demo(),public.fc1test_pt_reset_demo() from public,anon,authenticated;
grant execute on function fc1_test_private.client_complete(text,uuid,jsonb),public.fc1test_client_complete(text,uuid,jsonb) to anon;
grant execute on function fc1_test_private.pt_reset_demo(),public.fc1test_pt_reset_demo() to authenticated;
-- The only actual account is the unique existing verified PT; no new Auth user.
insert into fc1_test_private.pt_accounts select u.id from auth.users u where u.id in(select distinct owner_id from public.workout_templates);
do $$ begin if (select count(*) from fc1_test_private.pt_accounts)<>1 then raise exception 'PT não confirmado';end if;end $$;
insert into fc1_test_private.clients values ('11111111-1111-4111-8111-111111111111',true),('11111111-1111-4111-8111-111111111112',true),('11111111-1111-4111-8111-111111111113',false);
insert into fc1_test_private.workouts values ('22222222-2222-4222-8222-222222222222','11111111-1111-4111-8111-111111111111','sent'),('22222222-2222-4222-8222-222222222223','11111111-1111-4111-8111-111111111112','sent');
insert into fc1_test_private.blocks values ('33333333-3333-4333-8333-333333333331','22222222-2222-4222-8222-222222222222'),('33333333-3333-4333-8333-333333333332','22222222-2222-4222-8222-222222222222'),('33333333-3333-4333-8333-333333333333','22222222-2222-4222-8222-222222222222'),('33333333-3333-4333-8333-333333333334','22222222-2222-4222-8222-222222222223');
insert into fc1_test_private.plans(block_id,plan) values ('33333333-3333-4333-8333-333333333332','[{"id":"55555555-5555-4555-8555-000000000001","library_id":"44444444-4444-4444-8444-000000000001","name":"Pull-Ups","sets":3,"target":"8 reps","rest":60,"note":"","fields":["reps","load"]},{"id":"55555555-5555-4555-8555-000000000002","library_id":"44444444-4444-4444-8444-000000000002","name":"Push-Ups","sets":3,"target":"12 reps","rest":60,"note":"","fields":["reps"]}]'::jsonb),('33333333-3333-4333-8333-333333333333','[{"id":"55555555-5555-4555-8555-000000000004","library_id":"44444444-4444-4444-8444-000000000004","name":"Tuck Planche","sets":3,"target":"10 s","rest":60,"note":"","fields":["seconds","rpe"]}]'::jsonb),('33333333-3333-4333-8333-333333333334','[{"id":"55555555-5555-4555-8555-000000000001","library_id":"44444444-4444-4444-8444-000000000001","name":"Pull-Ups","sets":3,"target":"8 reps","rest":60,"note":"","fields":["reps","load"]},{"id":"55555555-5555-4555-8555-000000000002","library_id":"44444444-4444-4444-8444-000000000002","name":"Push-Ups","sets":3,"target":"12 reps","rest":60,"note":"","fields":["reps"]}]'::jsonb);
-- No client credentials generated until PT explicitly issues a test link.
commit;

```

## Teste transacional (PASS; rollback, zero chaves/registos/conclusões persistentes)

```sql
begin;
do $$ declare t text; begin
 if (select count(*) from fc1_test_private.pt_accounts)<>1 then raise exception 'missing PT'; end if;
 perform set_config('request.jwt.claim.sub',(select user_id::text from fc1_test_private.pt_accounts),true);
 perform set_config('fc1.test.pt',(select user_id::text from fc1_test_private.pt_accounts),true);
 perform set_config('fc1.test.inactive',encode(extensions.gen_random_bytes(32),'hex'),true);
 insert into fc1_test_private.client_keys(client_id,key_hash) values('11111111-1111-4111-8111-111111111113',extensions.digest(current_setting('fc1.test.inactive'),'sha256'));
end $$;
set local role authenticated;
do $$ declare rows jsonb; k text; begin
 rows:=public.fc1test_pt_get(); if jsonb_array_length(rows)<>3 then raise exception 'PT reads'; end if;
 perform public.fc1test_pt_save_plan('33333333-3333-4333-8333-333333333332','[{"id":"55555555-5555-4555-8555-000000000001","library_id":"44444444-4444-4444-8444-000000000001","name":"Pull-Ups","sets":3,"target":"8 reps","rest":60,"note":"","fields":["reps","load"]},{"id":"55555555-5555-4555-8555-000000000002","library_id":"44444444-4444-4444-8444-000000000002","name":"Push-Ups","sets":3,"target":"12 reps","rest":60,"note":"","fields":["reps"]}]'::jsonb);
 k:=public.fc1test_pt_issue_key('11111111-1111-4111-8111-111111111111'); if length(k)<>64 then raise exception 'key format'; end if;
 perform set_config('fc1.test.key',k,true);
 perform set_config('fc1.test.other',public.fc1test_pt_issue_key('11111111-1111-4111-8111-111111111112'),true);
 begin perform public.fc1test_pt_issue_key('11111111-1111-4111-8111-111111111113');raise exception 'issued inactive' using errcode='XX000';exception when raise_exception then null;end;
 perform set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
 begin perform public.fc1test_pt_get();raise exception 'non-PT allowed' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform public.fc1test_pt_issue_key('11111111-1111-4111-8111-111111111111');raise exception 'non-PT allowed issue' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform public.fc1test_pt_save_plan('33333333-3333-4333-8333-333333333332','[{"id":"55555555-5555-4555-8555-000000000001","library_id":"44444444-4444-4444-8444-000000000001","name":"Pull-Ups","sets":3,"target":"8 reps","rest":60,"note":"","fields":["reps","load"]},{"id":"55555555-5555-4555-8555-000000000002","library_id":"44444444-4444-4444-8444-000000000002","name":"Push-Ups","sets":3,"target":"12 reps","rest":60,"note":"","fields":["reps"]}]'::jsonb);raise exception 'non-PT allowed edit' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform 1 from fc1_test_private.plans;raise exception 'authenticated direct read' using errcode='XX000';exception when insufficient_privilege then null;end;
end $$;
reset role;
set local role anon;
do $$ declare k text:=current_setting('fc1.test.key'); rows jsonb; result jsonb; begin
 begin perform public.fc1test_pt_get();raise exception 'anon PT read' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform public.fc1test_pt_issue_key('11111111-1111-4111-8111-111111111111');raise exception 'anon issue' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform 1 from fc1_test_private.client_keys;raise exception 'anon key read' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform public.fc1test_client_get('cliente-demonstracao');raise exception 'legacy token accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform public.fc1test_client_get(repeat('0',64));raise exception 'unknown key accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform public.fc1test_client_get(current_setting('fc1.test.inactive'));raise exception 'inactive key accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 rows:=public.fc1test_client_get(k);
 if jsonb_array_length(rows)<>2 or exists(select 1 from jsonb_array_elements(rows) x where x->>'workout_id'<>'22222222-2222-4222-8222-222222222222') then raise exception 'client reads';end if;
 begin perform public.fc1test_client_save_set(k,'33333333-3333-4333-8333-333333333334','55555555-5555-4555-8555-000000000001',1,'{"reps":8,"load":0}');raise exception 'cross write allowed' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform public.fc1test_client_save_set(k,'33333333-3333-4333-8333-333333333332','55555555-5555-4555-8555-000000000001',4,'{"reps":8,"load":0}');raise exception 'invalid set accepted' using errcode='XX000';exception when raise_exception then null;end;
 begin perform public.fc1test_client_save_set(k,'33333333-3333-4333-8333-333333333332','55555555-5555-4555-8555-000000000001',1,'{"reps":8}');raise exception 'missing load accepted' using errcode='XX000';exception when raise_exception then null;end;
 begin perform public.fc1test_client_save_set(k,'33333333-3333-4333-8333-333333333332','55555555-5555-4555-8555-000000000001',1,'{"reps":-1,"load":0}');raise exception 'negative reps accepted' using errcode='XX000';exception when raise_exception then null;end;
 begin perform public.fc1test_client_save_set(k,'33333333-3333-4333-8333-333333333332','55555555-5555-4555-8555-000000000001',1,'{"reps":8,"load":0,"rpe":9}');raise exception 'unprescribed field accepted' using errcode='XX000';exception when raise_exception then null;end;
 result:=public.fc1test_client_save_set(k,'33333333-3333-4333-8333-333333333332','55555555-5555-4555-8555-000000000001',1,'{"reps":8,"load":0}');
 if result->'values'->>'reps'<>'8' then raise exception 'bad save';end if;
 result:=public.fc1test_client_save_set(k,'33333333-3333-4333-8333-333333333332','55555555-5555-4555-8555-000000000001',1,'{"reps":9,"load":2.5}');
 if result->'values'->>'load'<>'2.5' then raise exception 'bad update';end if;
 rows:=public.fc1test_client_get(k);
 if (select count(*) from jsonb_array_elements(rows) r cross join lateral jsonb_array_elements(r->'logs') l)<>1 then raise exception 'duplicates';end if;
 perform public.fc1test_client_save_set(k,'33333333-3333-4333-8333-333333333333','55555555-5555-4555-8555-000000000004',1,'{"seconds":10.5,"rpe":7.5}');
 begin perform public.fc1test_client_complete(k,'22222222-2222-4222-8222-222222222223','{}');raise exception 'cross completion allowed' using errcode='XX000';exception when insufficient_privilege then null;end;
end $$;
reset role;
set local role authenticated;
do $$ begin
 perform set_config('request.jwt.claim.sub',current_setting('fc1.test.pt'),true);
 if not exists(select 1 from jsonb_array_elements(public.fc1test_pt_get()) r cross join lateral jsonb_array_elements(r->'logs') l where l->'values'->>'reps'='9') then raise exception 'PT read logs';end if;
 begin perform public.fc1test_pt_save_plan('33333333-3333-4333-8333-333333333332','[{"id":"55555555-5555-4555-8555-000000000001","library_id":"44444444-4444-4444-8444-000000000001","name":"Pull-Ups","sets":3,"target":"8 reps","rest":60,"note":"","fields":["reps","load"]},{"id":"55555555-5555-4555-8555-000000000002","library_id":"44444444-4444-4444-8444-000000000002","name":"Push-Ups","sets":3,"target":"12 reps","rest":60,"note":"","fields":["reps"]}]'::jsonb);raise exception 'edited logged plan' using errcode='XX000';exception when raise_exception then null;end;
 perform set_config('fc1.test.new',public.fc1test_pt_issue_key('11111111-1111-4111-8111-111111111111'),true);
end $$;
reset role;
set local role anon;
do $$ declare k text:=current_setting('fc1.test.new'); rows jsonb; begin
 begin perform public.fc1test_client_get(current_setting('fc1.test.key'));raise exception 'old key accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 perform public.fc1test_client_complete(k,'22222222-2222-4222-8222-222222222222','{"effort":7,"discomfort":false}');
 rows:=public.fc1test_client_get(k);if exists(select 1 from jsonb_array_elements(rows) r where r->>'status'<>'done' or r->'completion' is null) then raise exception 'completion absent';end if;
 begin perform public.fc1test_client_save_set(k,'33333333-3333-4333-8333-333333333332','55555555-5555-4555-8555-000000000001',1,'{"reps":8,"load":0}');raise exception 'completed write allowed' using errcode='XX000';exception when insufficient_privilege then null;end;
end $$;
reset role;
set local role authenticated;
do $$ begin
 perform set_config('request.jwt.claim.sub',current_setting('fc1.test.pt'),true);
 perform public.fc1test_pt_reset_demo();
 if exists(select 1 from jsonb_array_elements(public.fc1test_pt_get()) r where r->>'workout_id'='22222222-2222-4222-8222-222222222222' and (r->>'status'<>'sent' or jsonb_array_length(r->'logs')<>0)) then raise exception 'reset failed';end if;
end $$;
reset role;
rollback;
select 'PASS' as status,(select count(*) from fc1_test_private.set_logs) as persistent_test_logs,(select count(*) from fc1_test_private.client_keys) as persistent_keys,(select count(*) from fc1_test_private.completions) as persistent_completions;
```

## Pré-visualização

`registo-supabase-teste.html` utiliza autenticação PT existente (sessão separada), API anon pública e apenas RPC `fc1test_*`. O cliente recebe uma chave aleatória no fragmento do link; a emissão invalida a chave de teste anterior. Áreas fora do registo individual e conclusão continuam simuladas; nenhum dado real é carregado.
