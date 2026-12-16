-- Preserve all existing behavior until an active teacher explicitly changes a feature switch.
create table jp_private.feature_settings (
 id smallint primary key check(id=1),
 shop_open boolean not null default true,
 student_groups_open boolean not null default true,
 student_trades_open boolean not null default true,
 revision bigint not null default 1
);
insert into jp_private.feature_settings(id) values(1);
alter table jp_private.feature_settings enable row level security;
revoke all on jp_private.feature_settings from public,anon,authenticated;

create function jp_private.require_feature_enabled(p_key text) returns void
language plpgsql set search_path='' as $$
declare enabled boolean;
begin
 select case p_key when 'shop_open' then shop_open when 'student_groups_open' then student_groups_open when 'student_trades_open' then student_trades_open end into enabled from jp_private.feature_settings where id=1 for share;
 if enabled is distinct from true then raise exception 'feature paused: %',p_key using errcode='55000'; end if;
end $$;
revoke all on function jp_private.require_feature_enabled(text) from public,anon,authenticated;

create function jp_private.feature_settings_read() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare vals jsonb;
begin
 if auth.uid() is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or not exists(select 1 from jp_private.chat_member(auth.uid())) then raise exception 'denied' using errcode='42501'; end if;
 select jsonb_build_object('shop_open',shop_open,'student_groups_open',student_groups_open,'student_trades_open',student_trades_open,'revision',revision) into vals from jp_private.feature_settings where id=1;
 return vals;
end $$;
create function public.jp_feature_settings_read() returns jsonb language sql stable set search_path='' as $$select jp_private.feature_settings_read()$$;
revoke all on function jp_private.feature_settings_read(),public.jp_feature_settings_read() from public,anon,authenticated;
grant execute on function jp_private.feature_settings_read(),public.jp_feature_settings_read() to authenticated;

create function jp_private.feature_setting_save(p_key text,p_enabled boolean,p_revision bigint) returns bigint
language plpgsql security definer set search_path='' as $$
declare actor uuid; oldrow jp_private.feature_settings%rowtype; previous boolean; rev bigint;
begin
 actor:=jp_private.require_active_teacher(); lock table public.jp_memberships in share mode; actor:=jp_private.require_active_teacher();
 if p_key is null or p_key not in ('shop_open','student_groups_open','student_trades_open') or p_enabled is null then raise exception 'invalid setting' using errcode='22023';end if;
 select * into oldrow from jp_private.feature_settings where id=1 for update;
 if not found or p_revision is distinct from oldrow.revision then raise exception 'stale settings' using errcode='40001'; end if;
 previous:=case p_key when 'shop_open' then oldrow.shop_open when 'student_groups_open' then oldrow.student_groups_open else oldrow.student_trades_open end;
 if previous=p_enabled then return oldrow.revision;end if;
 update jp_private.feature_settings set shop_open=case when p_key='shop_open' then p_enabled else shop_open end, student_groups_open=case when p_key='student_groups_open' then p_enabled else student_groups_open end, student_trades_open=case when p_key='student_trades_open' then p_enabled else student_trades_open end,revision=revision+1 where id=1 returning revision into rev;
 insert into public.jp_settings_audit(actor_id,before_data,after_data) values(actor,jsonb_build_object('feature',p_key,'enabled',previous),jsonb_build_object('feature',p_key,'enabled',p_enabled));
 return rev;
end $$;
create function public.jp_feature_setting_save(p_key text,p_enabled boolean,p_revision bigint) returns bigint language sql set search_path='' as $$select jp_private.feature_setting_save(p_key,p_enabled,p_revision)$$;
revoke all on function jp_private.feature_setting_save(text,boolean,bigint),public.jp_feature_setting_save(text,boolean,bigint) from public,anon,authenticated;
grant execute on function jp_private.feature_setting_save(text,boolean,bigint),public.jp_feature_setting_save(text,boolean,bigint) to authenticated;

-- Keep backup snapshots on the server; they contain only non-personal operational settings.
create table jp_private.settings_backups (
 id uuid primary key default gen_random_uuid(),
 created_at timestamptz not null default clock_timestamp(),
 kind text not null check(kind in ('manual','before_restore')),
 created_by uuid references auth.users(id) on delete set null,
 data jsonb not null check(jsonb_typeof(data)='object')
);
create index settings_backups_created_at_idx on jp_private.settings_backups(created_at desc);
alter table jp_private.settings_backups enable row level security;
revoke all on jp_private.settings_backups from public,anon,authenticated;

create function jp_private.settings_backup_current() returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('format',1,'absence_weeks',o.absence_weeks,'organization_year',o.organization_year,'advent',s.advent,'christmas',s.christmas,'lent',s.lent,'easter',s.easter,'saints',s.saints,'devotions',s.devotions,'shop_open',f.shop_open,'student_groups_open',f.student_groups_open,'student_trades_open',f.student_trades_open)
 from public.jp_ops_settings o cross join public.jp_season_settings s cross join jp_private.feature_settings f where o.id=1 and s.id=1 and f.id=1
$$;
revoke all on function jp_private.settings_backup_current() from public,anon,authenticated;

