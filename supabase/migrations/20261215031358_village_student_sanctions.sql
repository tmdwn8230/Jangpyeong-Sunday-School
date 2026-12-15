create table jp_private.village_sanctions (
 id uuid primary key default gen_random_uuid(),
 report_id uuid not null references jp_private.village_student_reports(id) on delete restrict,
 student_user uuid not null references auth.users(id) on delete cascade,
 issued_by uuid references auth.users(id) on delete set null,
 kind text not null check(kind in ('warning','chat','access')),
 false_report boolean not null default false,
 reason text not null check(char_length(reason) between 5 and 1000),
 created_at timestamptz not null default now(),
 ends_at timestamptz,
 revoked_at timestamptz,
 revoked_by uuid references auth.users(id) on delete set null,
 check((kind='warning' and ends_at is null) or (kind<>'warning' and ends_at is not null)),
 check(not false_report or kind='access')
);
alter table jp_private.village_sanctions enable row level security;
revoke all on jp_private.village_sanctions from public,anon,authenticated;
create index village_sanctions_student_idx on jp_private.village_sanctions(student_user,kind,ends_at);
create index village_sanctions_report_idx on jp_private.village_sanctions(report_id);
create function jp_private.village_restricted(p_user uuid,p_kind text) returns boolean language sql stable security invoker set search_path='' as $$
 select exists(select 1 from jp_private.village_sanctions s where s.student_user=p_user and s.kind=p_kind and s.revoked_at is null and s.ends_at>now())
$$;
revoke all on function jp_private.village_restricted(uuid,text) from public,anon,authenticated;
create function jp_private.village_sanction(p_action text,p_report uuid default null,p_kind text default null,p_days integer default null,p_reason text default null,p_id uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); own record; incident jp_private.village_student_reports%rowtype; s jp_private.village_sanctions%rowtype; subject uuid; false_case boolean; kind_value text; finish timestamptz; ts timestamptz:=clock_timestamp(); body text; rows jsonb;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501'; end if;
 select * into own from jp_private.chat_member(me);
 if not found then raise exception 'denied' using errcode='42501'; end if;
 if p_action='status' then
  select coalesce(jsonb_agg(jsonb_build_object('kind',a.kind,'reason',a.reason,'ends_at',a.ends_at) order by a.created_at desc),'[]'::jsonb) into rows from jp_private.village_sanctions a where a.student_user=me and a.revoked_at is null and a.ends_at>ts;
  return jsonb_build_object('access',jp_private.village_restricted(me,'access'),'chat',jp_private.village_restricted(me,'chat'),'restrictions',rows);
 end if;
 if own.role<>'teacher' or own.teacher_slot not in ('A','B','C','D','E','F') or own.class_id is null then raise exception 'denied' using errcode='42501'; end if;
 select * into incident from jp_private.village_student_reports where id=p_report and class_id=own.class_id;
 if incident.id is null then raise exception 'not assigned' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtextextended(incident.id::text,108));
 if p_action='issue' then
  if incident.reviewed_at is null then raise exception 'review first' using errcode='22023'; end if;
  body:=btrim(coalesce(p_reason,'')); if char_length(body) not between 5 and 1000 then raise exception 'invalid reason' using errcode='22023'; end if;
  false_case:=coalesce(p_kind='false-report',false);
  if false_case then subject:=incident.reporter_id;kind_value:='access';if p_days is distinct from 7 then raise exception 'invalid duration' using errcode='22023';end if;
  else subject:=incident.reported_id;kind_value:=p_kind;end if;
  if kind_value is null or kind_value not in ('warning','chat','access') or (kind_value='warning' and p_days is not null) or (kind_value<>'warning' and (p_days is null or p_days not in (1,3,7,14,30))) then raise exception 'invalid sanction' using errcode='22023'; end if;
  if not exists(select 1 from jp_private.chat_member(subject) where role='student') then raise exception 'student unavailable' using errcode='22023'; end if;
  if exists(select 1 from jp_private.village_sanctions where report_id=incident.id and revoked_at is null and (ends_at is null or ends_at>ts) and false_report=false_case and kind=kind_value) then raise exception 'already active' using errcode='22023'; end if;
  finish:=case when kind_value='warning' then null else ts+make_interval(days=>p_days) end;
  insert into jp_private.village_sanctions(report_id,student_user,issued_by,kind,false_report,reason,ends_at) values(incident.id,subject,me,kind_value,false_case,body,finish);
  if kind_value='access' then delete from jp_private.village_presence where user_id=subject;update jp_private.village_social_presence set seen_at=least(seen_at,ts-interval '36 seconds') where user_id=subject;end if;
 elsif p_action='revoke' then
  update jp_private.village_sanctions set revoked_at=ts,revoked_by=me where id=p_id and report_id=incident.id and revoked_at is null;
 elsif p_action is distinct from 'list' then raise exception 'invalid action' using errcode='22023';
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'kind',case when a.false_report then 'false-report' else a.kind end,'reason',a.reason,'created_at',a.created_at,'ends_at',a.ends_at,'revoked_at',a.revoked_at,'active',a.revoked_at is null and (a.ends_at is null or a.ends_at>ts)) order by a.created_at desc),'[]'::jsonb) into rows from jp_private.village_sanctions a where a.report_id=incident.id;
 return jsonb_build_object('sanctions',rows);
