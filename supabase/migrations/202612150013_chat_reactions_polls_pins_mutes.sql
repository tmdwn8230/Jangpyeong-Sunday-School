
alter table public.jp_chat_messages add column poll_options text[] check(poll_options is null or (cardinality(poll_options) between 2 and 6 and array_lower(poll_options,1)=1)), add column pinned boolean not null default false;
create table public.jp_chat_likes(message_id bigint references public.jp_chat_messages(id) on delete cascade,user_id uuid not null,primary key(message_id,user_id));
create table public.jp_chat_votes(message_id bigint references public.jp_chat_messages(id) on delete cascade,user_id uuid not null,choice smallint not null check(choice between 1 and 6),primary key(message_id,user_id));
create table public.jp_chat_mutes(room text not null,user_id uuid not null,primary key(room,user_id));
alter table public.jp_chat_likes enable row level security;alter table public.jp_chat_votes enable row level security;alter table public.jp_chat_mutes enable row level security;
revoke all on public.jp_chat_likes,public.jp_chat_votes,public.jp_chat_mutes from public,anon,authenticated;
grant select on public.jp_chat_likes,public.jp_chat_votes,public.jp_chat_mutes to authenticated;
create policy jp_chat_like_read on public.jp_chat_likes for select to authenticated using(exists(select 1 from public.jp_chat_messages m where m.id=message_id));
create policy jp_chat_vote_own_read on public.jp_chat_votes for select to authenticated using(user_id=auth.uid() and exists(select 1 from public.jp_chat_messages m where m.id=message_id));
create policy jp_chat_mute_own_read on public.jp_chat_mutes for select to authenticated using(user_id=auth.uid() and jp_private.chat_can_access(room));
create function jp_private.chat_poll(p_room text,p_title text,p_options text[]) returns bigint language plpgsql security definer set search_path='' as $$
declare mid bigint; opts text[];
begin
if p_title is null or char_length(btrim(p_title)) not between 1 and 120 or cardinality(p_options) not between 2 and 6 or p_options is null then raise exception 'invalid poll' using errcode='22023';end if;
select array_agg(btrim(x) order by ord) into opts from unnest(p_options) with ordinality as t(x,ord);
if exists(select 1 from unnest(opts) x where x is null or char_length(x) not between 1 and 100) or (select count(distinct x) from unnest(opts) x)<>cardinality(opts) then raise exception 'invalid poll options' using errcode='22023';end if;
mid:=jp_private.chat_send(p_room,btrim(p_title),null);update public.jp_chat_messages set poll_options=opts where id=mid;return mid;
end $$;
create function jp_private.chat_like(p_id bigint,p_on boolean) returns void language plpgsql security definer set search_path='' as $$
declare r text;begin select room into r from public.jp_chat_messages where id=p_id;if not found or not jp_private.chat_can_access(r) then raise exception 'chat denied' using errcode='42501';end if;
if p_on then insert into public.jp_chat_likes values(p_id,auth.uid()) on conflict do nothing;else delete from public.jp_chat_likes where message_id=p_id and user_id=auth.uid();end if;end $$;
create function jp_private.chat_vote(p_id bigint,p_choice smallint) returns void language plpgsql security definer set search_path='' as $$
declare m public.jp_chat_messages%rowtype;begin select * into m from public.jp_chat_messages where id=p_id;if not found or not jp_private.chat_can_access(m.room) then raise exception 'chat denied' using errcode='42501';end if;
if m.poll_options is null or p_choice is null or p_choice<1 or p_choice>cardinality(m.poll_options) then raise exception 'invalid vote' using errcode='22023';end if;
insert into public.jp_chat_votes values(p_id,auth.uid(),p_choice) on conflict(message_id,user_id) do update set choice=excluded.choice;end $$;
create function jp_private.chat_pin(p_id bigint,p_on boolean) returns void language plpgsql security definer set search_path='' as $$
declare r text;begin select room into r from public.jp_chat_messages where id=p_id;if not found or not jp_private.chat_can_access(r) or (left(r,3)<>'dm:' and not jp_private.is_teacher()) then raise exception 'pin denied' using errcode='42501';end if;
update public.jp_chat_messages set pinned=coalesce(p_on,false) where id=p_id;end $$;
create function jp_private.chat_mute(p_room text,p_on boolean) returns void language plpgsql security definer set search_path='' as $$
begin if not jp_private.chat_can_access(p_room) then raise exception 'chat denied' using errcode='42501';end if;
if p_on then insert into public.jp_chat_mutes values(p_room,auth.uid()) on conflict do nothing;else delete from public.jp_chat_mutes where room=p_room and user_id=auth.uid();end if;end $$;
create function jp_private.chat_vote_counts(p_room text,p_ids bigint[]) returns table(message_id bigint,choice smallint,total bigint) language plpgsql stable security definer set search_path='' as $$
begin if not jp_private.chat_can_access(p_room) then raise exception 'chat denied' using errcode='42501';end if;if cardinality(p_ids) is null or cardinality(p_ids)>100 then raise exception 'invalid ids' using errcode='22023';end if;
return query select v.message_id,v.choice,count(*) from public.jp_chat_votes v join public.jp_chat_messages m on m.id=v.message_id where m.room=p_room and m.id=any(p_ids) group by v.message_id,v.choice;end $$;
create function jp_private.chat_room_summary() returns table(room text,unread bigint,last_body text,last_at timestamptz,muted boolean) language sql stable security definer set search_path='' as $$
select r.room,(select count(*) from public.jp_chat_messages m where m.room=r.room and m.author_id<>auth.uid() and not exists(select 1 from public.jp_chat_reads rd where rd.message_id=m.id and rd.reader_id=auth.uid())),l.body,l.created_at,exists(select 1 from public.jp_chat_mutes mu where mu.room=r.room and mu.user_id=auth.uid()) from jp_private.chat_rooms() r left join lateral (select m.body,m.created_at from public.jp_chat_messages m where m.room=r.room order by m.id desc limit 1) l on true
$$;

