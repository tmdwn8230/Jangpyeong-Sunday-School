alter table jp_private.village_shop_catalog add column revision bigint not null default 0, add column updated_at timestamptz not null default now();
alter table jp_private.village_shop_purchases add column teacher_id uuid references auth.users(id) on delete restrict;
alter table jp_private.village_shop_purchases drop constraint village_shop_purchases_check, add constraint village_shop_purchase_one_owner check(num_nonnulls(student_id,guardian_id,teacher_id)=1);
create unique index village_shop_teacher_item on jp_private.village_shop_purchases(teacher_id,item_id) where teacher_id is not null;
create function jp_private.village_catalog_admin(p_action text,p_id text default null,p_name text default null,p_category text default null,p_price integer default null,p_active boolean default null,p_revision bigint default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); item jp_private.village_shop_catalog%rowtype; rows jsonb;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or not exists(select 1 from jp_private.chat_member(me) where role='teacher' and teacher_slot in ('priest','vice')) then raise exception 'denied' using errcode='42501';end if;
 if p_action='create' then
  if char_length(btrim(coalesce(p_name,''))) not between 1 and 80 or p_category is null or p_category not in ('outfit','furniture','pet','accessory') or p_price is null or p_price not between 1 and 1000000 then raise exception 'invalid product' using errcode='22023';end if;
  insert into jp_private.village_shop_catalog(id,name,category,price,active) values(gen_random_uuid()::text,btrim(p_name),p_category,p_price,false);
 elsif p_action='update' then
  select * into item from jp_private.village_shop_catalog where id=p_id for update;
  if item.id is null or p_revision is distinct from item.revision then raise exception 'catalog changed' using errcode='40001';end if;
  if char_length(btrim(coalesce(p_name,''))) not between 1 and 80 or p_price is null or p_price not between 1 and 1000000 or p_active is null then raise exception 'invalid product' using errcode='22023';end if;
  update jp_private.village_shop_catalog set name=btrim(p_name),price=p_price,active=p_active,revision=revision+1,updated_at=clock_timestamp() where id=p_id;
 elsif p_action is distinct from 'list' then raise exception 'invalid action' using errcode='22023';end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',c.name,'category',c.category,'price',c.price,'active',c.active,'revision',c.revision) order by c.category,c.name),'[]'::jsonb) into rows from jp_private.village_shop_catalog c;
 return jsonb_build_object('items',rows);
