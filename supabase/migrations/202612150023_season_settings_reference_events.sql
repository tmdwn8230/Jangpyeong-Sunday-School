
create table public.jp_season_settings(id smallint primary key check(id=1),advent boolean not null default true,christmas boolean not null default true,lent boolean not null default true,easter boolean not null default true,saints boolean not null default true,devotions boolean not null default true,revision bigint not null default 1);
insert into public.jp_season_settings(id) values(1);
alter table public.jp_season_settings enable row level security;
revoke all on public.jp_season_settings from public,anon,authenticated;
grant select on public.jp_season_settings to authenticated;
create policy jp_season_settings_read on public.jp_season_settings for select to authenticated using((select jp_private.is_member()));
create function jp_private.season_settings_save(p_revision bigint,p_advent boolean,p_christmas boolean,p_lent boolean,p_easter boolean,p_saints boolean,p_devotions boolean) returns bigint language plpgsql security definer set search_path='' as $$
declare actor uuid;oldrow public.jp_season_settings%rowtype;newrow public.jp_season_settings%rowtype;
begin
actor:=jp_private.require_active_teacher();lock table public.jp_memberships in share mode;actor:=jp_private.require_active_teacher();
select * into oldrow from public.jp_season_settings where id=1 for update;
if p_revision is distinct from oldrow.revision then raise exception 'stale season settings' using errcode='40001';end if;
if row(oldrow.advent,oldrow.christmas,oldrow.lent,oldrow.easter,oldrow.saints,oldrow.devotions) is not distinct from row(p_advent,p_christmas,p_lent,p_easter,p_saints,p_devotions) then return oldrow.revision;end if;
update public.jp_season_settings set advent=p_advent,christmas=p_christmas,lent=p_lent,easter=p_easter,saints=p_saints,devotions=p_devotions,revision=revision+1 where id=1 returning * into newrow;
insert into public.jp_settings_audit(actor_id,before_data,after_data) values(actor,to_jsonb(oldrow),to_jsonb(newrow));return newrow.revision;
end $$;
revoke all on function jp_private.season_settings_save(bigint,boolean,boolean,boolean,boolean,boolean,boolean) from public,anon,authenticated;
grant execute on function jp_private.season_settings_save(bigint,boolean,boolean,boolean,boolean,boolean,boolean) to authenticated;
create function public.jp_season_settings_save(p_revision bigint,p_advent boolean,p_christmas boolean,p_lent boolean,p_easter boolean,p_saints boolean,p_devotions boolean) returns bigint language sql security invoker set search_path='' as $$select jp_private.season_settings_save(p_revision,p_advent,p_christmas,p_lent,p_easter,p_saints,p_devotions)$$;
revoke all on function public.jp_season_settings_save(bigint,boolean,boolean,boolean,boolean,boolean,boolean) from public,anon,authenticated;
grant execute on function public.jp_season_settings_save(bigint,boolean,boolean,boolean,boolean,boolean,boolean) to authenticated;
create function jp_private.season_reference_add(p_rows jsonb) returns integer language plpgsql security definer set search_path='' as $$
declare actor uuid; item record;n integer:=0;
begin
actor:=jp_private.require_active_teacher();lock table public.jp_memberships in share mode;actor:=jp_private.require_active_teacher();
if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) not between 1 and 30 then raise exception 'invalid references' using errcode='22023';end if;
lock table public.jp_events in share row exclusive mode;
for item in select * from jsonb_to_recordset(p_rows) as t(event_date date,title text) loop
 if item.event_date is null or item.event_date<'2000-01-01' or item.event_date>'2100-01-01' or item.title is null or char_length(btrim(item.title)) not between 1 and 120 then raise exception 'invalid reference' using errcode='22023';end if;
 if not exists(select 1 from public.jp_events e where e.event_date=item.event_date and btrim(e.title)=btrim(item.title)) then
 perform jp_private.event_save(null,null,item.event_date,btrim(item.title),'전례',null,'','전례력 참고 일정입니다. 본당의 실제 미사·행사 시간은 별도로 확인해 주세요.');n:=n+1;
 end if;
end loop;return n;end $$;
revoke all on function jp_private.season_reference_add(jsonb) from public,anon,authenticated;
grant execute on function jp_private.season_reference_add(jsonb) to authenticated;
create function public.jp_season_reference_add(p_rows jsonb) returns integer language sql security invoker set search_path='' as $$select jp_private.season_reference_add(p_rows)$$;
revoke all on function public.jp_season_reference_add(jsonb) from public,anon,authenticated;
grant execute on function public.jp_season_reference_add(jsonb) to authenticated;
