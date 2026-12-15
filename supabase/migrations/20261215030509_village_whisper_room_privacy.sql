alter table jp_private.village_social_presence add column contact_id uuid not null default gen_random_uuid() unique;
create table jp_private.village_room_privacy (
 user_id uuid primary key references auth.users(id) on delete cascade,
 is_public boolean not null default false
);
create table jp_private.village_whisper_threads (
 id uuid primary key default gen_random_uuid(),
 sender uuid not null references auth.users(id) on delete cascade,
 recipient uuid not null references auth.users(id) on delete cascade,
 state text not null default 'pending' check(state in ('pending','accepted','declined')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check(sender<>recipient)
);
create table jp_private.village_whispers (
 id uuid primary key default gen_random_uuid(),
 thread_id uuid not null references jp_private.village_whisper_threads(id) on delete cascade,
 author uuid not null references auth.users(id) on delete cascade,
 body text not null check(char_length(body) between 1 and 200),
 created_at timestamptz not null default now(),
 hidden boolean not null default false
);
create table jp_private.village_interaction_blocks (
 blocker uuid not null references auth.users(id) on delete cascade,
 blocked uuid not null references auth.users(id) on delete cascade,
 primary key(blocker,blocked),check(blocker<>blocked)
);
create table jp_private.village_whisper_reports (
 message_id uuid not null references jp_private.village_whispers(id) on delete cascade,
 reporter uuid not null references auth.users(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(message_id,reporter)
);
alter table jp_private.village_room_privacy enable row level security;
alter table jp_private.village_whisper_threads enable row level security;
alter table jp_private.village_whispers enable row level security;
alter table jp_private.village_interaction_blocks enable row level security;
alter table jp_private.village_whisper_reports enable row level security;
revoke all on jp_private.village_room_privacy,jp_private.village_whisper_threads,jp_private.village_whispers,jp_private.village_interaction_blocks,jp_private.village_whisper_reports from public,anon,authenticated;
create index village_whisper_sender_idx on jp_private.village_whisper_threads(sender,created_at desc);
create index village_whisper_recipient_idx on jp_private.village_whisper_threads(recipient,created_at desc);
create index village_whisper_thread_idx on jp_private.village_whispers(thread_id,created_at desc);
create index village_whisper_author_idx on jp_private.village_whispers(author,created_at desc);
create function jp_private.village_interact(p_action text,p_session uuid,p_target uuid default null,p_id uuid default null,p_body text default null,p_public boolean default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); ts timestamptz:=clock_timestamp(); myrole text; otherrole text; otherid uuid; thread jp_private.village_whisper_threads%rowtype; msgrow jp_private.village_whispers%rowtype; msg text; contacts jsonb; threads jsonb; messages jsonb:='[]'; reports jsonb:='[]'; visit jsonb:=null;
begin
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
end; $$;
revoke all on function jp_private.village_interact(text,uuid,uuid,uuid,text,boolean) from public,anon,authenticated;
grant execute on function jp_private.village_interact(text,uuid,uuid,uuid,text,boolean) to authenticated;
create function public.jp_village_interact(p_action text,p_session uuid,p_target uuid default null,p_id uuid default null,p_body text default null,p_public boolean default null)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_interact(p_action,p_session,p_target,p_id,p_body,p_public) $$;
revoke all on function public.jp_village_interact(text,uuid,uuid,uuid,text,boolean) from public,anon,authenticated;
grant execute on function public.jp_village_interact(text,uuid,uuid,uuid,text,boolean) to authenticated;
