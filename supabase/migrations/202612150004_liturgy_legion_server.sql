create table public.jp_liturgy (
 id uuid primary key default gen_random_uuid(),
 service_date date not null, mass text not null check(mass in ('주일학교 미사','평일 미사','특별 미사')),
 role text not null check(role in ('해설','1독서','2독서','보편지향기도','예물 봉헌','대복사','소복사','건반','드럼','선창')),
 slot smallint not null check(slot between 1 and 10),
 assigned text not null, substitute text,
 status text not null check(status in ('미확인','봉사 완료','불참','대타 봉사 완료')),
 recipient_student uuid references public.jp_students(id), reward integer not null default 0 check(reward>=0),
 revision bigint not null default 1,
 unique(service_date,mass,role,slot),
 check((status='대타 봉사 완료')=(substitute is not null)),
 check(reward=0 or recipient_student is not null)
);
create table public.jp_legion (
 id uuid primary key default gen_random_uuid(),
 meeting_date date not null, group_id text not null check(group_id in ('elementary','secondary')),
 student_id uuid not null references public.jp_students(id),
 status text not null check(status in ('present','late','absent','unknown')),
 revision bigint not null default 1,
 unique(meeting_date,group_id,student_id)
);
create table public.jp_service_audit(
 id uuid primary key default gen_random_uuid(),actor_id uuid not null,entity text not null check(entity in ('liturgy','legion')),target_id uuid not null,
 before_data jsonb,after_data jsonb not null,created_at timestamptz not null default now()
);
alter table public.jp_liturgy enable row level security;
alter table public.jp_legion enable row level security;
alter table public.jp_service_audit enable row level security;
revoke all on public.jp_liturgy,public.jp_legion,public.jp_service_audit from public,anon,authenticated;
grant select on public.jp_liturgy,public.jp_legion,public.jp_service_audit to authenticated;
create policy jp_liturgy_teacher on public.jp_liturgy for select to authenticated using((select jp_private.is_teacher()));
create policy jp_legion_teacher on public.jp_legion for select to authenticated using((select jp_private.is_teacher()));
create policy jp_service_audit_teacher on public.jp_service_audit for select to authenticated using((select jp_private.is_teacher()));
create function jp_private.lit_candidate(p_person text,p_role text) returns boolean language plpgsql stable security definer set search_path='' as $$
declare uid uuid;
begin
 if p_person is null or p_person !~ '^[st]:[0-9a-fA-F-]{36}$' then return false; end if;
 uid:=substring(p_person from 3)::uuid;
 if left(p_person,2)='t:' then return exists(select 1 from public.jp_memberships m where m.user_id=uid and m.active and m.role='teacher'); end if;
 return exists(select 1 from public.jp_students s where s.id=uid and s.active and (p_role not in ('건반','드럼','선창') or case p_role when '건반' then '성가대·건반' else p_role end=any(s.activities)));
exception when invalid_text_representation then return false;
end $$;
revoke all on function jp_private.lit_candidate(text,text) from public,anon,authenticated;
create function jp_private.liturgy_save(p_date date,p_mass text,p_role text,p_slot smallint,p_assigned text,p_status text,p_substitute text,p_revision bigint) returns bigint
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
 if left(actual,2)='s:' then sid:=substring(actual from 3)::uuid;amount:=case when p_role in ('대복사','소복사') then 250 else 200 end * case when p_status='대타 봉사 완료' then 2 else 1 end;end if;
 if had and old_row.assigned=p_assigned and old_row.status=p_status and old_row.substitute is not distinct from p_substitute then return old_row.revision;end if;
 insert into public.jp_liturgy(service_date,mass,role,slot,assigned,substitute,status,recipient_student,reward) values(p_date,p_mass,p_role,p_slot,p_assigned,p_substitute,p_status,sid,amount)
 on conflict(service_date,mass,role,slot) do update set assigned=excluded.assigned,substitute=excluded.substitute,status=excluded.status,recipient_student=excluded.recipient_student,reward=excluded.reward,revision=public.jp_liturgy.revision+1 returning * into new_row;
 insert into public.jp_service_audit(actor_id,entity,target_id,before_data,after_data) values(actor,'liturgy',new_row.id,case when had then to_jsonb(old_row) end,to_jsonb(new_row));return new_row.revision;
end $$;
revoke all on function jp_private.liturgy_save(date,text,text,smallint,text,text,text,bigint) from public,anon,authenticated;
grant execute on function jp_private.liturgy_save(date,text,text,smallint,text,text,text,bigint) to authenticated;
create function public.jp_liturgy_save(p_date date,p_mass text,p_role text,p_slot smallint,p_assigned text,p_status text,p_substitute text,p_revision bigint) returns bigint language sql security invoker set search_path='' as $$select jp_private.liturgy_save(p_date,p_mass,p_role,p_slot,p_assigned,p_status,p_substitute,p_revision)$$;
revoke all on function public.jp_liturgy_save(date,text,text,smallint,text,text,text,bigint) from public,anon,authenticated;
grant execute on function public.jp_liturgy_save(date,text,text,smallint,text,text,text,bigint) to authenticated;
create function jp_private.legion_save(p_date date,p_group text,p_rows jsonb) returns integer language plpgsql security definer set search_path='' as $$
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
 insert into public.jp_legion(meeting_date,group_id,student_id,status) values(p_date,p_group,item.student_id,item.status)
 on conflict(meeting_date,group_id,student_id) do update set status=excluded.status,revision=public.jp_legion.revision+1 returning * into new_row;
 insert into public.jp_service_audit(actor_id,entity,target_id,before_data,after_data) values(actor,'legion',new_row.id,case when had then to_jsonb(old_row) end,to_jsonb(new_row));changed:=changed+1;
 end loop;return changed;
end $$;
revoke all on function jp_private.legion_save(date,text,jsonb) from public,anon,authenticated;
grant execute on function jp_private.legion_save(date,text,jsonb) to authenticated;
create function public.jp_legion_save(p_date date,p_group text,p_rows jsonb) returns integer language sql security invoker set search_path='' as $$select jp_private.legion_save(p_date,p_group,p_rows)$$;
revoke all on function public.jp_legion_save(date,text,jsonb) from public,anon,authenticated;
grant execute on function public.jp_legion_save(date,text,jsonb) to authenticated;
create view public.jp_talent_totals with(security_invoker=true) as
select student_id,sum(amount)::bigint total from (
 select student_id,reward::bigint amount from public.jp_attendance
 union all select recipient_student,reward::bigint from public.jp_liturgy where recipient_student is not null
 union all select student_id,100::bigint from public.jp_legion where status='present' group by student_id,meeting_date
) t where (select jp_private.is_teacher()) group by student_id;
revoke all on public.jp_talent_totals from public,anon,authenticated;
grant select on public.jp_talent_totals to authenticated;