end; $$;
revoke all on function jp_private.village_sanction(text,uuid,text,integer,text,uuid) from public,anon,authenticated;
grant execute on function jp_private.village_sanction(text,uuid,text,integer,text,uuid) to authenticated;
create function public.jp_village_sanction(p_action text,p_report uuid default null,p_kind text default null,p_days integer default null,p_reason text default null,p_id uuid default null)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_sanction(p_action,p_report,p_kind,p_days,p_reason,p_id) $$;
revoke all on function public.jp_village_sanction(text,uuid,text,integer,text,uuid) from public,anon,authenticated;
grant execute on function public.jp_village_sanction(text,uuid,text,integer,text,uuid) to authenticated;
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
 if p_action='invite' then
  if p_game is null or p_game not in ('bible-puzzle','memory','ox','rhythm') then raise exception 'invalid game' using errcode='22023'; end if;
  select s.user_id into otherid from jp_private.village_social_presence s join public.jp_memberships m on m.user_id=s.user_id and m.active and m.role in ('student','teacher','guardian') where s.contact_id=p_target and s.user_id<>me and s.seen_at>=ts-interval '35 seconds';
  if otherid is null or exists(select 1 from jp_private.village_interaction_blocks where (blocker=me and blocked=otherid) or (blocker=otherid and blocked=me)) then raise exception 'unavailable' using errcode='42501'; end if;
  if (select count(*) from jp_private.village_duels where sender=me and created_at>=ts-interval '1 minute')>=5 then raise exception 'rate limit' using errcode='54000'; end if;
  if not exists(select 1 from jp_private.village_duels where ((sender=me and recipient=otherid) or (sender=otherid and recipient=me)) and ((state='pending' and created_at>=ts-interval '2 minutes') or (state='accepted' and updated_at>=ts-interval '10 minutes'))) then insert into jp_private.village_duels(sender,recipient,game) values(me,otherid,p_game); end if;
 elsif p_action in ('accept','decline','cancel') then
  select * into d from jp_private.village_duels where id=p_id and me in (sender,recipient);
  if d.id is null then raise exception 'not participant' using errcode='42501'; end if;
  otherid:=case when d.sender=me then d.recipient else d.sender end;
  if p_action='cancel' then
   update jp_private.village_duels set state='cancelled',updated_at=ts where id=d.id and state in ('pending','accepted');
  else
   if d.recipient<>me or d.state<>'pending' or d.created_at<ts-interval '2 minutes' then raise exception 'expired' using errcode='22023'; end if;
   if p_action='accept' and (not exists(select 1 from jp_private.village_social_presence s join public.jp_memberships m on m.user_id=s.user_id and m.active where s.user_id=otherid and s.seen_at>=ts-interval '35 seconds') or exists(select 1 from jp_private.village_interaction_blocks where (blocker=me and blocked=otherid) or (blocker=otherid and blocked=me))) then raise exception 'unavailable' using errcode='42501'; end if;
   update jp_private.village_duels set state=case when p_action='accept' then 'accepted' else 'declined' end,updated_at=ts where id=d.id and state='pending';
  end if;
 elsif p_action is distinct from 'state' then raise exception 'invalid action' using errcode='22023';
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',v.id,'label',coalesce(s.label,'친구'),'incoming',v.recipient=me,'game',v.game,'state',v.state) order by v.updated_at desc),'[]'::jsonb) into rows from (select * from jp_private.village_duels where me in (sender,recipient) and ((state='pending' and created_at>=ts-interval '2 minutes') or (state='accepted' and updated_at>=ts-interval '10 minutes')) order by updated_at desc limit 40) v join public.jp_memberships m on m.user_id=case when v.sender=me then v.recipient else v.sender end and m.active left join jp_private.village_social_presence s on s.user_id=m.user_id where not exists(select 1 from jp_private.village_interaction_blocks b where (b.blocker=me and b.blocked=m.user_id) or (b.blocker=m.user_id and b.blocked=me));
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
 select coalesce(jsonb_agg(jsonb_build_object('id',s.contact_id,'peer',v.player_id,'label',s.label,'scene',s.scene,'public',coalesce(r.is_public,false),'blocked',exists(select 1 from jp_private.village_interaction_blocks b where b.blocker=me and b.blocked=s.user_id),'allowed',not ((myrole='guardian' and m.role='student') or (myrole='student' and m.role='guardian'))) order by s.label),'[]'::jsonb) into contacts
 from (select * from jp_private.village_social_presence where user_id<>me and seen_at>=ts-interval '35 seconds' order by seen_at desc limit 200) s join public.jp_memberships m on m.user_id=s.user_id and m.active and m.role in ('student','teacher','guardian') left join jp_private.village_room_privacy r on r.user_id=s.user_id left join jp_private.village_presence v on v.user_id=s.user_id and v.seen_at>=ts-interval '12 seconds';
 select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'label',coalesce(s.label,'친구'),'incoming',t.recipient=me,'state',t.state) order by t.updated_at desc),'[]'::jsonb) into threads from (select * from jp_private.village_whisper_threads where me in (sender,recipient) and ((state='pending' and created_at>=ts-interval '5 minutes') or (state='accepted' and updated_at>=ts-interval '30 minutes')) order by updated_at desc limit 40) t left join jp_private.village_social_presence s on s.user_id=case when t.sender=me then t.recipient else t.sender end join public.jp_memberships m on m.user_id=case when t.sender=me then t.recipient else t.sender end and m.active;
 return jsonb_build_object('contacts',contacts,'threads',threads,'messages',messages,'reports',reports,'visit',visit,'public',coalesce((select is_public from jp_private.village_room_privacy where user_id=me),false));
