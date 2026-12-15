alter table public.jp_profiles add column text_color text check(text_color is null or text_color ~ '^#[0-9A-Fa-f]{6}$');
create function jp_private.profile_style_save(p_revision bigint,p_status text,p_verse text,p_theme text,p_frame text,p_icon text,p_opacity smallint,p_photo text,p_background text,p_text_color text) returns bigint language plpgsql security definer set search_path='' as $$
declare rev bigint;
begin
if auth.uid() is null or not jp_private.is_member() then raise exception 'not authorized' using errcode='42501';end if;
rev:=jp_private.profile_save(p_revision,p_status,p_verse,p_theme,p_frame,p_icon,p_opacity,p_photo,p_background);
update public.jp_profiles set text_color=upper(p_text_color) where user_id=auth.uid();
return rev;
end $$;
revoke all on function jp_private.profile_style_save(bigint,text,text,text,text,text,smallint,text,text,text) from public,anon,authenticated;
grant execute on function jp_private.profile_style_save(bigint,text,text,text,text,text,smallint,text,text,text) to authenticated;
create function public.jp_profile_style_save(p_revision bigint,p_status text,p_verse text,p_theme text,p_frame text,p_icon text,p_opacity smallint,p_photo text,p_background text,p_text_color text) returns bigint language sql security invoker set search_path='' as $$select jp_private.profile_style_save(p_revision,p_status,p_verse,p_theme,p_frame,p_icon,p_opacity,p_photo,p_background,p_text_color)$$;
revoke all on function public.jp_profile_style_save(bigint,text,text,text,text,text,smallint,text,text,text) from public,anon,authenticated;
grant execute on function public.jp_profile_style_save(bigint,text,text,text,text,text,smallint,text,text,text) to authenticated;