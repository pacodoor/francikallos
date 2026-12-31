-- APENAS Francikallos-Teste. Não executar na produção. Dados e identidades exclusivamente fictícios; rollback obrigatório.
-- Requer estágios base, stage1, copy e stage2 já instalados e PT sintético de ensaio (UUID final 099).
begin;
set local role service_role;
insert into public.pending_client_intakes(id,tally_event_id,tally_form_id,full_name,email,submitted_at,answers)
values('10000000-0000-4000-8000-000000000051','fc1_approve_after_cutover','fc1_form','Ficha fictícia','fc1@example.invalid','2026-12-30','{"Data de nascimento":"1990-01-01","Qual é o teu nível de compromisso neste momento?":"9"}'),
('10000000-0000-4000-8000-000000000052','fc1_attach_after_cutover','fc1_form','Ficha fictícia','fc1@example.invalid','2026-12-30','{"Qual é o teu nível de compromisso neste momento?":"8"}');
reset role;set local role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000088',true);
do $$begin begin perform public.approve_pending_client_intake('10000000-0000-4000-8000-000000000051');raise exception 'non PT approval accepted' using errcode='XX000';exception when others then if sqlstate='XX000' then raise;end if;end;end$$;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000099',true);
do $$declare a uuid;b uuid;begin 
a:=public.approve_pending_client_intake('10000000-0000-4000-8000-000000000051');
b:=public.attach_pending_intake_existing('10000000-0000-4000-8000-000000000052');
if a is distinct from b or (select count(*) from public.clients)<>1 then raise exception 'duplicate client or attach failed';end if;
if not exists(select 1 from public.client_intakes where client_id=a and tally_event_id='fc1_approve_after_cutover' and age=36 and commitment=9) or not exists(select 1 from public.client_intakes where client_id=a and tally_event_id='fc1_attach_after_cutover' and age=36 and commitment=8) then raise exception 'age/commitment import failed';end if;
if (select count(*) from public.pending_client_intakes where status='approved' and approved_client_id=a)<>2 then raise exception 'pending status';end if;
end$$;reset role;rollback;
select 'PASS onboarding approve + attach RPC, post-cutover' result,(select count(*) from public.clients) clients,(select count(*) from public.client_intakes) intakes,(select count(*) from public.pending_client_intakes) pending;
