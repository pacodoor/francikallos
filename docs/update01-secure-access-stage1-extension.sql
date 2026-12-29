-- STAGE 1 EXTENSION. Apply only after update01-release-candidate.sql and explicit approval.
begin;
-- Key lookup serializes same-client requests; prevents concurrent lock upgrade on last access.
create or replace function fc1_private.key_client(p_key text) returns uuid
language plpgsql security definer set search_path='' as $$
declare c uuid;
begin
 if p_key is null or p_key !~ '^[0-9a-f]{64}$' then raise exception 'Acesso inválido.' using errcode='42501';end if;
 select k.client_id into c from fc1_private.client_keys k join public.clients x on x.id=k.client_id
 where k.key_hash=extensions.digest(p_key,'sha256') and k.revoked_at is null and x.is_active=true for share of k for update of x;
 if c is null then raise exception 'Acesso inválido.' using errcode='42501';end if;return c;
end $$;
create function fc1_private.client_bundle(p_key text) returns jsonb language plpgsql security definer set search_path='' as $$
declare cid uuid; payload jsonb;
begin
 cid:=fc1_private.key_client(p_key);
 update public.clients set last_seen_at=now() where id=cid;
 select jsonb_build_object(
 'client',jsonb_build_object('id',c.id,'name',c.name,'level',c.level,'location',c.location,'frequency',c.frequency,'is_active',c.is_active),
 'workouts',coalesce((select jsonb_agg(jsonb_build_object('id',w.id,'client_id',w.client_id,'title',w.title,'day',w.day,'week',w.week,'notes',w.notes,'created_at',w.created_at,'duration',w.duration,'status',w.status) order by w.created_at,w.id) from public.workouts w where w.client_id=cid and w.status in ('sent','done')),'[]'::jsonb),
 'blocks',coalesce((select jsonb_agg(jsonb_build_object('id',b.id,'workout_id',b.workout_id,'name',b.name,'duration',b.duration,'content',b.content,'video_url',b.video_url,'timer_type',b.timer_type,'timer_duration',b.timer_duration,'timer_interval',b.timer_interval,'timer_work',b.timer_work,'timer_rest',b.timer_rest,'timer_rounds',b.timer_rounds,'sort_order',b.sort_order,'created_at',b.created_at,'score_label',b.score_label,'has_score',b.has_score) order by b.sort_order,b.id) from public.blocks b join public.workouts w on w.id=b.workout_id where w.client_id=cid and w.status in ('sent','done')),'[]'::jsonb),
 'completions',coalesce((select jsonb_agg(jsonb_build_object('id',x.id,'workout_id',x.workout_id,'completed_at',x.completed_at,'difficulty',x.difficulty,'effort',x.effort,'discomfort',x.discomfort,'feedback_comment',x.feedback_comment,'movement_difficulty',x.movement_difficulty) order by x.completed_at,x.id) from public.completions x join public.workouts w on w.id=x.workout_id where w.client_id=cid and w.status in ('sent','done')),'[]'::jsonb),
 'scores',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'client_id',s.client_id,'workout_id',s.workout_id,'block_id',s.block_id,'label',s.label,'value',s.value,'recorded_at',s.recorded_at) order by s.recorded_at,s.id) from public.scores s where s.client_id=cid and (s.workout_id is null or exists(select 1 from public.workouts w where w.id=s.workout_id and w.client_id=cid and w.status in ('sent','done'))) and (s.block_id is null or exists(select 1 from public.blocks b join public.workouts w on w.id=b.workout_id where b.id=s.block_id and w.client_id=cid and w.status in ('sent','done') and (s.workout_id is null or s.workout_id=w.id)))),'[]'::jsonb),
 'videos',coalesce((select jsonb_agg(jsonb_build_object('id',v.id,'name',v.name,'type',v.type,'base_exercise',v.base_exercise,'url',v.url,'notes',v.notes) order by v.name,v.id) from public.videos v),'[]'::jsonb),
 'exercise_library',coalesce((select jsonb_agg(jsonb_build_object('id',e.id,'name',e.name,'category',e.category,'level',e.level,'equipment',e.equipment,'video_url',e.video_url,'instructions',e.instructions,'common_errors',e.common_errors,'progressions',e.progressions,'regressions',e.regressions,'primary_muscles',e.primary_muscles,'secondary_muscles',e.secondary_muscles,'is_active',e.is_active,'gif_url',e.gif_url) order by e.name,e.id) from public.exercise_library e where e.is_active=true),'[]'::jsonb)
 ) into payload from public.clients c where c.id=cid;
 return payload;
