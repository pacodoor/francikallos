-- Update 1 copy/edit extension. Candidate only; apply after base and stage1 extension, before activation.
begin;

-- A draft may be programmed before a secure link exists. It cannot be sent
-- with an individual prescription until the client's new key is issued.
create function fc1_private.require_key_on_send() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.status='sent' and old.status is distinct from 'sent'
    and exists(select 1 from fc1_private.plans p where p.workout_id=new.id)
    and not exists(select 1 from fc1_private.client_keys k join public.clients c on c.id=k.client_id
       where k.client_id=new.client_id and k.revoked_at is null and c.is_active) then
  raise exception 'Gera primeiro o link seguro do cliente para enviar este treino.';
 end if;
 return new;
end $$;
create trigger fc1_require_key_on_send before update of status on public.workouts
 for each row execute function fc1_private.require_key_on_send();

-- Only explicit prescription fields, never results, client identity, timestamps or completion state.
create function fc1_private.block_snapshot(p_block uuid) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object(
   'name',b.name,'duration',b.duration,'content',b.content,'video_url',b.video_url,
   'timer_type',coalesce(b.timer_type,'none'),'timer_duration',b.timer_duration,
   'timer_interval',b.timer_interval,'timer_work',b.timer_work,'timer_rest',b.timer_rest,'timer_rounds',b.timer_rounds,
   'has_score',coalesce(b.has_score,false),'score_label',b.score_label,'sort_order',coalesce(b.sort_order,0),
   'fc1_plan',coalesce((select p.plan from fc1_private.plans p where p.block_id=b.id and p.workout_id=b.workout_id),'[]'::jsonb))
 from public.blocks b where b.id=p_block
$$;
create function fc1_private.workout_snapshot(p_workout uuid) returns jsonb
language sql stable set search_path='' as $$
 select coalesce(jsonb_agg(fc1_private.block_snapshot(b.id) order by b.sort_order nulls last,b.id),'[]'::jsonb)
 from public.blocks b where b.workout_id=p_workout
$$;

-- Reissue every exercise id. Store a new, unlocked plan only; never copy set_logs.
create function fc1_private.install_copied_plan(p_block uuid,p_plan jsonb) returns void
language plpgsql set search_path='' as $$
declare wid uuid; cid uuid; st text; fresh jsonb;
begin
 perform fc1_private.validate_plan(p_plan);
 if jsonb_array_length(p_plan)=0 then return;end if;
 select w.id,w.client_id,w.status into wid,cid,st from public.blocks b join public.workouts w on w.id=b.workout_id
 where b.id=p_block for update of w;
 if wid is null or st is distinct from 'prep' or exists(select 1 from public.completions c where c.workout_id=wid) then
  raise exception 'As prescrições copiadas só podem ser adicionadas a treinos em preparação.';
 end if;
 if not exists(select 1 from public.clients c where c.id=cid and c.is_active) then raise exception 'Cliente indisponível.';end if;
 select jsonb_agg(jsonb_set(e.value,'{id}',to_jsonb(gen_random_uuid()),false) order by e.ord)
 into fresh from jsonb_array_elements(p_plan) with ordinality as e(value,ord);
 perform fc1_private.validate_plan(fresh);
 insert into fc1_private.plans(block_id,workout_id,client_id,plan) values(p_block,wid,cid,fresh);
end $$;

