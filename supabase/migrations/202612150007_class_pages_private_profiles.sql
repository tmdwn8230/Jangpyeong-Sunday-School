create function jp_private.can_edit_class(p_class smallint) returns boolean language sql stable security definer set search_path='' as $$
select exists(select 1 from public.jp_memberships m join public.jp_teacher_slots t on t.id=m.teacher_slot where m.user_id=(select auth.uid()) and m.role='teacher' and m.active and t.class_id=p_class and coalesce((select auth.jwt())->>'is_anonymous','false')='false')
$$;
revoke all on function jp_private.can_edit_class(smallint) from public,anon,authenticated;
grant execute on function jp_private.can_edit_class(smallint) to authenticated;
create table public.jp_class_pages(
 class_id smallint primary key references public.jp_classes(id),
 title text not null default '' check(char_length(title)<=80),
 intro text not null default '' check(char_length(intro)<=1000),
 greeting text not null default '' check(char_length(greeting)<=1000),
 scripture text not null default '' check(char_length(scripture)<=500),
 color text not null default '#B58AC5' check(color ~ '^#[0-9A-Fa-f]{6}$'),
 text_color text not null default '#FFFFFF' check(text_color ~ '^#[0-9A-Fa-f]{6}$'),
 icon text not null default '✦' check(icon in ('✦','🌸','🍀','🕊️','🎵','✝','⭐','🌈')),
 revision bigint not null default 1,
 updated_at timestamptz not null default now()
);
insert into public.jp_class_pages(class_id,title) select id,name from public.jp_classes;
create table public.jp_class_posts(
 id uuid primary key default gen_random_uuid(),class_id smallint not null references public.jp_classes(id),
 kind text not null check(kind in ('diary','guestbook','photo','video')),
 author_id uuid not null,author_label text not null check(char_length(author_label)<=100),
 title text not null default '' check(char_length(title)<=120),
 body text not null default '' check(char_length(body)<=4000),
 media_path text,
 created_at timestamptz not null default now(),
 revision bigint not null default 1,
 check((kind in ('photo','video'))=(media_path is not null)),
 check(media_path is null or media_path ~ '^[1-6]/[0-9a-f-]{36}\.(jpg|png|gif|webp|mp4|mov)$')
);
create unique index jp_class_post_media_unique on public.jp_class_posts(media_path) where media_path is not null;
create table public.jp_profiles(
 user_id uuid primary key,
 status text not null default '' check(char_length(status)<=160),
 verse text not null default '' check(char_length(verse)<=500),
 theme text not null default '#B58AC5' check(theme in ('#B58AC5','#7864A3','#D58BA8','#83AE9A','#83A5CE','#C6A16A')),
 frame text not null default 'white' check(frame in ('white','lavender','gold','pink','green')),
 icon text not null default '✦' check(icon in ('✦','🌸','🍀','🕊️','🎵','✝')),
 opacity smallint not null default 75 check(opacity between 0 and 100),
 photo_path text,background_path text,
 revision bigint not null default 1,updated_at timestamptz not null default now()
);
alter table public.jp_class_pages enable row level security;
alter table public.jp_class_posts enable row level security;
alter table public.jp_profiles enable row level security;
revoke all on public.jp_class_pages,public.jp_class_posts,public.jp_profiles from public,anon,authenticated;
grant select on public.jp_class_pages,public.jp_class_posts,public.jp_profiles to authenticated;
create policy jp_class_pages_read on public.jp_class_pages for select to authenticated using((select jp_private.is_member()) and jp_private.can_read_class(class_id));
create policy jp_class_posts_read on public.jp_class_posts for select to authenticated using((select jp_private.is_member()) and jp_private.can_read_class(class_id) and (kind<>'diary' or author_id=(select auth.uid()) or jp_private.can_edit_class(class_id)));
create policy jp_profiles_read on public.jp_profiles for select to authenticated using(user_id=(select auth.uid()) and (select jp_private.is_member()));
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
('jp-class-media','jp-class-media',false,41943040,array['image/jpeg','image/png','image/gif','image/webp','video/mp4','video/quicktime']),
('jp-profile-media','jp-profile-media',false,8388608,array['image/jpeg','image/png','image/gif','image/webp']);
create function jp_private.class_media_access(p_path text,p_edit boolean) returns boolean language sql stable security definer set search_path='' as $$
select case when p_path ~ '^[1-6]/[0-9a-f-]{36}\.(jpg|png|gif|webp|mp4|mov)$' then
case when p_edit then jp_private.can_edit_class(split_part(p_path,'/',1)::smallint) else jp_private.is_member() and jp_private.can_read_class(split_part(p_path,'/',1)::smallint) end else false end
$$;
revoke all on function jp_private.class_media_access(text,boolean) from public,anon,authenticated;
grant execute on function jp_private.class_media_access(text,boolean) to authenticated;
create policy jp_class_media_read on storage.objects for select to authenticated using(bucket_id='jp-class-media' and jp_private.class_media_access(name,false) and (exists(select 1 from public.jp_class_posts p where p.media_path=name) or jp_private.class_media_access(name,true) or (select jp_private.is_teacher())));
create policy jp_class_media_insert on storage.objects for insert to authenticated with check(bucket_id='jp-class-media' and jp_private.class_media_access(name,true));
create policy jp_class_media_delete on storage.objects for delete to authenticated using(bucket_id='jp-class-media' and ((select jp_private.is_teacher()) or jp_private.class_media_access(name,true)) and not exists(select 1 from public.jp_class_posts p where p.media_path=name));
create policy jp_profile_media_read on storage.objects for select to authenticated using(bucket_id='jp-profile-media' and (select jp_private.is_member()) and split_part(name,'/',1)=(select auth.uid())::text);
create policy jp_profile_media_insert on storage.objects for insert to authenticated with check(bucket_id='jp-profile-media' and (select jp_private.is_member()) and split_part(name,'/',1)=(select auth.uid())::text and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|gif|webp)$');
create policy jp_profile_media_delete on storage.objects for delete to authenticated using(bucket_id='jp-profile-media' and (select jp_private.is_member()) and split_part(name,'/',1)=(select auth.uid())::text and not exists(select 1 from public.jp_profiles p where p.photo_path=name or p.background_path=name));
create function jp_private.class_page_save(p_class smallint,p_revision bigint,p_title text,p_intro text,p_greeting text,p_scripture text,p_color text,p_text_color text,p_icon text) returns bigint language plpgsql security definer set search_path='' as $$
declare rev bigint;
begin
perform jp_private.require_active_teacher();lock table public.jp_memberships in share mode;
if not jp_private.can_edit_class(p_class) then raise exception 'assigned teacher required' using errcode='42501';end if;
update public.jp_class_pages set title=btrim(p_title),intro=p_intro,greeting=p_greeting,scripture=p_scripture,color=p_color,text_color=p_text_color,icon=p_icon,revision=revision+1,updated_at=now() where class_id=p_class and revision=p_revision returning revision into rev;
if not found then raise exception 'stale page' using errcode='40001';end if;return rev;
end $$;
create function jp_private.class_post_add(p_class smallint,p_kind text,p_title text,p_body text,p_media text,p_consent boolean) returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid();label text;pid uuid;
begin
if actor is null or not jp_private.is_member() then raise exception 'not authorized' using errcode='42501';end if;
lock table public.jp_memberships in share mode;
if not jp_private.is_member() or not jp_private.can_read_class(p_class) then raise exception 'not authorized' using errcode='42501';end if;
if p_kind is null or p_kind not in ('diary','guestbook','photo','video') then raise exception 'invalid kind' using errcode='22023';end if;
if p_kind<>'guestbook' and not jp_private.can_edit_class(p_class) then raise exception 'assigned teacher required' using errcode='42501';end if;
if p_kind in ('photo','video') then
 if p_consent is distinct from true or p_media is null or split_part(p_media,'/',1)<>p_class::text or not jp_private.class_media_access(p_media,true) or not exists(select 1 from storage.objects o where o.bucket_id='jp-class-media' and o.name=p_media) or (p_kind='photo' and p_media !~ '\.(jpg|png|gif|webp)$') or (p_kind='video' and p_media !~ '\.(mp4|mov)$') then raise exception 'media or consent invalid' using errcode='22023';end if;
