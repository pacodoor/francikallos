# Update 01 — Candidato de integração (não publicar)

Base: main `25e740b08c4fd19e6952938199a6686a34400e39`. Interface validada previamente em registo-supabase-teste.html; o index deste branch usa `FC1_RELEASE_ENABLED=false`. A migração `docs/update01-release-candidate.sql` não foi aplicada. Não promover ou ligar o interruptor sem validação integral e autorização.

## Resultado técnico

- Fonte actualizada, mantendo o texto, GIFs, timers, scores, feedback, notificações e historial existentes.
- Novos registos ficam em tabelas privadas, com RLS, chaves de acesso individuais aleatórias de 256 bits (hash na BD, fragmento no link) e PT allowlist. O token antigo não autoriza estes registos. O cliente continua sem criar conta.
- O PT gera o link seguro no modal de partilha. A emissão substitui exclusivamente a chave segura anterior; links antigos continuam a servir o modo simples. Gerar link antes de configurar uma prescrição. A conclusão de um treino estruturado exige chave segura e insere no mesmo histórico usado pelas notificações. Protecção contra mudar associação, apagar histórico inadvertidamente e reabrir a prescrição após concluir.
- As cópias/modelos mantêm o treino em texto, mas ainda não transportam a prescrição de séries. Quando existe prescrição, as ações de cópia apresentam aviso. Implementar cópia apenas da prescrição (sem transportar resultados) antes de promover a funcionalidade.
- A validação SQL em transação isolada com dados fictícios passou; rollback deixou zero schemas de validação persistentes. Foram testados: chave inválida, acesso transversal, PT não autorizado, RLS de escrita legado, guarda de conclusão simples/estruturada, edição sem duplicar, conclusão segura idempotente, bloqueio após treino, associação imutável, conservação do histórico, rotação e bloqueio após tentativa de reabrir. Teste JS simulado: flag desligada (zero RPC novos), modo simples, guarda legado, renderização cliente/PT, dados concluídos read-only e rota de conclusão. Sintaxe JS verificada. Não foi realizado teste real fim-a-fim deste candidato no navegador.

## Bloqueio de lançamento: segurança dos dados legados

A inspecção em 20/12/2026 revelou políticas públicas de leitura sem filtro nos clientes, treinos, blocos, conclusões e scores, e políticas de inserção abertas para conclusões/scores. O token legado não pode ser tratado como credencial nova confidencial. Nenhum dado pessoal foi extraído. A documentação Supabase recomenda permissões mínimas e RLS baseada na autorização, e não apenas na role: https://supabase.com/docs/guides/api/securing-your-api.

Antes de aplicar em produção: (1) inventariar todas as rotas cliente (treinos, biblioteca, score, conclusão, recap, última entrada e notificações); (2) substituir leituras/escritas sensíveis por endpoints escopados à chave segura e autorizar apenas o PT nas rotas administrativas; (3) preparar e validar a reemissão dos links, sem login para os clientes; (4) ao mudar, revogar acesso anónimo amplo a dados pessoais e desactivar credenciais antigas potencialmente expostas; (5) garantir compatibilidade com onboarding Tally e históricos e concluir cópia de prescrições; (6) regressão desktop/mobile sobre dados sintéticos e plano de rollback; (7) pedir autorização ao Francisco para publicação e distribuição de links. Não executar migração ou enviar links automaticamente.

## Teste SQL executado (só schemas sintéticos, tudo rollback)

