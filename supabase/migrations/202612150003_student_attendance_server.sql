alter table public.jp_students add column gender text check(gender in ('남','여')), add column first_communion boolean not null default false, add column activities text[] not null default '{}', add column revision bigint not null default 0;
alter table public.jp_students add constraint jp_student_activities_valid check(activities <@ array['레지오','성가대·건반','드럼','선창']::text[]);
alter table public.jp_attendance add column revision bigint not null default 1;
create table public.jp_ops_audit (
 id uuid primary key default gen_random_uuid(),
 actor_id uuid not null,
 entity text not null check(entity in ('student','attendance')),
 target_id uuid not null,
 session_date date,
 before_data jsonb,
 after_data jsonb not null,
 created_at timestamptz not null default now()
);
alter table public.jp_ops_audit enable row level security;
revoke all on public.jp_ops_audit from public,anon,authenticated;
grant select on public.jp_ops_audit to authenticated;
create policy jp_ops_audit_teacher on public.jp_ops_audit for select to authenticated using((select jp_private.is_teacher()));
create index jp_ops_audit_created_idx on public.jp_ops_audit(created_at desc);
create function jp_private.require_active_teacher() returns uuid language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid();
begin
 if actor is null or not jp_private.is_teacher() or not exists(select 1 from auth.users u where u.id=actor and u.email_confirmed_at is not null and coalesce(u.is_anonymous,false)=false and (u.banned_until is null or u.banned_until<=now())) then
 raise exception 'not authorized' using errcode='42501';
 end if;
 return actor;