elsif p_media is not null or char_length(btrim(coalesce(p_body,'')))=0 then raise exception 'invalid text' using errcode='22023';end if;
select case when m.role='guardian' then '학부모' else coalesce(a.name,'회원') end into label from public.jp_memberships m left join public.jp_applications a on a.user_id=m.user_id where m.user_id=actor;
insert into public.jp_class_posts(class_id,kind,author_id,author_label,title,body,media_path) values(p_class,p_kind,actor,left(coalesce(label,'회원'),100),coalesce(p_title,''),coalesce(p_body,''),p_media) returning id into pid;return pid;
end $$;
create function jp_private.class_post_delete(p_id uuid,p_revision bigint) returns text language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid();p public.jp_class_posts%rowtype;
begin
if actor is null or not jp_private.is_member() then raise exception 'not authorized' using errcode='42501';end if;
lock table public.jp_memberships in share mode;select * into p from public.jp_class_posts where id=p_id for update;
if not found or not jp_private.is_member() or not jp_private.can_read_class(p.class_id) or (p.kind='diary' and not(p.author_id=actor or jp_private.can_edit_class(p.class_id))) or (p.kind<>'diary' and not(p.author_id=actor or jp_private.is_teacher())) then raise exception 'not authorized' using errcode='42501';end if;
if p.revision is distinct from p_revision then raise exception 'stale post' using errcode='40001';end if;
delete from public.jp_class_posts where id=p_id;return p.media_path;
end $$;
create function jp_private.profile_save(p_revision bigint,p_status text,p_verse text,p_theme text,p_frame text,p_icon text,p_opacity smallint,p_photo text,p_background text) returns bigint language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid();oldrow public.jp_profiles%rowtype;had boolean;rev bigint;path text;
begin
if actor is null or not jp_private.is_member() then raise exception 'not authorized' using errcode='42501';end if;
lock table public.jp_memberships in share mode;if not jp_private.is_member() then raise exception 'not authorized' using errcode='42501';end if;
perform pg_advisory_xact_lock(hashtextextended(actor::text,42));
select * into oldrow from public.jp_profiles where user_id=actor;had:=found;
if p_revision is distinct from (case when had then oldrow.revision else null end) then raise exception 'stale profile' using errcode='40001';end if;
foreach path in array array[p_photo,p_background] loop
if path is not null and (split_part(path,'/',1)<>actor::text or path !~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|gif|webp)$' or not exists(select 1 from storage.objects o where o.bucket_id='jp-profile-media' and o.name=path)) then raise exception 'invalid photo' using errcode='22023';end if;
end loop;
insert into public.jp_profiles(user_id,status,verse,theme,frame,icon,opacity,photo_path,background_path) values(actor,p_status,p_verse,p_theme,p_frame,p_icon,p_opacity,p_photo,p_background)
on conflict(user_id) do update set status=excluded.status,verse=excluded.verse,theme=excluded.theme,frame=excluded.frame,icon=excluded.icon,opacity=excluded.opacity,photo_path=excluded.photo_path,background_path=excluded.background_path,revision=public.jp_profiles.revision+1,updated_at=now() returning revision into rev;return rev;
end $$;
revoke all on function jp_private.class_page_save(smallint,bigint,text,text,text,text,text,text,text) from public,anon,authenticated;
grant execute on function jp_private.class_page_save(smallint,bigint,text,text,text,text,text,text,text) to authenticated;
create function public.jp_class_page_save(p_class smallint,p_revision bigint,p_title text,p_intro text,p_greeting text,p_scripture text,p_color text,p_text_color text,p_icon text) returns bigint language sql security invoker set search_path='' as $$select jp_private.class_page_save(p_class,p_revision,p_title,p_intro,p_greeting,p_scripture,p_color,p_text_color,p_icon)$$;
revoke all on function public.jp_class_page_save(smallint,bigint,text,text,text,text,text,text,text) from public,anon,authenticated;
grant execute on function public.jp_class_page_save(smallint,bigint,text,text,text,text,text,text,text) to authenticated;
revoke all on function jp_private.class_post_add(smallint,text,text,text,text,boolean) from public,anon,authenticated;
grant execute on function jp_private.class_post_add(smallint,text,text,text,text,boolean) to authenticated;
create function public.jp_class_post_add(p_class smallint,p_kind text,p_title text,p_body text,p_media text,p_consent boolean) returns uuid language sql security invoker set search_path='' as $$select jp_private.class_post_add(p_class,p_kind,p_title,p_body,p_media,p_consent)$$;
revoke all on function public.jp_class_post_add(smallint,text,text,text,text,boolean) from public,anon,authenticated;
grant execute on function public.jp_class_post_add(smallint,text,text,text,text,boolean) to authenticated;
revoke all on function jp_private.class_post_delete(uuid,bigint) from public,anon,authenticated;
grant execute on function jp_private.class_post_delete(uuid,bigint) to authenticated;
create function public.jp_class_post_delete(p_id uuid,p_revision bigint) returns text language sql security invoker set search_path='' as $$select jp_private.class_post_delete(p_id,p_revision)$$;
revoke all on function public.jp_class_post_delete(uuid,bigint) from public,anon,authenticated;
grant execute on function public.jp_class_post_delete(uuid,bigint) to authenticated;
revoke all on function jp_private.profile_save(bigint,text,text,text,text,text,smallint,text,text) from public,anon,authenticated;
grant execute on function jp_private.profile_save(bigint,text,text,text,text,text,smallint,text,text) to authenticated;
create function public.jp_profile_save(p_revision bigint,p_status text,p_verse text,p_theme text,p_frame text,p_icon text,p_opacity smallint,p_photo text,p_background text) returns bigint language sql security invoker set search_path='' as $$select jp_private.profile_save(p_revision,p_status,p_verse,p_theme,p_frame,p_icon,p_opacity,p_photo,p_background)$$;
revoke all on function public.jp_profile_save(bigint,text,text,text,text,text,smallint,text,text) from public,anon,authenticated;
grant execute on function public.jp_profile_save(bigint,text,text,text,text,text,smallint,text,text) to authenticated;
