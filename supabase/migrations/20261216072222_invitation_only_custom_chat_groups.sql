-- Custom rooms are invitation-only. Existing class/guardian/teacher and DM rules remain unchanged.
create table jp_private.chat_custom_groups (
 id uuid primary key default gen_random_uuid(),
 label text not null check(char_length(btrim(label)) between 1 and 50 and label !~ '[[:cntrl:]]'),
 created_by uuid not null,
 created_at timestamptz not null default now()
);
create table jp_private.chat_custom_members (
 group_id uuid not null references jp_private.chat_custom_groups(id) on delete cascade,
 user_id uuid not null,
 primary key(group_id,user_id)
);
create index chat_custom_members_user_idx on jp_private.chat_custom_members(user_id,group_id);
alter table jp_private.chat_custom_groups enable row level security;
alter table jp_private.chat_custom_members enable row level security;
revoke all on jp_private.chat_custom_groups,jp_private.chat_custom_members from public,anon,authenticated;
create or replace function jp_private.chat_can_access(p_room text) returns boolean language plpgsql stable security definer set search_path='' as $$
declare me record;other record; a uuid;b uuid;
begin
if auth.uid() is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then return false;end if;
select * into me from jp_private.chat_member(auth.uid());if not found then return false;end if;
if p_room ~ '^custom:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return exists(select 1 from jp_private.chat_custom_members cm where cm.group_id=split_part(p_room,':',2)::uuid and cm.user_id=me.uid);end if;
if p_room in ('guardians:elementary','guardians:secondary') then return me.role='guardian' and exists(select 1 from public.jp_guardian_links g join public.jp_students s on s.id=g.student_id where g.guardian_id=me.uid and s.active and (case p_room when 'guardians:elementary' then s.class_id between 1 and 3 else s.class_id between 4 and 6 end));end if;
if p_room='teachers' then return coalesce(me.role='teacher' and me.teacher_slot<>'priest',false);end if;
if p_room='teachers:elementary' then return coalesce(me.role='teacher' and (me.teacher_slot='vice' or me.class_id between 1 and 3),false);end if;
if p_room='teachers:secondary' then return coalesce(me.role='teacher' and me.class_id between 4 and 6,false);end if;
if p_room ~ '^class:[1-6]$' then return coalesce(me.role in ('teacher','student') and me.class_id=right(p_room,1)::smallint,false);end if;
if p_room !~ '^dm:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' or p_room is null then return false;end if;
a:=split_part(p_room,':',2)::uuid;b:=split_part(p_room,':',3)::uuid;
if a=b or p_room<>jp_private.chat_dm_key(a,b) or auth.uid() not in (a,b) then return false;end if;
select * into other from jp_private.chat_member(case when a=auth.uid() then b else a end);
return found and (me.role='teacher' or other.role='teacher');
end $$;
create or replace function jp_private.chat_rooms() returns table(room text,label text,kind text,member_count bigint) language plpgsql stable security definer set search_path='' as $$
declare me record;
begin
if auth.uid() is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then return;end if;
select * into me from jp_private.chat_member(auth.uid());if not found then return;end if;
return query select 'custom:'||g.id,g.label,'group'::text,(select count(*) from jp_private.chat_custom_members m cross join lateral jp_private.chat_member(m.user_id) x where m.group_id=g.id) from jp_private.chat_custom_groups g join jp_private.chat_custom_members mine on mine.group_id=g.id and mine.user_id=me.uid;

if jp_private.chat_can_access('guardians:elementary') then return query select 'guardians:elementary'::text,'초등부 자모회 채팅방'::text,'group'::text,count(*) from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.role='guardian' and exists(select 1 from public.jp_guardian_links g join public.jp_students s on s.id=g.student_id where g.guardian_id=x.uid and s.active and s.class_id between 1 and 3);end if;
if jp_private.chat_can_access('guardians:secondary') then return query select 'guardians:secondary'::text,'중고등부 자모회 채팅방'::text,'group'::text,count(*) from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.role='guardian' and exists(select 1 from public.jp_guardian_links g join public.jp_students s on s.id=g.student_id where g.guardian_id=x.uid and s.active and s.class_id between 4 and 6);end if;
if jp_private.chat_can_access('teachers') then return query select 'teachers'::text,'교사 단체 채팅방'::text,'group'::text,count(*) from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.role='teacher' and x.teacher_slot<>'priest';end if;
if jp_private.chat_can_access('teachers:elementary') then return query select 'teachers:elementary'::text,'초등부 교사 채팅방'::text,'group'::text,count(*) from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.role='teacher' and (x.teacher_slot='vice' or x.class_id between 1 and 3);end if;
if jp_private.chat_can_access('teachers:secondary') then return query select 'teachers:secondary'::text,'중고등부 교사 채팅방'::text,'group'::text,count(*) from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.role='teacher' and x.class_id between 4 and 6;end if;
if me.role in ('teacher','student') and me.class_id is not null then return query select 'class:'||me.class_id,c.name||' 채팅방','group'::text,(select count(*) from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.class_id=me.class_id and x.role in ('teacher','student')) from public.jp_classes c where c.id=me.class_id;end if;
return query select jp_private.chat_dm_key(me.uid,x.uid),x.label||' · '||case x.role when 'teacher' then '교사' when 'student' then '학생' else '학부모' end,'dm'::text,2::bigint from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.uid<>me.uid and (me.role='teacher' or x.role='teacher') order by x.label,x.uid;
end $$;

