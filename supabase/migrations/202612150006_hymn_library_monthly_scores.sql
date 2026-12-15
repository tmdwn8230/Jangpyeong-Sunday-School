create table public.jp_hymns(
 id uuid primary key default gen_random_uuid(),
 number text not null check(char_length(btrim(number)) between 1 and 20),
 title text not null check(char_length(btrim(title)) between 1 and 120),
 season text not null default '연중' check(char_length(season) between 1 and 40),
 active boolean not null default true,
 created_by uuid not null, created_at timestamptz not null default now(),
 revision bigint not null default 1,
 unique(number)
);
create table public.jp_hymn_sets(
 service_date date not null,
 mass text not null check(mass in ('주일학교 미사','평일 미사','특별 미사')),
 entrance uuid references public.jp_hymns(id),
 offertory uuid references public.jp_hymns(id),
 communion1 uuid references public.jp_hymns(id),
 communion2 uuid references public.jp_hymns(id),
 closing uuid references public.jp_hymns(id),
 revision bigint not null default 1,
 updated_by uuid not null,
 updated_at timestamptz not null default now(),
 primary key(service_date,mass)
);
create table public.jp_hymn_audit(id uuid primary key default gen_random_uuid(),actor_id uuid not null,entity text not null check(entity in ('hymn','set')),before_data jsonb,after_data jsonb not null,created_at timestamptz not null default now());
alter table public.jp_hymns enable row level security;
alter table public.jp_hymn_sets enable row level security;
alter table public.jp_hymn_audit enable row level security;
revoke all on public.jp_hymns,public.jp_hymn_sets,public.jp_hymn_audit from public,anon,authenticated;
grant select on public.jp_hymns,public.jp_hymn_sets,public.jp_hymn_audit to authenticated;
create policy jp_hymns_read on public.jp_hymns for select to authenticated using((select jp_private.is_member()));
create policy jp_hymn_sets_read on public.jp_hymn_sets for select to authenticated using((select jp_private.is_member()));
create policy jp_hymn_audit_read on public.jp_hymn_audit for select to authenticated using((select jp_private.is_teacher()));
create function jp_private.hymn_save(p_id uuid,p_revision bigint,p_number text,p_title text,p_season text,p_active boolean) returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; oldrow public.jp_hymns%rowtype; newrow public.jp_hymns%rowtype;
begin
actor:=jp_private.require_active_teacher();lock table public.jp_memberships in share mode;actor:=jp_private.require_active_teacher();
if p_id is null then
 insert into public.jp_hymns(number,title,season,created_by) values(btrim(p_number),btrim(p_title),p_season,actor) returning * into newrow;
else
 select * into oldrow from public.jp_hymns where id=p_id for update;
 if not found or oldrow.revision is distinct from p_revision then raise exception 'stale hymn' using errcode='40001';end if;
 update public.jp_hymns set number=btrim(p_number),title=btrim(p_title),season=p_season,active=p_active,revision=revision+1 where id=p_id returning * into newrow;
