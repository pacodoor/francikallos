-- APENAS Francikallos-Teste. Não executar na produção. Dados e identidades exclusivamente fictícios; rollback obrigatório.
-- Requer estágios base, stage1, copy e stage2 já instalados e PT sintético de ensaio (UUID final 099).
begin;
insert into public.clients(id,name,is_active) values('10000000-0000-4000-8000-000000000001','Alfa fictício',true),('10000000-0000-4000-8000-000000000002','Beta fictício',true),('10000000-0000-4000-8000-000000000003','Inativo fictício',false);
insert into public.workouts(id,client_id,title,status,day,week,duration,notes) values('10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000001','Treino original','done','Segunda','1','30','Prescrição');
insert into public.blocks(id,workout_id,name,content,timer_type,timer_duration,has_score,score_label) values('10000000-0000-4000-8000-000000000021','10000000-0000-4000-8000-000000000011','Bloco original','3 x 8 Push-Up','countdown','2',true,'Reps');
insert into fc1_private.plans(block_id,workout_id,client_id,locked_at,plan) values('10000000-0000-4000-8000-000000000021','10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000001',now(),'[{"id":"10000000-0000-4000-8000-000000000041","name":"Push-Up","sets":2,"rest":60,"target":"8 reps","note":"Controlar","fields":["reps","load"]}]');
insert into fc1_private.set_logs(block_id,exercise_id,set_no,vals) values('10000000-0000-4000-8000-000000000021','10000000-0000-4000-8000-000000000041',1,'{"reps":8,"load":10}');
insert into public.completions(workout_id,difficulty,effort) values('10000000-0000-4000-8000-000000000011','adequate',7);
insert into public.scores(client_id,workout_id,block_id,label,value) values('10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000021','Reps','8');
set local role authenticated;select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000099',true);
do $$declare a uuid;b uuid;t uuid;nb uuid;cp jsonb;plans jsonb;tpl jsonb;srcplan jsonb;count0 int;
begin
 a:=public.fc1_pt_copy_workout('10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000001','Mesmo cliente');
 b:=public.fc1_pt_copy_workout('10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000002','Outro cliente');
 if (select count(*) from public.workouts where id in(a,b) and status='prep')<>2 then raise exception 'draft state';end if;
 if exists(select 1 from public.scores where workout_id in(a,b)) or exists(select 1 from public.completions where workout_id in(a,b)) then raise exception 'history copied';end if;
 plans:=public.fc1_pt_get();srcplan:=(select value from jsonb_array_elements(plans) where value->>'block_id'='10000000-0000-4000-8000-000000000021');
 if jsonb_array_length(srcplan->'logs')<>1 then raise exception 'source changed';end if;
 cp:=(select value from jsonb_array_elements(plans) where value->>'workout_id'=b::text);
 if cp is null or jsonb_array_length(cp->'logs')<>0 or cp->>'locked_at' is not null or cp->'plan'->0->>'id'='10000000-0000-4000-8000-000000000041' or cp->'plan'->0->>'name'<>'Push-Up' or cp->'plan'->0->>'rest'<>'60' or cp->'plan'->0->'fields'<>'["reps","load"]'::jsonb then raise exception 'copied plan';end if;
 if not exists(select 1 from public.blocks where workout_id=b and timer_duration='2' and has_score) then raise exception 'block fields lost';end if;
 perform public.fc1_pt_save_plan((cp->>'block_id')::uuid,cp->'plan');
 perform public.fc1_pt_copy_block('10000000-0000-4000-8000-000000000021','10000000-0000-4000-8000-000000000002',b,null);
 if (select count(*) from public.blocks where workout_id=b)<>2 then raise exception 'append';end if;
 t:=public.fc1_pt_save_template('10000000-0000-4000-8000-000000000011','Modelo teste');
 select blocks into tpl from public.workout_templates where id=t;
 if tpl->0->'fc1_plan'->0->>'name'<>'Push-Up' or tpl->0?'logs' or tpl->0?'id' or tpl->0?'client_id' then raise exception 'template data';end if;
 nb:=public.fc1_pt_save_workout(null,'10000000-0000-4000-8000-000000000002','{"title":"Modelo aplicado"}',tpl);
 if not exists(select 1 from public.workouts where id=nb and status='prep') then raise exception 'apply template';end if;
 select count(*) into count0 from public.workouts;
 begin perform public.fc1_pt_save_workout(null,'10000000-0000-4000-8000-000000000002','{"title":"Falha"}',tpl||'[{"name":"Inválido","fc1_plan":[{"id":"bad"}]}]'::jsonb);raise exception 'invalid accepted' using errcode='XX000';exception when others then if sqlstate='XX000' then raise;end if;end;
 if (select count(*) from public.workouts)<>count0 then raise exception 'atomic rollback';end if;
 begin perform public.fc1_pt_copy_block('10000000-0000-4000-8000-000000000021','10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000011',null);raise exception 'done target accepted' using errcode='XX000';exception when insufficient_privilege then null;end;
 begin perform public.fc1_pt_copy_workout('10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000003','Inactive');raise exception 'inactive accepted' using errcode='XX000';exception when others then if sqlstate='XX000' then raise;end if;end;
 begin update public.workouts set status='sent' where id=b;raise exception 'sent before key' using errcode='XX000';exception when others then if sqlstate='XX000' then raise;end if;end;
 perform public.fc1_pt_issue_key('10000000-0000-4000-8000-000000000002');update public.workouts set status='sent' where id=b;
 if (select status from public.workouts where id=b)<>'sent' then raise exception 'send blocked after key';end if;
end$$;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000088',true);
do $$begin begin perform public.fc1_pt_copy_workout('10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000002','Unauthorized');raise exception 'non PT accepted' using errcode='XX000';exception when insufficient_privilege then null;end;end$$;
reset role;set local role anon;do $$begin begin perform public.fc1_pt_copy_workout('10000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000002','Unauthorized');raise exception 'anon accepted' using errcode='XX000';exception when insufficient_privilege then null;end;end$$;reset role;

rollback;select 'PASS copy after cutover' result,(select count(*) from public.clients) clients,(select count(*) from public.workouts) workouts,(select count(*) from fc1_private.client_keys) keys;