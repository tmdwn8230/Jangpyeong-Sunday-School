create table jp_private.village_puzzle_questions(id smallint primary key,question text not null,answer text not null check(char_length(answer) between 2 and 12),explanation text not null,source_url text not null check(source_url like 'https://bible.cbck.or.kr/Knb/%'));
insert into jp_private.village_puzzle_questions values
(1,'예수님을 보려고 나무에 올라간 세관장의 이름은?','자캐오','루카 19,2-4 · 세관장 자캐오는 예수님을 만나고 싶어 나무에 올라갔어요.','https://bible.cbck.or.kr/Knb/Lk/19'),
(2,'자캐오가 예수님을 만난 고을은?','예리코','루카 19,1-2 · 예수님은 예리코에서 자캐오를 만나셨어요.','https://bible.cbck.or.kr/Knb/Lk/19'),
(3,'자캐오가 올라간 나무의 이름은?','돌무화과나무','루카 19,4 · 자캐오는 예수님을 보기 위해 돌무화과나무에 올라갔어요.','https://bible.cbck.or.kr/Knb/Lk/19'),
(4,'예수님께서 태어나신 고을은?','베들레헴','마태 2,1 · 예수님은 유다 베들레헴에서 태어나셨어요.','https://bible.cbck.or.kr/Knb/Mt/2'),
(5,'동방 박사들에게 아기가 있는 곳을 물었던 임금은?','헤로데','마태 2,7-8 · 헤로데는 박사들을 불러 아기를 찾으라고 했어요.','https://bible.cbck.or.kr/Knb/Mt/2'),
(6,'이집트에서 돌아온 예수님의 가족이 자리 잡은 고을은?','나자렛','마태 2,19-23 · 요셉은 가족과 함께 나자렛에 살게 되었어요.','https://bible.cbck.or.kr/Knb/Mt/2'),
(7,'예수님께 자기 발을 씻지 말아 달라고 했던 제자는?','베드로','요한 13,6-9 · 베드로는 처음에는 발을 씻어 주시는 일을 받아들이기 어려워했어요.','https://bible.cbck.or.kr/Knb/Jn/13'),
(8,'천사가 목자들에게 알린 구원자의 칭호는?','그리스도','루카 2,11 · 천사는 구원자이신 주 그리스도께서 태어나셨다고 전했어요.','https://bible.cbck.or.kr/Knb/Lk/2');
create table jp_private.village_puzzle_matches(duel_id uuid primary key references jp_private.village_duels(id) on delete cascade,question_ids smallint[] not null check(cardinality(question_ids)=5),sender_ready boolean not null default false,recipient_ready boolean not null default false,starts_at timestamptz,created_at timestamptz not null default now());
create table jp_private.village_puzzle_answers(duel_id uuid not null references jp_private.village_puzzle_matches(duel_id) on delete cascade,player uuid not null references auth.users(id) on delete cascade,round_no integer not null check(round_no between 1 and 5),answer text not null check(char_length(answer) between 1 and 20),correct boolean not null,answered_at timestamptz not null default now(),primary key(duel_id,player,round_no));
alter table jp_private.village_puzzle_questions enable row level security;
alter table jp_private.village_puzzle_matches enable row level security;
alter table jp_private.village_puzzle_answers enable row level security;
revoke all on jp_private.village_puzzle_questions,jp_private.village_puzzle_matches,jp_private.village_puzzle_answers from public,anon,authenticated;
CREATE OR REPLACE FUNCTION jp_private.village_puzzle(p_action text, p_session uuid, p_duel uuid, p_round integer DEFAULT NULL::integer, p_answer text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); ts timestamptz; d jp_private.village_duels%rowtype; m jp_private.village_puzzle_matches%rowtype; otherid uuid; rn integer; mine integer; theirs integer; q jp_private.village_puzzle_questions%rowtype; review jsonb; elapsed double precision; remaining integer; chosen text;
begin
 if me is null or p_session is null or p_duel is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or not exists(select 1 from jp_private.chat_member(me)) or jp_private.village_restricted(me,'access') or not exists(select 1 from jp_private.village_social_presence s where s.user_id=me and s.session_id=p_session and s.seen_at>=clock_timestamp()-interval '35 seconds') then raise exception 'denied' using errcode='42501'; end if;
 if p_action is null or p_action not in ('ready','state','answer') then raise exception 'invalid action' using errcode='22023'; end if;
 select * into d from jp_private.village_duels where id=p_duel and me in(sender,recipient) and game='bible-puzzle' and state='accepted' for update;
 if d.id is null then raise exception 'unavailable' using errcode='42501'; end if;
 otherid:=case when d.sender=me then d.recipient else d.sender end;
 if not exists(select 1 from jp_private.chat_member(otherid)) or jp_private.village_restricted(otherid,'access') or exists(select 1 from jp_private.village_interaction_blocks where (blocker=me and blocked=otherid) or (blocker=otherid and blocked=me)) then raise exception 'unavailable' using errcode='42501'; end if;
 ts:=clock_timestamp();
 if d.updated_at<ts-interval '10 minutes' then raise exception 'expired' using errcode='22023'; end if;
 if p_action='ready' then
  if not jp_private.village_duel_finished(d.id) and jp_private.village_priest_daily_complete(me,otherid) then raise exception 'priest daily win complete' using errcode='P0001';end if;
  if not exists(select 1 from jp_private.village_social_presence where user_id=otherid and seen_at>=ts-interval '35 seconds') then raise exception 'other offline' using errcode='22023'; end if;
  insert into jp_private.village_puzzle_matches(duel_id,question_ids) values(d.id,array(select id from jp_private.village_puzzle_questions order by random() limit 5)) on conflict do nothing;
  update jp_private.village_puzzle_matches set sender_ready=sender_ready or d.sender=me,recipient_ready=recipient_ready or d.recipient=me where duel_id=d.id;
  update jp_private.village_puzzle_matches set starts_at=ts+interval '5 seconds' where duel_id=d.id and sender_ready and recipient_ready and starts_at is null;
 end if;
 select * into m from jp_private.village_puzzle_matches where duel_id=d.id;
 if m.starts_at is null then
  if p_action='answer' then raise exception 'not started' using errcode='22023';end if;
  return jsonb_build_object('phase','waiting','ready',coalesce(case when d.sender=me then m.sender_ready else m.recipient_ready end,false),'other_ready',coalesce(case when d.sender=me then m.recipient_ready else m.sender_ready end,false));
 end if;
 elapsed:=extract(epoch from (ts-m.starts_at));
 if elapsed<0 then return jsonb_build_object('phase','countdown','remaining',ceil(-elapsed)::integer);end if;
 if elapsed>=100 then
  select count(*) filter(where correct and player=me),count(*) filter(where correct and player=otherid) into mine,theirs from jp_private.village_puzzle_answers where duel_id=d.id;
  select jsonb_agg(jsonb_build_object('round',z.ord,'question',q1.question,'answer',q1.answer,'explanation',q1.explanation,'source_url',q1.source_url,'mine',a.answer) order by z.ord) into review from unnest(m.question_ids) with ordinality z(id,ord) join jp_private.village_puzzle_questions q1 on q1.id=z.id left join jp_private.village_puzzle_answers a on a.duel_id=d.id and a.player=me and a.round_no=z.ord;
  return jsonb_build_object('phase','finished','daily_complete',jp_private.village_priest_daily_complete(me,otherid),'mine',mine,'theirs',theirs,'result',case when mine>theirs then 'win' when mine<theirs then 'lose' else 'draw' end,'review',review);
 end if;
 rn:=floor(elapsed/20)::integer+1;remaining:=ceil(rn*20-elapsed)::integer;
 select * into q from jp_private.village_puzzle_questions where id=m.question_ids[rn];
 if p_action='answer' then
  if p_round is distinct from rn or p_answer is null or char_length(p_answer) not between 1 and 20 then raise exception 'round expired' using errcode='22023'; end if;
  insert into jp_private.village_puzzle_answers(duel_id,player,round_no,answer,correct) values(d.id,me,rn,p_answer,p_answer=q.answer) on conflict do nothing;
 end if;
 select a.answer into chosen from jp_private.village_puzzle_answers a where a.duel_id=d.id and a.player=me and a.round_no=rn;
 return jsonb_build_object('phase','playing','round',rn,'remaining',remaining,'question',q.question,'tiles',(select jsonb_agg(substr(q.answer,i,1) order by md5(d.id::text||':'||rn::text||':'||i::text)) from generate_series(1,char_length(q.answer)) i),'chosen',chosen);
