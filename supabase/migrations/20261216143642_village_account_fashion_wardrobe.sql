-- v0.281: account wardrobe; immutable catalogue mapping, existing checked-out purchases.
create table jp_private.village_fashion_items(
 item_id text primary key references jp_private.village_shop_catalog(id) on delete restrict,
 slot text not null check(slot in ('hair','top','bottom','shoes','accessory')),
 patch jsonb not null check(jsonb_typeof(patch)='object')
);
create table jp_private.village_avatar_looks(
 user_id uuid not null references auth.users(id) on delete cascade,
 avatar_role text not null check(avatar_role in ('student','teacher','guardian','priest')),
 base jsonb not null check(jsonb_typeof(base)='object'),
 updated_at timestamptz not null default now(),
 primary key(user_id,avatar_role)
);
create table jp_private.village_fashion_equipped(
 user_id uuid not null references auth.users(id) on delete cascade,
 slot text not null check(slot in ('hair','top','bottom','shoes','accessory')),
 item_id text not null references jp_private.village_fashion_items(item_id) on delete restrict,
 primary key(user_id,slot)
);
alter table jp_private.village_fashion_items enable row level security;
alter table jp_private.village_avatar_looks enable row level security;
alter table jp_private.village_fashion_equipped enable row level security;
revoke all on jp_private.village_fashion_items,jp_private.village_avatar_looks,jp_private.village_fashion_equipped from public,anon,authenticated;
-- Catalog entries use the already-authorized checkout and transfer operations.
insert into jp_private.village_shop_catalog(id,name,category,price,active) values
 ('fashion-mint-wave','민트 웨이브','outfit',200,true),
 ('fashion-choco-bob','초콜릿 단발','outfit',160,true),
 ('fashion-rose-hood','딸기우유 후드','outfit',240,true),
 ('fashion-blue-cardigan','하늘색 가디건','outfit',220,true),
 ('fashion-lavender-dress','라벤더 리본 원피스','outfit',320,true),
 ('fashion-denim','데님 팬츠','outfit',160,true),
 ('fashion-plaid','라벤더 플리츠 스커트','outfit',180,true),
 ('fashion-white-high','화이트 하이탑','outfit',140,true),
 ('fashion-ribbon-shoes','리본 메리제인','outfit',180,true),
 ('fashion-bow','별빛 리본','accessory',100,true),
 ('fashion-satchel','미니 크로스백','accessory',180,true);
insert into jp_private.village_fashion_items(item_id,slot,patch) values
 ('fashion-mint-wave','hair','{"hairStyle":"long","hairColor":"mint"}'),
 ('fashion-choco-bob','hair','{"hairStyle":"bob","hairColor":"cocoa"}'),
 ('fashion-rose-hood','top','{"top":"hoodie","topColor":"rose"}'),
 ('fashion-blue-cardigan','top','{"top":"cardigan","topColor":"blue"}'),
 ('fashion-lavender-dress','top','{"top":"ribbon-dress","topColor":"lilac"}'),
 ('fashion-denim','bottom','{"uniform":"denim"}'),
 ('fashion-plaid','bottom','{"uniform":"plaid"}'),
 ('fashion-white-high','shoes','{"shoes":"high-top"}'),
 ('fashion-ribbon-shoes','shoes','{"shoes":"ribbon"}'),
 ('fashion-bow','accessory','{"accessory":"bow"}'),
 ('fashion-satchel','accessory','{"accessory":"satchel"}');

create function jp_private.village_sanitize_look(p_role text,p_base jsonb)
returns jsonb language sql immutable set search_path='' as $$
 select coalesce(jsonb_object_agg(v.key,p_base->v.key),'{}'::jsonb)
 from (values
 ('preset',array['purple-wave','brown-bun','black-beret','pink-braids','black-hood','blond-bow','silver-headset'],array['teacher','guardian']),
 ('uniform',array['trousers','skirt'],array['student']),
 ('top',array['uniform','sweater','jacket','dress'],array['student']),
 ('topColor',array['lilac','cream','blue','rose'],array['student']),
 ('shoes',array['school','sneaker','boots'],array['student']),
 ('accessory',array['none','scarf','cross'],array['student']),
 ('hairStyle',array['wavy-short','short','side-part','bob','long','braids','bun'],array['student','teacher','guardian','priest']),
 ('hairColor',array['brown','black','chestnut','blond','silver','lavender','pink'],array['student','teacher','guardian','priest']),
 ('eyeShape',array['round','soft','narrow'],array['student','teacher','guardian','priest']),
 ('eyeColor',array['brown','black','purple','blue','green'],array['student','teacher','guardian','priest']),
 ('skin',array['light','peach','warm','brown'],array['student','teacher','guardian','priest']),
 ('face',array['round','soft','oval'],array['student','teacher','guardian','priest']),
 ('glasses',array['none','round'],array['priest'])
 ) v(key,allowed,roles)
 where p_role=any(v.roles) and jsonb_typeof(p_base->v.key)='string' and p_base->>v.key=any(v.allowed);
