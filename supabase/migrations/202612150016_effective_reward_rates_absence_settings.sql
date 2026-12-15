
create table public.jp_reward_rates(start_date date primary key,catechism integer not null check(catechism between 0 and 100000),mass integer not null check(mass between 0 and 100000),altar integer not null check(altar between 0 and 100000),service integer not null check(service between 0 and 100000),legion integer not null check(legion between 0 and 100000),substitute integer not null check(substitute between 1 and 3),created_by uuid,created_at timestamptz not null default now());
insert into public.jp_reward_rates(start_date,catechism,mass,altar,service,legion,substitute) values('2000-01-01',50,150,250,200,100,2);
alter table public.jp_reward_rates enable row level security;revoke all on public.jp_reward_rates from public,anon,authenticated;grant select on public.jp_reward_rates to authenticated;
create policy jp_reward_rates_teacher on public.jp_reward_rates for select to authenticated using((select jp_private.is_teacher()));
create function jp_private.rate_at(p_date date) returns public.jp_reward_rates language sql stable security definer set search_path='' as $$select r from public.jp_reward_rates r where r.start_date<=p_date order by r.start_date desc limit 1$$;
revoke all on function jp_private.rate_at(date) from public,anon,authenticated;
create function jp_private.reward_rate_save(p_start date,p_catechism integer,p_mass integer,p_altar integer,p_service integer,p_legion integer,p_substitute integer) returns date language plpgsql security definer set search_path='' as $$
declare actor uuid; cutoff date;
begin
actor:=jp_private.require_active_teacher();lock table public.jp_memberships in share mode;actor:=jp_private.require_active_teacher();
-- Lock in the same order as attendance writers before reading the latest recorded date.
lock table public.jp_attendance,public.jp_liturgy,public.jp_legion in share mode;
lock table public.jp_reward_rates in share row exclusive mode;
select greatest((now() at time zone 'Asia/Seoul')::date,coalesce((select max(session_date) from public.jp_attendance),'2000-01-01'),coalesce((select max(service_date) from public.jp_liturgy where status<>'미확인'),'2000-01-01'),coalesce((select max(meeting_date) from public.jp_legion),'2000-01-01'),(select max(start_date) from public.jp_reward_rates)) into cutoff;
if p_start is null or p_start<=cutoff or p_start>'2100-01-01' then raise exception 'rate must start after recorded dates and reservations' using errcode='22023';end if;
insert into public.jp_reward_rates(start_date,catechism,mass,altar,service,legion,substitute,created_by) values(p_start,p_catechism,p_mass,p_altar,p_service,p_legion,p_substitute,actor);return p_start;end $$;
revoke all on function jp_private.reward_rate_save(date,integer,integer,integer,integer,integer,integer) from public,anon,authenticated;grant execute on function jp_private.reward_rate_save(date,integer,integer,integer,integer,integer,integer) to authenticated;
create function public.jp_reward_rate_save(p_start date,p_catechism integer,p_mass integer,p_altar integer,p_service integer,p_legion integer,p_substitute integer) returns date language sql security invoker set search_path='' as $$select jp_private.reward_rate_save(p_start,p_catechism,p_mass,p_altar,p_service,p_legion,p_substitute)$$;
revoke all on function public.jp_reward_rate_save(date,integer,integer,integer,integer,integer,integer) from public,anon,authenticated;grant execute on function public.jp_reward_rate_save(date,integer,integer,integer,integer,integer,integer) to authenticated;
alter table public.jp_legion add column reward integer not null default 0 check(reward>=0);
update public.jp_legion set reward=100 where status='present';
alter table public.jp_legion add constraint jp_legion_reward_status check(status='present' or reward=0);
create or replace function jp_private.attendance_save(p_date date,p_rows jsonb) returns integer language plpgsql security definer set search_path='' as $$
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
 amount:=case when item.status='present' then case when item.kind='mass' then (jp_private.rate_at(p_date)).mass else (jp_private.rate_at(p_date)).catechism end else 0 end;
 insert into public.jp_attendance(student_id,session_date,kind,status,reward,revision)
 values(item.student_id,p_date,item.kind,item.status,amount,1)
 on conflict(student_id,session_date,kind) do update set status=excluded.status,reward=excluded.reward,revision=public.jp_attendance.revision+1 returning * into new_row;
 insert into public.jp_ops_audit(actor_id,entity,target_id,session_date,before_data,after_data) values(actor,'attendance',item.student_id,p_date,case when old_exists then to_jsonb(old_row) else null end,to_jsonb(new_row));
 changed:=changed+1;
 end loop;
 return changed;