create function jp_private.settings_backup_manage(p_action text,p_backup uuid,p_expected_ops bigint,p_expected_season bigint,p_expected_features bigint) returns jsonb
language plpgsql security definer set search_path='' as $$
declare actor uuid; o public.jp_ops_settings%rowtype; s public.jp_season_settings%rowtype; f jp_private.feature_settings%rowtype; current_data jsonb; chosen jsonb; backups jsonb;
begin
 actor:=jp_private.require_active_teacher();
 if p_action is null or p_action not in ('list','create','restore') then raise exception 'invalid backup action' using errcode='22023';end if;
 lock table public.jp_memberships in share mode;actor:=jp_private.require_active_teacher();
 -- Protect a coherent snapshot and reject overwriting settings changed since the preview.
 select * into o from public.jp_ops_settings where id=1 for update;
 select * into s from public.jp_season_settings where id=1 for update;
 select * into f from jp_private.feature_settings where id=1 for update;
 current_data:=jp_private.settings_backup_current();
 if current_data is null then raise exception 'settings unavailable' using errcode='55000'; end if;
 if p_action='create' then
  if exists(select 1 from jp_private.settings_backups where created_by=actor and kind='manual' and created_at>clock_timestamp()-interval '10 seconds') then raise exception 'backup rate limit' using errcode='54000'; end if;
  insert into jp_private.settings_backups(kind,created_by,data) values('manual',actor,current_data);
 elsif p_action='restore' then
  if p_expected_ops is distinct from o.revision or p_expected_season is distinct from s.revision or p_expected_features is distinct from f.revision then raise exception 'stale settings' using errcode='40001';end if;
  select data into chosen from jp_private.settings_backups where id=p_backup;
  if not found or chosen->>'format'<>'1' then raise exception 'invalid backup' using errcode='22023';end if;
  if chosen is distinct from current_data then
   insert into jp_private.settings_backups(kind,created_by,data) values('before_restore',actor,current_data);
   update public.jp_ops_settings set absence_weeks=(chosen->>'absence_weeks')::integer,organization_year=(chosen->>'organization_year')::integer,revision=revision+1 where id=1 returning * into o;
   update public.jp_season_settings set advent=(chosen->>'advent')::boolean,christmas=(chosen->>'christmas')::boolean,lent=(chosen->>'lent')::boolean,easter=(chosen->>'easter')::boolean,saints=(chosen->>'saints')::boolean,devotions=(chosen->>'devotions')::boolean,revision=revision+1 where id=1 returning * into s;
   update jp_private.feature_settings set shop_open=(chosen->>'shop_open')::boolean,student_groups_open=(chosen->>'student_groups_open')::boolean,student_trades_open=(chosen->>'student_trades_open')::boolean,revision=revision+1 where id=1 returning * into f;
   insert into public.jp_settings_audit(actor_id,before_data,after_data) values(actor,current_data||jsonb_build_object('backup_restore',true),chosen||jsonb_build_object('backup_restore',true));
   current_data:=chosen;
  end if;
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'created_at',b.created_at,'kind',b.kind,'data',b.data) order by b.created_at desc,b.id desc),'[]'::jsonb) into backups from (select id,created_at,kind,data from jp_private.settings_backups order by created_at desc,id desc limit 100) b;
 return jsonb_build_object('current',current_data,'ops_revision',o.revision,'season_revision',s.revision,'feature_revision',f.revision,'backups',backups);
end $$;
create function public.jp_settings_backup_manage(p_action text,p_backup uuid default null,p_expected_ops bigint default null,p_expected_season bigint default null,p_expected_features bigint default null) returns jsonb language sql set search_path='' as $$select jp_private.settings_backup_manage(p_action,p_backup,p_expected_ops,p_expected_season,p_expected_features)$$;
revoke all on function jp_private.settings_backup_manage(text,uuid,bigint,bigint,bigint),public.jp_settings_backup_manage(text,uuid,bigint,bigint,bigint) from public,anon,authenticated;
grant execute on function jp_private.settings_backup_manage(text,uuid,bigint,bigint,bigint),public.jp_settings_backup_manage(text,uuid,bigint,bigint,bigint) to authenticated;

-- Guard the existing private implementations, including older clients.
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
 insert into jp_private.chat_custom_groups(label,created_by) values(n,me.uid) returning id into gid;
 insert into jp_private.chat_custom_members(group_id,user_id) select gid,unnest(array_append(p_members,me.uid));
 return 'custom:'||gid;
end $function$;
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
  perform jp_private.require_feature_enabled('shop_open');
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
 return jsonb_build_object('shop_open',(select shop_open from jp_private.feature_settings where id=1),'role',own.role,'activity',activity,'game',game,'spent',spent,'earned',activity+game,'balance',activity+game-spent,'today_paid',today_paid,'linked_count',cardinality(children),'items',coalesce(items,'[]'::jsonb),'inventory',coalesce(inventory,'[]'::jsonb));
end; $function$;
CREATE OR REPLACE FUNCTION jp_private.village_item_trade(p_action text, p_session uuid, p_target uuid DEFAULT NULL::uuid, p_trade uuid DEFAULT NULL::uuid, p_item text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); sid uuid; peer uuid; peer_sid uuid; tr jp_private.village_item_trades%rowtype; offer record; counter record; items jsonb; trades jsonb; peers jsonb; pending_count int;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or not exists(select 1 from jp_private.chat_member(me) where role='student') or jp_private.village_restricted(me,'access') then raise exception 'denied' using errcode='42501';end if;
 select student_id into sid from public.jp_memberships where user_id=me and active and role='student';
 if sid is null or p_session is null or not exists(select 1 from jp_private.village_social_presence v where v.user_id=me and v.session_id=p_session and v.seen_at>=clock_timestamp()-interval '35 seconds') then raise exception 'session denied' using errcode='42501';end if;
 if p_action is null or p_action not in ('summary','state','offer','counter','confirm','cancel') then raise exception 'invalid action' using errcode='22023';end if;
 if p_action in ('offer','counter','confirm') then perform jp_private.require_feature_enabled('student_trades_open'); end if;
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
 return jsonb_build_object('items',items,'trades',trades,'peers',peers,'pending',pending_count,'trade_open',(select student_trades_open from jp_private.feature_settings where id=1));
end $function$;
