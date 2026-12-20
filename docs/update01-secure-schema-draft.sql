-- DESIGN CANDIDATE ONLY — do not apply to production or auto-run.
-- Francikallos update 01. Private tables, per-client capability, PT allowlist.
-- Needs isolated PostgreSQL/Supabase execution and negative authorization tests.
-- The old client token is intentionally NOT accepted by these APIs.
begin;
create schema if not exists fc1_private;
revoke all on schema fc1_private from public, anon, authenticated;
grant usage on schema fc1_private to anon, authenticated;
create table if not exists fc1_private.pt_accounts(
  user_id uuid primary key references auth.users(id) on delete cascade
);
create table if not exists fc1_private.client_keys(
  client_id uuid primary key references public.clients(id) on delete cascade,
  key_hash bytea not null unique,
  issued_at timestamptz not null default now(),
  revoked_at timestamptz
);
create table if not exists fc1_private.plans(
  block_id uuid primary key references public.blocks(id) on delete cascade,
  plan jsonb not null check(jsonb_typeof(plan)='array'),
  updated_at timestamptz not null default now()
);
create table if not exists fc1_private.set_logs(
  block_id uuid not null references fc1_private.plans(block_id) on delete cascade,
  exercise_id uuid not null,
  set_no integer not null check(set_no between 1 and 50),
  vals jsonb not null check(jsonb_typeof(vals)='object'),
  recorded_at timestamptz not null default now(),
  primary key(block_id,exercise_id,set_no)
);
alter table fc1_private.pt_accounts enable row level security;
alter table fc1_private.client_keys enable row level security;
alter table fc1_private.plans enable row level security;
alter table fc1_private.set_logs enable row level security;
revoke all on all tables in schema fc1_private from public, anon, authenticated;

-- Single-PT app: only a manually provisioned, verified auth.users.id is authorized.
-- No automatic PT enrollment and no user-editable metadata authorization.
create or replace function fc1_private.require_pt() returns void
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not exists(select 1 from fc1_private.pt_accounts p where p.user_id=auth.uid()) then
    raise exception 'Acesso reservado ao PT.' using errcode='42501';
  end if;
end $$;

create or replace function fc1_private.key_client(p_key text) returns uuid
language plpgsql security definer set search_path='' as $$
declare c uuid;
begin
  if p_key is null or p_key !~ '^[0-9a-f]{64}$' then
    raise exception 'Acesso inválido.' using errcode='42501';
  end if;
  select k.client_id into c from fc1_private.client_keys k
  join public.clients x on x.id=k.client_id
  where k.key_hash=extensions.digest(p_key,'sha256') and k.revoked_at is null and x.is_active=true;
  if c is null then raise exception 'Acesso inválido.' using errcode='42501';end if;
  return c;
end $$;

create or replace function fc1_private.validate_plan(p_plan jsonb) returns void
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

create or replace function fc1_private.validate_values(e jsonb,p_vals jsonb) returns void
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

create or replace function fc1_private.row_json(p_block uuid) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object('block_id',p.block_id,'workout_id',b.workout_id,'plan',p.plan,'logs',
 coalesce((select jsonb_agg(jsonb_build_object('exercise_id',l.exercise_id,'set_no',l.set_no,'values',l.vals,'recorded_at',l.recorded_at) order by l.exercise_id,l.set_no)
 from fc1_private.set_logs l where l.block_id=p.block_id),'[]'::jsonb))
 from fc1_private.plans p join public.blocks b on b.id=p.block_id where p.block_id=p_block
$$;

create or replace function fc1_private.pt_get() returns jsonb
language plpgsql security definer set search_path='' as $$
begin perform fc1_private.require_pt();
 return coalesce((select jsonb_agg(fc1_private.row_json(p.block_id)) from fc1_private.plans p),'[]'::jsonb);
end $$;

create or replace function fc1_private.pt_issue_key(p_client uuid) returns text
language plpgsql security definer set search_path='' as $$
declare secret text;
begin
 perform fc1_private.require_pt();
 if not exists(select 1 from public.clients c where c.id=p_client and c.is_active=true) then raise exception 'Cliente indisponível.';end if;
 secret:=encode(extensions.gen_random_bytes(32),'hex');
 insert into fc1_private.client_keys(client_id,key_hash,issued_at,revoked_at)
 values(p_client,extensions.digest(secret,'sha256'),now(),null)
 on conflict(client_id) do update set key_hash=excluded.key_hash,issued_at=excluded.issued_at,revoked_at=null;
 return secret;
end $$;