$$;
revoke all on function jp_private.village_sanitize_look(text,jsonb) from public,anon,authenticated;
-- Internal helper only. Membership and ownership are checked on every read, including after transfer.
create function jp_private.village_resolve_look(p_user uuid)
returns jsonb language sql stable set search_path='' as $$
 with member as (
  select m.user_id,m.role,m.student_id,case when m.role='teacher' and m.teacher_slot='priest' then 'priest' else m.role end avatar_role
  from public.jp_memberships m where m.user_id=p_user and m.active and m.role in ('student','teacher','guardian')
 ), owned as (
  select e.slot,e.item_id,f.patch from member m join jp_private.village_fashion_equipped e on e.user_id=m.user_id
  join jp_private.village_fashion_items f on f.item_id=e.item_id and f.slot=e.slot
  where m.avatar_role<>'priest' and exists(select 1 from jp_private.village_shop_purchases p where p.item_id=e.item_id and
   ((m.role='student' and p.student_id=m.student_id) or (m.role='guardian' and p.guardian_id=m.user_id) or (m.role='teacher' and p.teacher_id=m.user_id)))
 ), base as (
  select l.base from member m left join jp_private.village_avatar_looks l on l.user_id=m.user_id and l.avatar_role=m.avatar_role
 )
 select jsonb_build_object('base',(select b.base from base b limit 1),
  'equipped',coalesce((select jsonb_object_agg(o.slot,o.item_id) from owned o),'{}'::jsonb),
  'fashion',coalesce((select jsonb_object_agg(z.key,z.value) from owned o cross join lateral jsonb_each(o.patch) z),'{}'::jsonb));
$$;
revoke all on function jp_private.village_resolve_look(uuid) from public,anon,authenticated;
create function jp_private.village_look_v1(p_action text,p_base jsonb,p_slot text,p_item text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); myself record; r text; sid uuid; s text; clean jsonb; info jsonb;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501'; end if;
 select * into myself from jp_private.chat_member(me);
 if not found or jp_private.village_restricted(me,'access') then raise exception 'denied' using errcode='42501';end if;
 r:=case when myself.role='teacher' and myself.teacher_slot='priest' then 'priest' else myself.role end;
 select student_id into sid from public.jp_memberships where user_id=me and active and role='student';
 if p_action in ('save','init') then
  if p_base is null or jsonb_typeof(p_base)<>'object' or octet_length(p_base::text)>4096 then raise exception 'invalid appearance' using errcode='22023';end if;
  clean:=jp_private.village_sanitize_look(r,p_base);
  if p_action='init' then insert into jp_private.village_avatar_looks(user_id,avatar_role,base) values(me,r,clean) on conflict do nothing;
  else insert into jp_private.village_avatar_looks(user_id,avatar_role,base) values(me,r,clean) on conflict(user_id,avatar_role) do update set base=excluded.base,updated_at=now();end if;
 elsif p_action='equip' then
  if r='priest' then raise exception 'denied' using errcode='42501';end if;
  select f.slot into s from jp_private.village_fashion_items f where f.item_id=p_item;
  if s is null or not exists(select 1 from jp_private.village_shop_purchases p where p.item_id=p_item and ((myself.role='student' and p.student_id=sid) or (myself.role='guardian' and p.guardian_id=me) or (myself.role='teacher' and p.teacher_id=me))) then raise exception 'not owned' using errcode='42501';end if;
  insert into jp_private.village_fashion_equipped(user_id,slot,item_id) values(me,s,p_item) on conflict(user_id,slot) do update set item_id=excluded.item_id;
 elsif p_action='unequip' then
  if p_slot is null or p_slot not in ('hair','top','bottom','shoes','accessory') then raise exception 'invalid slot' using errcode='22023';end if;
  delete from jp_private.village_fashion_equipped where user_id=me and slot=p_slot;
 elsif p_action is distinct from 'status' then raise exception 'invalid action' using errcode='22023';end if;
 info:=jp_private.village_resolve_look(me);
 return info||jsonb_build_object('role',r);
