
create table jp_private.village_park_settings (
 singleton boolean primary key default true check(singleton),
 video_id text check(video_id is null or video_id ~ '^[A-Za-z0-9_-]{11}$'),
 easter_from date, easter_until date,
 check((easter_from is null and easter_until is null) or (easter_from is not null and easter_until is not null and easter_until>=easter_from and easter_until-easter_from<=60))
);
insert into jp_private.village_park_settings(singleton) values(true);
create table jp_private.village_park_gifts (
 user_id uuid not null references auth.users(id) on delete cascade, day date not null, item_id text not null references jp_private.village_shop_catalog(id), primary key(user_id,day)
);
create table jp_private.village_park_quests (
 user_id uuid not null references auth.users(id) on delete cascade, day date not null, angel text not null check(angel in ('michael','gabriel','raphael')), primary key(user_id,day,angel)
);
create table jp_private.village_egg_rounds (
 id uuid primary key default gen_random_uuid(), started_at timestamptz not null default clock_timestamp(), ends_at timestamptz not null, check(ends_at>started_at)
);
create table jp_private.village_egg_items (
 round_id uuid not null references jp_private.village_egg_rounds(id) on delete cascade, egg integer not null, x integer not null, y integer not null, picked_by uuid references auth.users(id) on delete set null, picked_at timestamptz, primary key(round_id,egg)
);
alter table jp_private.village_park_settings enable row level security;
alter table jp_private.village_park_gifts enable row level security;
alter table jp_private.village_park_quests enable row level security;
alter table jp_private.village_egg_rounds enable row level security;
alter table jp_private.village_egg_items enable row level security;
revoke all on jp_private.village_park_settings,jp_private.village_park_gifts,jp_private.village_park_quests,jp_private.village_egg_rounds,jp_private.village_egg_items from public,anon,authenticated;
insert into jp_private.village_shop_catalog(id,name,category,price,active) values
 ('season-xmas-santa','성탄 한정 산타 복장','outfit',0,false),
 ('season-xmas-elf','성탄 한정 요정 복장','outfit',0,false),
 ('season-xmas-antlers','성탄 한정 루돌프 머리띠','accessory',0,false),
 ('season-xmas-scarf','성탄 한정 목도리','accessory',0,false),
 ('season-xmas-star','성탄 한정 별 장식','accessory',0,false),
 ('season-xmas-rudolph','성탄 레어 루돌프 펫','pet',0,false);
create function jp_private.village_park(p_action text,p_value text default null,p_egg integer default null,p_round uuid default null,p_from date default null,p_until date default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); own record; sid uuid; gid uuid; tid uuid; today date:=(clock_timestamp() at time zone 'Asia/Seoul')::date; month_no integer; cfg jp_private.village_park_settings%rowtype; gift text; px real; py real; near_ok boolean; r jp_private.village_egg_rounds%rowtype; is_admin boolean; christmas boolean; easter boolean; target_x integer; target_y integer; eggs jsonb:='[]'; ranks jsonb:='[]'; quests jsonb; gift_name text; collected integer:=0;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501';end if;
 select * into own from jp_private.chat_member(me);
 if not found or own.role not in ('student','guardian','teacher') or jp_private.village_restricted(me,'access') then raise exception 'denied' using errcode='42501';end if;
 is_admin:=own.role='teacher' and own.teacher_slot in ('priest','vice');
 month_no:=extract(month from today);christmas:=month_no=12;
 select * into cfg from jp_private.village_park_settings where singleton;
 easter:=coalesce(today between cfg.easter_from and cfg.easter_until,false);
 select x*1.75,y*1.75 into px,py from jp_private.village_presence where user_id=me and seen_at>clock_timestamp()-interval '8 seconds';
 if p_action in ('video','dates','start-eggs') and not is_admin then raise exception 'denied' using errcode='42501';end if;
 if p_action='video' then
  if p_value is not null and p_value !~ '^[A-Za-z0-9_-]{11}$' then raise exception 'invalid video' using errcode='22023';end if;
  update jp_private.village_park_settings set video_id=p_value where singleton;
 elsif p_action='dates' then
  if p_from is null or p_until is null or p_until<p_from or p_until-p_from>60 then raise exception 'invalid dates' using errcode='22023';end if;
  update jp_private.village_park_settings set easter_from=p_from,easter_until=p_until where singleton;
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
 easter:=coalesce(today between cfg.easter_from and cfg.easter_until,false);
 select c.name into gift_name from jp_private.village_park_gifts g join jp_private.village_shop_catalog c on c.id=g.item_id where g.user_id=me and g.day=today;
 select coalesce(jsonb_agg(angel),'[]'::jsonb) into quests from jp_private.village_park_quests where user_id=me and day=today;
 if easter then
  select * into r from jp_private.village_egg_rounds order by started_at desc limit 1;
  if r.id is not null then
   if r.ends_at>clock_timestamp() then select coalesce(jsonb_agg(jsonb_build_object('id',egg,'x',x,'y',y)),'[]'::jsonb) into eggs from jp_private.village_egg_items where round_id=r.id and picked_at is null;end if;
   select count(*) into collected from jp_private.village_egg_items where round_id=r.id and picked_by=me;
   select coalesce(jsonb_agg(jsonb_build_object('rank',z.rank,'label',z.label,'count',z.n,'mine',z.mine) order by z.rank,z.label),'[]'::jsonb) into ranks from
   (select dense_rank() over(order by n desc) as rank,coalesce((select left(label,40) from jp_private.chat_member(picked_by)),'참가자') as label,n,picked_by=me as mine from (select picked_by,count(*) n from jp_private.village_egg_items where round_id=r.id and picked_by is not null group by picked_by) q order by n desc limit 100) z;
  end if;
 end if;
 return jsonb_build_object('admin',is_admin,'season',case when month_no in (12,1,2) then 'winter' when month_no in (3,4,5) then 'spring' when month_no in (6,7,8) then 'summer' else 'autumn' end,'christmas',christmas,'gift',gift_name,'quests',quests,'video',cfg.video_id,'easter',easter,'easter_from',cfg.easter_from,'easter_until',cfg.easter_until,'round',case when r.id is not null then r.id else null end,'remaining',case when r.id is not null then greatest(0,ceil(extract(epoch from r.ends_at-clock_timestamp()))) else 0 end,'eggs',eggs,'score',collected,'ranks',ranks);
end;$$;
revoke all on function jp_private.village_park(text,text,integer,uuid,date,date) from public,anon,authenticated;
grant execute on function jp_private.village_park(text,text,integer,uuid,date,date) to authenticated;
create function public.jp_village_park(p_action text default 'state',p_value text default null,p_egg integer default null,p_round uuid default null,p_from date default null,p_until date default null)
returns jsonb language sql security invoker set search_path='' as $$select jp_private.village_park(p_action,p_value,p_egg,p_round,p_from,p_until)$$;
revoke all on function public.jp_village_park(text,text,integer,uuid,date,date) from public,anon,authenticated;
grant execute on function public.jp_village_park(text,text,integer,uuid,date,date) to authenticated;
;