end; $function$;
CREATE OR REPLACE FUNCTION jp_private.village_pulse(p_x integer, p_y integer, p_face text, p_leave boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); ts timestamptz:=clock_timestamp(); result jsonb;
begin
 if p_leave is not true and jp_private.village_restricted(me,'access') then raise exception 'village restricted' using errcode='42501'; end if;
 if me is null or coalesce((select auth.jwt())->>'is_anonymous','false')<>'false' or not exists(select 1 from public.jp_memberships m where m.user_id=me and m.active and m.role in ('student','teacher','guardian')) then raise exception 'not authorized' using errcode='42501'; end if;
 if p_leave is true then delete from jp_private.village_presence where user_id=me; return '[]'::jsonb; end if;
 if p_x is null or p_y is null or p_face is null or p_x not between 0 and 1536 or p_y not between 0 and 1024 or p_face not in ('down','up','left','right') then raise exception 'invalid position' using errcode='22023'; end if;
 insert into jp_private.village_presence(user_id,x,y,face,seen_at) values(me,p_x,p_y,p_face,ts)
 on conflict(user_id) do update set x=excluded.x,y=excluded.y,face=excluded.face,seen_at=excluded.seen_at,
 player_id=case when jp_private.village_presence.seen_at<ts-interval '12 seconds' then gen_random_uuid() else jp_private.village_presence.player_id end
 where jp_private.village_presence.seen_at<ts-interval '600 milliseconds';
 delete from jp_private.village_presence where seen_at<ts-interval '30 seconds';
 select coalesce(jsonb_agg(jsonb_build_object('id',p.player_id,'x',p.x,'y',p.y,'face',p.face)),'[]'::jsonb) into result
 from (select v.player_id,v.x,v.y,v.face from jp_private.village_presence v join public.jp_memberships m on m.user_id=v.user_id and m.active and m.role in ('student','teacher','guardian') where v.user_id<>me and v.seen_at>=ts-interval '12 seconds' order by v.seen_at desc limit 100) p;
 return result;
