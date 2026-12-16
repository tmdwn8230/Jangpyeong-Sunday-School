-- Annual graduation stage: preview and explicitly confirmed February execution.
create table jp_private.annual_graduation_runs (
 school_year integer primary key check (school_year between 2000 and 2099),
 actor_id uuid not null,
 applied_at timestamptz not null default now(),
 students_count integer not null,
 student_accounts_count integer not null,
 guardian_accounts_count integer not null,
 kept_guardians uuid[] not null default '{}'
);
alter table jp_private.annual_graduation_runs enable row level security;
revoke all on jp_private.annual_graduation_runs from public, anon, authenticated;

create function jp_private.annual_graduation_today()
returns date language sql stable set search_path='' as $$
 select (now() at time zone 'Asia/Seoul')::date
$$;
revoke all on function jp_private.annual_graduation_today() from public,anon,authenticated;

create function jp_private.annual_graduation_plan()
returns jsonb language sql stable security invoker set search_path='' as $$
 with graduating as (
   select s.id,s.name,s.baptism_name,s.grade,s.class_id,s.revision,m.user_id,
     case when s.class_id<>6 then 'review'
       when m.active=true and (m.role<>'student' or a.status is distinct from 'approved') then 'review'
       else 'graduate' end as action,
     (m.active is true) as account_active
   from public.jp_students s
   left join public.jp_memberships m on m.student_id=s.id
   left join public.jp_applications a on a.user_id=m.user_id
   where s.active and s.grade='고등 3학년'
 ), candidates as (
   select * from graduating where action='graduate'
 ), guardians as (
   select m.user_id,coalesce(a.name,'이름 미등록') as name,a.baptism_name,
     case when a.status is distinct from 'approved' then 'review'
          when exists(select 1 from public.jp_guardian_links l join public.jp_students s on s.id=l.student_id
          where l.guardian_id=m.user_id and s.active and not exists(select 1 from candidates c where c.id=s.id)) then 'retain'
          else 'deactivate' end as action,
     (select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'name',s.name,'grade',s.grade) order by s.id),'[]'::jsonb)
      from public.jp_guardian_links l join public.jp_students s on s.id=l.student_id
      where l.guardian_id=m.user_id and s.active and exists(select 1 from candidates c where c.id=s.id)) as graduating_children,
     (select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'name',s.name,'grade',s.grade) order by s.id),'[]'::jsonb)
      from public.jp_guardian_links l join public.jp_students s on s.id=l.student_id
      where l.guardian_id=m.user_id and s.active and not exists(select 1 from candidates c where c.id=s.id)) as remaining_children
   from public.jp_memberships m
   left join public.jp_applications a on a.user_id=m.user_id
   where m.role='guardian' and m.active
     and exists(select 1 from public.jp_guardian_links l join candidates c on c.id=l.student_id where l.guardian_id=m.user_id)
 )
 select jsonb_build_object(
   'students',(select coalesce(jsonb_agg(to_jsonb(g) order by g.id),'[]'::jsonb) from graduating g),
   'guardians',(select coalesce(jsonb_agg(to_jsonb(g) order by g.user_id),'[]'::jsonb) from guardians g)
 )
$$;
revoke all on function jp_private.annual_graduation_plan() from public,anon,authenticated;

create function jp_private.annual_graduation_preview(p_year integer)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare d date; plan jsonb; prior jp_private.annual_graduation_runs%rowtype;
begin
 perform jp_private.require_active_teacher();
 d:=jp_private.annual_graduation_today();
 if p_year is null or p_year not between 2000 and 2099 then raise exception 'invalid year' using errcode='22023';end if;
 select * into prior from jp_private.annual_graduation_runs where school_year=p_year;
 plan:=jp_private.annual_graduation_plan();
 return jsonb_build_object('year',p_year,'today',d,'completed',prior.school_year is not null,
  'result',case when prior.school_year is null then null else jsonb_build_object('students',prior.students_count,'student_accounts',prior.student_accounts_count,'guardian_accounts',prior.guardian_accounts_count,'applied_at',prior.applied_at) end,
  'can_run',prior.school_year is null and extract(year from d)=p_year and extract(month from d)=2,
  'fingerprint',md5(plan::text),'plan',plan);
end $$;
revoke all on function jp_private.annual_graduation_preview(integer) from public,anon,authenticated;
grant execute on function jp_private.annual_graduation_preview(integer) to authenticated;