end if;
insert into public.jp_hymn_audit(actor_id,entity,before_data,after_data) values(actor,'hymn',case when p_id is not null then to_jsonb(oldrow) end,to_jsonb(newrow));return newrow.id;end $$;
create function jp_private.hymn_set_save(p_date date,p_mass text,p_revision bigint,p_ids uuid[]) returns bigint language plpgsql security definer set search_path='' as $$
declare actor uuid; oldrow public.jp_hymn_sets%rowtype;newrow public.jp_hymn_sets%rowtype;had boolean;idx integer;prior uuid[];
begin
actor:=jp_private.require_active_teacher();lock table public.jp_memberships in share mode;actor:=jp_private.require_active_teacher();
if p_date is null or p_date<'2000-01-01' or p_date>'2100-01-01' or p_mass is null or p_mass not in ('주일학교 미사','평일 미사','특별 미사') or cardinality(p_ids) is distinct from 5 or array_lower(p_ids,1) is distinct from 1 then raise exception 'invalid hymn set' using errcode='22023';end if;
lock table public.jp_hymn_sets in share row exclusive mode;
select * into oldrow from public.jp_hymn_sets where service_date=p_date and mass=p_mass;had:=found;
if p_revision is distinct from (case when had then oldrow.revision else null end) then raise exception 'stale hymn set' using errcode='40001';end if;
prior:=array[oldrow.entrance,oldrow.offertory,oldrow.communion1,oldrow.communion2,oldrow.closing];
for idx in 1..5 loop
if p_ids[idx] is not null and (not had or p_ids[idx] is distinct from prior[idx]) and not exists(select 1 from public.jp_hymns where id=p_ids[idx] and active) then raise exception 'inactive hymn' using errcode='22023';end if;end loop;
insert into public.jp_hymn_sets(service_date,mass,entrance,offertory,communion1,communion2,closing,updated_by) values(p_date,p_mass,p_ids[1],p_ids[2],p_ids[3],p_ids[4],p_ids[5],actor)
on conflict(service_date,mass) do update set entrance=excluded.entrance,offertory=excluded.offertory,communion1=excluded.communion1,communion2=excluded.communion2,closing=excluded.closing,updated_by=actor,updated_at=now(),revision=public.jp_hymn_sets.revision+1 returning * into newrow;
insert into public.jp_hymn_audit(actor_id,entity,before_data,after_data) values(actor,'set',case when had then to_jsonb(oldrow) end,to_jsonb(newrow));return newrow.revision;end $$;
revoke all on function jp_private.hymn_save(uuid,bigint,text,text,text,boolean) from public,anon,authenticated;
grant execute on function jp_private.hymn_save(uuid,bigint,text,text,text,boolean) to authenticated;
create function public.jp_hymn_save(p_id uuid,p_revision bigint,p_number text,p_title text,p_season text,p_active boolean) returns uuid language sql security invoker set search_path='' as $$select jp_private.hymn_save(p_id,p_revision,p_number,p_title,p_season,p_active)$$;
revoke all on function public.jp_hymn_save(uuid,bigint,text,text,text,boolean) from public,anon,authenticated;
grant execute on function public.jp_hymn_save(uuid,bigint,text,text,text,boolean) to authenticated;
revoke all on function jp_private.hymn_set_save(date,text,bigint,uuid[]) from public,anon,authenticated;
grant execute on function jp_private.hymn_set_save(date,text,bigint,uuid[]) to authenticated;
create function public.jp_hymn_set_save(p_date date,p_mass text,p_revision bigint,p_ids uuid[]) returns bigint language sql security invoker set search_path='' as $$select jp_private.hymn_set_save(p_date,p_mass,p_revision,p_ids)$$;
revoke all on function public.jp_hymn_set_save(date,text,bigint,uuid[]) from public,anon,authenticated;
grant execute on function public.jp_hymn_set_save(date,text,bigint,uuid[]) to authenticated;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('jp-hymn-scores','jp-hymn-scores',false,41943040,array['application/pdf','image/jpeg','image/png']);
create policy jp_score_read on storage.objects for select to authenticated using(bucket_id='jp-hymn-scores' and (select jp_private.is_member()) and exists(select 1 from public.jp_hymns h where h.id::text=(storage.foldername(name))[1]));
create policy jp_score_insert on storage.objects for insert to authenticated with check(bucket_id='jp-hymn-scores' and (select jp_private.is_teacher()) and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(pdf|jpg|png)$' and exists(select 1 from public.jp_hymns h where h.id::text=(storage.foldername(name))[1] and h.active));
create policy jp_score_delete on storage.objects for delete to authenticated using(bucket_id='jp-hymn-scores' and (select jp_private.is_teacher()) and exists(select 1 from public.jp_hymns h where h.id::text=(storage.foldername(name))[1]));