end; $function$;
CREATE OR REPLACE FUNCTION jp_private.village_social(p_action text, p_session uuid, p_scene text DEFAULT NULL::text, p_scope text DEFAULT 'all'::text, p_body text DEFAULT NULL::text, p_id bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); member_role text; slot text; ts timestamptz:=clock_timestamp(); lbl text; cur jp_private.village_social_presence%rowtype; sc text; msg text; result jsonb; online jsonb; messages jsonb; reports jsonb; target jp_private.village_social_messages%rowtype;
begin
 if p_action is distinct from 'leave' and jp_private.village_restricted(me,'access') then raise exception 'village restricted' using errcode='42501'; end if; if p_action='send' and jp_private.village_restricted(me,'chat') then raise exception 'chat restricted' using errcode='42501'; end if;
 if me is null or p_session is null or coalesce((select auth.jwt())->>'is_anonymous','false')<>'false' then raise exception 'not authorized' using errcode='42501'; end if;
 select m.role,m.teacher_slot into member_role,slot from public.jp_memberships m where m.user_id=me and m.active and m.role in ('student','teacher','guardian');
 if member_role is null then raise exception 'not authorized' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtextextended(me::text,104));
 select * into cur from jp_private.village_social_presence where user_id=me;
 if p_action='leave' then
  update jp_private.village_social_presence set seen_at=least(seen_at,ts-interval '36 seconds') where user_id=me and session_id=p_session;
  return '{}'::jsonb;
 end if;
 if p_action='pulse' then
  if p_scene is null or p_scene not in ('plaza','church','class','game','shop','garden','pet','room','notice','other') then raise exception 'invalid scene' using errcode='22023'; end if;
  if cur.user_id is not null and cur.session_id<>p_session and cur.seen_at>=ts-interval '35 seconds' then raise exception 'another session' using errcode='55000'; end if;
  select left(nullif(btrim(regexp_replace(coalesce(a.baptism_name,''),'[[:cntrl:]]','','g')),''),40) into lbl from public.jp_applications a where a.user_id=me;
  if member_role='teacher' and slot='priest' then lbl:='주임 신부님'; elsif lbl is null then lbl:=case member_role when 'teacher' then '선생님' when 'guardian' then '보호자' else '친구' end||' '||upper(substr(md5(me::text),1,4)); elsif member_role='teacher' then lbl:=lbl||' 선생님'; elsif member_role='guardian' then lbl:=lbl||' 보호자'; end if;
  if cur.user_id is null or (cur.seen_at<ts-interval '35 seconds' and cur.joined_at<ts-interval '60 seconds') then
   insert into jp_private.village_social_messages(author_id,author_label,scope,kind,body) values(me,lbl,'all','join',lbl||'님이 입장하였습니다.');
   insert into jp_private.village_social_presence(user_id,session_id,scene,label,seen_at,joined_at) values(me,p_session,p_scene,lbl,ts,ts)
   on conflict(user_id) do update set session_id=excluded.session_id,scene=excluded.scene,label=excluded.label,seen_at=excluded.seen_at,joined_at=excluded.joined_at;
  else
   update jp_private.village_social_presence set session_id=p_session,scene=p_scene,label=lbl,seen_at=ts where user_id=me;
  end if;
  select * into cur from jp_private.village_social_presence where user_id=me;
 elsif cur.user_id is null or cur.session_id<>p_session or cur.seen_at<ts-interval '35 seconds' then
  raise exception 'not in village' using errcode='55000';
 end if;
 sc:=case when p_scope='all' then 'all' when p_scope='map' and cur.scene in ('plaza','church','class','game','shop','garden','pet','notice') then cur.scene else null end;
 if sc is null then raise exception 'invalid scope' using errcode='22023'; end if;
 if p_action='send' then
  msg:=btrim(coalesce(p_body,''));
  if char_length(msg) not between 1 and 200 or msg ~ '[[:cntrl:]]' then raise exception 'invalid message' using errcode='22023'; end if;
  if msg ~* '(https?://|www[.]|[[:alnum:]._%+-]+@[[:alnum:].-]+[.][[:alpha:]]{2,}|[0-9][0-9 ()-]{7,}[0-9]|씨발|시발|ㅅㅂ|개새끼|병신|ㅂㅅ|좆|꺼져)' then raise exception 'blocked message' using errcode='22023'; end if;
  if exists(select 1 from jp_private.village_social_messages where author_id=me and kind='chat' and created_at>ts-interval '2 seconds') or (select count(*) from jp_private.village_social_messages where author_id=me and kind='chat' and created_at>ts-interval '1 minute')>=15 then raise exception 'rate limit' using errcode='54000'; end if;
  insert into jp_private.village_social_messages(author_id,author_label,scope,kind,body) values(me,cur.label,sc,'chat',msg);
 elsif p_action='report' or p_action='hide' then
  select * into target from jp_private.village_social_messages where id=p_id and kind='chat' and created_at>=ts-interval '1 day';
  if target.id is null then raise exception 'message unavailable' using errcode='22023'; end if;
  if p_action='report' then
   if target.hidden or target.scope<>sc or target.author_id=me then raise exception 'not authorized' using errcode='42501'; end if;
   if (select count(*) from jp_private.village_social_reports where reporter_id=me and created_at>=ts-interval '1 minute')>=5 then raise exception 'rate limit' using errcode='54000'; end if;
   insert into jp_private.village_social_reports(message_id,reporter_id) values(target.id,me) on conflict do nothing;
  else
   if member_role<>'teacher' then raise exception 'not authorized' using errcode='42501'; end if;
   update jp_private.village_social_messages set hidden=true where id=target.id;
  end if;
 elsif p_action not in ('pulse','read','moderate') then raise exception 'invalid action' using errcode='22023';
 end if;
 if p_action='moderate' and member_role<>'teacher' then raise exception 'not authorized' using errcode='42501'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('label',v.label,'scene',v.scene,'self',v.user_id=me) order by v.label),'[]'::jsonb) into online
 from (select p.user_id,p.label,p.scene from jp_private.village_social_presence p join public.jp_memberships m on m.user_id=p.user_id and m.active and m.role in ('student','teacher','guardian') where p.seen_at>=ts-interval '35 seconds' order by p.seen_at desc limit 200) v;
 select coalesce(jsonb_agg(jsonb_build_object('id',v.id::text,'label',v.author_label,'kind',v.kind,'body',v.body,'self',v.author_id=me) order by v.id),'[]'::jsonb) into messages
 from (select * from jp_private.village_social_messages where scope=sc and not hidden and created_at>=ts-interval '1 day' order by id desc limit 60) v;
 if p_action='moderate' then
  select coalesce(jsonb_agg(jsonb_build_object('id',v.id::text,'label',v.author_label,'body',v.body,'count',v.n,'scope',v.scope) order by v.id desc),'[]'::jsonb) into reports
  from (select m.id,m.author_label,m.body,m.scope,count(*) n from jp_private.village_social_messages m join jp_private.village_social_reports r on r.message_id=m.id where not m.hidden and m.created_at>=ts-interval '1 day' group by m.id order by m.id desc limit 50) v;
 end if;
 return jsonb_build_object('online',online,'messages',messages,'reports',coalesce(reports,'[]'::jsonb));