create function jp_private.annual_graduation_apply(p_year integer,p_fingerprint text,p_keep uuid[])
returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid; d date; plan jsonb; r jsonb; old_row public.jp_students%rowtype; new_row public.jp_students%rowtype; ns integer:=0; nu integer:=0; ng integer:=0;
begin
 actor:=jp_private.require_active_teacher();
 d:=jp_private.annual_graduation_today();
 if p_year is null or p_year not between 2000 and 2099 or extract(year from d)<>p_year or extract(month from d)<>2
 then raise exception 'February only' using errcode='22023';end if;
 lock table public.jp_memberships in share row exclusive mode;
 actor:=jp_private.require_active_teacher();
 lock table public.jp_students,public.jp_guardian_links,public.jp_applications in share row exclusive mode;
 if exists(select 1 from jp_private.annual_graduation_runs where school_year=p_year) then raise exception 'annual graduation already completed' using errcode='23505';end if;
 plan:=jp_private.annual_graduation_plan();
 if p_fingerprint is distinct from md5(plan::text) then raise exception 'stale graduation preview' using errcode='40001';end if;
 if p_keep is null or array_position(p_keep,null) is not null or cardinality(p_keep)<>(select count(distinct x) from unnest(p_keep) x)
    or exists(select 1 from unnest(p_keep) x where not exists(select 1 from jsonb_array_elements(plan->'guardians') g where (g->>'user_id')::uuid=x and g->>'action'='deactivate'))
 then raise exception 'invalid guardian exceptions' using errcode='22023';end if;
 if exists(select 1 from jsonb_array_elements(plan->'students') s where s->>'action'='review')
 then raise exception 'graduation student needs review' using errcode='22023';end if;
 if exists(select 1 from jsonb_array_elements(plan->'guardians') g where g->>'action'='review')
 then raise exception 'guardian needs review' using errcode='22023';end if;
 for r in select value from jsonb_array_elements(plan->'students') where value->>'action'='graduate' loop
  select * into old_row from public.jp_students where id=(r->>'id')::uuid for update;
  if not found or old_row.active is distinct from true or old_row.grade<>'고등 3학년' or old_row.class_id<>6 then raise exception 'stale graduating student' using errcode='40001';end if;
  if (r->>'account_active')::boolean then
   perform jp_private.member_decision((r->>'user_id')::uuid,'deactivate','{}'::uuid[]);
   nu:=nu+1;
  end if;
  update public.jp_students set active=false,revision=revision+1 where id=old_row.id returning * into new_row;
  insert into public.jp_ops_audit(actor_id,entity,target_id,before_data,after_data)
   values(actor,'student',new_row.id,to_jsonb(old_row),to_jsonb(new_row));
  ns:=ns+1;
 end loop;
 for r in select value from jsonb_array_elements(plan->'guardians') where value->>'action'='deactivate' and not ((value->>'user_id')::uuid=any(p_keep)) loop
  if exists(select 1 from public.jp_guardian_links l join public.jp_students s on s.id=l.student_id where l.guardian_id=(r->>'user_id')::uuid and s.active)
  then raise exception 'guardian has remaining child' using errcode='40001';end if;
  perform jp_private.member_decision((r->>'user_id')::uuid,'deactivate','{}'::uuid[]);
  ng:=ng+1;
 end loop;
 if ns=0 then raise exception 'no graduating students' using errcode='22023';end if;
 insert into jp_private.annual_graduation_runs(school_year,actor_id,students_count,student_accounts_count,guardian_accounts_count,kept_guardians)
 values(p_year,actor,ns,nu,ng,p_keep);
 return jsonb_build_object('students',ns,'student_accounts',nu,'guardian_accounts',ng,'guardian_kept',cardinality(p_keep));
end $$;
revoke all on function jp_private.annual_graduation_apply(integer,text,uuid[]) from public,anon,authenticated;
grant execute on function jp_private.annual_graduation_apply(integer,text,uuid[]) to authenticated;

create function public.jp_annual_graduation_preview(p_year integer)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.annual_graduation_preview(p_year) $$;
create function public.jp_annual_graduation_apply(p_year integer,p_fingerprint text,p_keep uuid[])
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.annual_graduation_apply(p_year,p_fingerprint,p_keep) $$;
revoke all on function public.jp_annual_graduation_preview(integer) from public,anon,authenticated;
revoke all on function public.jp_annual_graduation_apply(integer,text,uuid[]) from public,anon,authenticated;
grant execute on function public.jp_annual_graduation_preview(integer) to authenticated;
grant execute on function public.jp_annual_graduation_apply(integer,text,uuid[]) to authenticated;