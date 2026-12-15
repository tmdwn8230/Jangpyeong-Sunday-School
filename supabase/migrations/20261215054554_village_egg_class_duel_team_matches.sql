
create table jp_private.village_egg_match(id uuid primary key default gen_random_uuid(),host uuid not null references auth.users(id) on delete cascade,mode text not null check(mode in ('class','duel','team')),created_at timestamptz not null default now(),starts timestamptz,ends timestamptz,closed boolean not null default false);
create table jp_private.village_egg_member(match_id uuid references jp_private.village_egg_match(id) on delete cascade,user_id uuid references auth.users(id) on delete cascade,accepted boolean not null default false,team int not null default 0,primary key(match_id,user_id));
create table jp_private.village_egg_pick(match_id uuid references jp_private.village_egg_match(id) on delete cascade,egg int,x int not null,y int not null,picker uuid references auth.users(id) on delete set null,picked_at timestamptz,primary key(match_id,egg));
alter table jp_private.village_egg_match enable row level security;
alter table jp_private.village_egg_member enable row level security;
alter table jp_private.village_egg_pick enable row level security;
revoke all on jp_private.village_egg_match,jp_private.village_egg_member,jp_private.village_egg_pick from public,anon,authenticated;
create index village_egg_member_user_idx on jp_private.village_egg_member(user_id);
create function jp_private.village_egg_mode(d date) returns text language sql stable set search_path='' as $$select case when d between e-1 and e then 'class' when d between e+1 and e+49 then 'private' else 'off' end from (select jp_private.village_easter(extract(year from d)::int) e) q$$;
revoke all on function jp_private.village_egg_mode(date) from public,anon,authenticated;
create function jp_private.village_egg_match_api(p_action text,p_match uuid default null,p_mode text default null,p_peer uuid default null,p_egg int default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); own record; season text:=jp_private.village_egg_mode((clock_timestamp() at time zone 'Asia/Seoul')::date); admin boolean; m jp_private.village_egg_match%rowtype; peer uuid; px numeric; py numeric; n int; rows jsonb; eggs jsonb:='[]'; board jsonb:='[]'; contacts jsonb:='[]';
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501';end if;
 select * into own from jp_private.chat_member(me);
 if not found or own.role not in ('student','teacher','guardian') or jp_private.village_restricted(me,'access') then raise exception 'denied' using errcode='42501';end if;
 admin:=own.role='teacher' and coalesce(own.teacher_slot in ('priest','vice'),false);
 if season='off' then return jsonb_build_object('enabled',false);end if;
 if p_action is null or p_action not in ('state','create','invite','join','accept','decline','cancel','start','egg') then raise exception 'invalid action' using errcode='22023';end if;
 select x*1.75,y*1.75 into px,py from jp_private.village_presence where user_id=me and seen_at>clock_timestamp()-interval '8 seconds';
 if p_action<>'state' then
 if px is null then raise exception 'enter plaza' using errcode='22023';end if;
 perform pg_advisory_xact_lock(138,1);
 if p_action='create' then
 if p_mode is null or (season='class' and (not admin or p_mode<>'class')) or (season='private' and p_mode not in ('duel','team')) then raise exception 'mode unavailable' using errcode='42501';end if;
 if exists(select 1 from jp_private.village_egg_member u join jp_private.village_egg_match g on g.id=u.match_id where u.user_id=me and u.accepted and not g.closed and coalesce(g.ends,g.created_at+interval '10 minutes')>now()) then raise exception 'already in match' using errcode='55000';end if;
 if p_mode='class' and exists(select 1 from jp_private.village_egg_match g where g.mode='class' and not g.closed and coalesce(g.ends,g.created_at+interval '10 minutes')>now()) then raise exception 'class match exists' using errcode='55000';end if;
 insert into jp_private.village_egg_match(host,mode) values(me,p_mode) returning * into m;
 insert into jp_private.village_egg_member values(m.id,me,true,0);p_match:=m.id;
 else
 select * into m from jp_private.village_egg_match where id=p_match and not closed and coalesce(ends,created_at+interval '10 minutes')>now();
 if not found then raise exception 'match expired' using errcode='22023';end if;
 if p_action='invite' then
 if m.host<>me or m.mode='class' or m.starts is not null then raise exception 'denied' using errcode='42501';end if;
 select user_id into peer from jp_private.village_presence where player_id=p_peer and seen_at>now()-interval '8 seconds';
 if peer is null or peer=me or not exists(select 1 from jp_private.chat_member(peer)) or jp_private.village_restricted(peer,'access') or exists(select 1 from jp_private.village_interaction_blocks z where (z.blocker=me and z.blocked=peer) or (z.blocker=peer and z.blocked=me)) then raise exception 'peer unavailable' using errcode='42501';end if;
 select count(*) into n from jp_private.village_egg_member where match_id=m.id;
 if n >= (case when m.mode='duel' then 2 else 12 end) then raise exception 'match full' using errcode='55000';end if;
 insert into jp_private.village_egg_member(match_id,user_id) values(m.id,peer) on conflict do nothing;
 elsif p_action in ('join','accept') then
 if m.starts is not null or (p_action='join' and (m.mode<>'class' or season<>'class')) or (p_action='accept' and not exists(select 1 from jp_private.village_egg_member where match_id=m.id and user_id=me)) then raise exception 'denied' using errcode='42501';end if;
 if exists(select 1 from jp_private.village_egg_member u join jp_private.village_egg_match g on g.id=u.match_id where u.user_id=me and u.accepted and g.id<>m.id and not g.closed and coalesce(g.ends,g.created_at+interval '10 minutes')>now()) then raise exception 'already in match' using errcode='55000';end if;
 if exists(select 1 from jp_private.village_egg_member u join jp_private.village_interaction_blocks z on (z.blocker=me and z.blocked=u.user_id) or (z.blocker=u.user_id and z.blocked=me) where u.match_id=m.id) then raise exception 'peer unavailable' using errcode='42501';end if;
 insert into jp_private.village_egg_member(match_id,user_id,accepted) values(m.id,me,true) on conflict(match_id,user_id) do update set accepted=true;
 elsif p_action='decline' then
 if m.host=me or m.starts is not null then raise exception 'denied' using errcode='42501';end if;
 delete from jp_private.village_egg_member where match_id=m.id and user_id=me;
 elsif p_action='cancel' then
 if m.host<>me or m.starts is not null then raise exception 'denied' using errcode='42501';end if;
 update jp_private.village_egg_match set closed=true where id=m.id;
 elsif p_action='start' then
 if m.host<>me or m.starts is not null or (season='class' and (not admin or m.mode<>'class')) or (season='private' and m.mode='class') then raise exception 'denied' using errcode='42501';end if;
 select count(*) into n from jp_private.village_egg_member u join jp_private.village_presence v on v.user_id=u.user_id where u.match_id=m.id and u.accepted and v.seen_at>now()-interval '8 seconds' and not jp_private.village_restricted(u.user_id,'access');
 if n < (case when m.mode='team' then 4 else 2 end) or (m.mode='duel' and n<>2) or (m.mode='team' and n%2<>0) then raise exception 'need ready online participants' using errcode='22023';end if;
 delete from jp_private.village_egg_member u where u.match_id=m.id and (not u.accepted or not exists(select 1 from jp_private.village_presence v where v.user_id=u.user_id and v.seen_at>now()-interval '8 seconds') or jp_private.village_restricted(u.user_id,'access'));
 if m.mode='team' then update jp_private.village_egg_member u set team=z.team from (select user_id,1+(row_number() over(order by random())%2)::int as team from jp_private.village_egg_member where match_id=m.id) z where u.match_id=m.id and u.user_id=z.user_id;end if;
 update jp_private.village_egg_match set starts=now()+interval '3 seconds',ends=now()+interval '183 seconds' where id=m.id;
 insert into jp_private.village_egg_pick(match_id,egg,x,y) select m.id,row_number() over()::int,x,y from (select x,y from generate_series(610,2070,50) x cross join generate_series(500,1300,45) y where not(x between 1209 and 1479 and y between 655 and 865) order by random() limit 120) q;
 elsif p_action='egg' then
 if m.starts is null or now()<m.starts or not exists(select 1 from jp_private.village_egg_member where match_id=m.id and user_id=me and accepted) then raise exception 'denied' using errcode='42501';end if;
 update jp_private.village_egg_pick set picker=me,picked_at=now() where match_id=m.id and egg=p_egg and picked_at is null and (px-x)^2+(py-y)^2<=85^2;
 end if;
 end if;
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',g.id,'mode',g.mode,'host',g.host=me,'label',coalesce((select label from jp_private.chat_member(g.host)),'참가자'),'accepted',coalesce(u.accepted,false),'invited',u.user_id is not null,'count',(select count(*) from jp_private.village_egg_member w where w.match_id=g.id and w.accepted),'phase',case when g.starts is null then 'waiting' when now()<g.starts then 'countdown' when now()<g.ends then 'playing' else 'finished' end) order by g.created_at desc),'[]'::jsonb) into rows from jp_private.village_egg_match g left join jp_private.village_egg_member u on u.match_id=g.id and u.user_id=me where not g.closed and (u.user_id is not null or (g.mode='class' and g.starts is null and season='class')) and coalesce(g.ends+interval '15 minutes',g.created_at+interval '10 minutes')>now();
 select g.* into m from jp_private.village_egg_match g join jp_private.village_egg_member u on u.match_id=g.id where u.user_id=me and u.accepted and not g.closed and coalesce(g.ends+interval '15 minutes',g.created_at+interval '10 minutes')>now() order by (coalesce(g.ends,g.created_at+interval '10 minutes')>now()) desc,g.created_at desc limit 1;
 if found then
 if now() between m.starts and m.ends then select coalesce(jsonb_agg(jsonb_build_object('id',egg,'x',x,'y',y)),'[]'::jsonb) into eggs from jp_private.village_egg_pick where match_id=m.id and picked_at is null;end if;
 select coalesce(jsonb_agg(jsonb_build_object('label',q.label,'score',q.score,'team',q.team,'mine',q.mine) order by q.score desc),'[]'::jsonb) into board from (select coalesce((select label from jp_private.chat_member(u.user_id)),'참가자') label,u.team,u.user_id=me mine,count(k.egg) score from jp_private.village_egg_member u left join jp_private.village_egg_pick k on k.match_id=u.match_id and k.picker=u.user_id where u.match_id=m.id and u.accepted group by u.user_id,u.team) q;
 if m.host=me and m.starts is null and m.mode<>'class' then select coalesce(jsonb_agg(jsonb_build_object('id',v.player_id,'label',c.label)),'[]'::jsonb) into contacts from jp_private.village_presence v cross join lateral jp_private.chat_member(v.user_id) c where v.user_id<>me and v.seen_at>now()-interval '8 seconds' and not jp_private.village_restricted(v.user_id,'access') and not exists(select 1 from jp_private.village_egg_member u where u.match_id=m.id and u.user_id=v.user_id) and not exists(select 1 from jp_private.village_interaction_blocks z where (z.blocker=me and z.blocked=v.user_id) or (z.blocker=v.user_id and z.blocked=me));end if;
 end if;
 return jsonb_build_object('enabled',true,'special',season='class','admin',admin,'matches',rows,'id',m.id,'mode',m.mode,'host',m.host=me,'phase',case when m.id is null then null when m.starts is null then 'waiting' when now()<m.starts then 'countdown' when now()<m.ends then 'playing' else 'finished' end,'remaining',case when m.starts>now() then ceil(extract(epoch from m.starts-now())) else greatest(0,ceil(extract(epoch from m.ends-now()))) end,'eggs',eggs,'board',board,'contacts',contacts);
