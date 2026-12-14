-- Initial schema draft for a NEW, empty Supabase development project.
-- Do not apply to production before policy and integration tests.
begin;
create schema if not exists jp_private;
revoke all on schema jp_private from public;
grant usage on schema jp_private to authenticated;

create table public.jp_classes (
 id smallint primary key check(id between 1 and 6),
 name text not null
);
insert into public.jp_classes values
 (1,'유치부 및 초등 1~2학년'),(2,'초등 3~4학년'),(3,'초등 5~6학년'),
 (4,'중등 1~2학년'),(5,'중등 3학년 및 고등 1학년'),(6,'고등 2~3학년');
create table public.jp_teacher_slots (
 id text primary key,
 class_id smallint references public.jp_classes(id),
 label text not null
);
insert into public.jp_teacher_slots values
 ('priest',null,'교장'),('vice',null,'교감'),
 ('A',1,'담임'),('B',2,'담임'),('C',3,'담임'),('D',4,'담임'),
 ('E',5,'담임'),('F',6,'담임'),('G',6,'부담임');
create table public.jp_students (
 id uuid primary key default gen_random_uuid(),
 name text not null check(char_length(name) between 1 and 80),
 baptism_name text,
 grade text not null,
 class_id smallint not null references public.jp_classes(id),
 active boolean not null default true
);
-- Requests are separate from authority. No client may approve itself.
create table public.jp_applications (
 user_id uuid primary key references auth.users(id) on delete cascade,
 username text not null unique check(username ~ '^[a-z0-9_-]{3,32}$'),
 name text not null check(char_length(name) between 1 and 80),
 requested_role text not null check(requested_role in ('student','teacher','guardian')),
 requested_slot text references public.jp_teacher_slots(id),
 grade text,
 baptism_name text,
 child_hint text check(char_length(child_hint)<=300),
 relation text check(relation in ('부','모','조부','조모','외조부','외조모','기타 보호자')),
 relation_other text check(char_length(relation_other)<=40),
 status text not null default 'pending' check(status in ('pending','approved','rejected','inactive')),
 created_at timestamptz not null default now(),
 check(requested_role <> 'guardian' or (relation is not null and nullif(btrim(child_hint),'') is not null and (relation <> '기타 보호자' or nullif(btrim(relation_other),'') is not null))),
 check(requested_role <> 'teacher' or requested_slot is not null),
 check(requested_role <> 'student' or grade is not null)
);
-- Only trusted server/database administrators can create approved memberships.
create table public.jp_memberships (
 user_id uuid primary key references auth.users(id) on delete cascade,
 role text not null check(role in ('student','teacher','guardian')),
 active boolean not null default true,
 teacher_slot text unique references public.jp_teacher_slots(id),
 student_id uuid unique references public.jp_students(id),
 check((role='teacher' and teacher_slot is not null and student_id is null)
 or (role='student' and student_id is not null and teacher_slot is null)
 or (role='guardian' and teacher_slot is null and student_id is null))
);
create table public.jp_guardian_links (
 guardian_id uuid references public.jp_memberships(user_id) on delete cascade,
 student_id uuid references public.jp_students(id),
 relation text not null check(relation in ('부','모','조부','조모','외조부','외조모','기타 보호자')),
 relation_other text check(char_length(relation_other)<=40),
 primary key(guardian_id,student_id),
 check(relation <> '기타 보호자' or nullif(btrim(relation_other),'') is not null)
);
create table public.jp_attendance (
 student_id uuid references public.jp_students(id),
 session_date date not null,
 kind text not null check(kind in ('catechism','mass')),
 status text not null check(status in ('present','late','absent','unknown')),
 reward integer not null default 0 check(reward>=0),
 primary key(student_id,session_date,kind),
 check(status='present' or reward=0)
);
create function jp_private.is_teacher() returns boolean
 language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.jp_memberships m
 where m.user_id=(select auth.uid()) and m.active and m.role='teacher'
 and coalesce((select auth.jwt())->>'is_anonymous','false')='false')
 $$;
create function jp_private.can_read_student(sid uuid) returns boolean
 language sql stable security definer set search_path='' as $$
 select jp_private.is_teacher() or exists(
 select 1 from public.jp_memberships m
 where m.user_id=(select auth.uid()) and m.active
 and coalesce((select auth.jwt())->>'is_anonymous','false')='false'
 and ((m.role='student' and m.student_id=sid)
 or (m.role='guardian' and exists(select 1 from public.jp_guardian_links g where g.guardian_id=m.user_id and g.student_id=sid))))
 $$;
revoke all on function jp_private.is_teacher() from public,anon,authenticated;
revoke all on function jp_private.can_read_student(uuid) from public,anon,authenticated;
grant execute on function jp_private.is_teacher() to authenticated;
grant execute on function jp_private.can_read_student(uuid) to authenticated;

alter table public.jp_classes enable row level security;
alter table public.jp_teacher_slots enable row level security;
alter table public.jp_students enable row level security;
alter table public.jp_applications enable row level security;
alter table public.jp_memberships enable row level security;
alter table public.jp_guardian_links enable row level security;
alter table public.jp_attendance enable row level security;
revoke all on public.jp_classes,public.jp_teacher_slots,public.jp_students,public.jp_applications,public.jp_memberships,public.jp_guardian_links,public.jp_attendance from public,anon,authenticated;
grant select on public.jp_classes,public.jp_teacher_slots,public.jp_students,public.jp_applications,public.jp_memberships,public.jp_guardian_links,public.jp_attendance to authenticated;
grant insert(user_id,username,name,requested_role,requested_slot,grade,baptism_name,child_hint,relation,relation_other) on public.jp_applications to authenticated;

create policy jp_classes_read on public.jp_classes for select to authenticated using(true);
create policy jp_slots_read on public.jp_teacher_slots for select to authenticated using(true);
create policy jp_applications_read on public.jp_applications for select to authenticated using((user_id=(select auth.uid()) and coalesce((select auth.jwt())->>'is_anonymous','false')='false') or (select jp_private.is_teacher()));
create policy jp_applications_request on public.jp_applications for insert to authenticated with check(user_id=(select auth.uid()) and status='pending' and coalesce((select auth.jwt())->>'is_anonymous','false')='false');
create policy jp_memberships_read on public.jp_memberships for select to authenticated using((user_id=(select auth.uid()) and coalesce((select auth.jwt())->>'is_anonymous','false')='false') or (select jp_private.is_teacher()));
create policy jp_guardian_read on public.jp_guardian_links for select to authenticated using((select jp_private.is_teacher()) or (guardian_id=(select auth.uid()) and exists(select 1 from public.jp_memberships m where m.user_id=guardian_id and m.active and m.role='guardian')));
create policy jp_students_read on public.jp_students for select to authenticated using(jp_private.can_read_student(id));
create policy jp_attendance_read on public.jp_attendance for select to authenticated using(jp_private.can_read_student(student_id));
-- Writes to approved membership, links, roster and attendance intentionally denied
-- until audited server workflows, validation and correction ledger are implemented.
commit;
