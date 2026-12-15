alter table public.jp_hymn_sets add column pending_numbers text[] not null default array[null,null,null,null,null]::text[] check(cardinality(pending_numbers)=5 and array_lower(pending_numbers,1)=1 and coalesce(char_length(pending_numbers[1]),0)<=20 and coalesce(char_length(pending_numbers[2]),0)<=20 and coalesce(char_length(pending_numbers[3]),0)<=20 and coalesce(char_length(pending_numbers[4]),0)<=20 and coalesce(char_length(pending_numbers[5]),0)<=20);
create or replace function jp_private.hymn_set_save(p_date date,p_mass text,p_revision bigint,p_ids uuid[]) returns bigint language plpgsql security definer set search_path='' as $$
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
on conflict(service_date,mass) do update set pending_numbers=array[null,null,null,null,null]::text[],entrance=excluded.entrance,offertory=excluded.offertory,communion1=excluded.communion1,communion2=excluded.communion2,closing=excluded.closing,updated_by=actor,updated_at=now(),revision=public.jp_hymn_sets.revision+1 returning * into newrow;
insert into public.jp_hymn_audit(actor_id,entity,before_data,after_data) values(actor,'set',case when had then to_jsonb(oldrow) end,to_jsonb(newrow));return newrow.revision;end $$;
create function jp_private.hymn_set_numbers_save(p_date date,p_revision bigint,p_numbers text[]) returns bigint language plpgsql security definer set search_path='' as $$
declare actor uuid; oldrow public.jp_hymn_sets%rowtype; newrow public.jp_hymn_sets%rowtype; had boolean; idx integer; n text; h public.jp_hymns%rowtype; prior uuid[]; ids uuid[]:=array[null,null,null,null,null]::uuid[]; pending text[]:=array[null,null,null,null,null]::text[];
begin
actor:=jp_private.require_active_teacher();lock table public.jp_memberships in share mode;actor:=jp_private.require_active_teacher();
if p_date is null or p_date<'2000-01-01' or p_date>'2100-01-01' or extract(dow from p_date)<>0 or cardinality(p_numbers) is distinct from 5 or array_lower(p_numbers,1) is distinct from 1 then raise exception 'invalid hymn set' using errcode='22023';end if;
lock table public.jp_hymn_sets in share row exclusive mode;
select * into oldrow from public.jp_hymn_sets where service_date=p_date and mass='주일학교 미사';had:=found;
if p_revision is distinct from (case when had then oldrow.revision else null end) then raise exception 'stale hymn set' using errcode='40001';end if;
prior:=array[oldrow.entrance,oldrow.offertory,oldrow.communion1,oldrow.communion2,oldrow.closing];
for idx in 1..5 loop
 n:=nullif(btrim(p_numbers[idx]),'');
 if n is null then continue;end if;
 if char_length(n)>20 or n ~ '[[:cntrl:]]' then raise exception 'invalid hymn number' using errcode='22023';end if;
 select * into h from public.jp_hymns where number=n;
 if found and (h.active or h.id=prior[idx]) then ids[idx]:=h.id;
 elsif found and not h.active then raise exception 'inactive hymn' using errcode='22023';
 else pending[idx]:=n;end if;
end loop;
insert into public.jp_hymn_sets(service_date,mass,entrance,offertory,communion1,communion2,closing,pending_numbers,updated_by) values(p_date,'주일학교 미사',ids[1],ids[2],ids[3],ids[4],ids[5],pending,actor)
on conflict(service_date,mass) do update set entrance=excluded.entrance,offertory=excluded.offertory,communion1=excluded.communion1,communion2=excluded.communion2,closing=excluded.closing,pending_numbers=excluded.pending_numbers,updated_by=actor,updated_at=now(),revision=public.jp_hymn_sets.revision+1 returning * into newrow;
insert into public.jp_hymn_audit(actor_id,entity,before_data,after_data) values(actor,'set',case when had then to_jsonb(oldrow) end,to_jsonb(newrow));return newrow.revision;
end $$;
revoke all on function jp_private.hymn_set_numbers_save(date,bigint,text[]) from public,anon,authenticated;
grant execute on function jp_private.hymn_set_numbers_save(date,bigint,text[]) to authenticated;
create function public.jp_hymn_set_numbers_save(p_date date,p_revision bigint,p_numbers text[]) returns bigint language sql security invoker set search_path='' as $$select jp_private.hymn_set_numbers_save(p_date,p_revision,p_numbers)$$;
revoke all on function public.jp_hymn_set_numbers_save(date,bigint,text[]) from public,anon,authenticated;
grant execute on function public.jp_hymn_set_numbers_save(date,bigint,text[]) to authenticated;