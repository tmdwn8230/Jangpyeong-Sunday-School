create function jp_private.village_priest_daily_complete(p_a uuid,p_b uuid)
returns boolean language sql stable security invoker set search_path='' as $$
with pair as (
 select case when m.user_id=p_a then p_b else p_a end challenger
 from public.jp_memberships m
 where m.user_id in(p_a,p_b) and m.active and m.role='teacher' and m.teacher_slot='priest'
), finishes as (
 select d.id,case when d.game='ox' then o.starts_at+interval '100 seconds'
 when d.game='memory' and x.completed_at is not null and y.completed_at is not null then least(m.starts_at+interval '90 seconds',greatest(x.completed_at,y.completed_at))
 when d.game='memory' then m.starts_at+interval '90 seconds' end finished_at
 from jp_private.village_duels d
 left join jp_private.village_ox_matches o on o.duel_id=d.id
 left join jp_private.village_memory_matches m on m.duel_id=d.id
 left join jp_private.village_memory_players x on x.duel_id=d.id and x.player=d.sender
 left join jp_private.village_memory_players y on y.duel_id=d.id and y.player=d.recipient
 where d.state='accepted' and ((d.sender=p_a and d.recipient=p_b) or (d.sender=p_b and d.recipient=p_a))
)
select exists(select 1 from finishes f cross join pair p where f.finished_at<=now() and (f.finished_at at time zone 'Asia/Seoul')::date=(now() at time zone 'Asia/Seoul')::date and jp_private.village_prize_winner(f.id)=p.challenger)
$$;
revoke all on function jp_private.village_priest_daily_complete(uuid,uuid) from public,anon,authenticated;

CREATE OR REPLACE FUNCTION jp_private.village_duel(p_action text, p_session uuid, p_target uuid DEFAULT NULL::uuid, p_id uuid DEFAULT NULL::uuid, p_game text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); ts timestamptz:=clock_timestamp(); otherid uuid; d jp_private.village_duels%rowtype; rows jsonb;
begin
 if jp_private.village_restricted(me,'access') then raise exception 'village restricted' using errcode='42501'; end if;
 if me is null or p_session is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or not exists(select 1 from public.jp_memberships where user_id=me and active and role in ('student','teacher','guardian')) or not exists(select 1 from jp_private.village_social_presence where user_id=me and session_id=p_session and seen_at>=ts-interval '35 seconds') then raise exception 'denied' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtextextended(me::text,106));
 if p_action in ('invite','rematch') then
  if p_action='rematch' then
   select * into d from jp_private.village_duels where id=p_id and me in(sender,recipient) and state='accepted';
   if d.id is null or not jp_private.village_duel_finished(d.id) then raise exception 'match not finished' using errcode='22023';end if;
   p_game:=d.game;otherid:=case when d.sender=me then d.recipient else d.sender end;
   if not exists(select 1 from jp_private.village_social_presence s where s.user_id=otherid and s.seen_at>=ts-interval '35 seconds') or not exists(select 1 from jp_private.chat_member(otherid)) then raise exception 'unavailable' using errcode='42501';end if;
  else
  if p_game is null or p_game not in ('bible-puzzle','memory','ox','rhythm') then raise exception 'invalid game' using errcode='22023'; end if;
  select s.user_id into otherid from jp_private.village_social_presence s join public.jp_memberships m on m.user_id=s.user_id and m.active and m.role in ('student','teacher','guardian') where s.contact_id=p_target and s.user_id<>me and s.seen_at>=ts-interval '35 seconds';
  end if;
  if otherid is null or jp_private.village_restricted(otherid,'access') or exists(select 1 from jp_private.village_interaction_blocks where (blocker=me and blocked=otherid) or (blocker=otherid and blocked=me)) then raise exception 'unavailable' using errcode='42501'; end if;
  if (select count(*) from jp_private.village_duels where sender=me and created_at>=ts-interval '1 minute')>=5 then raise exception 'rate limit' using errcode='54000'; end if;
  perform pg_advisory_xact_lock(hashtextextended(least(me,otherid)::text||greatest(me,otherid)::text,109));
  if jp_private.village_priest_daily_complete(me,otherid) then raise exception 'priest daily win complete' using errcode='P0001';end if;
  if exists(select 1 from jp_private.village_duels v where ((v.sender=me and v.recipient=otherid) or (v.sender=otherid and v.recipient=me)) and ((v.state='pending' and v.created_at>=ts-interval '2 minutes') or (v.state='accepted' and v.updated_at>=ts-interval '10 minutes' and not jp_private.village_duel_finished(v.id)))) then raise exception 'active invitation or match' using errcode='55000';end if;
  insert into jp_private.village_duels(sender,recipient,game) values(me,otherid,p_game);
 elsif p_action in ('accept','decline','cancel') then
  select * into d from jp_private.village_duels where id=p_id and me in (sender,recipient) for update;
  if d.id is null then raise exception 'not participant' using errcode='42501'; end if;
  otherid:=case when d.sender=me then d.recipient else d.sender end;
  if p_action='cancel' then
   if jp_private.village_duel_finished(d.id) then raise exception 'finished match' using errcode='22023';end if;
   update jp_private.village_duels set state='cancelled',updated_at=ts where id=d.id and state in ('pending','accepted');
  else
   if d.recipient<>me or d.state<>'pending' or d.created_at<ts-interval '2 minutes' then raise exception 'expired' using errcode='22023'; end if;
   if p_action='accept' and (not exists(select 1 from jp_private.village_social_presence s join public.jp_memberships m on m.user_id=s.user_id and m.active where s.user_id=otherid and s.seen_at>=ts-interval '35 seconds') or exists(select 1 from jp_private.village_interaction_blocks where (blocker=me and blocked=otherid) or (blocker=otherid and blocked=me))) then raise exception 'unavailable' using errcode='42501'; end if;
   if p_action='accept' and jp_private.village_priest_daily_complete(me,otherid) then raise exception 'priest daily win complete' using errcode='P0001';end if;
   update jp_private.village_duels set state=case when p_action='accept' then 'accepted' else 'declined' end,updated_at=ts where id=d.id and state='pending';
  end if;
 elsif p_action is distinct from 'state' then raise exception 'invalid action' using errcode='22023';
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',v.id,'label',coalesce(s.label,'친구'),'incoming',v.recipient=me,'game',v.game,'state',v.state,'finished',jp_private.village_duel_finished(v.id),'daily_complete',jp_private.village_priest_daily_complete(me,m.user_id)) order by v.updated_at desc),'[]'::jsonb) into rows from (select * from jp_private.village_duels where me in (sender,recipient) and ((state='pending' and created_at>=ts-interval '2 minutes') or (state='accepted' and updated_at>=ts-interval '10 minutes')) order by updated_at desc limit 40) v join public.jp_memberships m on m.user_id=case when v.sender=me then v.recipient else v.sender end and m.active left join jp_private.village_social_presence s on s.user_id=m.user_id where not exists(select 1 from jp_private.village_interaction_blocks b where (b.blocker=me and b.blocked=m.user_id) or (b.blocker=m.user_id and b.blocked=me));
 return jsonb_build_object('duels',rows);
