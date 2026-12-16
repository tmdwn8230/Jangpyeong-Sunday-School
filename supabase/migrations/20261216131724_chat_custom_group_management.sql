-- The manager can change room settings only, never gain access to new users or remove others.
alter table jp_private.chat_custom_groups
 add column manager_id uuid references auth.users(id) on delete set null,
 add column revision bigint not null default 1;

create function jp_private.chat_group_manager(p_group uuid) returns uuid
language sql stable set search_path='' as $$
 select x.uid from jp_private.chat_custom_groups g
 join jp_private.chat_custom_members cm on cm.group_id=g.id
 cross join lateral jp_private.chat_member(cm.user_id) x
 where g.id=p_group
 order by case when x.uid=g.manager_id then 0 when x.uid=g.created_by then 1 else 2 end,
 case x.role when 'teacher' then 0 when 'guardian' then 1 else 2 end,x.uid
 limit 1
$$;
revoke all on function jp_private.chat_group_manager(uuid) from public,anon,authenticated;

-- Keep the original creator as manager if still active and present.
update jp_private.chat_custom_groups g set manager_id=jp_private.chat_group_manager(g.id);

CREATE OR REPLACE FUNCTION jp_private.chat_group_create(p_label text, p_members uuid[])
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me record; gid uuid; n text:=btrim(p_label); eligible int;
begin
 if auth.uid() is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501';end if;
 select * into me from jp_private.chat_member(auth.uid());if not found then raise exception 'denied' using errcode='42501';end if;
 if me.role='student' then perform jp_private.require_feature_enabled('student_groups_open'); end if;
 if n is null or char_length(n) not between 1 and 50 or n ~ '[[:cntrl:]]' or p_members is null or cardinality(p_members) not between 2 and 99 or array_ndims(p_members)<>1 or array_position(p_members,null) is not null or me.uid=any(p_members) then raise exception 'invalid group' using errcode='22023';end if;
 select count(*) into eligible from jp_private.chat_group_candidates() c where c.user_id=any(p_members);
 if eligible<>cardinality(p_members) then raise exception 'invite denied' using errcode='42501';end if;
 insert into jp_private.chat_custom_groups(label,created_by,manager_id) values(n,me.uid,me.uid) returning id into gid;
 insert into jp_private.chat_custom_members(group_id,user_id) select gid,unnest(array_append(p_members,me.uid));
 return 'custom:'||gid;
end $function$;

create or replace function jp_private.chat_group_leave(p_room text) returns void
language plpgsql security definer set search_path='' as $$
declare gid uuid; actor uuid:=auth.uid();
begin
 if actor is null or p_room is null or p_room !~ '^custom:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' or not jp_private.chat_can_access(p_room) then raise exception 'denied' using errcode='42501';end if;
 gid:=split_part(p_room,':',2)::uuid;
 perform 1 from jp_private.chat_custom_groups where id=gid for update;
 if not found or not jp_private.chat_can_access(p_room) then raise exception 'denied' using errcode='42501';end if;
 delete from jp_private.chat_custom_members where group_id=gid and user_id=actor;
 if not found then raise exception 'denied' using errcode='42501';end if;
 update jp_private.chat_custom_groups set manager_id=jp_private.chat_group_manager(gid),revision=revision+1 where id=gid;
end $$;

create function jp_private.chat_group_manage(p_room text,p_action text,p_label text,p_new_manager uuid,p_revision bigint) returns jsonb
language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); gid uuid; g jp_private.chat_custom_groups%rowtype; mgr uuid; n text; members jsonb;
begin
 if actor is null or p_room is null or p_room !~ '^custom:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' or not jp_private.chat_can_access(p_room) then raise exception 'denied' using errcode='42501';end if;
 if p_action is null or p_action not in ('state','rename','transfer') then raise exception 'invalid action' using errcode='22023';end if;
 gid:=split_part(p_room,':',2)::uuid;
 if p_action='state' then select * into g from jp_private.chat_custom_groups where id=gid for share;
 else select * into g from jp_private.chat_custom_groups where id=gid for update;end if;
 if not found or not jp_private.chat_can_access(p_room) then raise exception 'denied' using errcode='42501';end if;
 mgr:=jp_private.chat_group_manager(gid);
 if p_action<>'state' then
  if mgr is distinct from actor then raise exception 'manager required' using errcode='42501';end if;
  if p_revision is distinct from g.revision then raise exception 'stale group settings' using errcode='40001';end if;
  if p_action='rename' then
   n:=btrim(p_label);
   if n is null or char_length(n) not between 1 and 50 or n ~ '[[:cntrl:]]' then raise exception 'invalid group name' using errcode='22023';end if;
   if n is distinct from g.label then
    update jp_private.chat_custom_groups set label=n,manager_id=mgr,revision=revision+1 where id=gid returning * into g;
   end if;
  else
   if p_new_manager is null or p_new_manager=actor or not exists(select 1 from jp_private.chat_custom_members cm cross join lateral jp_private.chat_member(cm.user_id) x where cm.group_id=gid and x.uid=p_new_manager) then raise exception 'invalid manager' using errcode='22023';end if;
   update jp_private.chat_custom_groups set manager_id=p_new_manager,revision=revision+1 where id=gid returning * into g;
   mgr:=p_new_manager;
  end if;
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('user_id',x.uid,'label',x.label,'role',x.role,'class_id',x.class_id,'is_me',x.uid=actor,'is_manager',x.uid=mgr) order by (x.uid=mgr) desc,(x.uid=actor) desc,x.role,x.label,x.uid),'[]'::jsonb)
 into members from jp_private.chat_custom_members cm cross join lateral jp_private.chat_member(cm.user_id) x where cm.group_id=gid;
 return jsonb_build_object('label',g.label,'revision',g.revision,'can_manage',mgr=actor,'participants',members);
end $$;
create function public.jp_chat_group_manage(p_room text,p_action text default 'state',p_label text default null,p_new_manager uuid default null,p_revision bigint default null) returns jsonb
language sql set search_path='' as $$select jp_private.chat_group_manage(p_room,p_action,p_label,p_new_manager,p_revision)$$;
revoke all on function jp_private.chat_group_manage(text,text,text,uuid,bigint),public.jp_chat_group_manage(text,text,text,uuid,bigint) from public,anon,authenticated;
grant execute on function jp_private.chat_group_manage(text,text,text,uuid,bigint),public.jp_chat_group_manage(text,text,text,uuid,bigint) to authenticated;