end $$;
revoke all on function jp_private.require_active_teacher() from public,anon,authenticated;
create function jp_private.student_save(p_id uuid,p_revision bigint,p_name text,p_grade text,p_gender text,p_baptism text,p_first_communion boolean,p_activities text[],p_active boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare actor uuid; class_no smallint; old_row public.jp_students%rowtype; new_row public.jp_students%rowtype;
begin
 actor:=jp_private.require_active_teacher();
 lock table public.jp_memberships in share mode;
 actor:=jp_private.require_active_teacher();
 class_no:=case
 when p_grade in ('유치부','초등 1학년','초등 2학년') then 1
 when p_grade in ('초등 3학년','초등 4학년') then 2
 when p_grade in ('초등 5학년','초등 6학년') then 3
 when p_grade in ('중등 1학년','중등 2학년') then 4
 when p_grade in ('중등 3학년','고등 1학년') then 5
 when p_grade in ('고등 2학년','고등 3학년') then 6 end;
 if class_no is null or p_name is null or char_length(btrim(p_name)) not between 1 and 80 or p_gender is null or p_gender not in ('남','여') or char_length(coalesce(p_baptism,''))>80 or p_first_communion is null or p_active is null or p_activities is null or array_position(p_activities,null) is not null or not (p_activities <@ array['레지오','성가대·건반','드럼','선창']::text[]) or cardinality(p_activities)<>(select count(distinct x) from unnest(p_activities) x) then raise exception 'invalid student' using errcode='22023'; end if;
 if p_id is null then
 insert into public.jp_students(name,grade,class_id,gender,baptism_name,first_communion,activities,active)
 values(btrim(p_name),p_grade,class_no,p_gender,nullif(btrim(p_baptism),''),p_first_communion,p_activities,true) returning * into new_row;
 else
 select * into old_row from public.jp_students where id=p_id for update;
 if not found or p_revision is distinct from old_row.revision then raise exception 'stale student record' using errcode='40001'; end if;
 update public.jp_students set name=btrim(p_name),grade=p_grade,class_id=class_no,gender=p_gender,baptism_name=nullif(btrim(p_baptism),''),first_communion=p_first_communion,activities=p_activities,active=p_active,revision=revision+1 where id=p_id returning * into new_row;
 end if;
 insert into public.jp_ops_audit(actor_id,entity,target_id,before_data,after_data) values(actor,'student',new_row.id,case when p_id is null then null else to_jsonb(old_row) end,to_jsonb(new_row));
 return new_row.id;
end $$;
revoke all on function jp_private.student_save(uuid,bigint,text,text,text,text,boolean,text[],boolean) from public,anon,authenticated;
grant execute on function jp_private.student_save(uuid,bigint,text,text,text,text,boolean,text[],boolean) to authenticated;
create function public.jp_student_save(p_id uuid,p_revision bigint,p_name text,p_grade text,p_gender text,p_baptism text,p_first_communion boolean,p_activities text[],p_active boolean)
returns uuid language sql security invoker set search_path='' as $$
select jp_private.student_save(p_id,p_revision,p_name,p_grade,p_gender,p_baptism,p_first_communion,p_activities,p_active)
$$;
revoke all on function public.jp_student_save(uuid,bigint,text,text,text,text,boolean,text[],boolean) from public,anon,authenticated;
grant execute on function public.jp_student_save(uuid,bigint,text,text,text,text,boolean,text[],boolean) to authenticated;
create function jp_private.attendance_save(p_date date,p_rows jsonb) returns integer language plpgsql security definer set search_path='' as $$
declare actor uuid; item record; old_row public.jp_attendance%rowtype; new_row public.jp_attendance%rowtype; amount integer; changed integer:=0; old_exists boolean;
begin
 actor:=jp_private.require_active_teacher();
 if p_date is null or p_date> (now() at time zone 'Asia/Seoul')::date or p_date<'2000-01-01'::date or p_rows is null or jsonb_typeof(p_rows)<>'array' then raise exception 'invalid date or rows' using errcode='22023'; end if;
 if jsonb_array_length(p_rows) not between 1 and 1000 then raise exception 'invalid row count' using errcode='22023'; end if;
 lock table public.jp_memberships in share mode;
 actor:=jp_private.require_active_teacher();
 -- Serialize writes and reject stale drafts instead of overwriting another teacher.
 lock table public.jp_attendance in share row exclusive mode;
 if exists(select 1 from jsonb_to_recordset(p_rows) as x(student_id uuid,kind text,status text,revision bigint) group by student_id,kind having count(*)>1) then raise exception 'duplicate row' using errcode='22023'; end if;
 for item in select * from jsonb_to_recordset(p_rows) as x(student_id uuid,kind text,status text,revision bigint) order by student_id,kind loop
 if item.student_id is null or item.kind is null or item.kind not in ('catechism','mass') or item.status is null or item.status not in ('present','late','absent','unknown') or not exists(select 1 from public.jp_students s where s.id=item.student_id and s.active) then raise exception 'invalid attendance' using errcode='22023'; end if;
 select * into old_row from public.jp_attendance where student_id=item.student_id and session_date=p_date and kind=item.kind;
 old_exists:=found;
 if item.revision is distinct from (case when old_exists then old_row.revision else null end) then raise exception 'stale attendance record' using errcode='40001'; end if;
 if old_exists and old_row.status=item.status then continue; end if;
 if not old_exists and item.status='unknown' then continue; end if;
 amount:=case when item.status='present' then case when item.kind='mass' then 150 else 50 end else 0 end;
 insert into public.jp_attendance(student_id,session_date,kind,status,reward,revision)
 values(item.student_id,p_date,item.kind,item.status,amount,1)
 on conflict(student_id,session_date,kind) do update set status=excluded.status,reward=excluded.reward,revision=public.jp_attendance.revision+1 returning * into new_row;
 insert into public.jp_ops_audit(actor_id,entity,target_id,session_date,before_data,after_data) values(actor,'attendance',item.student_id,p_date,case when old_exists then to_jsonb(old_row) else null end,to_jsonb(new_row));
 changed:=changed+1;
 end loop;
 return changed;
end $$;
revoke all on function jp_private.attendance_save(date,jsonb) from public,anon,authenticated;
grant execute on function jp_private.attendance_save(date,jsonb) to authenticated;
create function public.jp_attendance_save(p_date date,p_rows jsonb) returns integer language sql security invoker set search_path='' as $$
select jp_private.attendance_save(p_date,p_rows)
$$;
revoke all on function public.jp_attendance_save(date,jsonb) from public,anon,authenticated;
grant execute on function public.jp_attendance_save(date,jsonb) to authenticated;
create view public.jp_attendance_totals with(security_invoker=true) as
select student_id,sum(reward)::bigint as total from public.jp_attendance group by student_id;
revoke all on public.jp_attendance_totals from public,anon,authenticated;
grant select on public.jp_attendance_totals to authenticated;
