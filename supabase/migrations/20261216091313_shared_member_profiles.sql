-- Existing profile contents were explicitly private. Keep them private until opted in.
alter table public.jp_profiles add column share_profile boolean not null default false;

create table jp_private.profile_view_grants (
 viewer uuid primary key references auth.users(id) on delete cascade,
 target uuid not null references auth.users(id) on delete cascade,
 room text,
 session_id uuid,
 expires_at timestamptz not null
);
alter table jp_private.profile_view_grants enable row level security;
revoke all on jp_private.profile_view_grants from public, anon, authenticated;

create function jp_private.profile_context_allowed(p_target uuid,p_room text,p_session uuid) returns boolean
language plpgsql stable security definer set search_path='' as $$
declare me record; peer record;
begin
 if auth.uid() is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or p_target is null or p_target=auth.uid() then return false; end if;
 select * into me from jp_private.chat_member(auth.uid()); if not found then return false; end if;
 select * into peer from jp_private.chat_member(p_target); if not found then return false; end if;
 if exists(select 1 from jp_private.village_interaction_blocks b where (b.blocker=me.uid and b.blocked=peer.uid) or (b.blocker=peer.uid and b.blocked=me.uid)) then return false; end if;
 if p_room is not null and p_session is null then
  if not jp_private.chat_can_access(p_room) then return false; end if;
  if p_room like 'dm:%' then return p_room=jp_private.chat_dm_key(me.uid,peer.uid); end if;
  if p_room like 'custom:%' then return exists(select 1 from jp_private.chat_custom_members cm where cm.group_id=split_part(p_room,':',2)::uuid and cm.user_id=peer.uid); end if;
  return exists(select 1 from public.jp_chat_messages m where m.room=p_room and m.author_id=peer.uid);
 elsif p_room is null and p_session is not null then
  if (me.role='guardian' and peer.role='student') or (me.role='student' and peer.role='guardian') then return false; end if;
  return not jp_private.village_restricted(me.uid,'access') and not jp_private.village_restricted(peer.uid,'access')
   and exists(select 1 from jp_private.village_social_presence v where v.user_id=me.uid and v.session_id=p_session and v.seen_at>=now()-interval '35 seconds')
   and exists(select 1 from jp_private.village_social_presence v where v.user_id=peer.uid and v.seen_at>=now()-interval '35 seconds');
 end if;
 return false;
end $$;
revoke all on function jp_private.profile_context_allowed(uuid,text,uuid) from public,anon,authenticated;