end $$;
create or replace function jp_private.liturgy_save(p_date date,p_mass text,p_role text,p_slot smallint,p_assigned text,p_status text,p_substitute text,p_revision bigint) returns bigint
language plpgsql security definer set search_path='' as $$
declare actor uuid; old_row public.jp_liturgy%rowtype; new_row public.jp_liturgy%rowtype; had boolean; actual text; sid uuid; amount integer:=0;
begin
 actor:=jp_private.require_active_teacher();
 lock table public.jp_memberships in share mode;
 actor:=jp_private.require_active_teacher();
 lock table public.jp_liturgy in share row exclusive mode;
 if p_date is null or p_date<'2000-01-01' or p_date>'2100-01-01' or p_status is null or p_status not in ('미확인','봉사 완료','불참','대타 봉사 완료') or p_mass is null or p_role is null or p_slot is null then raise exception 'invalid liturgy' using errcode='22023';end if;
 select * into old_row from public.jp_liturgy where service_date=p_date and mass=p_mass and role=p_role and slot=p_slot;
 had:=found;
 if p_revision is distinct from (case when had then old_row.revision else null end) then raise exception 'stale liturgy' using errcode='40001';end if;
 if (not had or old_row.assigned<>p_assigned) and p_status<>'미확인' then raise exception 'save assignment first' using errcode='22023';end if;
 if had and old_row.assigned<>p_assigned and old_row.status<>'미확인' then raise exception 'reset completed record first' using errcode='22023';end if;
 if p_status<>'미확인' and p_date>(now() at time zone 'Asia/Seoul')::date then raise exception 'future service' using errcode='22023';end if;
 if (not had or old_row.assigned<>p_assigned) and not jp_private.lit_candidate(p_assigned,p_role) then raise exception 'ineligible person' using errcode='22023';end if;
 if p_status='대타 봉사 완료' then
 if p_substitute is null or p_substitute=p_assigned or (not (had and old_row.substitute=p_substitute and old_row.status='대타 봉사 완료') and not jp_private.lit_candidate(p_substitute,p_role)) then raise exception 'invalid substitute' using errcode='22023';end if;
 else p_substitute:=null;end if;
 if exists(select 1 from public.jp_liturgy l where l.service_date=p_date and l.mass=p_mass and (not had or l.id<>old_row.id) and (l.assigned in (p_assigned,p_substitute) or l.substitute in (p_assigned,p_substitute))) then raise exception 'duplicate person' using errcode='22023';end if;
 actual:=case p_status when '봉사 완료' then p_assigned when '대타 봉사 완료' then p_substitute end;
 if left(actual,2)='s:' then sid:=substring(actual from 3)::uuid;amount:=case when p_role in ('대복사','소복사') then (jp_private.rate_at(p_date)).altar else (jp_private.rate_at(p_date)).service end * case when p_status='대타 봉사 완료' then (jp_private.rate_at(p_date)).substitute else 1 end;end if;
 if had and old_row.assigned=p_assigned and old_row.status=p_status and old_row.substitute is not distinct from p_substitute then return old_row.revision;end if;
 insert into public.jp_liturgy(service_date,mass,role,slot,assigned,substitute,status,recipient_student,reward) values(p_date,p_mass,p_role,p_slot,p_assigned,p_substitute,p_status,sid,amount)
 on conflict(service_date,mass,role,slot) do update set assigned=excluded.assigned,substitute=excluded.substitute,status=excluded.status,recipient_student=excluded.recipient_student,reward=excluded.reward,revision=public.jp_liturgy.revision+1 returning * into new_row;
 insert into public.jp_service_audit(actor_id,entity,target_id,before_data,after_data) values(actor,'liturgy',new_row.id,case when had then to_jsonb(old_row) end,to_jsonb(new_row));return new_row.revision;
