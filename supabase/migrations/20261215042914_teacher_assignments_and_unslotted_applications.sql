alter table public.jp_applications drop constraint jp_applications_check1;
alter table public.jp_memberships drop constraint jp_memberships_check;
alter table public.jp_memberships add constraint jp_memberships_role_link_check check(
 (role='teacher' and student_id is null) or (role='student' and student_id is not null and teacher_slot is null) or (role='guardian' and teacher_slot is null and student_id is null));
alter table public.jp_memberships add column division_lead text, add column teacher_duties text[] not null default '{}', add column assignment_revision bigint not null default 0;
alter table public.jp_memberships add constraint jp_memberships_teacher_duties_check check(
 (division_lead is null or division_lead in ('elementary','secondary')) and
 teacher_duties <@ array['해설 담당','보편 담당','예물 담당','독서 담당','복사 담당','성가대•건반 담당','성가대•드럼 담당','성가대•선창 담당']::text[]
 and array_position(teacher_duties,null) is null and cardinality(teacher_duties)<=8
 and (role='teacher' or (division_lead is null and cardinality(teacher_duties)=0)));
create unique index jp_memberships_unique_division_lead on public.jp_memberships(division_lead) where division_lead is not null and active;
create function jp_private.teacher_assignment_manage(p_target uuid,p_slot text,p_lead text,p_duties text[],p_revision bigint)
returns bigint language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); actor record; oldrow public.jp_memberships%rowtype; newrow public.jp_memberships%rowtype; bootstrap boolean; normalized text[];
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501';end if;
 lock table public.jp_memberships in share row exclusive mode;
 select * into actor from jp_private.chat_member(me) where role='teacher';
 if not found then raise exception 'denied' using errcode='42501';end if;
 bootstrap:=not exists(select 1 from public.jp_memberships m where m.role='teacher' and m.active and m.teacher_slot in ('priest','vice'));
 if actor.teacher_slot not in ('priest','vice') and not (bootstrap and actor.teacher_slot in ('A','B','C','D','E','F','G')) or actor.teacher_slot is null then raise exception 'denied' using errcode='42501';end if;
 select * into oldrow from public.jp_memberships where user_id=p_target and role='teacher' and active for update;
 if not found or p_revision is distinct from oldrow.assignment_revision then raise exception 'assignment changed' using errcode='40001';end if;
 if p_slot is not null and p_slot not in ('priest','vice','A','B','C','D','E','F','G') or p_lead is not null and p_lead not in ('elementary','secondary') or p_duties is null or cardinality(p_duties)>8 or array_position(p_duties,null) is not null or not(p_duties <@ array['해설 담당','보편 담당','예물 담당','독서 담당','복사 담당','성가대•건반 담당','성가대•드럼 담당','성가대•선창 담당']::text[]) then raise exception 'invalid assignment' using errcode='22023';end if;
 if (p_slot='priest' or oldrow.teacher_slot='priest') and p_slot is distinct from oldrow.teacher_slot then raise exception 'principal assignment requires verified administration' using errcode='42501';end if;
 if p_slot is distinct from oldrow.teacher_slot and (p_slot='vice' or oldrow.teacher_slot='vice') and actor.teacher_slot<>'priest' and not (bootstrap and p_slot='vice' and p_target<>me) then raise exception 'vice appointment not permitted' using errcode='42501';end if;
 if p_target=me and p_slot is distinct from oldrow.teacher_slot and (oldrow.teacher_slot in ('priest','vice') or p_slot in ('priest','vice')) then raise exception 'self promotion not permitted' using errcode='42501';end if;
 select coalesce(array_agg(distinct x order by x),'{}'::text[]) into normalized from unnest(p_duties) x;
 update public.jp_memberships set teacher_slot=p_slot,division_lead=p_lead,teacher_duties=normalized,assignment_revision=assignment_revision+1 where user_id=p_target returning * into newrow;
 insert into public.jp_settings_audit(actor_id,before_data,after_data) values(me,jsonb_build_object('teacher_assignment',p_target,'slot',oldrow.teacher_slot,'lead',oldrow.division_lead,'duties',oldrow.teacher_duties),jsonb_build_object('teacher_assignment',p_target,'slot',newrow.teacher_slot,'lead',newrow.division_lead,'duties',newrow.teacher_duties));
 return newrow.assignment_revision;