end; $function$;
CREATE OR REPLACE FUNCTION jp_private.village_memory(p_action text, p_session uuid, p_duel uuid, p_card integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); ts timestamptz; d jp_private.village_duels%rowtype; m jp_private.village_memory_matches%rowtype; mine jp_private.village_memory_players%rowtype; theirs jp_private.village_memory_players%rowtype; otherid uuid; mypairs integer; theirpairs integer; result text; deadline timestamptz;
begin
 if me is null or p_session is null or p_duel is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or not exists(select 1 from jp_private.chat_member(me)) or jp_private.village_restricted(me,'access') or not exists(select 1 from jp_private.village_social_presence s where s.user_id=me and s.session_id=p_session and s.seen_at>=clock_timestamp()-interval '35 seconds') then raise exception 'denied' using errcode='42501';end if;
 if p_action is null or p_action not in ('ready','state','flip') then raise exception 'invalid action' using errcode='22023';end if;
 select * into d from jp_private.village_duels where id=p_duel and me in(sender,recipient) and game='memory' and state='accepted' for update;
 if d.id is null then raise exception 'unavailable' using errcode='42501';end if;
 otherid:=case when d.sender=me then d.recipient else d.sender end;
 if not exists(select 1 from jp_private.chat_member(otherid)) or jp_private.village_restricted(otherid,'access') or exists(select 1 from jp_private.village_interaction_blocks where (blocker=me and blocked=otherid) or (blocker=otherid and blocked=me)) then raise exception 'unavailable' using errcode='42501';end if;
 ts:=clock_timestamp();if d.updated_at<ts-interval '10 minutes' then raise exception 'expired' using errcode='22023';end if;
 if p_action='ready' then
  if not jp_private.village_duel_finished(d.id) and jp_private.village_priest_daily_complete(me,otherid) then raise exception 'priest daily win complete' using errcode='P0001';end if;
  if not exists(select 1 from jp_private.village_social_presence where user_id=otherid and seen_at>=ts-interval '35 seconds') then raise exception 'other offline' using errcode='22023';end if;
  insert into jp_private.village_memory_matches(duel_id,board) values(d.id,array(select x from generate_series(1,6) x cross join generate_series(1,2) y order by random())) on conflict do nothing;
  insert into jp_private.village_memory_players(duel_id,player) values(d.id,d.sender),(d.id,d.recipient) on conflict do nothing;
  update jp_private.village_memory_matches set sender_ready=sender_ready or d.sender=me,recipient_ready=recipient_ready or d.recipient=me where duel_id=d.id;
  update jp_private.village_memory_matches set starts_at=ts+interval '5 seconds' where duel_id=d.id and sender_ready and recipient_ready and starts_at is null;
 end if;
 select * into m from jp_private.village_memory_matches where duel_id=d.id;
 if m.starts_at is null then return jsonb_build_object('phase','waiting','ready',coalesce(case when d.sender=me then m.sender_ready else m.recipient_ready end,false),'other_ready',coalesce(case when d.sender=me then m.recipient_ready else m.sender_ready end,false));end if;
 if ts<m.starts_at then return jsonb_build_object('phase','countdown','remaining',ceil(extract(epoch from m.starts_at-ts))::integer);end if;
 deadline:=m.starts_at+interval '90 seconds';
 select * into mine from jp_private.village_memory_players where duel_id=d.id and player=me;
 select * into theirs from jp_private.village_memory_players where duel_id=d.id and player=otherid;
 if mine.reveal_until is not null and mine.reveal_until<=ts then
  update jp_private.village_memory_players set first_pick=null,second_pick=null,reveal_until=null where duel_id=d.id and player=me returning * into mine;
 end if;
 if p_action='flip' and ts<deadline and mine.completed_at is null then
  if p_card is null or p_card not between 1 and 12 then raise exception 'invalid card' using errcode='22023';end if;
  if p_card=any(mine.matched) or p_card=mine.first_pick or mine.reveal_until is not null then raise exception 'card unavailable' using errcode='22023';end if;
  if mine.first_pick is null then
   update jp_private.village_memory_players set first_pick=p_card where duel_id=d.id and player=me returning * into mine;
  elsif m.board[mine.first_pick]=m.board[p_card] then
   update jp_private.village_memory_players set matched=matched||array[mine.first_pick,p_card],first_pick=null,second_pick=null,reveal_until=null,attempts=attempts+1,completed_at=case when cardinality(matched)=10 then ts else null end where duel_id=d.id and player=me returning * into mine;
  else
   update jp_private.village_memory_players set second_pick=p_card,reveal_until=ts+interval '1.5 seconds',attempts=attempts+1 where duel_id=d.id and player=me returning * into mine;
  end if;
 end if;
 mypairs:=cardinality(mine.matched)/2;theirpairs:=cardinality(theirs.matched)/2;
 if ts>=deadline or (mine.completed_at is not null and theirs.completed_at is not null) then
  result:=case when mypairs>theirpairs then 'win' when mypairs<theirpairs then 'lose' when mypairs=6 and mine.completed_at<theirs.completed_at then 'win' when mypairs=6 and mine.completed_at>theirs.completed_at then 'lose' else 'draw' end;
  return jsonb_build_object('phase','finished','daily_complete',jp_private.village_priest_daily_complete(me,otherid),'mine',mypairs,'theirs',theirpairs,'attempts',mine.attempts,'result',result);
 end if;
 return jsonb_build_object('phase','playing','remaining',ceil(extract(epoch from deadline-ts))::integer,'mine',mypairs,'theirs',theirpairs,'attempts',mine.attempts,'completed',mine.completed_at is not null,'locked',mine.reveal_until is not null,'cards',jp_private.village_memory_visible(m.board,mine.matched,mine.first_pick,mine.second_pick));
