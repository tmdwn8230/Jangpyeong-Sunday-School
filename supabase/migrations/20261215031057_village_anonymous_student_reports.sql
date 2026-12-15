create table jp_private.village_student_reports (
 id uuid primary key default gen_random_uuid(),
 reporter_id uuid not null references auth.users(id) on delete cascade,
 reported_id uuid not null references auth.users(id) on delete cascade,
 class_id smallint not null references public.jp_classes(id),
 reason text not null check(char_length(reason) between 5 and 1000),
 scene text not null,
 created_at timestamptz not null default now(),
 reviewed_at timestamptz,
 reviewed_by uuid references auth.users(id) on delete set null,
 check(reporter_id<>reported_id)
);
alter table jp_private.village_student_reports enable row level security;
revoke all on jp_private.village_student_reports from public,anon,authenticated;
create index village_student_reports_class_idx on jp_private.village_student_reports(class_id,created_at desc);
create index village_student_reports_reporter_idx on jp_private.village_student_reports(reporter_id,created_at desc);
create function jp_private.village_student_report(p_action text,p_session uuid default null,p_target uuid default null,p_reason text default null,p_id uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); ts timestamptz:=clock_timestamp(); own record; target_user uuid; target_class smallint; my_scene text; body text; rows jsonb; unread bigint;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501'; end if;
 select * into own from jp_private.chat_member(me);
 if not found then raise exception 'denied' using errcode='42501'; end if;
 if p_action in ('check','submit') then
  if own.role<>'student' or p_session is null then raise exception 'denied' using errcode='42501'; end if;
  select scene into my_scene from jp_private.village_social_presence where user_id=me and session_id=p_session and seen_at>=ts-interval '35 seconds';
  if not found then raise exception 'not in village' using errcode='42501'; end if;
  select s.user_id,m.class_id into target_user,target_class from jp_private.village_social_presence s cross join lateral jp_private.chat_member(s.user_id) m where s.contact_id=p_target and s.user_id<>me and m.role='student' and s.seen_at>=ts-interval '35 seconds';
  if target_user is null or target_class is null then return jsonb_build_object('eligible',false); end if;
  if p_action='check' then return jsonb_build_object('eligible',true); end if;
  body:=btrim(coalesce(p_reason,''));
  if char_length(body) not between 5 and 1000 then raise exception 'invalid reason' using errcode='22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended(me::text,107));
  if (select count(*) from jp_private.village_student_reports where reporter_id=me and created_at>=ts-interval '1 hour')>=5 or exists(select 1 from jp_private.village_student_reports where reporter_id=me and reported_id=target_user and reason=body and created_at>=ts-interval '10 minutes') then raise exception 'rate limit' using errcode='54000'; end if;
  insert into jp_private.village_student_reports(reporter_id,reported_id,class_id,reason,scene) values(me,target_user,target_class,body,my_scene);
  return jsonb_build_object('submitted',true);
 end if;
 if own.role<>'teacher' or own.teacher_slot not in ('A','B','C','D','E','F') or own.class_id is null then raise exception 'denied' using errcode='42501'; end if;
 if p_action='review' then
  update jp_private.village_student_reports set reviewed_at=ts,reviewed_by=me where id=p_id and class_id=own.class_id and reviewed_at is null;
 elsif p_action not in ('list','count') then raise exception 'invalid action' using errcode='22023';
 end if;
 select count(*) into unread from jp_private.village_student_reports where class_id=own.class_id and reviewed_at is null;
 if p_action='count' then return jsonb_build_object('unread',unread); end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'student',coalesce(st.name,a.name,'학생'),'baptism',coalesce(nullif(st.baptism_name,''),a.baptism_name,''),'reason',r.reason,'scene',r.scene,'created_at',r.created_at,'reviewed_at',r.reviewed_at) order by r.created_at desc),'[]'::jsonb) into rows
 from (select * from jp_private.village_student_reports where class_id=own.class_id order by (reviewed_at is null) desc,created_at desc limit 100) r
 left join public.jp_memberships mm on mm.user_id=r.reported_id left join public.jp_students st on st.id=mm.student_id left join public.jp_applications a on a.user_id=r.reported_id;
 return jsonb_build_object('unread',unread,'reports',rows);
end; $$;
revoke all on function jp_private.village_student_report(text,uuid,uuid,text,uuid) from public,anon,authenticated;
grant execute on function jp_private.village_student_report(text,uuid,uuid,text,uuid) to authenticated;
create function public.jp_village_student_report(p_action text,p_session uuid default null,p_target uuid default null,p_reason text default null,p_id uuid default null)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_student_report(p_action,p_session,p_target,p_reason,p_id) $$;
revoke all on function public.jp_village_student_report(text,uuid,uuid,text,uuid) from public,anon,authenticated;
grant execute on function public.jp_village_student_report(text,uuid,uuid,text,uuid) to authenticated;