end; $function$;
revoke all on function jp_private.village_puzzle(text,uuid,uuid,integer,text) from public,anon,authenticated;
grant execute on function jp_private.village_puzzle(text,uuid,uuid,integer,text) to authenticated;
create function public.jp_village_puzzle(p_action text,p_session uuid,p_duel uuid,p_round integer default null,p_answer text default null) returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_puzzle(p_action,p_session,p_duel,p_round,p_answer) $$;
revoke all on function public.jp_village_puzzle(text,uuid,uuid,integer,text) from public,anon,authenticated;
grant execute on function public.jp_village_puzzle(text,uuid,uuid,integer,text) to authenticated;
CREATE OR REPLACE FUNCTION jp_private.village_duel_finished(p_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
select exists(select 1 from jp_private.village_ox_matches m where m.duel_id=p_id and m.starts_at+interval '100 seconds'<=now())
or exists(select 1 from jp_private.village_memory_matches m where m.duel_id=p_id and m.starts_at is not null and (m.starts_at+interval '90 seconds'<=now() or (select count(*) from jp_private.village_memory_players p where p.duel_id=p_id and p.completed_at is not null)=2))
or exists(select 1 from jp_private.village_puzzle_matches m where m.duel_id=p_id and m.starts_at+interval '100 seconds'<=now())
$function$;
CREATE OR REPLACE FUNCTION jp_private.village_prize_winner(p_duel uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare d jp_private.village_duels%rowtype; ox_start timestamptz; mem_start timestamptz; a integer; b integer; x jp_private.village_memory_players%rowtype; y jp_private.village_memory_players%rowtype;
begin
 select * into d from jp_private.village_duels where id=p_duel and state='accepted';
 if d.id is null then return null;end if;
 if d.game='ox' then
  select starts_at into ox_start from jp_private.village_ox_matches where duel_id=d.id;
  if ox_start is null or now()<ox_start+interval '100 seconds' then return null;end if;
  select count(*) filter(where correct and player=d.sender),count(*) filter(where correct and player=d.recipient) into a,b from jp_private.village_ox_answers where duel_id=d.id;
  return case when a>b then d.sender when b>a then d.recipient else null end;
 elsif d.game='bible-puzzle' then
  select starts_at into ox_start from jp_private.village_puzzle_matches where duel_id=d.id;
  if ox_start is null or now()<ox_start+interval '100 seconds' then return null;end if;
  select count(*) filter(where correct and player=d.sender),count(*) filter(where correct and player=d.recipient) into a,b from jp_private.village_puzzle_answers where duel_id=d.id;
  return case when a>b then d.sender when b>a then d.recipient else null end;
 elsif d.game='memory' then
  select starts_at into mem_start from jp_private.village_memory_matches where duel_id=d.id;
  if mem_start is null or now()<mem_start then return null;end if;
  select * into x from jp_private.village_memory_players where duel_id=d.id and player=d.sender;
  select * into y from jp_private.village_memory_players where duel_id=d.id and player=d.recipient;
  if x.player is null or y.player is null then return null;end if;
  if now()<mem_start+interval '90 seconds' and (x.completed_at is null or y.completed_at is null) then return null;end if;
  a:=cardinality(x.matched)/2;b:=cardinality(y.matched)/2;
  return case when a>b then d.sender when b>a then d.recipient when a=6 and x.completed_at<y.completed_at then d.sender when b=6 and y.completed_at<x.completed_at then d.recipient else null end;
 end if;
 return null;
end; $function$;
CREATE OR REPLACE FUNCTION jp_private.village_priest_daily_complete(p_a uuid, p_b uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
with pair as (
 select case when m.user_id=p_a then p_b else p_a end challenger
 from public.jp_memberships m
 where m.user_id in(p_a,p_b) and m.active and m.role='teacher' and m.teacher_slot='priest'
), finishes as (
 select d.id,case when d.game='ox' then o.starts_at+interval '100 seconds'
 when d.game='bible-puzzle' then z.starts_at+interval '100 seconds'
 when d.game='memory' and x.completed_at is not null and y.completed_at is not null then least(m.starts_at+interval '90 seconds',greatest(x.completed_at,y.completed_at))
 when d.game='memory' then m.starts_at+interval '90 seconds' end finished_at
 from jp_private.village_duels d
 left join jp_private.village_ox_matches o on o.duel_id=d.id
 left join jp_private.village_puzzle_matches z on z.duel_id=d.id
 left join jp_private.village_memory_matches m on m.duel_id=d.id
 left join jp_private.village_memory_players x on x.duel_id=d.id and x.player=d.sender
 left join jp_private.village_memory_players y on y.duel_id=d.id and y.player=d.recipient
 where d.state='accepted' and ((d.sender=p_a and d.recipient=p_b) or (d.sender=p_b and d.recipient=p_a))
)
select exists(select 1 from finishes f cross join pair p where f.finished_at<=now() and (f.finished_at at time zone 'Asia/Seoul')::date=(now() at time zone 'Asia/Seoul')::date and jp_private.village_prize_winner(f.id)=p.challenger)
$function$;