end $$;
create or replace function jp_private.legion_save(p_date date,p_group text,p_rows jsonb) returns integer language plpgsql security definer set search_path='' as $$
declare actor uuid; item record; old_row public.jp_legion%rowtype; new_row public.jp_legion%rowtype; had boolean; changed integer:=0;
begin
 actor:=jp_private.require_active_teacher();
 lock table public.jp_memberships in share mode;
 actor:=jp_private.require_active_teacher();
 lock table public.jp_legion in share row exclusive mode;
 if p_date is null or p_date<'2000-01-01' or p_date>(now() at time zone 'Asia/Seoul')::date or p_group is null or p_group not in ('elementary','secondary') or p_rows is null or jsonb_typeof(p_rows)<>'array' then raise exception 'invalid meeting' using errcode='22023';end if;
 if jsonb_array_length(p_rows) not between 1 and 500 or exists(select 1 from jsonb_to_recordset(p_rows) x(student_id uuid,status text,revision bigint) group by student_id having count(*)>1) then raise exception 'invalid rows' using errcode='22023';end if;
 for item in select * from jsonb_to_recordset(p_rows) x(student_id uuid,status text,revision bigint) loop
 select * into old_row from public.jp_legion where meeting_date=p_date and group_id=p_group and student_id=item.student_id;had:=found;
 if item.revision is distinct from (case when had then old_row.revision else null end) then raise exception 'stale legion' using errcode='40001';end if;
 if item.status is null or item.status not in ('present','late','absent','unknown') or (not had and not exists(select 1 from public.jp_students s where s.id=item.student_id and s.active and '레지오'=any(s.activities) and (case p_group when 'elementary' then s.grade like '초등 %' else s.grade like '중등 %' or s.grade like '고등 %' end))) then raise exception 'ineligible member' using errcode='22023';end if;
 if had and old_row.status=item.status or not had and item.status='unknown' then continue;end if;
 insert into public.jp_legion(meeting_date,group_id,student_id,status,reward) values(p_date,p_group,item.student_id,item.status,case when item.status='present' then (jp_private.rate_at(p_date)).legion else 0 end)
 on conflict(meeting_date,group_id,student_id) do update set status=excluded.status,reward=excluded.reward,revision=public.jp_legion.revision+1 returning * into new_row;
 insert into public.jp_service_audit(actor_id,entity,target_id,before_data,after_data) values(actor,'legion',new_row.id,case when had then to_jsonb(old_row) end,to_jsonb(new_row));changed:=changed+1;
 end loop;return changed;
