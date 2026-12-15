create table jp_private.village_room_layouts(
 owner_id uuid primary key references auth.users(id) on delete cascade,
 revision bigint not null default 0 check(revision>=0),
 layout jsonb not null default '[]'::jsonb check(jsonb_typeof(layout)='array'),
 updated_at timestamptz not null default now()
);
alter table jp_private.village_room_layouts enable row level security;
revoke all on jp_private.village_room_layouts from public,anon,authenticated;
create function jp_private.village_room_owned_furniture(p_owner uuid) returns table(id text,name text,category text) language sql stable security invoker set search_path='' as $$
select distinct c.id,c.name,c.category from jp_private.village_shop_purchases p
join jp_private.village_shop_catalog c on c.id=p.item_id
join public.jp_memberships m on m.user_id=p_owner and m.active
where c.category in ('furniture','pet') and ((m.role='student' and p.student_id=m.student_id) or (m.role='guardian' and p.guardian_id=m.user_id))
$$;
revoke all on function jp_private.village_room_owned_furniture(uuid) from public,anon,authenticated;
create function jp_private.village_room_layout_view(p_owner uuid) returns jsonb language sql stable security invoker set search_path='' as $$
select jsonb_build_object('revision',coalesce((select revision from jp_private.village_room_layouts where owner_id=p_owner),0),'layout',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'name',f.name,'category',f.category,'x',a->'x','y',a->'y') order by f.id) from jp_private.village_room_layouts l cross join lateral jsonb_array_elements(l.layout) a join jp_private.village_room_owned_furniture(p_owner) f on f.id=a->>'id' where l.owner_id=p_owner),'[]'::jsonb))
$$;
revoke all on function jp_private.village_room_layout_view(uuid) from public,anon,authenticated;
create function jp_private.village_room_layout_save(p_session uuid,p_revision bigint,p_layout jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); own record; entry jsonb; item text; px integer; py integer; ids text[]:='{}'; cells integer[]:='{}'; clean jsonb:='[]'; current_revision bigint;
begin
 if me is null or p_session is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or jp_private.village_restricted(me,'access') then raise exception 'denied' using errcode='42501';end if;
 select * into own from jp_private.chat_member(me);
 if not found or own.role not in ('student','guardian','teacher') then raise exception 'denied' using errcode='42501';end if;
 if not exists(select 1 from jp_private.village_social_presence where user_id=me and session_id=p_session and scene='room' and seen_at>=clock_timestamp()-interval '35 seconds') or exists(select 1 from jp_private.village_room_visits where visitor=me and session_id=p_session and seen_at>=clock_timestamp()-interval '35 seconds') then raise exception 'own room required' using errcode='42501';end if;
 if p_revision is null or p_revision<0 or p_layout is null or jsonb_typeof(p_layout)<>'array' or octet_length(p_layout::text)>12000 then raise exception 'invalid layout' using errcode='22023';end if;
 if jsonb_array_length(p_layout)>40 then raise exception 'invalid layout' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended(me::text,116));
 select revision into current_revision from jp_private.village_room_layouts where owner_id=me;
 if coalesce(current_revision,0)<>p_revision then raise exception 'layout changed' using errcode='40001';end if;
 for entry in select value from jsonb_array_elements(p_layout) loop
  if jsonb_typeof(entry)<>'object' or coalesce(entry->>'id','')!~'^[a-z0-9_-]{1,80}$' or jsonb_typeof(entry->'x') is distinct from 'number' or jsonb_typeof(entry->'y') is distinct from 'number' or coalesce(entry->>'x','')!~'^[0-7]$' or coalesce(entry->>'y','')!~'^[0-4]$' then raise exception 'invalid placement' using errcode='22023';end if;
  item:=entry->>'id';px:=(entry->>'x')::integer;py:=(entry->>'y')::integer;
  if item=any(ids) or (py*8+px)=any(cells) or not exists(select 1 from jp_private.village_room_owned_furniture(me) f where f.id=item) then raise exception 'unowned or overlapping placement' using errcode='22023';end if;
  ids:=array_append(ids,item);cells:=array_append(cells,py*8+px);clean:=clean||jsonb_build_array(jsonb_build_object('id',item,'x',px,'y',py));
 end loop;
 insert into jp_private.village_room_layouts(owner_id,revision,layout) values(me,1,clean)
 on conflict(owner_id) do update set revision=jp_private.village_room_layouts.revision+1,layout=excluded.layout,updated_at=clock_timestamp();
 return jp_private.village_room_layout_view(me);