end; $function$;
CREATE OR REPLACE FUNCTION jp_private.village_student_report(p_action text, p_session uuid DEFAULT NULL::uuid, p_target uuid DEFAULT NULL::uuid, p_reason text DEFAULT NULL::text, p_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); ts timestamptz:=clock_timestamp(); own record; target_user uuid; target_class smallint; my_scene text; body text; rows jsonb; unread bigint;
begin
 if p_action in ('check','submit') and jp_private.village_restricted(me,'access') then raise exception 'village restricted' using errcode='42501'; end if;
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501'; end if;
 select * into own from jp_private.chat_member(me);
 if not found then raise exception 'denied' using errcode='42501'; end if;
 if p_action in ('check','submit') then
  if own.role<>'student' or p_session is null then raise exception 'denied' using errcode='42501'; end if;
  select scene into my_scene from jp_private.village_social_presence where user_id=me and session_id=p_session and seen_at>=ts-interval '35 seconds';
  if not found then raise exception 'not in village' using errcode='42501'; end if;
  select s.user_id,m.class_id into target_user,target_class from jp_private.village_social_presence s cross join lateral jp_private.chat_member(s.user_id) m where s.contact_id=p_target and s.user_id<>me and m.role='student' and s.seen_at>=ts-interval '35 seconds';
  if target_user is null or target_class is null then return jsonb_build_object('eligible',false); end if;
  if p_action='check' then return jsonb_build_object('eligible',true); end if;
  body:=btrim(coalesce(p_reason,''));
  if char_length(body) not between 5 and 1000 then raise exception 'invalid reason' using errcode='22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended(me::text,107));
  if (select count(*) from jp_private.village_student_reports where reporter_id=me and created_at>=ts-interval '1 hour')>=5 or exists(select 1 from jp_private.village_student_reports where reporter_id=me and reported_id=target_user and reason=body and created_at>=ts-interval '10 minutes') then raise exception 'rate limit' using errcode='54000'; end if;
  insert into jp_private.village_student_reports(reporter_id,reported_id,class_id,reason,scene) values(me,target_user,target_class,body,my_scene);
  return jsonb_build_object('submitted',true);
 end if;
 if own.role<>'teacher' or own.teacher_slot not in ('A','B','C','D','E','F') or own.class_id is null then raise exception 'denied' using errcode='42501'; end if;
 if p_action='review' then
  update jp_private.village_student_reports set reviewed_at=ts,reviewed_by=me where id=p_id and class_id=own.class_id and reviewed_at is null;
 elsif p_action not in ('list','count') then raise exception 'invalid action' using errcode='22023';
 end if;
 select count(*) into unread from jp_private.village_student_reports where class_id=own.class_id and reviewed_at is null;
 if p_action='count' then return jsonb_build_object('unread',unread); end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'student',coalesce(st.name,a.name,'학생'),'baptism',coalesce(nullif(st.baptism_name,''),a.baptism_name,''),'reason',r.reason,'scene',r.scene,'created_at',r.created_at,'reviewed_at',r.reviewed_at) order by r.created_at desc),'[]'::jsonb) into rows
 from (select * from jp_private.village_student_reports where class_id=own.class_id order by (reviewed_at is null) desc,created_at desc limit 100) r
 left join public.jp_memberships mm on mm.user_id=r.reported_id left join public.jp_students st on st.id=mm.student_id left join public.jp_applications a on a.user_id=r.reported_id;
 return jsonb_build_object('unread',unread,'reports',rows);
end; $function$;
