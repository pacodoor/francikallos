-- APENAS Francikallos-Teste. Não executar na produção. Dados e identidades exclusivamente fictícios; rollback obrigatório.
-- Requer estágios base, stage1, copy e stage2 já instalados e PT sintético de ensaio (UUID final 099).
begin;
insert into public.clients(id,name,email,is_active) values ('10000000-0000-4000-8000-000000000001','Alfa fictício','alfa@example.invalid',true),('10000000-0000-4000-8000-000000000002','Beta fictício','beta@example.invalid',true),('10000000-0000-4000-8000-000000000003','Inativo fictício','inativo@example.invalid',false);
insert into public.workouts(id,client_id,title,status) values
('10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000001','Enviado A','sent'),
('10000000-0000-4000-8000-000000000012','10000000-0000-4000-8000-000000000001','Rascunho A','prep'),
('10000000-0000-4000-8000-000000000013','10000000-0000-4000-8000-000000000002','Enviado B','sent'),
('10000000-0000-4000-8000-000000000014','10000000-0000-4000-8000-000000000001','Histórico A','done');
insert into public.blocks(id,workout_id,name,has_score,score_label) values
('10000000-0000-4000-8000-000000000021','10000000-0000-4000-8000-000000000011','Bloco A',true,'Reps'),
('10000000-0000-4000-8000-000000000023','10000000-0000-4000-8000-000000000013','Bloco B',true,'Reps'),
('10000000-0000-4000-8000-000000000024','10000000-0000-4000-8000-000000000014','Histórico',true,'Reps');
insert into public.completions(workout_id,difficulty,effort) values ('10000000-0000-4000-8000-000000000014','adequate',7);
insert into public.scores(client_id,workout_id,block_id,label,value) values ('10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000014','10000000-0000-4000-8000-000000000024','Reps','42');
insert into public.exercise_library(name,is_active) values ('FC1 Fictício ativo',true),('FC1 Fictício inativo',false);
set local role service_role;
insert into public.pending_client_intakes(tally_event_id,tally_form_id,full_name,email,answers) values ('fc1_postcutover_event','fc1_test_form','Onboarding fictício','onboarding@example.invalid','{"age":36,"commitment":9}');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000088',true);
do $$declare t text; n bigint;begin
 foreach t in array array['clients','workouts','blocks','scores','completions','exercise_library','exercises','videos','workout_templates','client_intakes','pending_client_intakes'] loop
 execute format('select count(*) from public.%I',t) into n;
 if n<>0 then raise exception 'non-PT read %',t;end if;
 end loop;
 begin insert into public.clients(name) values ('nonPT forbidden');raise exception 'nonPT insert accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform public.fc1_pt_issue_key('10000000-0000-4000-8000-000000000001');raise exception 'nonPT issue accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000099',true);
do $$declare a text;b text;begin
 if (select count(*) from public.clients)<>3 then raise exception 'PT read blocked';end if;
 if not exists(select 1 from public.pending_client_intakes where tally_event_id='fc1_postcutover_event') then raise exception 'service role intake blocked';end if;
 update public.pending_client_intakes set status='approved',approved_client_id='10000000-0000-4000-8000-000000000001',reviewed_at=now() where tally_event_id='fc1_postcutover_event';
 insert into public.client_intakes(client_id,tally_event_id,age,commitment) values ('10000000-0000-4000-8000-000000000001','fc1_postcutover_event',36,9);
 if not exists(select 1 from public.client_intakes where tally_event_id='fc1_postcutover_event' and age=36 and commitment=9) then raise exception 'PT intake blocked';end if;
 a:=public.fc1_pt_issue_key('10000000-0000-4000-8000-000000000001');
 b:=public.fc1_pt_issue_key('10000000-0000-4000-8000-000000000002');
 perform set_config('fc1.test.a',a,true);perform set_config('fc1.test.b',b,true);
 begin perform public.fc1_pt_issue_key('10000000-0000-4000-8000-000000000003');raise exception 'inactive key accepted' using errcode='XX000';exception when others then if sqlstate='XX000' then raise;end if;end;
 perform public.fc1_pt_save_plan('10000000-0000-4000-8000-000000000021','[{"id":"10000000-0000-4000-8000-000000000041","name":"Push-Up","sets":2,"rest":60,"target":"8 reps","note":"","fields":["reps","load"]}]');
 perform public.fc1_pt_save_plan('10000000-0000-4000-8000-000000000023','[{"id":"10000000-0000-4000-8000-000000000043","name":"Pull-Up","sets":2,"rest":60,"target":"5 reps","note":"","fields":["reps","load"]}]');