end; $$;
revoke all on function jp_private.teacher_assignment_manage(uuid,text,text,text[],bigint) from public,anon,authenticated;
grant execute on function jp_private.teacher_assignment_manage(uuid,text,text,text[],bigint) to authenticated;
create function public.jp_teacher_assignment_manage(p_target uuid,p_slot text,p_lead text,p_duties text[],p_revision bigint)
returns bigint language sql security invoker set search_path='' as $$ select jp_private.teacher_assignment_manage(p_target,p_slot,p_lead,p_duties,p_revision) $$;
revoke all on function public.jp_teacher_assignment_manage(uuid,text,text,text[],bigint) from public,anon,authenticated;
grant execute on function public.jp_teacher_assignment_manage(uuid,text,text,text[],bigint) to authenticated;
CREATE OR REPLACE FUNCTION jp_private.member_decision(p_target uuid, p_action text, p_students uuid[] DEFAULT '{}'::uuid[])
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 actor uuid := auth.uid();
 a public.jp_applications%rowtype;
 m public.jp_memberships%rowtype;
 next_status text;
begin
 if actor is null or actor=p_target or not jp_private.is_teacher() then
   raise exception 'not authorized' using errcode='42501';
 end if;
 -- Serialize approval/deactivation and recheck actor after taking the lock.
 lock table public.jp_memberships in share row exclusive mode;
 if not jp_private.is_teacher() or not exists(
   select 1 from auth.users u where u.id=actor and u.email_confirmed_at is not null
    and coalesce(u.is_anonymous,false)=false and (u.banned_until is null or u.banned_until<=now())
 ) then raise exception 'not authorized' using errcode='42501'; end if;
 select * into a from public.jp_applications where user_id=p_target for update;
 if not found then raise exception 'application not found' using errcode='22023'; end if;
 select * into m from public.jp_memberships where user_id=p_target;
 if m.role='teacher' and m.teacher_slot='priest' then raise exception 'principal account protected' using errcode='42501';end if;
 if m.role='teacher' and m.teacher_slot='vice' and not exists(select 1 from jp_private.chat_member(actor) where teacher_slot='priest') then raise exception 'supervisor account protected' using errcode='42501';end if;
 if p_action in ('approve','reject') then
   if a.status<>'pending' or m.user_id is not null then raise exception 'not pending' using errcode='22023'; end if;
   if p_action='approve' then
     if not exists(select 1 from auth.users u where u.id=p_target and u.email_confirmed_at is not null and coalesce(u.is_anonymous,false)=false and (u.banned_until is null or u.banned_until<=now())) then
       raise exception 'verified account required' using errcode='22023';
     end if;
     if a.requested_role='teacher' then
       if coalesce(cardinality(p_students),0)<>0 then raise exception 'invalid teacher approval' using errcode='22023'; end if;
       insert into public.jp_memberships(user_id,role,teacher_slot) values(p_target,'teacher',null);
     elsif a.requested_role='student' then
       if coalesce(cardinality(p_students),0)<>1 or not exists(select 1 from public.jp_students s where s.id=p_students[1] and s.active and s.grade=a.grade) or exists(select 1 from public.jp_memberships where student_id=p_students[1]) then raise exception 'eligible student required' using errcode='22023'; end if;
       insert into public.jp_memberships(user_id,role,student_id) values(p_target,'student',p_students[1]);
     elsif a.requested_role='guardian' then
       if coalesce(cardinality(p_students),0)<1 or cardinality(p_students)>20 or (select count(*) from public.jp_students where id=any(p_students) and active)<>cardinality(p_students) then raise exception 'valid distinct children required' using errcode='22023'; end if;
       insert into public.jp_memberships(user_id,role) values(p_target,'guardian');
       insert into public.jp_guardian_links(guardian_id,student_id,relation,relation_other)
       select p_target,s.id,a.relation,a.relation_other from public.jp_students s where s.id=any(p_students);
     else raise exception 'invalid role' using errcode='22023'; end if;
     next_status:='approved';
   else next_status:='rejected'; end if;
 elsif p_action='deactivate' then
   if a.status<>'approved' or m.active is distinct from true then raise exception 'active membership required' using errcode='22023'; end if;
   update public.jp_memberships set active=false where user_id=p_target;
   next_status:='inactive';
 elsif p_action='reactivate' then
   if a.status<>'inactive' or m.active is distinct from false then raise exception 'inactive membership required' using errcode='22023'; end if;
   if not exists(select 1 from auth.users u where u.id=p_target and u.email_confirmed_at is not null and coalesce(u.is_anonymous,false)=false and (u.banned_until is null or u.banned_until<=now())) then raise exception 'verified account required' using errcode='22023'; end if;
   if m.role='student' and not exists(select 1 from public.jp_students where id=m.student_id and active) then raise exception 'active student required' using errcode='22023'; end if;
   update public.jp_memberships set active=true where user_id=p_target;
   next_status:='approved';
 else raise exception 'invalid action' using errcode='22023'; end if;
 update public.jp_applications set status=next_status where user_id=p_target;
 insert into public.jp_member_audit(actor_id,target_id,action,previous_status,new_status) values(actor,p_target,p_action,a.status,next_status);
 return next_status;
end $function$;
