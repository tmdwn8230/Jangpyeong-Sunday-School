
create function jp_private.chat_member(p_user uuid) returns table(uid uuid,role text,class_id smallint,label text,teacher_slot text) language sql stable security definer set search_path='' as $$
select m.user_id,m.role,case when m.role='teacher' then t.class_id when m.role='student' then s.class_id end,
coalesce(case when m.role='student' then s.name else a.name end,case m.role when 'teacher' then '교사' when 'student' then '학생' else '학부모' end),m.teacher_slot
from public.jp_memberships m join auth.users u on u.id=m.user_id
left join public.jp_teacher_slots t on t.id=m.teacher_slot left join public.jp_students s on s.id=m.student_id
left join public.jp_applications a on a.user_id=m.user_id
where m.user_id=p_user and m.active and u.email_confirmed_at is not null and (u.banned_until is null or u.banned_until<=now()) and not coalesce(u.is_anonymous,false)
and (m.role='teacher' or (m.role='student' and s.active) or (m.role='guardian' and exists(select 1 from public.jp_guardian_links g join public.jp_students st on st.id=g.student_id and st.active where g.guardian_id=m.user_id)))
$$;
revoke all on function jp_private.chat_member(uuid) from public,anon,authenticated;
create function jp_private.chat_dm_key(a uuid,b uuid) returns text language sql immutable set search_path='' as $$select 'dm:'||least(a::text,b::text)||':'||greatest(a::text,b::text)$$;
revoke all on function jp_private.chat_dm_key(uuid,uuid) from public,anon,authenticated;
create function jp_private.chat_can_access(p_room text) returns boolean language plpgsql stable security definer set search_path='' as $$
declare me record;other record; a uuid;b uuid;
begin
if auth.uid() is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then return false;end if;
select * into me from jp_private.chat_member(auth.uid());if not found then return false;end if;
if p_room='teachers' then return me.role='teacher';end if;
if p_room ~ '^class:[1-6]$' then return coalesce(me.role in ('teacher','student') and me.class_id=right(p_room,1)::smallint,false);end if;
if p_room !~ '^dm:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' or p_room is null then return false;end if;
a:=split_part(p_room,':',2)::uuid;b:=split_part(p_room,':',3)::uuid;
if a=b or p_room<>jp_private.chat_dm_key(a,b) or auth.uid() not in (a,b) then return false;end if;
select * into other from jp_private.chat_member(case when a=auth.uid() then b else a end);
return found and (me.role='teacher' or other.role='teacher');
end $$;
revoke all on function jp_private.chat_can_access(text) from public,anon,authenticated;
grant execute on function jp_private.chat_can_access(text) to authenticated;
create table public.jp_chat_messages(id bigint generated always as identity primary key,room text not null,author_id uuid not null,author_label text not null,body text not null check(char_length(btrim(body)) between 1 and 2000),reply_id bigint references public.jp_chat_messages(id),created_at timestamptz not null default now());
create index jp_chat_room_id on public.jp_chat_messages(room,id desc);
create table public.jp_chat_reads(message_id bigint references public.jp_chat_messages(id) on delete cascade,reader_id uuid not null,read_at timestamptz not null default now(),primary key(message_id,reader_id));
create table public.jp_chat_reports(id uuid primary key default gen_random_uuid(),message_id bigint not null references public.jp_chat_messages(id),reporter_id uuid not null,reported_id uuid not null,room text not null,body_snapshot text not null,reason text not null check(char_length(btrim(reason)) between 1 and 500),created_at timestamptz not null default now(),unique(message_id,reporter_id));
alter table public.jp_chat_messages enable row level security;
alter table public.jp_chat_reads enable row level security;
alter table public.jp_chat_reports enable row level security;
revoke all on public.jp_chat_messages,public.jp_chat_reads,public.jp_chat_reports from public,anon,authenticated;
grant select on public.jp_chat_messages,public.jp_chat_reads,public.jp_chat_reports to authenticated;
create policy jp_chat_message_read on public.jp_chat_messages for select to authenticated using(jp_private.chat_can_access(room));
create policy jp_chat_receipt_read on public.jp_chat_reads for select to authenticated using(exists(select 1 from public.jp_chat_messages m where m.id=message_id));
create function jp_private.chat_supervisor() returns boolean language sql stable security definer set search_path='' as $$select coalesce(auth.jwt()->>'is_anonymous','false')='false' and exists(select 1 from jp_private.chat_member(auth.uid()) where teacher_slot in ('priest','vice'))$$;
revoke all on function jp_private.chat_supervisor() from public,anon,authenticated;grant execute on function jp_private.chat_supervisor() to authenticated;
create policy jp_chat_report_read on public.jp_chat_reports for select to authenticated using((reporter_id=auth.uid() and jp_private.chat_can_access(room)) or (jp_private.chat_supervisor() and reported_id<>auth.uid()));
create function jp_private.chat_rooms() returns table(room text,label text,kind text,member_count bigint) language plpgsql stable security definer set search_path='' as $$
declare me record;
begin
if auth.uid() is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then return;end if;
select * into me from jp_private.chat_member(auth.uid());if not found then return;end if;
if me.role='teacher' then return query select 'teachers'::text,'교사 단체 채팅방'::text,'group'::text,count(*) from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.role='teacher';end if;
if me.role in ('teacher','student') and me.class_id is not null then return query select 'class:'||me.class_id,c.name||' 채팅방','group'::text,(select count(*) from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.class_id=me.class_id and x.role in ('teacher','student')) from public.jp_classes c where c.id=me.class_id;end if;
return query select jp_private.chat_dm_key(me.uid,x.uid),x.label||' · '||case x.role when 'teacher' then '교사' when 'student' then '학생' else '학부모' end,'dm'::text,2::bigint from public.jp_memberships m cross join lateral jp_private.chat_member(m.user_id) x where x.uid<>me.uid and (me.role='teacher' or x.role='teacher') order by x.label,x.uid;
end $$;
create function jp_private.chat_send(p_room text,p_body text,p_reply bigint) returns bigint language plpgsql security definer set search_path='' as $$
declare me record;mid bigint;
begin
lock table public.jp_memberships in share mode;
if not jp_private.chat_can_access(p_room) then raise exception 'chat denied' using errcode='42501';end if;
if p_body is null or char_length(btrim(p_body)) not between 1 and 2000 then raise exception 'invalid message' using errcode='22023';end if;
if p_reply is not null and not exists(select 1 from public.jp_chat_messages where id=p_reply and room=p_room) then raise exception 'invalid reply' using errcode='22023';end if;
select * into me from jp_private.chat_member(auth.uid());
insert into public.jp_chat_messages(room,author_id,author_label,body,reply_id) values(p_room,me.uid,me.label,btrim(p_body),p_reply) returning id into mid;return mid;
end $$;
create function jp_private.chat_read(p_room text,p_ids bigint[]) returns integer language plpgsql security definer set search_path='' as $$
declare n integer;
begin
if not jp_private.chat_can_access(p_room) then raise exception 'chat denied' using errcode='42501';end if;
if cardinality(p_ids) is null or cardinality(p_ids)>100 then raise exception 'invalid receipts' using errcode='22023';end if;
insert into public.jp_chat_reads(message_id,reader_id) select id,auth.uid() from public.jp_chat_messages where room=p_room and id=any(p_ids) and author_id<>auth.uid() on conflict do nothing;get diagnostics n=row_count;return n;
end $$;
create function jp_private.chat_report(p_id bigint,p_reason text) returns uuid language plpgsql security definer set search_path='' as $$
declare msg public.jp_chat_messages%rowtype;rid uuid;
begin
select * into msg from public.jp_chat_messages where id=p_id;
if not found or not jp_private.chat_can_access(msg.room) or msg.author_id=auth.uid() then raise exception 'report denied' using errcode='42501';end if;
if p_reason is null or char_length(btrim(p_reason)) not between 1 and 500 then raise exception 'invalid reason' using errcode='22023';end if;
insert into public.jp_chat_reports(message_id,reporter_id,reported_id,room,body_snapshot,reason) values(msg.id,auth.uid(),msg.author_id,msg.room,msg.body,btrim(p_reason)) on conflict(message_id,reporter_id) do nothing returning id into rid;
if rid is null then select id into rid from public.jp_chat_reports where message_id=p_id and reporter_id=auth.uid();end if;return rid;
end $$;

