
alter table public.jp_chat_messages add column media_path text unique, add column media_kind text check(media_kind in ('photo','video')), add constraint jp_chat_media_pair check((media_path is null)=(media_kind is null)), add constraint jp_chat_media_path_format check(media_path is null or media_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|gif|webp|mp4|mov)$');
alter table public.jp_chat_reports add column media_path text,add column media_kind text check(media_kind in ('photo','video'));
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('jp-chat-media','jp-chat-media',false,20971520,array['image/jpeg','image/png','image/gif','image/webp','video/mp4','video/quicktime']);
create function jp_private.chat_media_owner(p_path text) returns boolean language sql stable security definer set search_path='' as $$
select coalesce(auth.jwt()->>'is_anonymous','false')='false' and auth.uid() is not null and split_part(p_path,'/',1)=auth.uid()::text and p_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|gif|webp|mp4|mov)$' and exists(select 1 from jp_private.chat_member(auth.uid()))
$$;
create function jp_private.chat_media_pending(p_path text) returns boolean language sql stable security definer set search_path='' as $$
select jp_private.chat_media_owner(p_path) and not exists(select 1 from public.jp_chat_messages m where m.media_path=p_path)
$$;
create function jp_private.chat_media_access(p_path text) returns boolean language sql stable security definer set search_path='' as $$
select jp_private.chat_media_pending(p_path) or exists(select 1 from public.jp_chat_messages m where m.media_path=p_path and jp_private.chat_can_access(m.room)) or (jp_private.chat_supervisor() and exists(select 1 from public.jp_chat_reports r where r.media_path=p_path and r.reported_id<>auth.uid()))
$$;
revoke all on function jp_private.chat_media_owner(text),jp_private.chat_media_pending(text),jp_private.chat_media_access(text) from public,anon,authenticated;
grant execute on function jp_private.chat_media_owner(text),jp_private.chat_media_pending(text),jp_private.chat_media_access(text) to authenticated;
create policy jp_chat_media_insert on storage.objects for insert to authenticated with check(bucket_id='jp-chat-media' and jp_private.chat_media_pending(name));
create policy jp_chat_media_select on storage.objects for select to authenticated using(bucket_id='jp-chat-media' and jp_private.chat_media_access(name));
create policy jp_chat_media_delete on storage.objects for delete to authenticated using(bucket_id='jp-chat-media' and jp_private.chat_media_pending(name));
create function jp_private.chat_media_send(p_room text,p_body text,p_reply bigint,p_path text,p_consent boolean) returns bigint language plpgsql security definer set search_path='' as $$
declare obj storage.objects%rowtype;mid bigint;kind text;mime text;size_bytes bigint;existing public.jp_chat_messages%rowtype;
begin
lock table public.jp_memberships in share mode;
if not jp_private.chat_can_access(p_room) or not jp_private.chat_media_owner(p_path) then raise exception 'chat media denied' using errcode='42501';end if;
if p_consent is distinct from true or char_length(coalesce(btrim(p_body),''))>2000 then raise exception 'consent or caption invalid' using errcode='22023';end if;
perform pg_advisory_xact_lock(hashtextextended(p_path,0));
select * into existing from public.jp_chat_messages where media_path=p_path;
if found then if existing.room=p_room and existing.author_id=auth.uid() then return existing.id;end if;raise exception 'media already used' using errcode='22023';end if;
select * into obj from storage.objects where bucket_id='jp-chat-media' and name=p_path for update;
if not found or obj.owner_id is distinct from auth.uid()::text then raise exception 'file missing or owner invalid' using errcode='22023';end if;
mime:=obj.metadata->>'mimetype';size_bytes:=coalesce((obj.metadata->>'size')::bigint,0);
kind:=case when (mime='image/jpeg' and p_path like '%.jpg') or (mime='image/png' and p_path like '%.png') or (mime='image/gif' and p_path like '%.gif') or (mime='image/webp' and p_path like '%.webp') then 'photo' when (mime='video/mp4' and p_path like '%.mp4') or (mime='video/quicktime' and p_path like '%.mov') then 'video' end;
if kind is null or size_bytes<1 or size_bytes>(case when kind='photo' then 8388608 else 20971520 end) then raise exception 'unsupported file type or size' using errcode='22023';end if;
mid:=jp_private.chat_send(p_room,coalesce(nullif(btrim(p_body),''),case when kind='photo' then '사진' else '동영상' end),p_reply);
update public.jp_chat_messages set media_path=p_path,media_kind=kind where id=mid;return mid;end $$;
revoke all on function jp_private.chat_media_send(text,text,bigint,text,boolean) from public,anon,authenticated;
grant execute on function jp_private.chat_media_send(text,text,bigint,text,boolean) to authenticated;
create function public.jp_chat_media_send(p_room text,p_body text,p_reply bigint,p_path text,p_consent boolean) returns bigint language sql security invoker set search_path='' as $$select jp_private.chat_media_send(p_room,p_body,p_reply,p_path,p_consent)$$;
revoke all on function public.jp_chat_media_send(text,text,bigint,text,boolean) from public,anon,authenticated;
grant execute on function public.jp_chat_media_send(text,text,bigint,text,boolean) to authenticated;
create or replace function jp_private.chat_report(p_id bigint,p_reason text) returns uuid language plpgsql security definer set search_path='' as $$
declare msg public.jp_chat_messages%rowtype;rid uuid;
begin
select * into msg from public.jp_chat_messages where id=p_id;
if not found or not jp_private.chat_can_access(msg.room) or msg.author_id=auth.uid() then raise exception 'report denied' using errcode='42501';end if;
if p_reason is null or char_length(btrim(p_reason)) not between 1 and 500 then raise exception 'invalid reason' using errcode='22023';end if;
insert into public.jp_chat_reports(message_id,reporter_id,reported_id,room,body_snapshot,reason,media_path,media_kind) values(msg.id,auth.uid(),msg.author_id,msg.room,msg.body,btrim(p_reason),msg.media_path,msg.media_kind) on conflict(message_id,reporter_id) do nothing returning id into rid;
if rid is null then select id into rid from public.jp_chat_reports where message_id=p_id and reporter_id=auth.uid();end if;return rid;
end $$;
