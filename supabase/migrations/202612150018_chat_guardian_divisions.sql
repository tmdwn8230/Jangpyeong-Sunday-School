create or replace function jp_private.chat_can_access(p_room text) returns boolean language plpgsql stable security definer set search_path='' as $$
declare me record;other record; a uuid;b uuid;
begin
if auth.uid() is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then return false;end if;
select * into me from jp_private.chat_member(auth.uid());if not found then return false;end if;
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
if jp_private.chat_can_access('guardians:elementary') then return query select 'guardians:elementary'::text,'초등부 자모회 채팅방'::text,'group'::text,count(*) from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.role='guardian' and exists(select 1 from public.jp_guardian_links g join public.jp_students s on s.id=g.student_id where g.guardian_id=x.uid and s.active and s.class_id between 1 and 3);end if;
if jp_private.chat_can_access('guardians:secondary') then return query select 'guardians:secondary'::text,'중고등부 자모회 채팅방'::text,'group'::text,count(*) from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.role='guardian' and exists(select 1 from public.jp_guardian_links g join public.jp_students s on s.id=g.student_id where g.guardian_id=x.uid and s.active and s.class_id between 4 and 6);end if;
if jp_private.chat_can_access('teachers') then return query select 'teachers'::text,'교사 단체 채팅방'::text,'group'::text,count(*) from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.role='teacher' and x.teacher_slot<>'priest';end if;
if jp_private.chat_can_access('teachers:elementary') then return query select 'teachers:elementary'::text,'초등부 교사 채팅방'::text,'group'::text,count(*) from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.role='teacher' and (x.teacher_slot='vice' or x.class_id between 1 and 3);end if;
if jp_private.chat_can_access('teachers:secondary') then return query select 'teachers:secondary'::text,'중고등부 교사 채팅방'::text,'group'::text,count(*) from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.role='teacher' and x.class_id between 4 and 6;end if;
if me.role in ('teacher','student') and me.class_id is not null then return query select 'class:'||me.class_id,c.name||' 채팅방','group'::text,(select count(*) from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.class_id=me.class_id and x.role in ('teacher','student')) from public.jp_classes c where c.id=me.class_id;end if;
return query select jp_private.chat_dm_key(me.uid,x.uid),x.label||' · '||case x.role when 'teacher' then '교사' when 'student' then '학생' else '학부모' end,'dm'::text,2::bigint from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.uid<>me.uid and (me.role='teacher' or x.role='teacher') order by x.label,x.uid;
end $$;