-- Store the displayed organization year independently from the calendar date.
alter table public.jp_ops_settings
  add column organization_year integer not null default 2026
  check (organization_year between 2000 and 2100);

create function jp_private.organization_year_save(p_year integer,p_revision bigint)
returns bigint language plpgsql security definer set search_path='' as $$
declare actor uuid; oldrow public.jp_ops_settings%rowtype; newrow public.jp_ops_settings%rowtype;
begin
  actor:=jp_private.require_active_teacher();
  lock table public.jp_memberships in share mode;
  actor:=jp_private.require_active_teacher();
  if p_year is null or p_year not between 2000 and 2100 then
    raise exception 'invalid organization year' using errcode='22023';
  end if;
  select * into oldrow from public.jp_ops_settings where id=1 for update;
  if not found or oldrow.revision is distinct from p_revision then
    raise exception 'stale settings' using errcode='40001';
  end if;
  if oldrow.organization_year=p_year then return oldrow.revision; end if;
  update public.jp_ops_settings set organization_year=p_year,revision=revision+1 where id=1 returning * into newrow;
  insert into public.jp_settings_audit(actor_id,before_data,after_data)
    values(actor,jsonb_build_object('organization_year',oldrow.organization_year),jsonb_build_object('organization_year',newrow.organization_year));
  return newrow.revision;
end $$;
revoke all on function jp_private.organization_year_save(integer,bigint) from public,anon,authenticated;
grant execute on function jp_private.organization_year_save(integer,bigint) to authenticated;

create function public.jp_organization_year_save(p_year integer,p_revision bigint)
returns bigint language sql security invoker set search_path='' as $$
  select jp_private.organization_year_save(p_year,p_revision)
$$;
revoke all on function public.jp_organization_year_save(integer,bigint) from public,anon,authenticated;
grant execute on function public.jp_organization_year_save(integer,bigint) to authenticated;