end $$;
create or replace function jp_private.my_talent() returns table(student_id uuid,total bigint) language sql stable security definer set search_path='' as $$
select t.student_id,sum(t.amount)::bigint from (select a.student_id,a.reward::bigint amount from public.jp_attendance a union all select l.recipient_student,l.reward::bigint from public.jp_liturgy l where l.recipient_student is not null union all select g.student_id,max(g.reward)::bigint from public.jp_legion g where status='present' group by g.student_id,g.meeting_date)t where (select jp_private.is_member()) and jp_private.can_read_student(t.student_id) group by t.student_id
$$;
create or replace view public.jp_talent_totals with(security_invoker=true) as
select student_id,sum(amount)::bigint total from (
select student_id,reward::bigint amount from public.jp_attendance union all select recipient_student,reward::bigint from public.jp_liturgy where recipient_student is not null union all select student_id,max(reward)::bigint from public.jp_legion where status='present' group by student_id,meeting_date
) t where (select jp_private.is_teacher()) group by student_id;
create table public.jp_ops_settings(id smallint primary key check(id=1),absence_weeks integer not null default 3 check(absence_weeks between 2 and 5),revision bigint not null default 1);
insert into public.jp_ops_settings(id) values(1);
create table public.jp_settings_audit(id bigint generated always as identity primary key,actor_id uuid not null,before_data jsonb not null,after_data jsonb not null,created_at timestamptz not null default now());
alter table public.jp_ops_settings enable row level security;alter table public.jp_settings_audit enable row level security;revoke all on public.jp_ops_settings,public.jp_settings_audit from public,anon,authenticated;grant select on public.jp_ops_settings,public.jp_settings_audit to authenticated;
create policy jp_ops_settings_teacher on public.jp_ops_settings for select to authenticated using((select jp_private.is_teacher()));
create policy jp_settings_audit_teacher on public.jp_settings_audit for select to authenticated using((select jp_private.is_teacher()));
create function jp_private.absence_setting_save(p_weeks integer,p_revision bigint) returns bigint language plpgsql security definer set search_path='' as $$
declare actor uuid;oldrow public.jp_ops_settings%rowtype;newrow public.jp_ops_settings%rowtype;
begin actor:=jp_private.require_active_teacher();lock table public.jp_memberships in share mode;actor:=jp_private.require_active_teacher();
select * into oldrow from public.jp_ops_settings where id=1 for update;
if oldrow.revision is distinct from p_revision then raise exception 'stale settings' using errcode='40001';end if;
if oldrow.absence_weeks=p_weeks then return oldrow.revision;end if;
update public.jp_ops_settings set absence_weeks=p_weeks,revision=revision+1 where id=1 returning * into newrow;
insert into public.jp_settings_audit(actor_id,before_data,after_data) values(actor,to_jsonb(oldrow),to_jsonb(newrow));return newrow.revision;end $$;
revoke all on function jp_private.absence_setting_save(integer,bigint) from public,anon,authenticated;grant execute on function jp_private.absence_setting_save(integer,bigint) to authenticated;
create function public.jp_absence_setting_save(p_weeks integer,p_revision bigint) returns bigint language sql security invoker set search_path='' as $$select jp_private.absence_setting_save(p_weeks,p_revision)$$;
revoke all on function public.jp_absence_setting_save(integer,bigint) from public,anon,authenticated;grant execute on function public.jp_absence_setting_save(integer,bigint) to authenticated;
create function jp_private.long_absences(p_date date) returns table(student_id uuid,name text,grade text,kind text,weeks bigint,since date) language plpgsql stable security definer set search_path='' as $$
begin perform jp_private.require_active_teacher();
if p_date is null or p_date>(now() at time zone 'Asia/Seoul')::date or p_date<'2000-01-01' then raise exception 'invalid date' using errcode='22023';end if;
return query with weekly as(select a.student_id,a.kind,date_trunc('week',a.session_date::timestamp)::date wk,bool_and(a.status='absent') absent,min(a.session_date) first_date from public.jp_attendance a join public.jp_students s on s.id=a.student_id and s.active where a.session_date<=p_date group by a.student_id,a.kind,date_trunc('week',a.session_date::timestamp)::date), ranked as(select w.*,sum(case when w.absent then 0 else 1 end) over(partition by w.student_id,w.kind order by w.wk desc rows unbounded preceding) breaks from weekly w)
select r.student_id,s.name,s.grade,r.kind,count(*),min(r.first_date) from ranked r join public.jp_students s on s.id=r.student_id where r.breaks=0 group by r.student_id,s.name,s.grade,r.kind having count(*)>=(select o.absence_weeks from public.jp_ops_settings o where o.id=1) order by count(*) desc,s.name;
end $$;
revoke all on function jp_private.long_absences(date) from public,anon,authenticated;grant execute on function jp_private.long_absences(date) to authenticated;
create function public.jp_long_absences(p_date date) returns table(student_id uuid,name text,grade text,kind text,weeks bigint,since date) language sql security invoker set search_path='' as $$select * from jp_private.long_absences(p_date)$$;
revoke all on function public.jp_long_absences(date) from public,anon,authenticated;grant execute on function public.jp_long_absences(date) to authenticated;