revoke all on function jp_private.chat_poll(text,text,text[]) from public,anon,authenticated;grant execute on function jp_private.chat_poll(text,text,text[]) to authenticated;create function public.jp_chat_poll(p_room text,p_title text,p_options text[]) returns bigint language sql security invoker set search_path='' as $$select jp_private.chat_poll(p_room,p_title,p_options)$$;revoke all on function public.jp_chat_poll(text,text,text[]) from public,anon,authenticated;grant execute on function public.jp_chat_poll(text,text,text[]) to authenticated;

revoke all on function jp_private.chat_like(bigint,boolean) from public,anon,authenticated;grant execute on function jp_private.chat_like(bigint,boolean) to authenticated;create function public.jp_chat_like(p_id bigint,p_on boolean) returns void language sql security invoker set search_path='' as $$select jp_private.chat_like(p_id,p_on)$$;revoke all on function public.jp_chat_like(bigint,boolean) from public,anon,authenticated;grant execute on function public.jp_chat_like(bigint,boolean) to authenticated;

revoke all on function jp_private.chat_vote(bigint,smallint) from public,anon,authenticated;grant execute on function jp_private.chat_vote(bigint,smallint) to authenticated;create function public.jp_chat_vote(p_id bigint,p_choice smallint) returns void language sql security invoker set search_path='' as $$select jp_private.chat_vote(p_id,p_choice)$$;revoke all on function public.jp_chat_vote(bigint,smallint) from public,anon,authenticated;grant execute on function public.jp_chat_vote(bigint,smallint) to authenticated;

revoke all on function jp_private.chat_pin(bigint,boolean) from public,anon,authenticated;grant execute on function jp_private.chat_pin(bigint,boolean) to authenticated;create function public.jp_chat_pin(p_id bigint,p_on boolean) returns void language sql security invoker set search_path='' as $$select jp_private.chat_pin(p_id,p_on)$$;revoke all on function public.jp_chat_pin(bigint,boolean) from public,anon,authenticated;grant execute on function public.jp_chat_pin(bigint,boolean) to authenticated;

revoke all on function jp_private.chat_mute(text,boolean) from public,anon,authenticated;grant execute on function jp_private.chat_mute(text,boolean) to authenticated;create function public.jp_chat_mute(p_room text,p_on boolean) returns void language sql security invoker set search_path='' as $$select jp_private.chat_mute(p_room,p_on)$$;revoke all on function public.jp_chat_mute(text,boolean) from public,anon,authenticated;grant execute on function public.jp_chat_mute(text,boolean) to authenticated;

revoke all on function jp_private.chat_vote_counts(text,bigint[]) from public,anon,authenticated;grant execute on function jp_private.chat_vote_counts(text,bigint[]) to authenticated;create function public.jp_chat_vote_counts(p_room text,p_ids bigint[]) returns table(message_id bigint,choice smallint,total bigint) language sql security invoker set search_path='' as $$select * from jp_private.chat_vote_counts(p_room,p_ids)$$;revoke all on function public.jp_chat_vote_counts(text,bigint[]) from public,anon,authenticated;grant execute on function public.jp_chat_vote_counts(text,bigint[]) to authenticated;

revoke all on function jp_private.chat_room_summary() from public,anon,authenticated;grant execute on function jp_private.chat_room_summary() to authenticated;create function public.jp_chat_room_summary() returns table(room text,unread bigint,last_body text,last_at timestamptz,muted boolean) language sql security invoker set search_path='' as $$select * from jp_private.chat_room_summary()$$;revoke all on function public.jp_chat_room_summary() from public,anon,authenticated;grant execute on function public.jp_chat_room_summary() to authenticated;