end $$;
revoke all on function jp_private.village_look_v1(text,jsonb,text,text) from public,anon,authenticated;
grant execute on function jp_private.village_look_v1(text,jsonb,text,text) to authenticated;
create function public.jp_village_look(p_action text default 'status',p_base jsonb default null,p_slot text default null,p_item text default null)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_look_v1(p_action,p_base,p_slot,p_item) $$;
revoke all on function public.jp_village_look(text,jsonb,text,text) from public,anon,authenticated;
grant execute on function public.jp_village_look(text,jsonb,text,text) to authenticated;
-- Enrich ONLY the peers returned by existing permission-checked presence functions.
create function jp_private.village_pulse_v3(p_x integer,p_y integer,p_face text,p_leave boolean,p_variant text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare rows jsonb; result jsonb;
begin
 if auth.uid() is null then raise exception 'denied' using errcode='42501';end if;
 rows:=jp_private.village_pulse_v2(p_x,p_y,p_face,p_leave,p_variant);
 select coalesce(jsonb_agg(e.value||jsonb_build_object('look',jp_private.village_resolve_look(v.user_id)) order by e.ord),'[]'::jsonb) into result
 from jsonb_array_elements(rows) with ordinality e(value,ord)
 join jp_private.village_presence v on v.player_id=(e.value->>'id')::uuid;
 return result;
end $$;
revoke all on function jp_private.village_pulse_v3(integer,integer,text,boolean,text) from public,anon,authenticated;
grant execute on function jp_private.village_pulse_v3(integer,integer,text,boolean,text) to authenticated;
create function public.jp_village_pulse_v3(p_x integer,p_y integer,p_face text,p_leave boolean default false,p_variant text default null)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_pulse_v3(p_x,p_y,p_face,p_leave,p_variant) $$;
revoke all on function public.jp_village_pulse_v3(integer,integer,text,boolean,text) from public,anon,authenticated;
grant execute on function public.jp_village_pulse_v3(integer,integer,text,boolean,text) to authenticated;
create function jp_private.village_room_pulse_v2(p_session uuid,p_visit uuid,p_x integer,p_y integer,p_face text,p_variant text,p_leave boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare d jsonb; peers jsonb;
begin
 if auth.uid() is null then raise exception 'denied' using errcode='42501';end if;
 d:=jp_private.village_room_pulse(p_session,p_visit,p_x,p_y,p_face,p_variant,p_leave);
 select coalesce(jsonb_agg(e.value||jsonb_build_object('look',jp_private.village_resolve_look(s.user_id)) order by e.ord),'[]'::jsonb) into peers
 from jsonb_array_elements(coalesce(d->'peers','[]'::jsonb)) with ordinality e(value,ord)
 join jp_private.village_social_presence s on s.contact_id=(e.value->>'id')::uuid;
 return d||jsonb_build_object('peers',peers);
end $$;
revoke all on function jp_private.village_room_pulse_v2(uuid,uuid,integer,integer,text,text,boolean) from public,anon,authenticated;
grant execute on function jp_private.village_room_pulse_v2(uuid,uuid,integer,integer,text,text,boolean) to authenticated;
create function public.jp_village_room_pulse_v2(p_session uuid,p_visit uuid,p_x integer,p_y integer,p_face text,p_variant text,p_leave boolean default false)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_room_pulse_v2(p_session,p_visit,p_x,p_y,p_face,p_variant,p_leave) $$;
revoke all on function public.jp_village_room_pulse_v2(uuid,uuid,integer,integer,text,text,boolean) from public,anon,authenticated;
grant execute on function public.jp_village_room_pulse_v2(uuid,uuid,integer,integer,text,text,boolean) to authenticated;
