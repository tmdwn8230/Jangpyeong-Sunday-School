
create table jp_private.village_seasonal_equipment (
 user_id uuid not null references auth.users(id) on delete cascade,
 slot text not null check(slot in ('outfit','accessory','pet')),
 item_id text not null references jp_private.village_shop_catalog(id),
 primary key(user_id,slot)
);
alter table jp_private.village_seasonal_equipment enable row level security;
revoke all on jp_private.village_seasonal_equipment from public,anon,authenticated;
create function jp_private.village_seasonal_items(p_action text,p_item text default null,p_slot text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); own record; sid uuid; gid uuid; tid uuid; slot_name text; items jsonb; equipment jsonb;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501';end if;
 select * into own from jp_private.chat_member(me);
 if not found or own.role not in ('student','guardian','teacher') or jp_private.village_restricted(me,'access') then raise exception 'denied' using errcode='42501';end if;
 if own.role='student' then select student_id into sid from public.jp_memberships where user_id=me and active and role='student';if sid is null then raise exception 'denied' using errcode='42501';end if;
 elsif own.role='guardian' then gid:=me;else tid:=me;end if;
 if p_action is null or p_action not in ('state','equip','remove') then raise exception 'invalid action' using errcode='22023';end if;
 if p_action='equip' then
 select c.category into slot_name from jp_private.village_shop_catalog c where c.id in ('season-xmas-santa','season-xmas-elf','season-xmas-antlers','season-xmas-scarf','season-xmas-star','season-xmas-rudolph') and c.id=p_item and exists(select 1 from jp_private.village_shop_purchases v where v.item_id=c.id and (v.student_id=sid or v.guardian_id=gid or v.teacher_id=tid));
 if slot_name is null then raise exception 'not owned' using errcode='42501';end if;
 insert into jp_private.village_seasonal_equipment(user_id,slot,item_id) values(me,slot_name,p_item) on conflict(user_id,slot) do update set item_id=excluded.item_id;
 elsif p_action='remove' then
 if p_slot is null or p_slot not in ('outfit','accessory','pet') then raise exception 'invalid slot' using errcode='22023';end if;
 delete from jp_private.village_seasonal_equipment where user_id=me and slot=p_slot;
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',c.name,'category',c.category) order by c.category,c.name),'[]'::jsonb) into items from jp_private.village_shop_catalog c where c.id in ('season-xmas-santa','season-xmas-elf','season-xmas-antlers','season-xmas-scarf','season-xmas-star','season-xmas-rudolph') and exists(select 1 from jp_private.village_shop_purchases v where v.item_id=c.id and (v.student_id=sid or v.guardian_id=gid or v.teacher_id=tid));
 select coalesce(jsonb_object_agg(e.slot,e.item_id),'{}'::jsonb) into equipment from jp_private.village_seasonal_equipment e where e.user_id=me and exists(select 1 from jp_private.village_shop_purchases v where v.item_id=e.item_id and (v.student_id=sid or v.guardian_id=gid or v.teacher_id=tid));
 return jsonb_build_object('items',items,'equipment',equipment);
end;$$;
revoke all on function jp_private.village_seasonal_items(text,text,text) from public,anon,authenticated;
grant execute on function jp_private.village_seasonal_items(text,text,text) to authenticated;
create function public.jp_village_seasonal_items(p_action text default 'state',p_item text default null,p_slot text default null) returns jsonb language sql security invoker set search_path='' as $$select jp_private.village_seasonal_items(p_action,p_item,p_slot)$$;
revoke all on function public.jp_village_seasonal_items(text,text,text) from public,anon,authenticated;
grant execute on function public.jp_village_seasonal_items(text,text,text) to authenticated;
;