revoke all on function jp_private.chat_rooms() from public,anon,authenticated;grant execute on function jp_private.chat_rooms() to authenticated;
create function public.jp_chat_rooms() returns table(room text,label text,kind text,member_count bigint) language sql security invoker set search_path='' as $$select * from jp_private.chat_rooms()$$;
revoke all on function public.jp_chat_rooms() from public,anon,authenticated;grant execute on function public.jp_chat_rooms() to authenticated;

revoke all on function jp_private.chat_send(text,text,bigint) from public,anon,authenticated;grant execute on function jp_private.chat_send(text,text,bigint) to authenticated;
create function public.jp_chat_send(p_room text,p_body text,p_reply bigint) returns bigint language sql security invoker set search_path='' as $$select jp_private.chat_send(p_room,p_body,p_reply)$$;
revoke all on function public.jp_chat_send(text,text,bigint) from public,anon,authenticated;grant execute on function public.jp_chat_send(text,text,bigint) to authenticated;

revoke all on function jp_private.chat_read(text,bigint[]) from public,anon,authenticated;grant execute on function jp_private.chat_read(text,bigint[]) to authenticated;
create function public.jp_chat_read(p_room text,p_ids bigint[]) returns integer language sql security invoker set search_path='' as $$select jp_private.chat_read(p_room,p_ids)$$;
revoke all on function public.jp_chat_read(text,bigint[]) from public,anon,authenticated;grant execute on function public.jp_chat_read(text,bigint[]) to authenticated;

revoke all on function jp_private.chat_report(bigint,text) from public,anon,authenticated;grant execute on function jp_private.chat_report(bigint,text) to authenticated;
create function public.jp_chat_report(p_id bigint,p_reason text) returns uuid language sql security invoker set search_path='' as $$select jp_private.chat_report(p_id,p_reason)$$;
revoke all on function public.jp_chat_report(bigint,text) from public,anon,authenticated;grant execute on function public.jp_chat_report(bigint,text) to authenticated;
