
create table public.jp_notification_settings(
 user_id uuid primary key references auth.users(id) on delete cascade,
 enabled boolean not null default true,
 chat_enabled boolean not null default true,
 preview boolean not null default false,
 quiet boolean not null default false,
 quiet_from time(0) not null default '22:00',
 quiet_to time(0) not null default '08:00',
 revision bigint not null default 1,
 updated_at timestamptz not null default now(),
 check(not quiet or quiet_from<>quiet_to)
);
alter table public.jp_notification_settings enable row level security;
revoke all on public.jp_notification_settings from public,anon,authenticated;
grant select on public.jp_notification_settings to authenticated;
create policy jp_notification_own on public.jp_notification_settings for select to authenticated using(user_id=auth.uid() and (select jp_private.is_member()));
create function jp_private.notification_save(p_revision bigint,p_enabled boolean,p_chat boolean,p_preview boolean,p_quiet boolean,p_from time,p_to time) returns bigint language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid();oldrev bigint;newrev bigint;
begin
if actor is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'not authorized' using errcode='42501';end if;
lock table public.jp_memberships in share mode;
if not exists(select 1 from jp_private.chat_member(actor)) then raise exception 'not authorized' using errcode='42501';end if;
if p_enabled is null or p_chat is null or p_preview is null or p_quiet is null or p_from is null or p_to is null or (p_quiet and p_from=p_to) then raise exception 'invalid settings' using errcode='22023';end if;
perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('jp_notification:'||actor::text,0));
select revision into oldrev from public.jp_notification_settings where user_id=actor;
if p_revision is distinct from oldrev then raise exception 'stale settings' using errcode='40001';end if;
insert into public.jp_notification_settings(user_id,enabled,chat_enabled,preview,quiet,quiet_from,quiet_to) values(actor,p_enabled,p_chat,p_preview,p_quiet,p_from,p_to)
on conflict(user_id) do update set enabled=excluded.enabled,chat_enabled=excluded.chat_enabled,preview=excluded.preview,quiet=excluded.quiet,quiet_from=excluded.quiet_from,quiet_to=excluded.quiet_to,revision=public.jp_notification_settings.revision+1,updated_at=now() returning revision into newrev;
return newrev;
end $$;
revoke all on function jp_private.notification_save(bigint,boolean,boolean,boolean,boolean,time,time) from public,anon,authenticated;
grant execute on function jp_private.notification_save(bigint,boolean,boolean,boolean,boolean,time,time) to authenticated;
create function public.jp_notification_save(p_revision bigint,p_enabled boolean,p_chat boolean,p_preview boolean,p_quiet boolean,p_from time,p_to time) returns bigint language sql security invoker set search_path='' as $$select jp_private.notification_save(p_revision,p_enabled,p_chat,p_preview,p_quiet,p_from,p_to)$$;
revoke all on function public.jp_notification_save(bigint,boolean,boolean,boolean,boolean,time,time) from public,anon,authenticated;
grant execute on function public.jp_notification_save(bigint,boolean,boolean,boolean,boolean,time,time) to authenticated;
