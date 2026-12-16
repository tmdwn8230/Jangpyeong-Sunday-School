
-- Current ownership may move, but the purchase cost remains with its original student payer.
alter table jp_private.village_shop_purchases add column paid_student_id uuid references public.jp_students(id) on delete restrict;
update jp_private.village_shop_purchases set paid_student_id=student_id where student_id is not null;
alter table jp_private.village_shop_purchases add constraint village_shop_paid_student_owner check((student_id is null)=(paid_student_id is null));
create index village_shop_paid_student_idx on jp_private.village_shop_purchases(paid_student_id) where paid_student_id is not null;
create function jp_private.village_purchase_payer_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='INSERT' then new.paid_student_id:=new.student_id;
 elsif new.paid_student_id is distinct from old.paid_student_id or new.amount is distinct from old.amount or new.item_id is distinct from old.item_id then raise exception 'immutable purchase ledger' using errcode='42501';
 end if;
 return new;
end $$;
revoke all on function jp_private.village_purchase_payer_guard() from public,anon,authenticated;
create trigger village_purchase_payer_guard before insert or update on jp_private.village_shop_purchases for each row execute function jp_private.village_purchase_payer_guard();
CREATE OR REPLACE FUNCTION jp_private.village_wallet_v2(p_action text, p_item text, p_expected_price integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 select coalesce(sum(p.amount),0)::bigint into spent from jp_private.village_shop_purchases p where p.paid_student_id=sid or p.guardian_id=gid or p.teacher_id=tid;
 select exists(select 1 from jp_private.village_shop_purchases p join jp_private.village_shop_catalog c on c.id=p.item_id where c.category='pet' and (p.student_id=sid or p.guardian_id=gid or p.teacher_id=tid)) into has_pet;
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
end; $function$
;
create table jp_private.village_item_trades (
 id uuid primary key default gen_random_uuid(),
 sender uuid not null,recipient uuid not null, sender_student uuid not null,recipient_student uuid not null,
 offered_purchase uuid not null references jp_private.village_shop_purchases(id) on delete restrict,
 requested_purchase uuid references jp_private.village_shop_purchases(id) on delete restrict,
 status text not null default 'pending' check(status in ('pending','countered','completed','cancelled','declined')),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),expires_at timestamptz not null default (now()+interval '24 hours'),
 check(sender<>recipient and sender_student<>recipient_student),
 check(status not in ('countered','completed') or requested_purchase is not null)
);
create index village_item_trades_sender_idx on jp_private.village_item_trades(sender,created_at desc);
create index village_item_trades_recipient_idx on jp_private.village_item_trades(recipient,created_at desc);
alter table jp_private.village_item_trades enable row level security;
revoke all on jp_private.village_item_trades from public,anon,authenticated;
create function jp_private.village_trade_allowed(p_a uuid,p_b uuid) returns boolean language sql stable set search_path='' as $$
select p_a<>p_b and exists(select 1 from jp_private.chat_member(p_a) where role='student') and exists(select 1 from jp_private.chat_member(p_b) where role='student')
 and not jp_private.village_restricted(p_a,'access') and not jp_private.village_restricted(p_b,'access')
 and not jp_private.village_restricted(p_a,'chat') and not jp_private.village_restricted(p_b,'chat')
 and not exists(select 1 from jp_private.village_interaction_blocks b where (b.blocker=p_a and b.blocked=p_b) or (b.blocker=p_b and b.blocked=p_a))