end; $$;
revoke all on function jp_private.village_room_layout_save(uuid,bigint,jsonb) from public,anon,authenticated;
grant execute on function jp_private.village_room_layout_save(uuid,bigint,jsonb) to authenticated;
create function public.jp_village_room_layout_save(p_session uuid,p_revision bigint,p_layout jsonb) returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_room_layout_save(p_session,p_revision,p_layout) $$;
revoke all on function public.jp_village_room_layout_save(uuid,bigint,jsonb) from public,anon,authenticated;
grant execute on function public.jp_village_room_layout_save(uuid,bigint,jsonb) to authenticated;
CREATE OR REPLACE FUNCTION jp_private.village_room(p_action text, p_session uuid, p_target uuid DEFAULT NULL::uuid, p_visit uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); ts timestamptz:=clock_timestamp(); myscene text; hostid uuid; v jp_private.village_room_visits%rowtype; hostlabel text; guests jsonb; furniture jsonb;
begin
 if me is null or p_session is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501';end if;
 if p_action='leave' then
  delete from jp_private.village_room_visits where visitor=me and session_id=p_session and visit_id=p_visit;
  return jsonb_build_object('active',false);
 end if;
 if not exists(select 1 from jp_private.chat_member(me)) or jp_private.village_restricted(me,'access') then raise exception 'denied' using errcode='42501';end if;
 select scene into myscene from jp_private.village_social_presence where user_id=me and session_id=p_session and seen_at>=ts-interval '35 seconds';
 if not found then raise exception 'not in village' using errcode='42501';end if;
 if p_action='join' then
  select user_id into hostid from jp_private.village_social_presence where contact_id=p_target and user_id<>me and seen_at>=ts-interval '35 seconds';
  if hostid is null or not jp_private.village_room_allowed(me,hostid) or not exists(select 1 from jp_private.village_room_privacy where user_id=hostid and is_public) then raise exception 'room unavailable' using errcode='42501';end if;
  insert into jp_private.village_room_visits(visitor,host,session_id,seen_at) values(me,hostid,p_session,ts)
  on conflict(visitor) do update set host=excluded.host,session_id=excluded.session_id,seen_at=excluded.seen_at,visit_id=gen_random_uuid() returning * into v;
 elsif p_action='status' then
  select * into v from jp_private.village_room_visits where visitor=me and session_id=p_session and visit_id=p_visit;
  if v.visit_id is null or myscene<>'room' or v.seen_at<ts-interval '35 seconds' then return jsonb_build_object('active',false);end if;
  hostid:=v.host;
 elsif p_action='own' then
  if myscene<>'room' or exists(select 1 from jp_private.village_room_visits where visitor=me and session_id=p_session and seen_at>=ts-interval '35 seconds') then return jsonb_build_object('active',false);end if;
  select coalesce(jsonb_agg(jsonb_build_object('label',s.label) order by s.label),'[]'::jsonb) into guests
  from jp_private.village_room_visits z join jp_private.village_social_presence s on s.user_id=z.visitor and s.session_id=z.session_id and s.scene='room' and s.seen_at>=ts-interval '35 seconds'
  where z.host=me and z.seen_at>=ts-interval '35 seconds' and jp_private.village_room_allowed(z.visitor,me) and exists(select 1 from jp_private.village_room_privacy where user_id=me and is_public);
  return jsonb_build_object('active',true,'guests',guests,'public',coalesce((select is_public from jp_private.village_room_privacy where user_id=me),false),'owned',(select coalesce(jsonb_agg(jsonb_build_object('id',f.id,'name',f.name,'category',f.category) order by f.name),'[]'::jsonb) from jp_private.village_room_owned_furniture(me) f))||jp_private.village_room_layout_view(me);
 else raise exception 'invalid action' using errcode='22023';end if;
 select s.label into hostlabel from jp_private.village_social_presence s where s.user_id=hostid and s.seen_at>=ts-interval '35 seconds';
 if hostlabel is null or not jp_private.village_room_allowed(me,hostid) or not exists(select 1 from jp_private.village_room_privacy where user_id=hostid and is_public) then
  delete from jp_private.village_room_visits where visitor=me and session_id=p_session and visit_id=v.visit_id;
  return jsonb_build_object('active',false);
 end if;
 update jp_private.village_room_visits set seen_at=ts where visitor=me and session_id=p_session and visit_id=v.visit_id;
 if not found then return jsonb_build_object('active',false);end if;
 -- Only cosmetic item names, never balances, real names, or payment records.
 select coalesce(jsonb_agg(jsonb_build_object('name',c.name,'category',c.category) order by c.name),'[]'::jsonb) into furniture
 from jp_private.village_shop_purchases p join jp_private.village_shop_catalog c on c.id=p.item_id join public.jp_memberships m on m.user_id=hostid and m.active
 where c.category in ('furniture','pet') and ((m.role='student' and p.student_id=m.student_id) or (m.role='guardian' and p.guardian_id=m.user_id));
 return jsonb_build_object('active',true,'visit_id',v.visit_id,'label',hostlabel,'items',furniture)||jp_private.village_room_layout_view(hostid);
end; $function$;