create function jp_private.chat_group_candidates() returns table(user_id uuid,label text,role text,class_id smallint) language plpgsql stable security definer set search_path='' as $$
declare me record;
begin
 if auth.uid() is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then return;end if;
 select * into me from jp_private.chat_member(auth.uid());if not found then return;end if;
 return query select x.uid,x.label,x.role,x.class_id from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x
 where x.uid<>me.uid and (me.role='teacher' or (me.role='student' and x.role='student') or (me.role='guardian' and (x.role in ('teacher','guardian') or (x.role='student' and exists(select 1 from public.jp_guardian_links g where g.guardian_id=me.uid and g.student_id=m.student_id)))))
 order by x.role,x.label,x.uid;
end $$;
create function jp_private.chat_group_create(p_label text,p_members uuid[]) returns text language plpgsql security definer set search_path='' as $$
declare me record; gid uuid; n text:=btrim(p_label); eligible int;
begin
 if auth.uid() is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501';end if;
 select * into me from jp_private.chat_member(auth.uid());if not found then raise exception 'denied' using errcode='42501';end if;
 if n is null or char_length(n) not between 1 and 50 or n ~ '[[:cntrl:]]' or p_members is null or cardinality(p_members) not between 2 and 99 or array_ndims(p_members)<>1 or array_position(p_members,null) is not null or me.uid=any(p_members) then raise exception 'invalid group' using errcode='22023';end if;
 select count(*) into eligible from jp_private.chat_group_candidates() c where c.user_id=any(p_members);
 if eligible<>cardinality(p_members) then raise exception 'invite denied' using errcode='42501';end if;
 insert into jp_private.chat_custom_groups(label,created_by) values(n,me.uid) returning id into gid;
 insert into jp_private.chat_custom_members(group_id,user_id) select gid,unnest(array_append(p_members,me.uid));
 return 'custom:'||gid;
end $$;
create function jp_private.chat_group_participants(p_room text) returns table(label text,role text,is_me boolean,class_id smallint) language plpgsql stable security definer set search_path='' as $$
begin
 if p_room is null or p_room !~ '^custom:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' or not jp_private.chat_can_access(p_room) then raise exception 'denied' using errcode='42501';end if;
 return query select x.label,x.role,x.uid=auth.uid(),x.class_id from jp_private.chat_custom_members cm cross join lateral jp_private.chat_member(cm.user_id) x where cm.group_id=split_part(p_room,':',2)::uuid order by (x.uid=auth.uid()) desc,x.role,x.label;
end $$;
create function jp_private.chat_group_leave(p_room text) returns void language plpgsql security definer set search_path='' as $$
begin
 if p_room is null or p_room !~ '^custom:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' or not jp_private.chat_can_access(p_room) then raise exception 'denied' using errcode='42501';end if;
 delete from jp_private.chat_custom_members where group_id=split_part(p_room,':',2)::uuid and user_id=auth.uid();
end $$;
revoke all on function jp_private.chat_group_candidates() from public,anon,authenticated;
grant execute on function jp_private.chat_group_candidates() to authenticated;
create function public.jp_chat_group_candidates() returns table(user_id uuid,label text,role text,class_id smallint) language sql stable security invoker set search_path='' as $$select * from jp_private.chat_group_candidates()$$;
revoke all on function public.jp_chat_group_candidates() from public,anon,authenticated;
grant execute on function public.jp_chat_group_candidates() to authenticated;
revoke all on function jp_private.chat_group_create(text,uuid[]) from public,anon,authenticated;
grant execute on function jp_private.chat_group_create(text,uuid[]) to authenticated;
create function public.jp_chat_group_create(p_label text,p_members uuid[]) returns text language sql  security invoker set search_path='' as $$select * from jp_private.chat_group_create(p_label,p_members)$$;
revoke all on function public.jp_chat_group_create(text,uuid[]) from public,anon,authenticated;
grant execute on function public.jp_chat_group_create(text,uuid[]) to authenticated;
revoke all on function jp_private.chat_group_participants(text) from public,anon,authenticated;
grant execute on function jp_private.chat_group_participants(text) to authenticated;
create function public.jp_chat_group_participants(p_room text) returns table(label text,role text,is_me boolean,class_id smallint) language sql stable security invoker set search_path='' as $$select * from jp_private.chat_group_participants(p_room)$$;
revoke all on function public.jp_chat_group_participants(text) from public,anon,authenticated;
grant execute on function public.jp_chat_group_participants(text) to authenticated;
revoke all on function jp_private.chat_group_leave(text) from public,anon,authenticated;
grant execute on function jp_private.chat_group_leave(text) to authenticated;
create function public.jp_chat_group_leave(p_room text) returns void language sql  security invoker set search_path='' as $$select * from jp_private.chat_group_leave(p_room)$$;
revoke all on function public.jp_chat_group_leave(text) from public,anon,authenticated;
grant execute on function public.jp_chat_group_leave(text) to authenticated;
