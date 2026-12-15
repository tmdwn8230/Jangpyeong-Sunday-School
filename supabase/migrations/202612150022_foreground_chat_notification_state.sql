
create function jp_private.chat_notification_state() returns table(room text,label text,last_id text,unread boolean,allowed boolean,preview_text text) language sql stable security definer set search_path='' as $$
with pref as (
select coalesce(p.enabled,true) and coalesce(p.chat_enabled,true) and not (coalesce(p.quiet,false) and (case when p.quiet_from<p.quiet_to then (now() at time zone 'Asia/Seoul')::time>=p.quiet_from and (now() at time zone 'Asia/Seoul')::time<p.quiet_to else (now() at time zone 'Asia/Seoul')::time>=p.quiet_from or (now() at time zone 'Asia/Seoul')::time<p.quiet_to end)) enabled,
coalesce(p.preview,false) preview
from (select auth.uid() uid) a left join public.jp_notification_settings p on p.user_id=a.uid
)
select r.room,r.label,l.id::text,coalesce(l.id is not null and not exists(select 1 from public.jp_chat_reads rd where rd.message_id=l.id and rd.reader_id=auth.uid()),false),
pref.enabled and not exists(select 1 from public.jp_chat_mutes mu where mu.room=r.room and mu.user_id=auth.uid()),
case when pref.enabled and pref.preview and not exists(select 1 from public.jp_chat_mutes mu where mu.room=r.room and mu.user_id=auth.uid()) then left(l.author_label||': '||l.body,160) end
from jp_private.chat_rooms() r cross join pref left join lateral (select m.id,m.body,m.author_label from public.jp_chat_messages m where m.room=r.room and m.author_id<>auth.uid() order by m.id desc limit 1) l on true
$$;
revoke all on function jp_private.chat_notification_state() from public,anon,authenticated;
grant execute on function jp_private.chat_notification_state() to authenticated;
create function public.jp_chat_notification_state() returns table(room text,label text,last_id text,unread boolean,allowed boolean,preview_text text) language sql security invoker set search_path='' as $$select * from jp_private.chat_notification_state()$$;
revoke all on function public.jp_chat_notification_state() from public,anon,authenticated;
grant execute on function public.jp_chat_notification_state() to authenticated;
