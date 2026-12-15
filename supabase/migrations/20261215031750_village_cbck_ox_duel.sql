create table jp_private.village_ox_questions(
 id smallint primary key, question text not null, answer boolean not null, explanation text not null, source_url text not null
);
insert into jp_private.village_ox_questions values
(1,'예수님의 탄생 장소는 베들레헴이다.',true,'예수님의 탄생 장소는 베들레헴이다. (마태 2,1)','https://bible.cbck.or.kr/Knb/Mt/2'),
(2,'노아는 하느님의 명령을 받고 방주를 만들었다.',true,'노아는 방주를 만들라는 명령을 따랐다. (창세 6,14.22)','https://bible.cbck.or.kr/Knb/Gn/6'),
(3,'예수님은 마지막 만찬에서 제자들의 발을 씻어 주지 않으셨다.',false,'예수님은 제자들의 발을 직접 씻어 주셨다. (요한 13,4-5)','https://bible.cbck.or.kr/Knb/Jn/13'),
(4,'자캐오는 예수님을 보려고 돌무화과나무에 올라갔다.',true,'키가 작았던 자캐오는 나무에 올라가 예수님을 보려고 했다. (루카 19,3-4)','https://bible.cbck.or.kr/Knb/Lk/19'),
(5,'요나는 물고기 배 속에서 하루만 지냈다.',false,'요나는 물고기 배 속에서 사흘 낮과 사흘 밤을 지냈다. (요나 2,1)','https://bible.cbck.or.kr/Knb/Jon/2'),
(6,'오천 명을 먹이신 이야기에서 빵은 열 개였다.',false,'빵은 다섯 개였고 물고기는 두 마리였다. (마태 14,17-21)','https://bible.cbck.or.kr/Knb/Mt/14'),
(7,'자캐오는 예수님을 만나기 전에 세관장이었다.',true,'루카 복음은 자캐오를 부유한 세관장으로 소개한다. (루카 19,2)','https://bible.cbck.or.kr/Knb/Lk/19'),
(8,'노아는 방주를 돌로 만들라는 명령을 받았다.',false,'하느님께서 명하신 재료는 전나무였다. (창세 6,14)','https://bible.cbck.or.kr/Knb/Gn/6');
create table jp_private.village_ox_matches(
 duel_id uuid primary key references jp_private.village_duels(id) on delete cascade,
 question_ids smallint[] not null check(cardinality(question_ids)=5),
 sender_ready boolean not null default false, recipient_ready boolean not null default false,
 starts_at timestamptz, created_at timestamptz not null default now()
);
create table jp_private.village_ox_answers(
 duel_id uuid not null references jp_private.village_ox_matches(duel_id) on delete cascade,
 player uuid not null references auth.users(id) on delete cascade,
 round_no integer not null check(round_no between 1 and 5), answer boolean not null, correct boolean not null,
 answered_at timestamptz not null default now(), primary key(duel_id,player,round_no)
);
alter table jp_private.village_ox_questions enable row level security;
alter table jp_private.village_ox_matches enable row level security;
alter table jp_private.village_ox_answers enable row level security;
revoke all on jp_private.village_ox_questions,jp_private.village_ox_matches,jp_private.village_ox_answers from public,anon,authenticated;
create function jp_private.village_ox(p_action text,p_session uuid,p_duel uuid,p_round integer default null,p_answer boolean default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); ts timestamptz; d jp_private.village_duels%rowtype; m jp_private.village_ox_matches%rowtype; otherid uuid; rn integer; mine integer; theirs integer; q jp_private.village_ox_questions%rowtype; review jsonb; elapsed double precision; remaining integer; chosen boolean;
begin
 if me is null or p_session is null or p_duel is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or not exists(select 1 from jp_private.chat_member(me)) or jp_private.village_restricted(me,'access') or not exists(select 1 from jp_private.village_social_presence s where s.user_id=me and s.session_id=p_session and s.seen_at>=clock_timestamp()-interval '35 seconds') then raise exception 'denied' using errcode='42501'; end if;
 if p_action is null or p_action not in ('ready','state','answer') then raise exception 'invalid action' using errcode='22023'; end if;
 select * into d from jp_private.village_duels where id=p_duel and me in(sender,recipient) and game='ox' and state='accepted' for update;
 if d.id is null then raise exception 'unavailable' using errcode='42501'; end if;
 otherid:=case when d.sender=me then d.recipient else d.sender end;
 if not exists(select 1 from jp_private.chat_member(otherid)) or jp_private.village_restricted(otherid,'access') or exists(select 1 from jp_private.village_interaction_blocks where (blocker=me and blocked=otherid) or (blocker=otherid and blocked=me)) then raise exception 'unavailable' using errcode='42501'; end if;
 ts:=clock_timestamp();
 if d.updated_at<ts-interval '10 minutes' then raise exception 'expired' using errcode='22023'; end if;
 if p_action='ready' then
  if not exists(select 1 from jp_private.village_social_presence where user_id=otherid and seen_at>=ts-interval '35 seconds') then raise exception 'other offline' using errcode='22023'; end if;
  insert into jp_private.village_ox_matches(duel_id,question_ids) values(d.id,array(select id from jp_private.village_ox_questions order by random() limit 5)) on conflict do nothing;
  update jp_private.village_ox_matches set sender_ready=sender_ready or d.sender=me,recipient_ready=recipient_ready or d.recipient=me where duel_id=d.id;
  update jp_private.village_ox_matches set starts_at=ts+interval '5 seconds' where duel_id=d.id and sender_ready and recipient_ready and starts_at is null;
 end if;
 select * into m from jp_private.village_ox_matches where duel_id=d.id;
 if m.starts_at is null then
  if p_action='answer' then raise exception 'not started' using errcode='22023';end if;
  return jsonb_build_object('phase','waiting','ready',coalesce(case when d.sender=me then m.sender_ready else m.recipient_ready end,false),'other_ready',coalesce(case when d.sender=me then m.recipient_ready else m.sender_ready end,false));
 end if;
 elapsed:=extract(epoch from (ts-m.starts_at));
 if elapsed<0 then return jsonb_build_object('phase','countdown','remaining',ceil(-elapsed)::integer);end if;
 if elapsed>=100 then
  select count(*) filter(where correct and player=me),count(*) filter(where correct and player=otherid) into mine,theirs from jp_private.village_ox_answers where duel_id=d.id;
  select jsonb_agg(jsonb_build_object('round',z.ord,'question',q1.question,'answer',q1.answer,'explanation',q1.explanation,'source_url',q1.source_url,'mine',a.answer) order by z.ord) into review from unnest(m.question_ids) with ordinality z(id,ord) join jp_private.village_ox_questions q1 on q1.id=z.id left join jp_private.village_ox_answers a on a.duel_id=d.id and a.player=me and a.round_no=z.ord;
  return jsonb_build_object('phase','finished','mine',mine,'theirs',theirs,'result',case when mine>theirs then 'win' when mine<theirs then 'lose' else 'draw' end,'review',review);
 end if;
 rn:=floor(elapsed/20)::integer+1;remaining:=ceil(rn*20-elapsed)::integer;
 select * into q from jp_private.village_ox_questions where id=m.question_ids[rn];
 if p_action='answer' then
  if p_round is distinct from rn or p_answer is null then raise exception 'round expired' using errcode='22023'; end if;
  insert into jp_private.village_ox_answers(duel_id,player,round_no,answer,correct) values(d.id,me,rn,p_answer,p_answer=q.answer) on conflict do nothing;
 end if;
 select a.answer into chosen from jp_private.village_ox_answers a where a.duel_id=d.id and a.player=me and a.round_no=rn;
 return jsonb_build_object('phase','playing','round',rn,'remaining',remaining,'question',q.question,'chosen',chosen);
end; $$;
revoke all on function jp_private.village_ox(text,uuid,uuid,integer,boolean) from public,anon,authenticated;
grant execute on function jp_private.village_ox(text,uuid,uuid,integer,boolean) to authenticated;
create function public.jp_village_ox(p_action text,p_session uuid,p_duel uuid,p_round integer default null,p_answer boolean default null)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_ox(p_action,p_session,p_duel,p_round,p_answer) $$;
revoke all on function public.jp_village_ox(text,uuid,uuid,integer,boolean) from public,anon,authenticated;
grant execute on function public.jp_village_ox(text,uuid,uuid,integer,boolean) to authenticated;