end;$$;
revoke all on function jp_private.village_egg_match_api(text,uuid,text,uuid,int) from public,anon,authenticated;
grant execute on function jp_private.village_egg_match_api(text,uuid,text,uuid,int) to authenticated;
create function public.jp_village_egg_match(p_action text default 'state',p_match uuid default null,p_mode text default null,p_peer uuid default null,p_egg int default null) returns jsonb language sql security invoker set search_path='' as $$select jp_private.village_egg_match_api(p_action,p_match,p_mode,p_peer,p_egg)$$;
revoke all on function public.jp_village_egg_match(text,uuid,text,uuid,int) from public,anon,authenticated;
grant execute on function public.jp_village_egg_match(text,uuid,text,uuid,int) to authenticated;
CREATE OR REPLACE FUNCTION jp_private.village_park(p_action text, p_value text DEFAULT NULL::text, p_egg integer DEFAULT NULL::integer, p_round uuid DEFAULT NULL::uuid, p_from date DEFAULT NULL::date, p_until date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); own record; sid uuid; gid uuid; tid uuid; today date:=(clock_timestamp() at time zone 'Asia/Seoul')::date; month_no integer; cfg jp_private.village_park_settings%rowtype; gift text; px real; py real; near_ok boolean; r jp_private.village_egg_rounds%rowtype; is_admin boolean; christmas boolean; easter boolean; target_x integer; target_y integer; eggs jsonb:='[]'; ranks jsonb:='[]'; quests jsonb; gift_name text; collected integer:=0;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501';end if;
 select * into own from jp_private.chat_member(me);
 if not found or own.role not in ('student','guardian','teacher') or jp_private.village_restricted(me,'access') then raise exception 'denied' using errcode='42501';end if;
 is_admin:=own.role='teacher' and own.teacher_slot in ('priest','vice');
 month_no:=extract(month from today);christmas:=today>=jp_private.village_advent(extract(year from today)::integer) or today<=jp_private.village_baptism(extract(year from today)::integer);
 select * into cfg from jp_private.village_park_settings where singleton;
 cfg.easter_from:=jp_private.village_easter(extract(year from today)::integer)-1;cfg.easter_until:=cfg.easter_from+50;easter:=today between cfg.easter_from and cfg.easter_until;
 select x*1.75,y*1.75 into px,py from jp_private.village_presence where user_id=me and seen_at>clock_timestamp()-interval '8 seconds';
 if p_action in ('start-eggs','egg') then raise exception 'use egg match API' using errcode='22023';end if;
 if p_action in ('video','dates','start-eggs') and not is_admin then raise exception 'denied' using errcode='42501';end if;
 if p_action='video' then
  if p_value is not null and p_value !~ '^[A-Za-z0-9_-]{11}$' then raise exception 'invalid video' using errcode='22023';end if;
  update jp_private.village_park_settings set video_id=p_value where singleton;
 elsif p_action='dates' then
  raise exception 'liturgical dates are automatic' using errcode='22023';
 elsif p_action='start-eggs' then
  if not easter then raise exception 'outside event dates' using errcode='22023';end if;
  perform pg_advisory_xact_lock(137,1);
  if exists(select 1 from jp_private.village_egg_rounds where ends_at>clock_timestamp()) then raise exception 'round active' using errcode='55000';end if;
  insert into jp_private.village_egg_rounds(ends_at) values(clock_timestamp()+interval '3 minutes') returning * into r;
  insert into jp_private.village_egg_items(round_id,egg,x,y)
  select r.id,row_number() over()::integer,x,y from (select x,y from generate_series(610,2070,50) x cross join generate_series(500,1300,45) y
   where not (x between 1209 and 1479 and y between 655 and 865)
   and not (x between 1230 and 1455 and y between 880 and 1040)
   and not (x between 1600 and 1900 and y between 630 and 790)
   and not (x between 785 and 950 and y between 850 and 1080)
   and not (x between 1730 and 1900 and y between 1080 and 1290)
   order by random() limit 120) p;
 elsif p_action='gift' then
  if not christmas or px is null or ((px-1344)^2+(py-1060)^2)>130^2 then raise exception 'approach tree during Christmas' using errcode='22023';end if;
  if own.role='student' then select student_id into sid from public.jp_memberships where user_id=me and active and role='student';if sid is null then raise exception 'denied' using errcode='42501';end if;
  elsif own.role='guardian' then gid:=me;else tid:=me;end if;
  perform pg_advisory_xact_lock(hashtextextended(coalesce(sid,gid,tid)::text||own.role,114));
  if not exists(select 1 from jp_private.village_park_gifts where user_id=me and day=today) then
   select c.id into gift from jp_private.village_shop_catalog c where c.id in ('season-xmas-santa','season-xmas-elf','season-xmas-antlers','season-xmas-scarf','season-xmas-star','season-xmas-rudolph') and not exists(select 1 from jp_private.village_shop_purchases p where p.item_id=c.id and (p.student_id=sid or p.guardian_id=gid or p.teacher_id=tid)) order by -ln(greatest(random(),0.00000001))/(case when c.id='season-xmas-rudolph' then 1.0 else 10.0 end) limit 1;
   if gift is null then raise exception 'collection complete' using errcode='55000';end if;
   insert into jp_private.village_shop_purchases(student_id,guardian_id,teacher_id,item_id,amount) values(sid,gid,tid,gift,0);
   insert into jp_private.village_park_gifts(user_id,day,item_id) values(me,today,gift);
  end if;
 elsif p_action='quest' then
  select case p_value when 'michael' then 980 when 'gabriel' then 1710 when 'raphael' then 1000 end,case p_value when 'michael' then 810 when 'gabriel' then 940 when 'raphael' then 1230 end into target_x,target_y;
  if target_x is null or px is null or ((px-target_x)^2+(py-target_y)^2)>95^2 then raise exception 'approach angel' using errcode='22023';end if;
  insert into jp_private.village_park_quests(user_id,day,angel) values(me,today,p_value) on conflict do nothing;
 elsif p_action='egg' then
  select * into r from jp_private.village_egg_rounds where id=p_round and ends_at>clock_timestamp();
  if r.id is null or not easter or px is null then raise exception 'event unavailable' using errcode='22023';end if;
  update jp_private.village_egg_items set picked_by=me,picked_at=clock_timestamp() where round_id=r.id and egg=p_egg and picked_at is null and ((px-x)^2+(py-y)^2)<=85^2;
 elsif p_action is distinct from 'state' then raise exception 'invalid action' using errcode='22023';end if;
 select * into cfg from jp_private.village_park_settings where singleton;
 cfg.easter_from:=jp_private.village_easter(extract(year from today)::integer)-1;cfg.easter_until:=cfg.easter_from+50;easter:=today between cfg.easter_from and cfg.easter_until;
 select c.name into gift_name from jp_private.village_park_gifts g join jp_private.village_shop_catalog c on c.id=g.item_id where g.user_id=me and g.day=today;
 select coalesce(jsonb_agg(angel),'[]'::jsonb) into quests from jp_private.village_park_quests where user_id=me and day=today;
 if false then
  select * into r from jp_private.village_egg_rounds order by started_at desc limit 1;
  if r.id is not null then
   if r.ends_at>clock_timestamp() then select coalesce(jsonb_agg(jsonb_build_object('id',egg,'x',x,'y',y)),'[]'::jsonb) into eggs from jp_private.village_egg_items where round_id=r.id and picked_at is null;end if;
   select count(*) into collected from jp_private.village_egg_items where round_id=r.id and picked_by=me;
   select coalesce(jsonb_agg(jsonb_build_object('rank',z.rank,'label',z.label,'count',z.n,'mine',z.mine) order by z.rank,z.label),'[]'::jsonb) into ranks from
   (select dense_rank() over(order by n desc) as rank,coalesce((select left(label,40) from jp_private.chat_member(picked_by)),'참가자') as label,n,picked_by=me as mine from (select picked_by,count(*) n from jp_private.village_egg_items where round_id=r.id and picked_by is not null group by picked_by) q order by n desc limit 100) z;
  end if;
 end if;
 return jsonb_build_object('admin',is_admin,'season',case when month_no in (12,1,2) then 'winter' when month_no in (3,4,5) then 'spring' when month_no in (6,7,8) then 'summer' else 'autumn' end,'christmas',christmas,'christmas_from',jp_private.village_advent(extract(year from today)::integer-case when today<=jp_private.village_baptism(extract(year from today)::integer) then 1 else 0 end),'christmas_until',jp_private.village_baptism(extract(year from today)::integer+case when today<=jp_private.village_baptism(extract(year from today)::integer) then 0 else 1 end),'gift',gift_name,'quests',quests,'video',cfg.video_id,'easter',easter,'easter_from',cfg.easter_from,'easter_until',cfg.easter_until,'round',case when r.id is not null then r.id else null end,'remaining',case when r.id is not null then greatest(0,ceil(extract(epoch from r.ends_at-clock_timestamp()))) else 0 end,'eggs',eggs,'score',collected,'ranks',ranks);
end;$function$
;
;
