create function jp_private.village_duel_online(p_user uuid) returns boolean language sql stable security invoker set search_path='' as $$
select exists(select 1 from jp_private.village_social_presence s where s.user_id=p_user and s.seen_at>=clock_timestamp()-interval '35 seconds')
and exists(select 1 from jp_private.chat_member(p_user))
and not jp_private.village_restricted(p_user,'access')
$$;
revoke all on function jp_private.village_duel_online(uuid) from public,anon,authenticated;
CREATE OR REPLACE FUNCTION jp_private.village_duel(p_action text, p_session uuid, p_target uuid DEFAULT NULL::uuid, p_id uuid DEFAULT NULL::uuid, p_game text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); ts timestamptz:=clock_timestamp(); otherid uuid; d jp_private.village_duels%rowtype; rows jsonb;
begin
 if jp_private.village_restricted(me,'access') then raise exception 'village restricted' using errcode='42501'; end if;
 if me is null or p_session is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or not exists(select 1 from jp_private.chat_member(me)) or not exists(select 1 from jp_private.village_social_presence where user_id=me and session_id=p_session and seen_at>=ts-interval '35 seconds') then raise exception 'denied' using errcode='42501'; end if;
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
  if otherid is null then raise exception 'opponent offline' using errcode='P0001';end if;
  if jp_private.village_restricted(otherid,'access') or exists(select 1 from jp_private.village_interaction_blocks where (blocker=me and blocked=otherid) or (blocker=otherid and blocked=me)) then raise exception 'unavailable' using errcode='42501'; end if;
  if (select count(*) from jp_private.village_duels where sender=me and created_at>=ts-interval '1 minute')>=5 then raise exception 'rate limit' using errcode='54000'; end if;
  perform pg_advisory_xact_lock(hashtextextended(least(me,otherid)::text||greatest(me,otherid)::text,109));
  if not jp_private.village_duel_online(otherid) then raise exception 'opponent offline' using errcode='P0001';end if;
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
   if p_action='accept' and not jp_private.village_duel_online(otherid) then raise exception 'opponent offline' using errcode='P0001';end if;
   if p_action='accept' and d.game='rhythm' then raise exception 'rhythm coming soon' using errcode='P0001';end if;
   if p_action='accept' and jp_private.village_priest_daily_complete(me,otherid) then raise exception 'priest daily win complete' using errcode='P0001';end if;
   update jp_private.village_duels set state=case when p_action='accept' then 'accepted' else 'declined' end,updated_at=ts where id=d.id and state='pending';
  end if;
 elsif p_action is distinct from 'state' then raise exception 'invalid action' using errcode='22023';
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',v.id,'label',coalesce(s.label,'친구'),'incoming',v.recipient=me,'online',jp_private.village_duel_online(m.user_id),'game',v.game,'state',v.state,'finished',jp_private.village_duel_finished(v.id),'daily_complete',jp_private.village_priest_daily_complete(me,m.user_id)) order by v.updated_at desc),'[]'::jsonb) into rows from (select * from jp_private.village_duels where me in (sender,recipient) and ((state='pending' and created_at>=ts-interval '2 minutes') or (state='accepted' and updated_at>=ts-interval '10 minutes')) order by updated_at desc limit 40) v join public.jp_memberships m on m.user_id=case when v.sender=me then v.recipient else v.sender end and m.active left join jp_private.village_social_presence s on s.user_id=m.user_id where not exists(select 1 from jp_private.village_interaction_blocks b where (b.blocker=me and b.blocked=m.user_id) or (b.blocker=m.user_id and b.blocked=me));
 return jsonb_build_object('duels',rows);
