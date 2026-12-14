create table public.jp_member_audit (
 id uuid primary key default gen_random_uuid(),
 actor_id uuid not null,
 target_id uuid not null,
 action text not null check(action in ('approve','reject','deactivate','reactivate')),
 previous_status text not null,
 new_status text not null,
 created_at timestamptz not null default now()
);
alter table public.jp_member_audit enable row level security;
revoke all on public.jp_member_audit from public,anon,authenticated;
grant select on public.jp_member_audit to authenticated;
create policy jp_audit_teacher_read on public.jp_member_audit for select to authenticated using((select jp_private.is_teacher()));
create index jp_member_audit_created_idx on public.jp_member_audit(created_at desc);
create function jp_private.member_decision(p_target uuid,p_action text,p_students uuid[] default '{}'::uuid[])
returns text language plpgsql security definer set search_path='' as $$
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
 if p_action in ('approve','reject') then
   if a.status<>'pending' or m.user_id is not null then raise exception 'not pending' using errcode='22023'; end if;
   if p_action='approve' then
     if not exists(select 1 from auth.users u where u.id=p_target and u.email_confirmed_at is not null and coalesce(u.is_anonymous,false)=false and (u.banned_until is null or u.banned_until<=now())) then
       raise exception 'verified account required' using errcode='22023';
     end if;
     if a.requested_role='teacher' then
       if coalesce(cardinality(p_students),0)<>0 or exists(select 1 from public.jp_memberships where teacher_slot=a.requested_slot) then raise exception 'teacher slot unavailable' using errcode='22023'; end if;
       insert into public.jp_memberships(user_id,role,teacher_slot) values(p_target,'teacher',a.requested_slot);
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
end $$;
revoke all on function jp_private.member_decision(uuid,text,uuid[]) from public,anon,authenticated;
grant execute on function jp_private.member_decision(uuid,text,uuid[]) to authenticated;
create function public.jp_member_decision(p_target uuid,p_action text,p_students uuid[] default '{}'::uuid[])
returns text language sql security invoker set search_path='' as $$
select jp_private.member_decision(p_target,p_action,p_students)
$$;
revoke all on function public.jp_member_decision(uuid,text,uuid[]) from public,anon,authenticated;
grant execute on function public.jp_member_decision(uuid,text,uuid[]) to authenticated;