end $$;
create function fc1_private.client_poll(p_key text) returns jsonb language plpgsql security definer set search_path='' as $$
declare cid uuid; begin
 cid:=fc1_private.key_client(p_key);
 return jsonb_build_object('client_id',cid,
 'workouts',coalesce((select jsonb_agg(jsonb_build_object('id',w.id,'status',w.status) order by w.id) from public.workouts w where w.client_id=cid and w.status in ('sent','done')),'[]'::jsonb),
 'completions',coalesce((select jsonb_agg(jsonb_build_object('workout_id',x.workout_id) order by x.workout_id) from public.completions x join public.workouts w on w.id=x.workout_id where w.client_id=cid and w.status in ('sent','done')),'[]'::jsonb));
end $$;
create function fc1_private.client_save_score(p_key text,p_workout uuid,p_block uuid,p_value text) returns uuid language plpgsql security definer set search_path='' as $$
declare cid uuid; lbl text; inserted uuid;
begin
 cid:=fc1_private.key_client(p_key);
 if p_value is null or length(btrim(p_value)) not between 1 and 200 then raise exception 'Score inválido.';end if;
 select b.score_label into lbl from public.blocks b join public.workouts w on w.id=b.workout_id where b.id=p_block and w.id=p_workout and w.client_id=cid and w.status in ('sent','done') and b.has_score=true for share of b,w;
 if not found then raise exception 'Score indisponível.' using errcode='42501';end if;
 insert into public.scores(client_id,workout_id,block_id,label,value) values(cid,p_workout,p_block,coalesce(nullif(lbl,''),'Score'),btrim(p_value)) returning id into inserted;return inserted;
end $$;
create function fc1_private.pt_link_status() returns jsonb language plpgsql security definer set search_path='' as $$
begin perform fc1_private.require_pt();return coalesce((select jsonb_agg(jsonb_build_object('client_id',c.id,'issued_at',k.issued_at,'revoked_at',k.revoked_at,'is_active',c.is_active)) from public.clients c left join fc1_private.client_keys k on k.client_id=c.id),'[]'::jsonb);end $$;
create function fc1_private.pt_revoke_key(p_client uuid) returns void language plpgsql security definer set search_path='' as $$
begin perform fc1_private.require_pt();update fc1_private.client_keys set revoked_at=now() where client_id=p_client and revoked_at is null;end $$;
create function public.fc1_client_bundle(p_key text) returns jsonb language sql security invoker set search_path='' as $$select fc1_private.client_bundle(p_key)$$;
create function public.fc1_client_poll(p_key text) returns jsonb language sql security invoker set search_path='' as $$select fc1_private.client_poll(p_key)$$;
create function public.fc1_client_save_score(p_key text,p_workout uuid,p_block uuid,p_value text) returns uuid language sql security invoker set search_path='' as $$select fc1_private.client_save_score(p_key,p_workout,p_block,p_value)$$;
create function public.fc1_pt_link_status() returns jsonb language sql security invoker set search_path='' as $$select fc1_private.pt_link_status()$$;
create function public.fc1_pt_revoke_key(p_client uuid) returns void language sql security invoker set search_path='' as $$select fc1_private.pt_revoke_key(p_client)$$;
revoke all on function fc1_private.client_bundle(text),fc1_private.client_poll(text),fc1_private.client_save_score(text,uuid,uuid,text),fc1_private.pt_link_status(),fc1_private.pt_revoke_key(uuid),public.fc1_client_bundle(text),public.fc1_client_poll(text),public.fc1_client_save_score(text,uuid,uuid,text),public.fc1_pt_link_status(),public.fc1_pt_revoke_key(uuid) from public,anon,authenticated;
grant execute on function fc1_private.client_bundle(text),fc1_private.client_poll(text),fc1_private.client_save_score(text,uuid,uuid,text),public.fc1_client_bundle(text),public.fc1_client_poll(text),public.fc1_client_save_score(text,uuid,uuid,text) to anon;
grant execute on function fc1_private.pt_link_status(),fc1_private.pt_revoke_key(uuid),public.fc1_pt_link_status(),public.fc1_pt_revoke_key(uuid) to authenticated;
commit;