create function jp_private.member_profile_view(p_target uuid,p_room text,p_session uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare target_id uuid; display_name text; member_role text; p public.jp_profiles%rowtype;
begin
 if auth.uid() is null then raise exception 'profile unavailable' using errcode='42501'; end if;
 if p_session is not null and p_room is null then
  select v.user_id,v.label into target_id,display_name from jp_private.village_social_presence v where v.contact_id=p_target and v.seen_at>=now()-interval '35 seconds';
 elsif p_room is not null and p_session is null then target_id:=p_target;
 else raise exception 'profile unavailable' using errcode='42501'; end if;
 if not jp_private.profile_context_allowed(target_id,p_room,p_session) then raise exception 'profile unavailable' using errcode='42501'; end if;
 select x.role,coalesce(display_name,x.label) into member_role,display_name from jp_private.chat_member(target_id) x;
 select * into p from public.jp_profiles where user_id=target_id and share_profile;
 if not found then
  return jsonb_build_object('name',display_name,'role',member_role,'shared',false);
 end if;
 -- The profile owner has opted in, including their normal chat display name.
 select x.label into display_name from jp_private.chat_member(target_id) x;
 insert into jp_private.profile_view_grants(viewer,target,room,session_id,expires_at)
 values(auth.uid(),target_id,p_room,p_session,now()+interval '2 minutes')
 on conflict(viewer) do update set target=excluded.target,room=excluded.room,session_id=excluded.session_id,expires_at=excluded.expires_at;
 return jsonb_build_object('name',display_name,'role',member_role,'shared',true,'status',p.status,'verse',p.verse,'theme',p.theme,'frame',p.frame,'icon',p.icon,'opacity',p.opacity,'text_color',p.text_color,'photo_path',p.photo_path,'background_path',p.background_path);
end $$;

create function public.jp_member_profile_view(p_target uuid,p_room text default null,p_session uuid default null) returns jsonb
language sql set search_path='' as $$select jp_private.member_profile_view(p_target,p_room,p_session)$$;
revoke all on function jp_private.member_profile_view(uuid,text,uuid),public.jp_member_profile_view(uuid,text,uuid) from public,anon,authenticated;
grant execute on function jp_private.member_profile_view(uuid,text,uuid),public.jp_member_profile_view(uuid,text,uuid) to authenticated;

-- Only currently selected profile media, only for an authorized recent viewer.
create function jp_private.profile_shared_media_allowed(p_path text) returns boolean
language sql stable security definer set search_path='' as $$
 select coalesce(exists(
  select 1 from jp_private.profile_view_grants g join public.jp_profiles p on p.user_id=g.target
  where g.viewer=auth.uid() and g.expires_at>now() and p.share_profile
  and split_part(p_path,'/',1)=g.target::text
  and (p.photo_path=p_path or p.background_path=p_path)
  and jp_private.profile_context_allowed(g.target,g.room,g.session_id)
 ),false)
$$;
revoke all on function jp_private.profile_shared_media_allowed(text) from public,anon,authenticated;
grant execute on function jp_private.profile_shared_media_allowed(text) to authenticated;
create policy jp_profile_media_shared_read on storage.objects for select to authenticated
using (bucket_id='jp-profile-media' and jp_private.profile_shared_media_allowed(name));

-- Save opt-in and style atomically with the existing optimistic revision check.
create function jp_private.profile_style_save_shared(p_revision bigint,p_status text,p_verse text,p_theme text,p_frame text,p_icon text,p_opacity smallint,p_photo text,p_background text,p_text_color text,p_share boolean) returns bigint
language plpgsql security definer set search_path='' as $$
declare rev bigint;
begin
 if auth.uid() is null or not jp_private.is_member() or p_share is null then raise exception 'not authorized' using errcode='42501'; end if;
 rev:=jp_private.profile_style_save(p_revision,p_status,p_verse,p_theme,p_frame,p_icon,p_opacity,p_photo,p_background,p_text_color);
 update public.jp_profiles set share_profile=p_share where user_id=auth.uid();
 return rev;
end $$;
create function public.jp_profile_style_save_shared(p_revision bigint,p_status text,p_verse text,p_theme text,p_frame text,p_icon text,p_opacity smallint,p_photo text,p_background text,p_text_color text,p_share boolean) returns bigint
language sql set search_path='' as $$select jp_private.profile_style_save_shared(p_revision,p_status,p_verse,p_theme,p_frame,p_icon,p_opacity,p_photo,p_background,p_text_color,p_share)$$;
revoke all on function jp_private.profile_style_save_shared(bigint,text,text,text,text,text,smallint,text,text,text,boolean),public.jp_profile_style_save_shared(bigint,text,text,text,text,text,smallint,text,text,text,boolean) from public,anon,authenticated;
grant execute on function jp_private.profile_style_save_shared(bigint,text,text,text,text,text,smallint,text,text,text,boolean),public.jp_profile_style_save_shared(bigint,text,text,text,text,text,smallint,text,text,text,boolean) to authenticated;

-- Custom room members can open each other's profiles before anyone sends a message.
create function jp_private.chat_profile_participants(p_room text) returns table(user_id uuid,label text,role text,is_me boolean,class_id smallint)
language plpgsql stable security definer set search_path='' as $$
begin
 if p_room is null or p_room !~ '^custom:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' or not jp_private.chat_can_access(p_room) then raise exception 'denied' using errcode='42501'; end if;
 return query select x.uid,x.label,x.role,x.uid=auth.uid(),x.class_id from jp_private.chat_custom_members cm cross join lateral jp_private.chat_member(cm.user_id) x where cm.group_id=split_part(p_room,':',2)::uuid order by (x.uid=auth.uid()) desc,x.role,x.label;
end $$;
create function public.jp_chat_profile_participants(p_room text) returns table(user_id uuid,label text,role text,is_me boolean,class_id smallint)
language sql stable set search_path='' as $$select * from jp_private.chat_profile_participants(p_room)$$;
revoke all on function jp_private.chat_profile_participants(text),public.jp_chat_profile_participants(text) from public,anon,authenticated;
grant execute on function jp_private.chat_profile_participants(text),public.jp_chat_profile_participants(text) to authenticated;
