
create table jp_private.village_event_notice_seen (
 user_id uuid not null references auth.users(id) on delete cascade,
 day date not null,
 event text not null check(event in ('easter','christmas')),
 primary key(user_id,day,event)
);
alter table jp_private.village_event_notice_seen enable row level security;
revoke all on jp_private.village_event_notice_seen from public,anon,authenticated;
create function jp_private.village_event_notice_window(p_day date)
returns table(event text, starts date, ends date, days_left integer)
language sql stable set search_path='' as $$
 select v.event,v.starts,v.ends,v.starts-p_day
 from (values
 ('easter'::text,jp_private.village_easter(extract(year from p_day)::integer)-1,jp_private.village_easter(extract(year from p_day)::integer)+49),
 ('christmas'::text,jp_private.village_advent(extract(year from p_day)::integer),jp_private.village_baptism(extract(year from p_day)::integer+1))
 ) v(event,starts,ends)
 where p_day between v.starts-7 and v.starts
$$;
revoke all on function jp_private.village_event_notice_window(date) from public,anon,authenticated;
create function jp_private.village_event_notice()
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); own record; today date:=(clock_timestamp() at time zone 'Asia/Seoul')::date; n record;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501';end if;
 select * into own from jp_private.chat_member(me);
 if not found or own.role not in ('student','guardian','teacher') or jp_private.village_restricted(me,'access') then raise exception 'denied' using errcode='42501';end if;
 select * into n from jp_private.village_event_notice_window(today);
 if not found then return null;end if;
 insert into jp_private.village_event_notice_seen(user_id,day,event) values(me,today,n.event) on conflict do nothing;
 if not found then return null;end if;
 return jsonb_build_object('event',n.event,'starts',n.starts,'ends',n.ends,'days_left',n.days_left);
end;$$;
revoke all on function jp_private.village_event_notice() from public,anon,authenticated;
grant execute on function jp_private.village_event_notice() to authenticated;
create function public.jp_village_event_notice() returns jsonb language sql security invoker set search_path='' as $$select jp_private.village_event_notice()$$;
revoke all on function public.jp_village_event_notice() from public,anon,authenticated;
grant execute on function public.jp_village_event_notice() to authenticated;
;