$$;
revoke all on function jp_private.village_trade_allowed(uuid,uuid) from public,anon,authenticated;
create function jp_private.village_trade_eligible(p_student uuid) returns table(purchase_id uuid,item_id text,name text,category text) language sql stable set search_path='' as $$
select p.id,c.id,c.name,c.category from jp_private.village_shop_purchases p join jp_private.village_shop_catalog c on c.id=p.item_id where p.student_id=p_student and p.amount>0 and c.category in ('outfit','furniture','accessory') and c.id not like 'season-%'
$$;
revoke all on function jp_private.village_trade_eligible(uuid) from public,anon,authenticated;
create function jp_private.village_item_trade(p_action text,p_session uuid,p_target uuid default null,p_trade uuid default null,p_item text default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); sid uuid; peer uuid; peer_sid uuid; tr jp_private.village_item_trades%rowtype; offer record; counter record; items jsonb; trades jsonb; peers jsonb; pending_count int;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or not exists(select 1 from jp_private.chat_member(me) where role='student') or jp_private.village_restricted(me,'access') then raise exception 'denied' using errcode='42501';end if;
 select student_id into sid from public.jp_memberships where user_id=me and active and role='student';
 if sid is null or p_session is null or not exists(select 1 from jp_private.village_social_presence v where v.user_id=me and v.session_id=p_session and v.seen_at>=clock_timestamp()-interval '35 seconds') then raise exception 'session denied' using errcode='42501';end if;
 if p_action is null or p_action not in ('summary','state','offer','counter','confirm','cancel') then raise exception 'invalid action' using errcode='22023';end if;
 if p_action='offer' then
  select v.user_id into peer from jp_private.village_social_presence v where v.contact_id=p_target and v.seen_at>=clock_timestamp()-interval '35 seconds';
  select student_id into peer_sid from public.jp_memberships where user_id=peer and active and role='student';
  if peer is null or peer_sid is null or peer_sid=sid or not jp_private.village_trade_allowed(me,peer) then raise exception 'trade denied' using errcode='42501';end if;
  perform pg_advisory_xact_lock(hashtextextended(least(sid,peer_sid)::text||'student',114));
  perform pg_advisory_xact_lock(hashtextextended(greatest(sid,peer_sid)::text||'student',114));
  if (select count(*) from jp_private.village_item_trades t where t.sender=me and t.created_at>now()-interval '10 minutes')>=5 then raise exception 'too many offers' using errcode='54000';end if;
  if exists(select 1 from jp_private.village_item_trades t where t.status in ('pending','countered') and t.expires_at>now() and ((t.sender=me and t.recipient=peer) or (t.sender=peer and t.recipient=me))) then raise exception 'existing trade' using errcode='55000';end if;
  select * into offer from jp_private.village_trade_eligible(sid) e where e.item_id=p_item;
  if not found then raise exception 'ineligible item' using errcode='22023';end if;
  if exists(select 1 from jp_private.village_shop_purchases p where p.student_id=peer_sid and p.item_id=offer.item_id) then raise exception 'duplicate item' using errcode='22023';end if;
  insert into jp_private.village_item_trades(sender,recipient,sender_student,recipient_student,offered_purchase) values(me,peer,sid,peer_sid,offer.purchase_id);
 elsif p_action in ('counter','confirm','cancel') then
  select * into tr from jp_private.village_item_trades t where t.id=p_trade and me in (t.sender,t.recipient) for update;
  if not found or tr.status not in ('pending','countered') or tr.expires_at<=now() then raise exception 'trade unavailable' using errcode='55000';end if;
  if p_action='cancel' then
   update jp_private.village_item_trades set status=case when me=tr.sender then 'cancelled' else 'declined' end,updated_at=now() where id=tr.id;
  else
   if not jp_private.village_trade_allowed(tr.sender,tr.recipient) or not exists(select 1 from public.jp_memberships m where m.user_id=tr.sender and m.role='student' and m.active and m.student_id=tr.sender_student) or not exists(select 1 from public.jp_memberships m where m.user_id=tr.recipient and m.role='student' and m.active and m.student_id=tr.recipient_student) then raise exception 'trade denied' using errcode='42501';end if;
   perform pg_advisory_xact_lock(hashtextextended(least(tr.sender_student,tr.recipient_student)::text||'student',114));
   perform pg_advisory_xact_lock(hashtextextended(greatest(tr.sender_student,tr.recipient_student)::text||'student',114));
   select * into offer from jp_private.village_trade_eligible(tr.sender_student) e where e.purchase_id=tr.offered_purchase;
   if not found then raise exception 'offered item changed' using errcode='22023';end if;
   if p_action='counter' then
    if me<>tr.recipient or tr.status<>'pending' then raise exception 'counter denied' using errcode='42501';end if;
    select * into counter from jp_private.village_trade_eligible(tr.recipient_student) e where e.item_id=p_item;
   else
    if me<>tr.sender or tr.status<>'countered' then raise exception 'confirm denied' using errcode='42501';end if;
    select * into counter from jp_private.village_trade_eligible(tr.recipient_student) e where e.purchase_id=tr.requested_purchase;
   end if;
   if not found or offer.item_id=counter.item_id or exists(select 1 from jp_private.village_shop_purchases p where (p.student_id=tr.sender_student and p.item_id=counter.item_id) or (p.student_id=tr.recipient_student and p.item_id=offer.item_id)) then raise exception 'ineligible or duplicate item' using errcode='22023';end if;
   if p_action='counter' then
    update jp_private.village_item_trades set requested_purchase=counter.purchase_id,status='countered',updated_at=now() where id=tr.id;
   else
    -- Synchronize with each owner's layout saves before transferring either item.
    perform pg_advisory_xact_lock(hashtextextended(least(tr.sender,tr.recipient)::text,116));
    perform pg_advisory_xact_lock(hashtextextended(greatest(tr.sender,tr.recipient)::text,116));
    update jp_private.village_shop_purchases set student_id=case when id=offer.purchase_id then tr.recipient_student else tr.sender_student end where id in (offer.purchase_id,counter.purchase_id);
    update jp_private.village_room_layouts l set layout=coalesce((select jsonb_agg(x.value) from jsonb_array_elements(l.layout) x where x.value->>'id'<>case when l.owner_id=tr.sender then offer.item_id else counter.item_id end),'[]'::jsonb),revision=l.revision+1,updated_at=now() where l.owner_id in(tr.sender,tr.recipient) and exists(select 1 from jsonb_array_elements(l.layout) x where x.value->>'id'=case when l.owner_id=tr.sender then offer.item_id else counter.item_id end);
    update jp_private.village_item_trades set status='completed',updated_at=now() where id=tr.id;
   end if;
  end if;
 end if;
 select count(*) into pending_count from jp_private.village_item_trades t where t.expires_at>now() and ((t.recipient=me and t.status='pending') or (t.sender=me and t.status='countered'));
 if p_action='summary' then return jsonb_build_object('pending',pending_count);end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',e.item_id,'name',e.name,'category',e.category) order by e.category,e.name),'[]'::jsonb) into items from jp_private.village_trade_eligible(sid) e;
 select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'incoming',t.recipient=me,'label',coalesce(x.label,'친구'),'offer',o.name,'offer_id',o.id,'counter',c.name,'status',case when t.expires_at<=now() and t.status in ('pending','countered') then 'expired' else t.status end,'expires_at',t.expires_at) order by t.created_at desc),'[]'::jsonb) into trades
 from (select * from jp_private.village_item_trades z where me in(z.sender,z.recipient) and z.created_at>now()-interval '14 days' order by z.created_at desc limit 60) t
 join jp_private.village_shop_purchases a on a.id=t.offered_purchase join jp_private.village_shop_catalog o on o.id=a.item_id
 left join jp_private.village_shop_purchases b on b.id=t.requested_purchase left join jp_private.village_shop_catalog c on c.id=b.item_id
 left join lateral jp_private.chat_member(case when t.sender=me then t.recipient else t.sender end) x on true;
 select coalesce(jsonb_agg(jsonb_build_object('id',v.contact_id,'label',v.label) order by v.label),'[]'::jsonb) into peers from (select * from jp_private.village_social_presence z where z.seen_at>=clock_timestamp()-interval '35 seconds' and z.user_id<>me order by z.seen_at desc limit 200) v where jp_private.village_trade_allowed(me,v.user_id);
 return jsonb_build_object('items',items,'trades',trades,'peers',peers,'pending',pending_count);
end $$;
revoke all on function jp_private.village_item_trade(text,uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function jp_private.village_item_trade(text,uuid,uuid,uuid,text) to authenticated;
create function public.jp_village_item_trade(p_action text,p_session uuid,p_target uuid default null,p_trade uuid default null,p_item text default null) returns jsonb language sql security invoker set search_path='' as $$select jp_private.village_item_trade(p_action,p_session,p_target,p_trade,p_item)$$;
revoke all on function public.jp_village_item_trade(text,uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.jp_village_item_trade(text,uuid,uuid,uuid,text) to authenticated;