-- Within one transaction: create/update workout and blocks. Existing identities and
-- historical structured prescriptions remain intact. Any failure reverts the entire request.
create function fc1_private.pt_save_workout(p_workout uuid,p_client uuid,p_meta jsonb,p_blocks jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare wid uuid; cid uuid; st text; b jsonb; bid uuid; kept uuid[]:='{}'; plan jsonb; i int:=0;
begin
 perform fc1_private.require_pt();
 if jsonb_typeof(p_meta) is distinct from 'object' or length(btrim(coalesce(p_meta->>'title',''))) not between 1 and 250
 or exists(select 1 from jsonb_object_keys(p_meta) k where k not in ('title','day','week','duration','notes')) then
  raise exception 'Dados de treino inválidos.';
 end if;
 if jsonb_typeof(p_blocks) is distinct from 'array' or jsonb_array_length(p_blocks)>100 then
  raise exception 'Blocos inválidos.';
 end if;
 if p_workout is null then
  if not exists(select 1 from public.clients where id=p_client and is_active) then raise exception 'Cliente indisponível.';end if;
  insert into public.workouts(client_id,title,day,week,duration,notes,status)
  values(p_client,btrim(p_meta->>'title'),p_meta->>'day',p_meta->>'week',p_meta->>'duration',coalesce(p_meta->>'notes',''),'prep')
  returning id into wid;
  st:='prep';
 else
  select w.id,w.client_id,w.status into wid,cid,st from public.workouts w where w.id=p_workout for update;
  if wid is null or cid is distinct from p_client then raise exception 'Treino indisponível.' using errcode='42501';end if;
  update public.workouts set title=btrim(p_meta->>'title'),day=p_meta->>'day',week=p_meta->>'week',
  duration=p_meta->>'duration',notes=coalesce(p_meta->>'notes','') where id=wid;
 end if;
 for b in select value from jsonb_array_elements(p_blocks) loop
  if jsonb_typeof(b) is distinct from 'object' or length(btrim(coalesce(b->>'name',''))) not between 1 and 250
   or exists(select 1 from jsonb_object_keys(b) k where k not in ('id','name','duration','content','video_url','timer_type','timer_duration','timer_interval','timer_work','timer_rest','timer_rounds','has_score','score_label','sort_order','fc1_plan'))
   then raise exception 'Bloco inválido.';end if;
  bid:=nullif(b->>'id','')::uuid;
  plan:=coalesce(b->'fc1_plan','[]'::jsonb);
  perform fc1_private.validate_plan(plan);
  if bid is null then
   insert into public.blocks(workout_id,name,duration,content,video_url,timer_type,timer_duration,timer_interval,timer_work,timer_rest,timer_rounds,has_score,score_label,sort_order)
   values(wid,b->>'name',b->>'duration',b->>'content',b->>'video_url',coalesce(b->>'timer_type','none'),b->>'timer_duration',b->>'timer_interval',b->>'timer_work',b->>'timer_rest',b->>'timer_rounds',coalesce((b->>'has_score')::boolean,false),b->>'score_label',i)
   returning id into bid;
   perform fc1_private.install_copied_plan(bid,plan);
  else
   if bid=any(kept) or not exists(select 1 from public.blocks x where x.id=bid and x.workout_id=wid) then
    raise exception 'Identificador de bloco inválido.' using errcode='42501';
   end if;
   if jsonb_array_length(plan)>0 then raise exception 'Não é permitido substituir uma prescrição existente nesta operação.';end if;
   update public.blocks set name=b->>'name',duration=b->>'duration',content=b->>'content',video_url=b->>'video_url',
   timer_type=coalesce(b->>'timer_type','none'),timer_duration=b->>'timer_duration',timer_interval=b->>'timer_interval',
   timer_work=b->>'timer_work',timer_rest=b->>'timer_rest',timer_rounds=b->>'timer_rounds',
   has_score=coalesce((b->>'has_score')::boolean,false),score_label=b->>'score_label',sort_order=i
   where id=bid and workout_id=wid;
  end if;
  kept:=array_append(kept,bid);i:=i+1;
 end loop;
 if exists(select 1 from public.blocks b join fc1_private.plans p on p.block_id=b.id where b.workout_id=wid and not(b.id=any(kept))) then
  raise exception 'Remove primeiro a prescrição individual do bloco; se já houver resultados, mantém o bloco.';
 end if;
 if exists(select 1 from public.blocks b join public.scores s on s.block_id=b.id where b.workout_id=wid and not(b.id=any(kept))) then
  raise exception 'O bloco tem resultados anteriores e não pode ser removido.';
 end if;
 delete from public.blocks b where b.workout_id=wid and not(b.id=any(kept));
 return wid;
end $$;

create function fc1_private.pt_copy_workout(p_source uuid,p_client uuid,p_title text) returns uuid
language plpgsql security definer set search_path='' as $$
declare w public.workouts%rowtype;
begin
 perform fc1_private.require_pt();
 select * into w from public.workouts where id=p_source;
 if not found then raise exception 'Treino indisponível.';end if;
 return fc1_private.pt_save_workout(null,p_client,jsonb_build_object('title',coalesce(nullif(btrim(p_title),''),w.title||' (cópia)'),'day',w.day,'week',w.week,'duration',w.duration,'notes',w.notes),fc1_private.workout_snapshot(p_source));
end $$;

create function fc1_private.pt_copy_block(p_source uuid,p_client uuid,p_target uuid,p_title text) returns uuid
language plpgsql security definer set search_path='' as $$
declare b jsonb; cid uuid; st text; bid uuid; n integer;
begin
 perform fc1_private.require_pt();
 b:=fc1_private.block_snapshot(p_source);
 if b is null then raise exception 'Bloco indisponível.';end if;
 if p_target is null then
  return fc1_private.pt_save_workout(null,p_client,jsonb_build_object('title',coalesce(nullif(btrim(p_title),''),'Treino com bloco copiado'),'notes',''),jsonb_build_array(b));
 end if;
 select w.client_id,w.status into cid,st from public.workouts w where w.id=p_target for update;
 if cid is distinct from p_client or st is distinct from 'prep' or exists(select 1 from public.completions c where c.workout_id=p_target) then
  raise exception 'Seleciona um treino em preparação do cliente destino.' using errcode='42501';
 end if;
 if not exists(select 1 from public.clients where id=cid and is_active) then raise exception 'Cliente indisponível.';end if;
 select coalesce(max(sort_order),-1)+1 into n from public.blocks where workout_id=p_target;
 insert into public.blocks(workout_id,name,duration,content,video_url,timer_type,timer_duration,timer_interval,timer_work,timer_rest,timer_rounds,has_score,score_label,sort_order)
 values(p_target,b->>'name',b->>'duration',b->>'content',b->>'video_url',b->>'timer_type',b->>'timer_duration',b->>'timer_interval',b->>'timer_work',b->>'timer_rest',b->>'timer_rounds',(b->>'has_score')::boolean,b->>'score_label',n)
 returning id into bid;
 perform fc1_private.install_copied_plan(bid,b->'fc1_plan');
 return p_target;
end $$;

create function fc1_private.pt_save_template(p_source uuid,p_name text) returns uuid
language plpgsql security definer set search_path='' as $$
declare w public.workouts%rowtype; tid uuid;
begin
 perform fc1_private.require_pt();
 if length(btrim(coalesce(p_name,''))) not between 1 and 250 then raise exception 'Nome inválido.';end if;
 select * into w from public.workouts where id=p_source;
 if not found then raise exception 'Treino indisponível.';end if;
 insert into public.workout_templates(owner_id,name,day,week,duration,notes,blocks)
 values(auth.uid(),btrim(p_name),w.day,w.week,w.duration,coalesce(w.notes,''),fc1_private.workout_snapshot(p_source)) returning id into tid;
 return tid;
end $$;

create function public.fc1_pt_save_workout(p_workout uuid,p_client uuid,p_meta jsonb,p_blocks jsonb) returns uuid language sql security invoker set search_path='' as $$select fc1_private.pt_save_workout(p_workout,p_client,p_meta,p_blocks)$$;
create function public.fc1_pt_copy_workout(p_source uuid,p_client uuid,p_title text) returns uuid language sql security invoker set search_path='' as $$select fc1_private.pt_copy_workout(p_source,p_client,p_title)$$;
create function public.fc1_pt_copy_block(p_source uuid,p_client uuid,p_target uuid,p_title text) returns uuid language sql security invoker set search_path='' as $$select fc1_private.pt_copy_block(p_source,p_client,p_target,p_title)$$;
create function public.fc1_pt_save_template(p_source uuid,p_name text) returns uuid language sql security invoker set search_path='' as $$select fc1_private.pt_save_template(p_source,p_name)$$;
revoke all on function fc1_private.require_key_on_send(),fc1_private.block_snapshot(uuid),fc1_private.workout_snapshot(uuid),fc1_private.install_copied_plan(uuid,jsonb),
fc1_private.pt_save_workout(uuid,uuid,jsonb,jsonb),fc1_private.pt_copy_workout(uuid,uuid,text),fc1_private.pt_copy_block(uuid,uuid,uuid,text),fc1_private.pt_save_template(uuid,text),
public.fc1_pt_save_workout(uuid,uuid,jsonb,jsonb),public.fc1_pt_copy_workout(uuid,uuid,text),public.fc1_pt_copy_block(uuid,uuid,uuid,text),public.fc1_pt_save_template(uuid,text) from public,anon,authenticated;
grant execute on function fc1_private.pt_save_workout(uuid,uuid,jsonb,jsonb),fc1_private.pt_copy_workout(uuid,uuid,text),fc1_private.pt_copy_block(uuid,uuid,uuid,text),fc1_private.pt_save_template(uuid,text),
public.fc1_pt_save_workout(uuid,uuid,jsonb,jsonb),public.fc1_pt_copy_workout(uuid,uuid,text),public.fc1_pt_copy_block(uuid,uuid,uuid,text),public.fc1_pt_save_template(uuid,text) to authenticated;
commit;
