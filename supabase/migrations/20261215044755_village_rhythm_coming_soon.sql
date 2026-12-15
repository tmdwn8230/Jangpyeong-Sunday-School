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
  if p_game='rhythm' then raise exception 'rhythm coming soon' using errcode='P0001';end if;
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
   if p_action='accept' and d.game='rhythm' then raise exception 'rhythm coming soon' using errcode='P0001';end if;
   if p_action='accept' and jp_private.village_priest_daily_complete(me,otherid) then raise exception 'priest daily win complete' using errcode='P0001';end if;
   update jp_private.village_duels set state=case when p_action='accept' then 'accepted' else 'declined' end,updated_at=ts where id=d.id and state='pending';
  end if;
 elsif p_action is distinct from 'state' then raise exception 'invalid action' using errcode='22023';
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',v.id,'label',coalesce(s.label,'친구'),'incoming',v.recipient=me,'game',v.game,'state',v.state,'finished',jp_private.village_duel_finished(v.id),'daily_complete',jp_private.village_priest_daily_complete(me,m.user_id)) order by v.updated_at desc),'[]'::jsonb) into rows from (select * from jp_private.village_duels where me in (sender,recipient) and ((state='pending' and created_at>=ts-interval '2 minutes') or (state='accepted' and updated_at>=ts-interval '10 minutes')) order by updated_at desc limit 40) v join public.jp_memberships m on m.user_id=case when v.sender=me then v.recipient else v.sender end and m.active left join jp_private.village_social_presence s on s.user_id=m.user_id where not exists(select 1 from jp_private.village_interaction_blocks b where (b.blocker=me and b.blocked=m.user_id) or (b.blocker=m.user_id and b.blocked=me));
 return jsonb_build_object('duels',rows);
end; $function$;
CREATE OR REPLACE FUNCTION jp_private.village_rhythm(p_action text, p_session uuid, p_duel uuid, p_beat integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); d jp_private.village_duels%rowtype;m jp_private.village_rhythm_matches%rowtype; otherid uuid; ts timestamptz; elapsed double precision; mine integer; theirs integer; beatno integer; hit integer; tapped integer[];
begin
 if me is null or p_session is null or p_duel is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or not exists(select 1 from jp_private.chat_member(me)) or jp_private.village_restricted(me,'access') or not exists(select 1 from jp_private.village_social_presence s where s.user_id=me and s.session_id=p_session and s.seen_at>=clock_timestamp()-interval '35 seconds') then raise exception 'denied' using errcode='42501';end if;
 raise exception 'rhythm coming soon' using errcode='P0001';
 if p_action is null or p_action not in ('ready','state','tap') then raise exception 'invalid action' using errcode='22023';end if;
 select * into d from jp_private.village_duels where id=p_duel and me in(sender,recipient) and game='rhythm' and state='accepted' for update;
 if d.id is null then raise exception 'unavailable' using errcode='42501';end if;
 otherid:=case when d.sender=me then d.recipient else d.sender end;
 if not exists(select 1 from jp_private.chat_member(otherid)) or jp_private.village_restricted(otherid,'access') or exists(select 1 from jp_private.village_interaction_blocks where (blocker=me and blocked=otherid) or (blocker=otherid and blocked=me)) then raise exception 'unavailable' using errcode='42501';end if;
 ts:=clock_timestamp();
 if d.updated_at<ts-interval '10 minutes' then raise exception 'expired' using errcode='22023';end if;
 if p_action='ready' then
 if not jp_private.village_duel_finished(d.id) and jp_private.village_priest_daily_complete(me,otherid) then raise exception 'priest daily win complete' using errcode='P0001';end if;
 if not exists(select 1 from jp_private.village_social_presence where user_id=otherid and seen_at>=ts-interval '35 seconds') then raise exception 'other offline' using errcode='22023';end if;
 insert into jp_private.village_rhythm_matches(duel_id,beats) values(d.id,array(select case when i%4=1 then true else random()>.35 end from generate_series(1,32) i)) on conflict do nothing;
 update jp_private.village_rhythm_matches set sender_ready=sender_ready or d.sender=me,recipient_ready=recipient_ready or d.recipient=me where duel_id=d.id;
 update jp_private.village_rhythm_matches set starts_at=ts+interval '5 seconds' where duel_id=d.id and sender_ready and recipient_ready and starts_at is null;
 end if;
 select * into m from jp_private.village_rhythm_matches where duel_id=d.id;
 if m.starts_at is null then return jsonb_build_object('phase','waiting','ready',coalesce(case when d.sender=me then m.sender_ready else m.recipient_ready end,false),'other_ready',coalesce(case when d.sender=me then m.recipient_ready else m.sender_ready end,false));end if;
 elapsed:=extract(epoch from (ts-m.starts_at));
 if elapsed>=0 and elapsed<32 and p_action='tap' then
 beatno:=floor(elapsed)::integer+1;
 if p_beat is distinct from beatno then raise exception 'beat expired' using errcode='22023';end if;
 hit:=case when not m.beats[beatno] then -1 when abs(elapsed-(beatno-0.5))<=0.38 then 1 else 0 end;
 insert into jp_private.village_rhythm_taps(duel_id,player,beat,points) values(d.id,me,beatno,hit) on conflict do nothing;
 end if;
 select coalesce(sum(points) filter(where player=me),0),coalesce(sum(points) filter(where player=otherid),0),coalesce(array_agg(beat) filter(where player=me),'{}'::integer[]) into mine,theirs,tapped from jp_private.village_rhythm_taps where duel_id=d.id;
 if elapsed>=32 then return jsonb_build_object('phase','finished','mine',mine,'theirs',theirs,'result',case when mine>theirs then 'win' when mine<theirs then 'lose' else 'draw' end,'daily_complete',jp_private.village_priest_daily_complete(me,otherid));end if;
 return jsonb_build_object('phase',case when elapsed<0 then 'countdown' else 'playing' end,'elapsed',elapsed,'beats',m.beats,'mine',mine,'theirs',theirs,'tapped',tapped);
end; $function$;