```sql
begin;
create schema fc1_validation_src;
grant usage on schema fc1_validation_src to anon,authenticated;
create table fc1_validation_src.clients(id uuid primary key,is_active boolean not null default true);
create table fc1_validation_src.workouts(id uuid primary key,client_id uuid references fc1_validation_src.clients on delete cascade,status text);
create table fc1_validation_src.blocks(id uuid primary key,workout_id uuid references fc1_validation_src.workouts on delete cascade);
create table fc1_validation_src.completions(id uuid primary key default gen_random_uuid(),workout_id uuid references fc1_validation_src.workouts on delete cascade,completed_at timestamptz default now(),difficulty text,effort smallint,discomfort boolean,movement_difficulty boolean not null default false,feedback_comment text);
create table fc1_validation_src.scores(id uuid primary key);
create table fc1_validation_src.workout_templates(owner_id uuid);
insert into fc1_validation_src.workout_templates select distinct owner_id from public.workout_templates where owner_id in(select id from auth.users);
insert into fc1_validation_src.clients values('11111111-1111-4111-8111-111111111111',true),('11111111-1111-4111-8111-111111111112',true);
insert into fc1_validation_src.workouts values('22222222-2222-4222-8222-222222222221','11111111-1111-4111-8111-111111111111','sent'),('22222222-2222-4222-8222-222222222222','11111111-1111-4111-8111-111111111112','sent'),('22222222-2222-4222-8222-222222222223','11111111-1111-4111-8111-111111111111','sent');
insert into fc1_validation_src.blocks values('33333333-3333-4333-8333-333333333331','22222222-2222-4222-8222-222222222221'),('33333333-3333-4333-8333-333333333332','22222222-2222-4222-8222-222222222222');
alter table fc1_validation_src.clients enable row level security;
grant select on fc1_validation_src.clients to anon;
grant select,insert,update,delete on fc1_validation_src.clients to authenticated;
create policy legacy_authenticated on fc1_validation_src.clients for all to authenticated using(true) with check(true);
create policy legacy_read on fc1_validation_src.clients for select to public using(true);
alter table fc1_validation_src.workouts enable row level security;
grant select on fc1_validation_src.workouts to anon;
grant select,insert,update,delete on fc1_validation_src.workouts to authenticated;
create policy legacy_authenticated on fc1_validation_src.workouts for all to authenticated using(true) with check(true);
create policy legacy_read on fc1_validation_src.workouts for select to public using(true);
alter table fc1_validation_src.blocks enable row level security;
grant select on fc1_validation_src.blocks to anon;
grant select,insert,update,delete on fc1_validation_src.blocks to authenticated;
create policy legacy_authenticated on fc1_validation_src.blocks for all to authenticated using(true) with check(true);
create policy legacy_read on fc1_validation_src.blocks for select to public using(true);
alter table fc1_validation_src.completions enable row level security;
grant select on fc1_validation_src.completions to anon;
grant select,insert,update,delete on fc1_validation_src.completions to authenticated;
create policy legacy_authenticated on fc1_validation_src.completions for all to authenticated using(true) with check(true);
create policy legacy_read on fc1_validation_src.completions for select to public using(true);
alter table fc1_validation_src.scores enable row level security;
grant select on fc1_validation_src.scores to anon;
grant select,insert,update,delete on fc1_validation_src.scores to authenticated;
create policy legacy_authenticated on fc1_validation_src.scores for all to authenticated using(true) with check(true);
create policy legacy_read on fc1_validation_src.scores for select to public using(true);
grant insert on fc1_validation_src.completions to anon;
create policy legacy_insert on fc1_validation_src.completions for insert to public with check(true);

create schema fc1_validation_private;
revoke all on schema fc1_validation_private from public, anon, authenticated;
grant usage on schema fc1_validation_private to anon, authenticated;
create table if not exists fc1_validation_private.pt_accounts(
  user_id uuid primary key references auth.users(id) on delete cascade
);
create table if not exists fc1_validation_private.client_keys(
  client_id uuid primary key references fc1_validation_src.clients(id) on delete cascade,
  key_hash bytea not null unique,
  issued_at timestamptz not null default now(),
  revoked_at timestamptz
);
create table if not exists fc1_validation_private.plans(
  block_id uuid primary key references fc1_validation_src.blocks(id) on delete restrict,
  workout_id uuid not null references fc1_validation_src.workouts(id) on delete restrict,
  client_id uuid not null references fc1_validation_src.clients(id) on delete restrict,
  locked_at timestamptz,
  plan jsonb not null check(jsonb_typeof(plan)='array'),
  updated_at timestamptz not null default now()
);
create table if not exists fc1_validation_private.set_logs(
  block_id uuid not null references fc1_validation_private.plans(block_id) on delete restrict,
  exercise_id uuid not null,
  set_no integer not null check(set_no between 1 and 50),
  vals jsonb not null check(jsonb_typeof(vals)='object'),
  recorded_at timestamptz not null default now(),
  primary key(block_id,exercise_id,set_no)
);
alter table fc1_validation_private.pt_accounts enable row level security;
alter table fc1_validation_private.client_keys enable row level security;
alter table fc1_validation_private.plans enable row level security;
alter table fc1_validation_private.set_logs enable row level security;
revoke all on all tables in schema fc1_validation_private from public, anon, authenticated;

-- Single-PT app: only a manually provisioned, verified auth.users.id is authorized.
-- No automatic PT enrollment and no user-editable metadata authorization.
create or replace function fc1_validation_private.require_pt() returns void
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not exists(select 1 from fc1_validation_private.pt_accounts p where p.user_id=auth.uid()) then
    raise exception 'Acesso reservado ao PT.' using errcode='42501';
  end if;
end $$;

create or replace function fc1_validation_private.key_client(p_key text) returns uuid
language plpgsql security definer set search_path='' as $$
declare c uuid;
begin
  if p_key is null or p_key !~ '^[0-9a-f]{64}$' then
    raise exception 'Acesso inválido.' using errcode='42501';
  end if;
  select k.client_id into c from fc1_validation_private.client_keys k
  join fc1_validation_src.clients x on x.id=k.client_id
  where k.key_hash=extensions.digest(p_key,'sha256') and k.revoked_at is null and x.is_active=true for share of k,x;
  if c is null then raise exception 'Acesso inválido.' using errcode='42501';end if;
  return c;
end $$;

create or replace function fc1_validation_private.validate_plan(p_plan jsonb) returns void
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

create or replace function fc1_validation_private.validate_values(e jsonb,p_vals jsonb) returns void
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

create or replace function fc1_validation_private.row_json(p_block uuid) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object('block_id',p.block_id,'workout_id',p.workout_id,'locked_at',p.locked_at,'plan',p.plan,'logs',
 coalesce((select jsonb_agg(jsonb_build_object('exercise_id',l.exercise_id,'set_no',l.set_no,'values',l.vals,'recorded_at',l.recorded_at) order by l.exercise_id,l.set_no)
 from fc1_validation_private.set_logs l where l.block_id=p.block_id),'[]'::jsonb))
 from fc1_validation_private.plans p where p.block_id=p_block
$$;

create or replace function fc1_validation_private.pt_get() returns jsonb
language plpgsql security definer set search_path='' as $$
begin perform fc1_validation_private.require_pt();
 return coalesce((select jsonb_agg(fc1_validation_private.row_json(p.block_id)) from fc1_validation_private.plans p),'[]'::jsonb);
end $$;

create or replace function fc1_validation_private.pt_issue_key(p_client uuid) returns text
language plpgsql security definer set search_path='' as $$
declare secret text;
begin
 perform fc1_validation_private.require_pt();
 if not exists(select 1 from fc1_validation_src.clients c where c.id=p_client and c.is_active=true) then raise exception 'Cliente indisponível.';end if;
 secret:=encode(extensions.gen_random_bytes(32),'hex');
 insert into fc1_validation_private.client_keys(client_id,key_hash,issued_at,revoked_at)
 values(p_client,extensions.digest(secret,'sha256'),now(),null)
 on conflict(client_id) do update set key_hash=excluded.key_hash,issued_at=excluded.issued_at,revoked_at=null;
 return secret;
end $$;

create or replace function fc1_validation_private.pt_save_plan(p_block uuid,p_plan jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare wid uuid; cid uuid; wstatus text; old_client uuid; old_workout uuid; locked timestamptz;
begin
 perform fc1_validation_private.require_pt();perform fc1_validation_private.validate_plan(p_plan);
 select b.workout_id into wid from fc1_validation_src.blocks b where b.id=p_block for update;
 if wid is null then raise exception 'Bloco indisponível.';end if;
 select w.status,w.client_id into wstatus,cid from fc1_validation_src.workouts w where w.id=wid for update;
 if wstatus is null or wstatus='done' or exists(select 1 from fc1_validation_src.completions c where c.workout_id=wid) then raise exception 'Prescrição protegida.';end if;
 select p.client_id,p.workout_id,p.locked_at into old_client,old_workout,locked from fc1_validation_private.plans p where p.block_id=p_block for update;
 if locked is not null or exists(select 1 from fc1_validation_private.set_logs l where l.block_id=p_block) then raise exception 'Prescrição protegida.';end if;
 if old_client is not null and (old_client is distinct from cid or old_workout is distinct from wid) then raise exception 'Associação do bloco protegida.';end if;
 if jsonb_array_length(p_plan)=0 then
  delete from fc1_validation_private.plans where block_id=p_block;
  return jsonb_build_object('block_id',p_block,'workout_id',wid,'plan','[]'::jsonb,'logs','[]'::jsonb);
 end if;
 if cid is null or not exists(select 1 from fc1_validation_private.client_keys k join fc1_validation_src.clients c on c.id=k.client_id where k.client_id=cid and k.revoked_at is null and c.is_active) then
  raise exception 'Gera primeiro o link seguro do cliente.';
 end if;
 insert into fc1_validation_private.plans(block_id,workout_id,client_id,plan) values(p_block,wid,cid,p_plan)
 on conflict(block_id) do update set plan=excluded.plan,updated_at=now();
 return fc1_validation_private.row_json(p_block);
end $$;

create or replace function fc1_validation_private.client_get(p_key text,p_client uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare cid uuid;
begin
 cid:=fc1_validation_private.key_client(p_key);
 if cid is distinct from p_client then raise exception 'Acesso inválido.' using errcode='42501';end if;
 return coalesce((select jsonb_agg(fc1_validation_private.row_json(p.block_id)) from fc1_validation_private.plans p
 join fc1_validation_src.blocks b on b.id=p.block_id join fc1_validation_src.workouts w on w.id=b.workout_id
 where p.client_id=cid and p.workout_id=w.id and w.client_id=cid and w.status in ('sent','done')),'[]'::jsonb);
end $$;

create or replace function fc1_validation_private.client_save_set(p_key text,p_client uuid,p_block uuid,p_exercise uuid,p_set integer,p_values jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare cid uuid; wid uuid; wstatus text; prescription jsonb; e jsonb; result jsonb;
begin
 cid:=fc1_validation_private.key_client(p_key);
 if cid is distinct from p_client then raise exception 'Acesso inválido.' using errcode='42501';end if;
 select b.workout_id into wid from fc1_validation_src.blocks b join fc1_validation_src.workouts w on w.id=b.workout_id
 where b.id=p_block and w.client_id=cid for update of b;
 if wid is null then raise exception 'Treino indisponível.' using errcode='42501';end if;
 select w.status into wstatus from fc1_validation_src.workouts w where w.id=wid for update;
 if wstatus is distinct from 'sent' or exists(select 1 from fc1_validation_src.completions c where c.workout_id=wid) then raise exception 'Treino indisponível.' using errcode='42501';end if;
 select p.plan into prescription from fc1_validation_private.plans p where p.block_id=p_block and p.workout_id=wid and p.client_id=cid and p.locked_at is null for update;
 select value into e from jsonb_array_elements(prescription) where value->>'id'=p_exercise::text;
 if e is null or p_set is null or p_set not between 1 and (e->>'sets')::integer then raise exception 'Série inválida.';end if;
 perform fc1_validation_private.validate_values(e,p_values);
 insert into fc1_validation_private.set_logs(block_id,exercise_id,set_no,vals)
 values(p_block,p_exercise,p_set,p_values)
 on conflict(block_id,exercise_id,set_no) do update set vals=excluded.vals,recorded_at=now()
 returning jsonb_build_object('exercise_id',exercise_id,'set_no',set_no,'values',vals,'recorded_at',recorded_at) into result;
 return result;
end $$;

-- The exposed functions are INVOKER wrappers; privileged code is private.
create or replace function fc1_validation_src.fc1validation_pt_get() returns jsonb language sql security invoker set search_path='' as $$select fc1_validation_private.pt_get()$$;
create or replace function fc1_validation_src.fc1validation_pt_issue_key(p_client uuid) returns text language sql security invoker set search_path='' as $$select fc1_validation_private.pt_issue_key(p_client)$$;
create or replace function fc1_validation_src.fc1validation_pt_save_plan(p_block uuid,p_plan jsonb) returns jsonb language sql security invoker set search_path='' as $$select fc1_validation_private.pt_save_plan(p_block,p_plan)$$;
create or replace function fc1_validation_src.fc1validation_client_get(p_key text,p_client uuid) returns jsonb language sql security invoker set search_path='' as $$select fc1_validation_private.client_get(p_key,p_client)$$;
create or replace function fc1_validation_src.fc1validation_client_save_set(p_key text,p_client uuid,p_block uuid,p_exercise uuid,p_set integer,p_values jsonb) returns jsonb language sql security invoker set search_path='' as $$select fc1_validation_private.client_save_set(p_key,p_client,p_block,p_exercise,p_set,p_values)$$;

revoke all on all functions in schema fc1_validation_private from public,anon,authenticated;
revoke all on function fc1_validation_src.fc1validation_pt_get(),fc1_validation_src.fc1validation_pt_issue_key(uuid),fc1_validation_src.fc1validation_pt_save_plan(uuid,jsonb),fc1_validation_src.fc1validation_client_get(text,uuid),fc1_validation_src.fc1validation_client_save_set(text,uuid,uuid,uuid,integer,jsonb) from public,anon,authenticated;
grant execute on function fc1_validation_private.pt_get(),fc1_validation_private.pt_issue_key(uuid),fc1_validation_private.pt_save_plan(uuid,jsonb),fc1_validation_src.fc1validation_pt_get(),fc1_validation_src.fc1validation_pt_issue_key(uuid),fc1_validation_src.fc1validation_pt_save_plan(uuid,jsonb) to authenticated;
grant execute on function fc1_validation_private.client_get(text,uuid),fc1_validation_private.client_save_set(text,uuid,uuid,uuid,integer,jsonb),fc1_validation_src.fc1validation_client_get(text,uuid),fc1_validation_src.fc1validation_client_save_set(text,uuid,uuid,uuid,integer,jsonb) to anon;

-- Plan ownership is frozen at first prescription; client_id and workout_id never derive authorization
-- solely from mutable legacy rows. Any reparented block fails closed.
create function fc1_validation_private.is_pt() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(select 1 from fc1_validation_private.pt_accounts where user_id=auth.uid())
$$;
-- Completion can be inserted directly by an old link only for an unstructured workout.
-- Acquire the workout lock so concurrent plan activation and legacy completion serialize.
create function fc1_validation_private.legacy_completion_allowed(p_workout uuid) returns boolean language plpgsql security definer set search_path='' as $$
begin
 perform 1 from fc1_validation_src.workouts where id=p_workout for update;
 if not found then return false;end if;
 return not exists(select 1 from fc1_validation_private.plans where workout_id=p_workout);
end $$;
create function fc1_validation_src.fc1validation_legacy_completion_allowed(p_workout uuid) returns boolean language sql security invoker set search_path='' as $$select fc1_validation_private.legacy_completion_allowed(p_workout)$$;
-- Existing completion row is written so PT notification and historical views stay intact.
create function fc1_validation_private.client_complete(p_key text,p_client uuid,p_workout uuid,p_feedback jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare cid uuid; st text; effort integer; inserted uuid;
begin
 cid:=fc1_validation_private.key_client(p_key);
 if cid is distinct from p_client then raise exception 'Acesso inválido.' using errcode='42501';end if;
 select w.status into st from fc1_validation_src.workouts w where w.id=p_workout and w.client_id=cid for update;
 if st is null then raise exception 'Treino indisponível.' using errcode='42501';end if;
 if exists(select 1 from fc1_validation_src.completions c where c.workout_id=p_workout) or st='done' then return jsonb_build_object('already_done',true);end if;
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
 insert into fc1_validation_src.completions(workout_id,difficulty,effort,discomfort,movement_difficulty,feedback_comment)
 values(p_workout,p_feedback->>'difficulty',effort,(p_feedback->>'discomfort')::boolean,(p_feedback->>'movement_difficulty')::boolean,p_feedback->>'feedback_comment') returning id into inserted;
 update fc1_validation_src.workouts set status='done' where id=p_workout;
 return jsonb_build_object('already_done',false,'id',inserted);
end $$;
create function fc1_validation_src.fc1validation_client_complete(p_key text,p_client uuid,p_workout uuid,p_feedback jsonb) returns jsonb language sql security invoker set search_path='' as $$select fc1_validation_private.client_complete(p_key,p_client,p_workout,p_feedback)$$;
-- Completion is irreversible for the structured prescription even if old completion rows
-- are later removed (e.g. legacy PT reopening). No history is deleted or overwritten.
create function fc1_validation_private.lock_completed() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_table_name='completions' then
  update fc1_validation_private.plans set locked_at=coalesce(locked_at,now()) where workout_id=new.workout_id;
 elsif new.status='done' then
  update fc1_validation_private.plans set locked_at=coalesce(locked_at,now()) where workout_id=new.id;
 end if;
 return new;
end $$;
create trigger fc1_lock_after_completion after insert on fc1_validation_src.completions for each row execute function fc1_validation_private.lock_completed();
create trigger fc1_lock_after_workout_done after update of status on fc1_validation_src.workouts for each row when (new.status='done') execute function fc1_validation_private.lock_completed();
-- Reject identity changes of legacy entities which have structured prescriptions.
create function fc1_validation_private.protect_identity() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_table_name='blocks' then
  if new.workout_id is distinct from old.workout_id and exists(select 1 from fc1_validation_private.plans where block_id=old.id) then raise exception 'Associação de bloco protegida.';end if;
 elsif new.client_id is distinct from old.client_id and exists(select 1 from fc1_validation_private.plans where workout_id=old.id) then raise exception 'Associação de treino protegida.';end if;
 return new;
end $$;
create trigger fc1_blocks_identity before update of workout_id on fc1_validation_src.blocks for each row execute function fc1_validation_private.protect_identity();
create trigger fc1_workouts_identity before update of client_id on fc1_validation_src.workouts for each row execute function fc1_validation_private.protect_identity();
revoke all on function fc1_validation_private.is_pt(),fc1_validation_private.legacy_completion_allowed(uuid),fc1_validation_src.fc1validation_legacy_completion_allowed(uuid),fc1_validation_private.client_complete(text,uuid,uuid,jsonb),fc1_validation_src.fc1validation_client_complete(text,uuid,uuid,jsonb),fc1_validation_private.lock_completed(),fc1_validation_private.protect_identity() from public,anon,authenticated;
grant execute on function fc1_validation_private.is_pt() to authenticated;
grant execute on function fc1_validation_private.legacy_completion_allowed(uuid),fc1_validation_src.fc1validation_legacy_completion_allowed(uuid),fc1_validation_private.client_complete(text,uuid,uuid,jsonb),fc1_validation_src.fc1validation_client_complete(text,uuid,uuid,jsonb) to anon;
-- Keep the existing anonymous simple-workout flow. Other authenticated users are
-- not trainers: restrict the existing broad authenticated policies on core entities.
create policy fc1_auth_pt_clients on fc1_validation_src.clients as restrictive for all to authenticated using(fc1_validation_private.is_pt()) with check(fc1_validation_private.is_pt());
create policy fc1_auth_pt_workouts on fc1_validation_src.workouts as restrictive for all to authenticated using(fc1_validation_private.is_pt()) with check(fc1_validation_private.is_pt());
create policy fc1_auth_pt_blocks on fc1_validation_src.blocks as restrictive for all to authenticated using(fc1_validation_private.is_pt()) with check(fc1_validation_private.is_pt());
create policy fc1_auth_pt_completions on fc1_validation_src.completions as restrictive for all to authenticated using(fc1_validation_private.is_pt()) with check(fc1_validation_private.is_pt());
create policy fc1_auth_pt_scores on fc1_validation_src.scores as restrictive for all to authenticated using(fc1_validation_private.is_pt()) with check(fc1_validation_private.is_pt());
create policy fc1_legacy_insert_guard on fc1_validation_src.completions as restrictive for insert to anon with check(fc1_validation_private.legacy_completion_allowed(workout_id));
-- Existing single-account owner is matched to the actual Auth account. Abort on ambiguity.
insert into fc1_validation_private.pt_accounts(user_id) select u.id from auth.users u where u.id in(select distinct owner_id from fc1_validation_src.workout_templates);
do $$ begin if (select count(*) from fc1_validation_private.pt_accounts)<>1 then raise exception 'PT não confirmado.';end if;end $$;
-- No client credentials generated in migration. Issue only on explicit PT action.

do $$ begin perform set_config('request.jwt.claim.sub',(select user_id::text from fc1_validation_private.pt_accounts),true);perform set_config('fc1.test.pt',(select user_id::text from fc1_validation_private.pt_accounts),true);end $$;
set local role authenticated;
do $$ declare k text; begin
 begin perform fc1_validation_src.fc1validation_pt_save_plan('33333333-3333-4333-8333-333333333331','[{"id":"55555555-5555-4555-8555-000000000001","name":"Pull-Ups","sets":3,"target":"8 reps","note":"","rest":60,"fields":["reps","load"]}]');raise exception 'allowed plan without key' using errcode='XX000';exception when raise_exception then null;end;
 k:=fc1_validation_src.fc1validation_pt_issue_key('11111111-1111-4111-8111-111111111111');perform set_config('fc1.test.key',k,true);
 perform fc1_validation_src.fc1validation_pt_issue_key('11111111-1111-4111-8111-111111111112');
 perform fc1_validation_src.fc1validation_pt_save_plan('33333333-3333-4333-8333-333333333331','[{"id":"55555555-5555-4555-8555-000000000001","name":"Pull-Ups","sets":3,"target":"8 reps","note":"","rest":60,"fields":["reps","load"]}]');
 perform fc1_validation_src.fc1validation_pt_save_plan('33333333-3333-4333-8333-333333333332','[{"id":"55555555-5555-4555-8555-000000000001","name":"Pull-Ups","sets":3,"target":"8 reps","note":"","rest":60,"fields":["reps","load"]}]');
 if jsonb_array_length(fc1_validation_src.fc1validation_pt_get())<>2 then raise exception 'missing plans';end if;
 perform set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
 begin perform fc1_validation_src.fc1validation_pt_get();raise exception 'non-PT access' using errcode='XX000';exception when insufficient_privilege then null;end;
 update fc1_validation_src.workouts set status='done' where id='22222222-2222-4222-8222-222222222221';if found then raise exception 'non-PT write';end if;
end $$;
reset role;
set local role anon;
do $$ declare k text:=current_setting('fc1.test.key'); j jsonb;begin
 begin perform 1 from fc1_validation_private.plans;raise exception 'direct read' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform fc1_validation_src.fc1validation_client_get('legacy','11111111-1111-4111-8111-111111111111');raise exception 'legacy secret accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform fc1_validation_src.fc1validation_client_get(k,'11111111-1111-4111-8111-111111111112');raise exception 'wrong client accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 j:=fc1_validation_src.fc1validation_client_get(k,'11111111-1111-4111-8111-111111111111');if jsonb_array_length(j)<>1 or j->0->>'block_id'<>'33333333-3333-4333-8333-333333333331' then raise exception 'cross read';end if;
 begin perform fc1_validation_src.fc1validation_client_save_set(k,'11111111-1111-4111-8111-111111111111','33333333-3333-4333-8333-333333333332','55555555-5555-4555-8555-000000000001',1,'{"reps":8,"load":0}');raise exception 'cross write' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin insert into fc1_validation_src.completions(workout_id) values('22222222-2222-4222-8222-222222222221');raise exception 'old link completed structured' using errcode='XX000';exception when insufficient_privilege then null;end;
 insert into fc1_validation_src.completions(workout_id) values('22222222-2222-4222-8222-222222222223');
 j:=fc1_validation_src.fc1validation_client_save_set(k,'11111111-1111-4111-8111-111111111111','33333333-3333-4333-8333-333333333331','55555555-5555-4555-8555-000000000001',1,'{"reps":8,"load":0}');
 if j->'values'->>'reps'<>'8' then raise exception 'save';end if;
 j:=fc1_validation_src.fc1validation_client_save_set(k,'11111111-1111-4111-8111-111111111111','33333333-3333-4333-8333-333333333331','55555555-5555-4555-8555-000000000001',1,'{"reps":9,"load":2.5}');
 if j->'values'->>'reps'<>'9' then raise exception 'edit';end if;
 begin perform fc1_validation_src.fc1validation_client_complete(k,'11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','{"difficulty":"adequate","effort":7,"discomfort":false,"movement_difficulty":false,"feedback_comment":null}');raise exception 'cross complete' using errcode='XX000';exception when insufficient_privilege then null;end;
 j:=fc1_validation_src.fc1validation_client_complete(k,'11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222221','{"difficulty":"adequate","effort":7,"discomfort":false,"movement_difficulty":false,"feedback_comment":null}');if j->>'already_done'<>'false' then raise exception 'secure complete';end if;
 j:=fc1_validation_src.fc1validation_client_complete(k,'11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222221','{"difficulty":"adequate","effort":7,"discomfort":false,"movement_difficulty":false,"feedback_comment":null}');if j->>'already_done'<>'true' then raise exception 'repeat completion';end if;
 begin perform fc1_validation_src.fc1validation_client_save_set(k,'11111111-1111-4111-8111-111111111111','33333333-3333-4333-8333-333333333331','55555555-5555-4555-8555-000000000001',1,'{"reps":9,"load":0}');raise exception 'completed write' using errcode='XX000';exception when insufficient_privilege then null;end;
end $$;
reset role;
set local role authenticated;
do $$ declare j jsonb;begin
 perform set_config('request.jwt.claim.sub',current_setting('fc1.test.pt'),true);
 j:=fc1_validation_src.fc1validation_pt_get();if not exists(select 1 from jsonb_array_elements(j) x where x->>'block_id'='33333333-3333-4333-8333-333333333331' and x->>'locked_at' is not null and jsonb_array_length(x->'logs')=1) then raise exception 'lock or logs missing';end if;
 begin delete from fc1_validation_src.blocks where id='33333333-3333-4333-8333-333333333331';raise exception 'history deleted' using errcode='XX000';exception when foreign_key_violation then null;end;
 begin update fc1_validation_src.workouts set client_id='11111111-1111-4111-8111-111111111112' where id='22222222-2222-4222-8222-222222222221';raise exception 'reassigned' using errcode='XX000';exception when raise_exception then null;end;
 delete from fc1_validation_src.completions where workout_id='22222222-2222-4222-8222-222222222221';
 update fc1_validation_src.workouts set status='sent' where id='22222222-2222-4222-8222-222222222221';
 begin perform fc1_validation_src.fc1validation_pt_save_plan('33333333-3333-4333-8333-333333333331','[{"id":"55555555-5555-4555-8555-000000000001","name":"Pull-Ups","sets":3,"target":"8 reps","note":"","rest":60,"fields":["reps","load"]}]');raise exception 'reopened prescription allowed' using errcode='XX000';exception when raise_exception then null;end;
 perform set_config('fc1.test.new',fc1_validation_src.fc1validation_pt_issue_key('11111111-1111-4111-8111-111111111111'),true);
end $$;
reset role;
set local role anon;
do $$ begin
 begin perform fc1_validation_src.fc1validation_client_get(current_setting('fc1.test.key'),'11111111-1111-4111-8111-111111111111');raise exception 'old key valid' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform fc1_validation_src.fc1validation_client_save_set(current_setting('fc1.test.new'),'11111111-1111-4111-8111-111111111111','33333333-3333-4333-8333-333333333331','55555555-5555-4555-8555-000000000001',1,'{"reps":8,"load":0}');raise exception 'reopened write' using errcode='XX000';exception when raise_exception then null;end;
end $$;
reset role;
rollback;
select 'PASS' as status, (select count(*) from pg_namespace where nspname in ('fc1_validation_src','fc1_validation_private','fc1_private')) as validation_schemas_persisted;
```