end; $$;
revoke all on function jp_private.village_catalog_admin(text,text,text,text,integer,boolean,bigint) from public,anon,authenticated;
grant execute on function jp_private.village_catalog_admin(text,text,text,text,integer,boolean,bigint) to authenticated;
create function public.jp_village_catalog_admin(p_action text,p_id text default null,p_name text default null,p_category text default null,p_price integer default null,p_active boolean default null,p_revision bigint default null)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_catalog_admin(p_action,p_id,p_name,p_category,p_price,p_active,p_revision) $$;
revoke all on function public.jp_village_catalog_admin(text,text,text,text,integer,boolean,bigint) from public,anon,authenticated;
grant execute on function public.jp_village_catalog_admin(text,text,text,text,integer,boolean,bigint) to authenticated;
create function jp_private.village_wallet_v2(p_action text,p_item text,p_expected_price integer)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); own record; sid uuid; gid uuid; tid uuid; children uuid[]:='{}'; activity bigint; game bigint; spent bigint; item jp_private.village_shop_catalog%rowtype; items jsonb; inventory jsonb; today_paid boolean; has_pet boolean; cost integer;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501';end if;
 select * into own from jp_private.chat_member(me);
 if not found or own.role not in ('student','guardian','teacher') then raise exception 'denied' using errcode='42501';end if;
 if p_action is null or p_action not in ('status','catalog','buy') then raise exception 'invalid action' using errcode='22023';end if;
 if own.role='student' then
  select student_id into sid from public.jp_memberships where user_id=me and active and role='student';
  if sid is null then raise exception 'denied' using errcode='42501';end if;children:=array[sid];
 elsif own.role='guardian' then
  gid:=me;select coalesce(array_agg(distinct l.student_id),'{}'::uuid[]) into children from public.jp_guardian_links l join public.jp_students s on s.id=l.student_id and s.active where l.guardian_id=me;
 else tid:=me;end if;
 if p_action='buy' then
  if jp_private.village_restricted(me,'access') then raise exception 'denied' using errcode='42501';end if;
  perform pg_advisory_xact_lock(hashtextextended(coalesce(sid,gid,tid)::text||own.role,114));
 end if;
 activity:=jp_private.village_activity_talent(children);
 select coalesce(sum(r.amount),0)::bigint,coalesce(bool_or((r.issued_at at time zone 'Asia/Seoul')::date=(now() at time zone 'Asia/Seoul')::date),false) into game,today_paid from jp_private.village_priest_prizes r where r.student_id=sid or r.guardian_id=gid;
 select coalesce(sum(p.amount),0)::bigint,coalesce(bool_or(c.category='pet'),false) into spent,has_pet from jp_private.village_shop_purchases p join jp_private.village_shop_catalog c on c.id=p.item_id where p.student_id=sid or p.guardian_id=gid or p.teacher_id=tid;
 if p_action='buy' then
  select * into item from jp_private.village_shop_catalog where id=p_item and active for share;
  if item.id is null then raise exception 'item unavailable' using errcode='22023';end if;
  cost:=case when tid is not null or (item.category='pet' and not has_pet) then 0 else item.price end;
  if p_expected_price is distinct from cost then raise exception 'price changed' using errcode='40001';end if;
  if cost>0 and activity+game-spent<cost then raise exception 'insufficient balance' using errcode='22023';end if;
  insert into jp_private.village_shop_purchases(student_id,guardian_id,teacher_id,item_id,amount) values(sid,gid,tid,item.id,cost) on conflict do nothing;
  if not found then raise exception 'already owned' using errcode='23505';end if;
  spent:=spent+cost;if item.category='pet' then has_pet:=true;end if;
 end if;
 if p_action in ('catalog','buy') then
  select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',c.name,'category',c.category,'price',case when tid is not null or (c.category='pet' and not has_pet) then 0 else c.price end,'owned',exists(select 1 from jp_private.village_shop_purchases p where p.item_id=c.id and (p.student_id=sid or p.guardian_id=gid or p.teacher_id=tid))) order by c.category,c.name),'[]'::jsonb) into items from jp_private.village_shop_catalog c where c.active;
  select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',c.name,'category',c.category,'amount',p.amount) order by p.purchased_at desc),'[]'::jsonb) into inventory from jp_private.village_shop_purchases p join jp_private.village_shop_catalog c on c.id=p.item_id where p.student_id=sid or p.guardian_id=gid or p.teacher_id=tid;
 end if;
 return jsonb_build_object('role',own.role,'activity',activity,'game',game,'spent',spent,'earned',activity+game,'balance',activity+game-spent,'today_paid',today_paid,'linked_count',cardinality(children),'items',coalesce(items,'[]'::jsonb),'inventory',coalesce(inventory,'[]'::jsonb));
end; $$;
revoke all on function jp_private.village_wallet_v2(text,text,integer) from public,anon,authenticated;
grant execute on function jp_private.village_wallet_v2(text,text,integer) to authenticated;
create or replace function jp_private.village_wallet(p_action text default 'status',p_item text default null)
returns jsonb language sql security definer set search_path='' as $$ select jp_private.village_wallet_v2(p_action,p_item,null) $$;
create function public.jp_village_checkout(p_item text,p_expected_price integer) returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_wallet_v2('buy',p_item,p_expected_price) $$;
revoke all on function public.jp_village_checkout(text,integer) from public,anon,authenticated;
grant execute on function public.jp_village_checkout(text,integer) to authenticated;
CREATE OR REPLACE FUNCTION jp_private.village_room_owned_furniture(p_owner uuid)
 RETURNS TABLE(id text, name text, category text)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
select distinct c.id,c.name,c.category from jp_private.village_shop_purchases p
join jp_private.village_shop_catalog c on c.id=p.item_id
join public.jp_memberships m on m.user_id=p_owner and m.active
where c.category in ('furniture','pet') and ((m.role='student' and p.student_id=m.student_id) or (m.role='guardian' and p.guardian_id=m.user_id) or (m.role='teacher' and p.teacher_id=m.user_id))
$function$;