end$$;
reset role; set local role anon;
do $$declare a text:=current_setting('fc1.test.a');b text:=current_setting('fc1.test.b');payload jsonb;plans jsonb;res jsonb;t text;f jsonb:='{"difficulty":"adequate","effort":7,"discomfort":false,"movement_difficulty":false,"feedback_comment":"Fictício"}';begin
 foreach t in array array['blocks','client_intakes','clients','completions','exercise_library','exercises','integration_secrets','pending_client_intakes','scores','videos','workout_templates','workouts'] loop
  begin execute format('select 1 from public.%I limit 1',t);raise exception 'anon table accessible %',t using errcode='XX000';exception when insufficient_privilege then null;end;
 end loop;
 begin perform public.fc1test_client_get('invalid');raise exception 'legacy demo accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform public.touch_client_access('invalid');raise exception 'legacy touch accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform public.fc1_client_bundle('invalid');raise exception 'invalid key accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 payload:=public.fc1_client_bundle(a);
 if payload->'client'->>'id'<>'10000000-0000-4000-8000-000000000001' or (payload->'client')?'email' or jsonb_array_length(payload->'workouts')<>2 or jsonb_array_length(payload->'exercise_library')<>1 or jsonb_array_length(payload->'scores')<>1 then raise exception 'bundle isolation';end if;
 payload:=public.fc1_client_bundle(b);
 if payload->'client'->>'id'<>'10000000-0000-4000-8000-000000000002' or jsonb_array_length(payload->'workouts')<>1 or jsonb_array_length(payload->'scores')<>0 then raise exception 'bundle B';end if;
 begin perform public.fc1_client_get(a,'10000000-0000-4000-8000-000000000002');raise exception 'cross read accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform public.fc1_client_save_score(a,'10000000-0000-4000-8000-000000000013','10000000-0000-4000-8000-000000000023','5');raise exception 'cross score accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform public.fc1_client_save_set(a,'10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000023','10000000-0000-4000-8000-000000000043',1,'{"reps":5,"load":0}');raise exception 'cross set accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform public.fc1_client_complete(a,'10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000013',f);raise exception 'cross complete accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 perform public.fc1_client_save_score(a,'10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000021','8');
 perform public.fc1_client_save_set(a,'10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000021','10000000-0000-4000-8000-000000000041',1,'{"reps":8,"load":10}');
 perform public.fc1_client_save_set(a,'10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000021','10000000-0000-4000-8000-000000000041',1,'{"reps":9,"load":10}');
 plans:=public.fc1_client_get(a,'10000000-0000-4000-8000-000000000001');
 if jsonb_array_length(plans)<>1 or jsonb_array_length(plans->0->'logs')<>1 or plans->0->'logs'->0->'vals'->>'reps'<>'9' then raise exception 'resume/edit data incorrect: %',plans;end if;
 res:=public.fc1_client_complete(a,'10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000011',f);
 if (res->>'already_done')::boolean then raise exception 'first complete already done';end if;
 res:=public.fc1_client_complete(a,'10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000011',f);
 if not (res->>'already_done')::boolean then raise exception 'completion duplicated';end if;
 begin perform public.fc1_client_save_set(a,'10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000021','10000000-0000-4000-8000-000000000041',2,'{"reps":8,"load":10}');raise exception 'write after complete accepted' using errcode='XX000';exception when others then if sqlstate='XX000' then raise;end if;end;
end$$;
reset role;set local role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000099',true);
do $$begin
 if (select count(*) from public.completions where workout_id='10000000-0000-4000-8000-000000000011')<>1 then raise exception 'duplicate completion';end if;
 if not exists(select 1 from public.scores where workout_id='10000000-0000-4000-8000-000000000014' and value='42') then raise exception 'history lost';end if;
 perform set_config('fc1.test.new',public.fc1_pt_issue_key('10000000-0000-4000-8000-000000000001'),true);
 perform public.fc1_pt_revoke_key('10000000-0000-4000-8000-000000000002');
end$$;
reset role;set local role anon;
do $$begin
 begin perform public.fc1_client_poll(current_setting('fc1.test.a'));raise exception 'rotated old key accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform public.fc1_client_bundle(current_setting('fc1.test.b'));raise exception 'revoked key accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 if public.fc1_client_poll(current_setting('fc1.test.new'))->>'client_id'<>'10000000-0000-4000-8000-000000000001' then raise exception 'new key invalid';end if;
end$$;
reset role;rollback;
select 'PASS authorisation, client flow, onboarding and revocation after cutover' result, (select count(*) from public.clients) clients,(select count(*) from public.workouts) workouts,(select count(*) from public.completions) completions,(select count(*) from fc1_private.client_keys) keys,(select count(*) from public.pending_client_intakes) pending;