end; $function$;
CREATE OR REPLACE FUNCTION jp_private.village_interact(p_action text, p_session uuid, p_target uuid DEFAULT NULL::uuid, p_id uuid DEFAULT NULL::uuid, p_body text DEFAULT NULL::text, p_public boolean DEFAULT NULL::boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); ts timestamptz:=clock_timestamp(); myrole text; otherrole text; otherid uuid; thread jp_private.village_whisper_threads%rowtype; msgrow jp_private.village_whispers%rowtype; msg text; contacts jsonb; threads jsonb; messages jsonb:='[]'; reports jsonb:='[]'; visit jsonb:=null;
begin
 if jp_private.village_restricted(me,'access') then raise exception 'village restricted' using errcode='42501'; end if; if p_action in ('send','invite','accept') and jp_private.village_restricted(me,'chat') then raise exception 'chat restricted' using errcode='42501'; end if;
 if me is null or p_session is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501'; end if;
 select role into myrole from public.jp_memberships where user_id=me and active and role in ('student','teacher','guardian');
 if myrole is null or not exists(select 1 from jp_private.village_social_presence where user_id=me and session_id=p_session and seen_at>=ts-interval '35 seconds') then raise exception 'not in village' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtextextended(me::text,105));
 if p_action='privacy' then
  if p_public is null then raise exception 'invalid setting' using errcode='22023'; end if;
  insert into jp_private.village_room_privacy values(me,p_public) on conflict(user_id) do update set is_public=excluded.is_public;
 elsif p_action in ('invite','visit','block','unblock') then
  select s.user_id,m.role into otherid,otherrole from jp_private.village_social_presence s join public.jp_memberships m on m.user_id=s.user_id and m.active and m.role in ('student','teacher','guardian') left join jp_private.village_presence v on v.user_id=s.user_id and v.seen_at>=ts-interval '12 seconds' where (s.contact_id=p_target or v.player_id=p_target) and s.seen_at>=ts-interval '35 seconds' and s.user_id<>me;
  if otherid is null then raise exception 'friend unavailable' using errcode='22023'; end if;
  if p_action='block' then
   insert into jp_private.village_interaction_blocks values(me,otherid) on conflict do nothing;
   update jp_private.village_whisper_threads set state='declined',updated_at=ts where ((sender=me and recipient=otherid) or (sender=otherid and recipient=me)) and state<>'declined';
  elsif p_action='unblock' then delete from jp_private.village_interaction_blocks where blocker=me and blocked=otherid;
  else
   if (myrole='guardian' and otherrole='student') or (myrole='student' and otherrole='guardian') or exists(select 1 from jp_private.village_interaction_blocks where (blocker=me and blocked=otherid) or (blocker=otherid and blocked=me)) then raise exception 'interaction unavailable' using errcode='42501'; end if;
   if p_action='visit' then
    if not exists(select 1 from jp_private.village_room_privacy where user_id=otherid and is_public) then raise exception 'private room' using errcode='42501'; end if;
    select jsonb_build_object('label',label,'allowed',true) into visit from jp_private.village_social_presence where user_id=otherid;
   else
    if (select count(*) from jp_private.village_whisper_threads where sender=me and created_at>ts-interval '1 minute')>=5 then raise exception 'rate limit' using errcode='54000'; end if;
    if not exists(select 1 from jp_private.village_whisper_threads where ((sender=me and recipient=otherid) or (sender=otherid and recipient=me)) and ((state='pending' and created_at>ts-interval '5 minutes') or (state='accepted' and updated_at>ts-interval '30 minutes'))) then
     insert into jp_private.village_whisper_threads(sender,recipient) values(me,otherid);
    end if;
   end if;
  end if;
 elsif p_action in ('accept','decline','read','send','report') then
  if p_action='report' then
   select * into msgrow from jp_private.village_whispers where id=p_id and author<>me and created_at>=ts-interval '1 day';
   if msgrow.id is null then raise exception 'unavailable' using errcode='22023'; end if;
   select * into thread from jp_private.village_whisper_threads where id=msgrow.thread_id and me in (sender,recipient);
  else select * into thread from jp_private.village_whisper_threads where id=p_id and me in (sender,recipient);
  end if;
  if thread.id is null then raise exception 'not participant' using errcode='42501'; end if;
  otherid:=case when thread.sender=me then thread.recipient else thread.sender end;
  if p_action='report' then
   if (select count(*) from jp_private.village_whisper_reports where reporter=me and created_at>ts-interval '1 minute')>=5 then raise exception 'rate limit' using errcode='54000'; end if;
   insert into jp_private.village_whisper_reports(message_id,reporter) values(msgrow.id,me) on conflict do nothing;
   perform jp_private.village_chat_evidence(me,msgrow.author,'whisper',msgrow.id::text,coalesce((select scene from jp_private.village_social_presence where user_id=me),'other'),
    (select coalesce(jsonb_agg(jsonb_build_object('body',case when e.author=msgrow.author then e.body else '[다른 참여자의 메시지 비공개]' end,'time',e.created_at,'reported',e.id=msgrow.id,'author',case when e.author=msgrow.author then '신고 대상 학생' else '다른 참여자' end) order by e.created_at,e.id),'[]'::jsonb) from
    (select * from (select id,author,body,created_at from jp_private.village_whispers where thread_id=msgrow.thread_id and (created_at,id)<(msgrow.created_at,msgrow.id) and created_at>=msgrow.created_at-interval '5 minutes' order by created_at desc,id desc limit 5) b
     union all select msgrow.id,msgrow.author,msgrow.body,msgrow.created_at
     union all select * from (select id,author,body,created_at from jp_private.village_whispers where thread_id=msgrow.thread_id and (created_at,id)>(msgrow.created_at,msgrow.id) and created_at<=msgrow.created_at+interval '5 minutes' order by created_at,id limit 5) a) e));
  else
   select role into otherrole from public.jp_memberships where user_id=otherid and active;
   if otherrole is null or (myrole='guardian' and otherrole='student') or (myrole='student' and otherrole='guardian') or exists(select 1 from jp_private.village_interaction_blocks where (blocker=me and blocked=otherid) or (blocker=otherid and blocked=me)) then raise exception 'interaction unavailable' using errcode='42501'; end if;
   if p_action in ('accept','decline') then
    if thread.recipient<>me or thread.state<>'pending' or thread.created_at<ts-interval '5 minutes' then raise exception 'request expired' using errcode='22023'; end if;
    update jp_private.village_whisper_threads set state=case when p_action='accept' then 'accepted' else 'declined' end,updated_at=ts where id=thread.id and state='pending';
   else
    if thread.state<>'accepted' or thread.updated_at<ts-interval '30 minutes' then raise exception 'request required' using errcode='42501'; end if;
    if p_action='send' then
     msg:=btrim(coalesce(p_body,''));
     if char_length(msg) not between 1 and 200 or msg ~ '[[:cntrl:]]' or msg ~* '(https?://|www[.]|[[:alnum:]._%+-]+@[[:alnum:].-]+[.][[:alpha:]]{2,}|[0-9][0-9 ()-]{7,}[0-9]|씨발|시발|ㅅㅂ|개새끼|병신|ㅂㅅ|좆|꺼져)' then raise exception 'blocked message' using errcode='22023'; end if;
     if exists(select 1 from jp_private.village_whispers where author=me and created_at>ts-interval '2 seconds') or (select count(*) from jp_private.village_whispers where author=me and created_at>ts-interval '1 minute')>=15 then raise exception 'rate limit' using errcode='54000'; end if;
     insert into jp_private.village_whispers(thread_id,author,body) values(thread.id,me,msg);
     update jp_private.village_whisper_threads set updated_at=ts where id=thread.id;
    end if;
    select coalesce(jsonb_agg(jsonb_build_object('id',w.id,'body',w.body,'self',w.author=me) order by w.created_at),'[]'::jsonb) into messages from (select * from jp_private.village_whispers where thread_id=thread.id and not hidden and created_at>=ts-interval '1 day' order by created_at desc limit 60) w;
   end if;
  end if;
 elsif p_action in ('moderate','hide') then
  if myrole<>'teacher' then raise exception 'denied' using errcode='42501'; end if;
  if p_action='hide' then update jp_private.village_whispers w set hidden=true where w.id=p_id and exists(select 1 from jp_private.village_whisper_reports r where r.message_id=w.id); end if;
  select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'body',r.body,'count',r.n) order by r.created_at desc),'[]'::jsonb) into reports from (select w.id,w.body,w.created_at,count(*) n from jp_private.village_whispers w join jp_private.village_whisper_reports r on r.message_id=w.id where not w.hidden and w.created_at>=ts-interval '1 day' group by w.id order by w.created_at desc limit 50) r;
 elsif p_action is distinct from 'state' then raise exception 'invalid action' using errcode='22023';
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',s.contact_id,'peer',v.player_id,'label',s.label,'scene',s.scene,'public',coalesce(r.is_public,false),'room_allowed',jp_private.village_room_allowed(me,s.user_id),'duel_available',jp_private.village_duel_online(s.user_id) and not exists(select 1 from jp_private.village_interaction_blocks b where (b.blocker=me and b.blocked=s.user_id) or (b.blocker=s.user_id and b.blocked=me)),'blocked',exists(select 1 from jp_private.village_interaction_blocks b where b.blocker=me and b.blocked=s.user_id),'allowed',not ((myrole='guardian' and m.role='student') or (myrole='student' and m.role='guardian'))) order by s.label),'[]'::jsonb) into contacts
 from (select * from jp_private.village_social_presence where user_id<>me and seen_at>=ts-interval '35 seconds' order by seen_at desc limit 200) s join public.jp_memberships m on m.user_id=s.user_id and m.active and m.role in ('student','teacher','guardian') left join jp_private.village_room_privacy r on r.user_id=s.user_id left join jp_private.village_presence v on v.user_id=s.user_id and v.seen_at>=ts-interval '12 seconds';
 select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'label',coalesce(s.label,'친구'),'incoming',t.recipient=me,'state',t.state) order by t.updated_at desc),'[]'::jsonb) into threads from (select * from jp_private.village_whisper_threads where me in (sender,recipient) and ((state='pending' and created_at>=ts-interval '5 minutes') or (state='accepted' and updated_at>=ts-interval '30 minutes')) order by updated_at desc limit 40) t left join jp_private.village_social_presence s on s.user_id=case when t.sender=me then t.recipient else t.sender end join public.jp_memberships m on m.user_id=case when t.sender=me then t.recipient else t.sender end and m.active;
 return jsonb_build_object('contacts',contacts,'threads',threads,'messages',messages,'reports',reports,'visit',visit,'public',coalesce((select is_public from jp_private.village_room_privacy where user_id=me),false));
end; $function$;