create or replace function fc1_private.pt_save_plan(p_block uuid,p_plan jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare wid uuid; wstatus text;
begin
 perform fc1_private.require_pt();perform fc1_private.validate_plan(p_plan);
 select b.workout_id into wid from public.blocks b where b.id=p_block for update;
 if wid is null then raise exception 'Bloco indisponível.';end if;
 select w.status into wstatus from public.workouts w where w.id=wid for update;
 if wstatus is null or wstatus='done' or exists(select 1 from public.completions c where c.workout_id=wid) then raise exception 'Prescrição protegida.';end if;
 perform 1 from fc1_private.plans p where p.block_id=p_block for update;
 if exists(select 1 from fc1_private.set_logs l where l.block_id=p_block) then raise exception 'Prescrição protegida.';end if;
 insert into fc1_private.plans(block_id,plan) values(p_block,p_plan)
 on conflict(block_id) do update set plan=excluded.plan,updated_at=now();
 return fc1_private.row_json(p_block);
end $$;

create or replace function fc1_private.client_get(p_key text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare cid uuid;
begin
 cid:=fc1_private.key_client(p_key);
 return coalesce((select jsonb_agg(fc1_private.row_json(p.block_id)) from fc1_private.plans p
 join public.blocks b on b.id=p.block_id join public.workouts w on w.id=b.workout_id
 where w.client_id=cid and w.status in ('sent','done')),'[]'::jsonb);
end $$;

create or replace function fc1_private.client_save_set(p_key text,p_block uuid,p_exercise uuid,p_set integer,p_values jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare cid uuid; wid uuid; wstatus text; prescription jsonb; e jsonb; result jsonb;
begin
 cid:=fc1_private.key_client(p_key);
 select b.workout_id into wid from public.blocks b join public.workouts w on w.id=b.workout_id
 where b.id=p_block and w.client_id=cid for update of b;
 if wid is null then raise exception 'Treino indisponível.' using errcode='42501';end if;
 select w.status into wstatus from public.workouts w where w.id=wid for update;
 if wstatus is distinct from 'sent' or exists(select 1 from public.completions c where c.workout_id=wid) then raise exception 'Treino indisponível.' using errcode='42501';end if;
 select p.plan into prescription from fc1_private.plans p where p.block_id=p_block for update;
 select value into e from jsonb_array_elements(prescription) where value->>'id'=p_exercise::text;
 if e is null or p_set is null or p_set not between 1 and (e->>'sets')::integer then raise exception 'Série inválida.';end if;
 perform fc1_private.validate_values(e,p_values);
 insert into fc1_private.set_logs(block_id,exercise_id,set_no,vals)
 values(p_block,p_exercise,p_set,p_values)
 on conflict(block_id,exercise_id,set_no) do update set vals=excluded.vals,recorded_at=now()
 returning jsonb_build_object('exercise_id',exercise_id,'set_no',set_no,'values',vals,'recorded_at',recorded_at) into result;
 return result;
end $$;

-- The exposed functions are INVOKER wrappers; privileged code is private.
create or replace function public.fc1_pt_get() returns jsonb language sql security invoker set search_path='' as $$select fc1_private.pt_get()$$;
create or replace function public.fc1_pt_issue_key(p_client uuid) returns text language sql security invoker set search_path='' as $$select fc1_private.pt_issue_key(p_client)$$;
create or replace function public.fc1_pt_save_plan(p_block uuid,p_plan jsonb) returns jsonb language sql security invoker set search_path='' as $$select fc1_private.pt_save_plan(p_block,p_plan)$$;
create or replace function public.fc1_client_get(p_key text) returns jsonb language sql security invoker set search_path='' as $$select fc1_private.client_get(p_key)$$;
create or replace function public.fc1_client_save_set(p_key text,p_block uuid,p_exercise uuid,p_set integer,p_values jsonb) returns jsonb language sql security invoker set search_path='' as $$select fc1_private.client_save_set(p_key,p_block,p_exercise,p_set,p_values)$$;

revoke all on all functions in schema fc1_private from public,anon,authenticated;
revoke all on function public.fc1_pt_get(),public.fc1_pt_issue_key(uuid),public.fc1_pt_save_plan(uuid,jsonb),public.fc1_client_get(text),public.fc1_client_save_set(text,uuid,uuid,integer,jsonb) from public,anon,authenticated;
grant execute on function fc1_private.pt_get(),fc1_private.pt_issue_key(uuid),fc1_private.pt_save_plan(uuid,jsonb),public.fc1_pt_get(),public.fc1_pt_issue_key(uuid),public.fc1_pt_save_plan(uuid,jsonb) to authenticated;
grant execute on function fc1_private.client_get(text),fc1_private.client_save_set(text,uuid,uuid,integer,jsonb),public.fc1_client_get(text),public.fc1_client_save_set(text,uuid,uuid,integer,jsonb) to anon;
-- No key generation or allowlist population during migration.
commit;
