-- Follow-up records are operational student-care information, not attendance or reward changes.
create table jp_private.absence_followups (
 id uuid primary key,
 student_id uuid not null references public.jp_students(id) on delete cascade,
 contact_date date not null check(contact_date>='2000-01-01'),
 status text not null check(status in ('attempted','reached','follow_up')),
 recorded_by uuid references auth.users(id) on delete set null,
 recorded_at timestamptz not null default clock_timestamp()
);
create index absence_followups_student_date_idx on jp_private.absence_followups(student_id,contact_date desc,recorded_at desc,id desc);
alter table jp_private.absence_followups enable row level security;
revoke all on jp_private.absence_followups from public,anon,authenticated;

create function jp_private.absence_followup_list(p_date date) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare today date:=(now() at time zone 'Asia/Seoul')::date; rows jsonb;
begin
 perform jp_private.require_active_teacher();
 if p_date is null or p_date>today or p_date<'2000-01-01' then raise exception 'invalid date' using errcode='22023';end if;
 with grouped as (
  select x.student_id,min(x.since) since,max(x.weeks) max_weeks,
   jsonb_agg(jsonb_build_object('kind',x.kind,'weeks',x.weeks,'since',x.since) order by case x.kind when 'mass' then 0 else 1 end) streaks
  from jp_private.long_absences(p_date) x group by x.student_id
 )
 select coalesce(jsonb_agg(jsonb_build_object('student_id',g.student_id,'name',s.name,'baptism_name',s.baptism_name,'grade',s.grade,'since',g.since,'streaks',g.streaks,'history',coalesce(h.entries,'[]'::jsonb)) order by g.max_weeks desc,s.class_id,s.name,g.student_id),'[]'::jsonb)
 into rows from grouped g join public.jp_students s on s.id=g.student_id and s.active
 left join lateral (
  select jsonb_agg(jsonb_build_object('contact_date',f.contact_date,'status',f.status,'recorded_at',f.recorded_at,'teacher',coalesce(t.label,'이전 담당 교사')) order by f.contact_date desc,f.recorded_at desc,f.id desc) entries
  from (select id,contact_date,status,recorded_at,recorded_by from jp_private.absence_followups where student_id=g.student_id and contact_date between g.since and p_date order by contact_date desc,recorded_at desc,id desc limit 10) f
  left join lateral jp_private.chat_member(f.recorded_by) t on t.role='teacher'
 ) h on true;
 return jsonb_build_object('as_of',p_date,'today',today,'can_record',p_date=today,'students',rows);
end $$;
create function public.jp_absence_followup_list(p_date date) returns jsonb
language sql stable set search_path='' as $$select jp_private.absence_followup_list(p_date)$$;
revoke all on function jp_private.absence_followup_list(date),public.jp_absence_followup_list(date) from public,anon,authenticated;
grant execute on function jp_private.absence_followup_list(date),public.jp_absence_followup_list(date) to authenticated;

create function jp_private.absence_followup_add(p_student uuid,p_as_of date,p_since date,p_contact_date date,p_status text,p_request uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare actor uuid; today date:=(now() at time zone 'Asia/Seoul')::date; actual_since date; rid uuid;
begin
 actor:=jp_private.require_active_teacher();
 if p_student is null or p_as_of is distinct from today or p_since is null or p_contact_date is null or p_contact_date>today or p_contact_date<p_since or p_status is null or p_status not in ('attempted','reached','follow_up') or p_request is null then raise exception 'invalid contact record' using errcode='22023';end if;
 lock table public.jp_memberships in share mode; actor:=jp_private.require_active_teacher();
 -- Serialize with attendance corrections while validating the current absence streak.
 perform 1 from public.jp_ops_settings where id=1 for share;
 lock table public.jp_attendance in share mode;
 select min(x.since) into actual_since from jp_private.long_absences(today) x where x.student_id=p_student;
 if actual_since is null or actual_since is distinct from p_since then raise exception 'absence status changed' using errcode='40001';end if;
 insert into jp_private.absence_followups(id,student_id,contact_date,status,recorded_by) values(p_request,p_student,p_contact_date,p_status,actor) on conflict(id) do nothing returning id into rid;
 if rid is null then
  select f.id into rid from jp_private.absence_followups f where f.id=p_request and f.student_id=p_student and f.recorded_by=actor and f.contact_date=p_contact_date and f.status=p_status;
  if rid is null then raise exception 'duplicate contact request' using errcode='23505';end if;
 end if;
 return rid;
end $$;
create function public.jp_absence_followup_add(p_student uuid,p_as_of date,p_since date,p_contact_date date,p_status text,p_request uuid) returns uuid
language sql set search_path='' as $$select jp_private.absence_followup_add(p_student,p_as_of,p_since,p_contact_date,p_status,p_request)$$;
revoke all on function jp_private.absence_followup_add(uuid,date,date,date,text,uuid),public.jp_absence_followup_add(uuid,date,date,date,text,uuid) from public,anon,authenticated;
grant execute on function jp_private.absence_followup_add(uuid,date,date,date,text,uuid),public.jp_absence_followup_add(uuid,date,date,date,text,uuid) to authenticated;
