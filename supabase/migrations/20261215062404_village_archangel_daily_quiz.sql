alter table jp_private.village_park_quests add column quiz_completed boolean not null default false;
create function jp_private.village_daily_questions(p_day date)
returns table(angel text,question text,options jsonb,answer integer)
language sql immutable set search_path='' as $$
select b.angel,b.question,b.options,b.answer from (values ('michael',0,'친구가 놀림을 받고 있을 때 어떻게 하면 좋을까요?','["함께 놀린다","친구를 도와주고 선생님께 알린다","모른 척한다"]'::jsonb,1),
('michael',1,'실수했을 때 용기 있는 행동은 무엇일까요?','["솔직하게 인정하고 사과한다","다른 친구 탓을 한다","거짓말로 숨긴다"]'::jsonb,0),
('michael',2,'어려운 일이 생겼을 때 어떻게 하면 좋을까요?','["친구에게 화를 낸다","무조건 포기한다","기도하고 믿을 만한 어른에게 도움을 청한다"]'::jsonb,2),
('gabriel',0,'가브리엘 대천사가 예수님의 탄생 소식을 전한 분은 누구일까요?','["성모 마리아","베드로 사도","모세"]'::jsonb,0),
('gabriel',1,'예수님께서 태어나신 곳은 어디일까요?','["로마","베들레헴","나자렛"]'::jsonb,1),
('gabriel',2,'예수님의 부활을 기뻐하는 대축일은 무엇일까요?','["성탄 대축일","모든 성인 대축일","부활 대축일"]'::jsonb,2),
('raphael',0,'아픈 친구에게 할 수 있는 좋은 행동은 무엇일까요?','["놀리기","따뜻한 말을 건네고 필요한 도움을 주기","소문내기"]'::jsonb,1),
('raphael',1,'도움이 필요한 친구를 만나면 어떻게 할까요?','["무시한다","혼자 해결하라고 한다","안전하게 도와주거나 어른께 알린다"]'::jsonb,2),
('raphael',2,'친구가 나에게 친절을 베풀었을 때 어떻게 말하면 좋을까요?','["고마워!","당연하지!","아무 말도 하지 않기"]'::jsonb,0)) b(angel,rotation,question,options,answer)
where b.rotation=((p_day-date '2026-01-01')%3+3)%3
$$;
revoke all on function jp_private.village_daily_questions(date) from public,anon,authenticated;
CREATE OR REPLACE FUNCTION jp_private.village_park(p_action text, p_value text DEFAULT NULL::text, p_egg integer DEFAULT NULL::integer, p_round uuid DEFAULT NULL::uuid, p_from date DEFAULT NULL::date, p_until date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); own record; sid uuid; gid uuid; tid uuid; today date:=(clock_timestamp() at time zone 'Asia/Seoul')::date; month_no integer; cfg jp_private.village_park_settings%rowtype; gift text; px real; py real; near_ok boolean; r jp_private.village_egg_rounds%rowtype; is_admin boolean; christmas boolean; easter boolean; target_x integer; target_y integer; eggs jsonb:='[]'; ranks jsonb:='[]'; quests jsonb; gift_name text; collected integer:=0; quiz_result text:=null; quiz_questions jsonb;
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
  if exists(select 1 from jp_private.village_park_quests where user_id=me and day=today and angel=p_value and quiz_completed) then quiz_result:='completed';
  elsif p_egg is null or not exists(select 1 from jp_private.village_daily_questions(today) q where q.angel=p_value and q.answer=p_egg) then quiz_result:='incorrect';
  else
   insert into jp_private.village_park_quests(user_id,day,angel,quiz_completed) values(me,today,p_value,true) on conflict(user_id,day,angel) do update set quiz_completed=true;
   quiz_result:='correct';
  end if;
 elsif p_action='egg' then
  select * into r from jp_private.village_egg_rounds where id=p_round and ends_at>clock_timestamp();
  if r.id is null or not easter or px is null then raise exception 'event unavailable' using errcode='22023';end if;
  update jp_private.village_egg_items set picked_by=me,picked_at=clock_timestamp() where round_id=r.id and egg=p_egg and picked_at is null and ((px-x)^2+(py-y)^2)<=85^2;
 elsif p_action is distinct from 'state' then raise exception 'invalid action' using errcode='22023';end if;
 select * into cfg from jp_private.village_park_settings where singleton;
 cfg.easter_from:=jp_private.village_easter(extract(year from today)::integer)-1;cfg.easter_until:=cfg.easter_from+50;easter:=today between cfg.easter_from and cfg.easter_until;
 select c.name into gift_name from jp_private.village_park_gifts g join jp_private.village_shop_catalog c on c.id=g.item_id where g.user_id=me and g.day=today;
 select coalesce(jsonb_agg(angel),'[]'::jsonb) into quests from jp_private.village_park_quests where user_id=me and day=today and quiz_completed;
 select coalesce(jsonb_agg(jsonb_build_object('angel',q.angel,'question',q.question,'options',q.options)),'[]'::jsonb) into quiz_questions from jp_private.village_daily_questions(today) q;
 if false then
  select * into r from jp_private.village_egg_rounds order by started_at desc limit 1;
  if r.id is not null then
   if r.ends_at>clock_timestamp() then select coalesce(jsonb_agg(jsonb_build_object('id',egg,'x',x,'y',y)),'[]'::jsonb) into eggs from jp_private.village_egg_items where round_id=r.id and picked_at is null;end if;
   select count(*) into collected from jp_private.village_egg_items where round_id=r.id and picked_by=me;
   select coalesce(jsonb_agg(jsonb_build_object('rank',z.rank,'label',z.label,'count',z.n,'mine',z.mine) order by z.rank,z.label),'[]'::jsonb) into ranks from
   (select dense_rank() over(order by n desc) as rank,coalesce((select left(label,40) from jp_private.chat_member(picked_by)),'참가자') as label,n,picked_by=me as mine from (select picked_by,count(*) n from jp_private.village_egg_items where round_id=r.id and picked_by is not null group by picked_by) q order by n desc limit 100) z;
  end if;
 end if;
 return jsonb_build_object('admin',is_admin,'season',case when month_no in (12,1,2) then 'winter' when month_no in (3,4,5) then 'spring' when month_no in (6,7,8) then 'summer' else 'autumn' end,'christmas',christmas,'christmas_from',jp_private.village_advent(extract(year from today)::integer-case when today<=jp_private.village_baptism(extract(year from today)::integer) then 1 else 0 end),'christmas_until',jp_private.village_baptism(extract(year from today)::integer+case when today<=jp_private.village_baptism(extract(year from today)::integer) then 0 else 1 end),'gift',gift_name,'quests',quests,'quiz_questions',quiz_questions,'quiz_result',quiz_result,'video',cfg.video_id,'easter',easter,'easter_from',cfg.easter_from,'easter_until',cfg.easter_until,'round',case when r.id is not null then r.id else null end,'remaining',case when r.id is not null then greatest(0,ceil(extract(epoch from r.ends_at-clock_timestamp()))) else 0 end,'eggs',eggs,'score',collected,'ranks',ranks);
end;$function$;
;