end; $function$;
CREATE OR REPLACE FUNCTION jp_private.village_ox(p_action text, p_session uuid, p_duel uuid, p_round integer DEFAULT NULL::integer, p_answer boolean DEFAULT NULL::boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  if not jp_private.village_duel_finished(d.id) and jp_private.village_priest_daily_complete(me,otherid) then raise exception 'priest daily win complete' using errcode='P0001';end if;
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
  return jsonb_build_object('phase','finished','daily_complete',jp_private.village_priest_daily_complete(me,otherid),'mine',mine,'theirs',theirs,'result',case when mine>theirs then 'win' when mine<theirs then 'lose' else 'draw' end,'review',review);
 end if;
 rn:=floor(elapsed/20)::integer+1;remaining:=ceil(rn*20-elapsed)::integer;
 select * into q from jp_private.village_ox_questions where id=m.question_ids[rn];
 if p_action='answer' then
  if p_round is distinct from rn or p_answer is null then raise exception 'round expired' using errcode='22023'; end if;
  insert into jp_private.village_ox_answers(duel_id,player,round_no,answer,correct) values(d.id,me,rn,p_answer,p_answer=q.answer) on conflict do nothing;
 end if;
 select a.answer into chosen from jp_private.village_ox_answers a where a.duel_id=d.id and a.player=me and a.round_no=rn;
 return jsonb_build_object('phase','playing','round',rn,'remaining',remaining,'question',q.question,'chosen',chosen);
end; $function$;
