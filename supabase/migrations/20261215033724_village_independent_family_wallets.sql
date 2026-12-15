create table jp_private.village_shop_catalog(
 id text primary key check(id ~ '^[a-z0-9_-]{1,80}$'),
 name text not null check(char_length(name) between 1 and 80),
 category text not null check(category in ('outfit','furniture','pet','accessory')),
 price integer not null check(price>=0),
 active boolean not null default false
);
create table jp_private.village_shop_purchases(
 id uuid primary key default gen_random_uuid(),
 student_id uuid references public.jp_students(id) on delete restrict,
 guardian_id uuid references auth.users(id) on delete restrict,
 item_id text not null references jp_private.village_shop_catalog(id) on delete restrict,
 amount integer not null check(amount>=0),
 purchased_at timestamptz not null default now(),
 check((student_id is not null)<>(guardian_id is not null))
);
create unique index village_shop_student_item on jp_private.village_shop_purchases(student_id,item_id) where student_id is not null;
create unique index village_shop_guardian_item on jp_private.village_shop_purchases(guardian_id,item_id) where guardian_id is not null;
alter table jp_private.village_shop_catalog enable row level security;
alter table jp_private.village_shop_purchases enable row level security;
revoke all on jp_private.village_shop_catalog,jp_private.village_shop_purchases from public,anon,authenticated;
create function jp_private.village_activity_talent(p_students uuid[])
returns bigint language sql stable security invoker set search_path='' as $$
select coalesce(sum(t.amount),0)::bigint from (
 select a.reward::bigint amount from public.jp_attendance a where a.student_id=any(p_students)
 union all select l.reward::bigint from public.jp_liturgy l where l.recipient_student=any(p_students)
 union all select max(g.reward)::bigint from public.jp_legion g where g.status='present' and g.student_id=any(p_students) group by g.student_id,g.meeting_date
) t
$$;
revoke all on function jp_private.village_activity_talent(uuid[]) from public,anon,authenticated;
create function jp_private.village_wallet(p_action text default 'status',p_item text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); own record; sid uuid; gid uuid; children uuid[]; activity bigint; game bigint; spent bigint; item jp_private.village_shop_catalog%rowtype; items jsonb; inventory jsonb; today_paid boolean;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501';end if;
 select * into own from jp_private.chat_member(me);
 if not found or own.role not in ('student','guardian') then raise exception 'denied' using errcode='42501';end if;
 if p_action is null or p_action not in ('status','catalog','buy') then raise exception 'invalid action' using errcode='22023';end if;
 if own.role='student' then
  select student_id into sid from public.jp_memberships where user_id=me and active and role='student';
  if sid is null then raise exception 'denied' using errcode='42501';end if;
  children:=array[sid];
 else
  gid:=me;
  select coalesce(array_agg(distinct l.student_id),'{}'::uuid[]) into children from public.jp_guardian_links l join public.jp_students s on s.id=l.student_id and s.active where l.guardian_id=me;
 end if;
 if p_action='buy' then
  if jp_private.village_restricted(me,'access') then raise exception 'denied' using errcode='42501';end if;
  perform pg_advisory_xact_lock(hashtextextended(coalesce(sid,gid)::text||own.role,114));
 end if;
 activity:=jp_private.village_activity_talent(children);
 select coalesce(sum(r.amount),0)::bigint,coalesce(bool_or((r.issued_at at time zone 'Asia/Seoul')::date=(now() at time zone 'Asia/Seoul')::date),false) into game,today_paid
 from jp_private.village_priest_prizes r where (sid is not null and r.student_id=sid) or (gid is not null and r.guardian_id=gid);
 select coalesce(sum(p.amount),0)::bigint into spent from jp_private.village_shop_purchases p where (sid is not null and p.student_id=sid) or (gid is not null and p.guardian_id=gid);
 if p_action='buy' then
  select * into item from jp_private.village_shop_catalog where id=p_item and active for share;
  if item.id is null then raise exception 'item unavailable' using errcode='22023';end if;
  if activity+game-spent<item.price then raise exception 'insufficient balance' using errcode='22023';end if;
  insert into jp_private.village_shop_purchases(student_id,guardian_id,item_id,amount) values(sid,gid,item.id,item.price) on conflict do nothing;
  if not found then raise exception 'already owned' using errcode='23505';end if;
  spent:=spent+item.price;
 end if;
 if p_action in ('catalog','buy') then
  select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',c.name,'category',c.category,'price',c.price,'owned',exists(select 1 from jp_private.village_shop_purchases p where p.item_id=c.id and ((sid is not null and p.student_id=sid) or (gid is not null and p.guardian_id=gid)))) order by c.category,c.name),'[]'::jsonb) into items from jp_private.village_shop_catalog c where c.active;
  select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',c.name,'category',c.category,'amount',p.amount) order by p.purchased_at desc),'[]'::jsonb) into inventory from jp_private.village_shop_purchases p join jp_private.village_shop_catalog c on c.id=p.item_id where (sid is not null and p.student_id=sid) or (gid is not null and p.guardian_id=gid);
 end if;
 return jsonb_build_object('role',own.role,'activity',activity,'game',game,'spent',spent,'earned',activity+game,'balance',activity+game-spent,'today_paid',today_paid,'linked_count',cardinality(children),'items',coalesce(items,'[]'::jsonb),'inventory',coalesce(inventory,'[]'::jsonb));
end; $$;
revoke all on function jp_private.village_wallet(text,text) from public,anon,authenticated;
grant execute on function jp_private.village_wallet(text,text) to authenticated;
create function public.jp_village_wallet(p_action text default 'status',p_item text default null)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_wallet(p_action,p_item) $$;
revoke all on function public.jp_village_wallet(text,text) from public,anon,authenticated;
grant execute on function public.jp_village_wallet(text,text) to authenticated;
