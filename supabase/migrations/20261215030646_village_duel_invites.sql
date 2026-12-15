create table jp_private.village_duels (
 id uuid primary key default gen_random_uuid(),
 sender uuid not null references auth.users(id) on delete cascade,
 recipient uuid not null references auth.users(id) on delete cascade,
 game text not null check(game in ('bible-puzzle','memory','ox','rhythm')),
 state text not null default 'pending' check(state in ('pending','accepted','declined','cancelled')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check(sender<>recipient)
);
alter table jp_private.village_duels enable row level security;
revoke all on jp_private.village_duels from public,anon,authenticated;
create index village_duels_sender_idx on jp_private.village_duels(sender,created_at desc);
create index village_duels_recipient_idx on jp_private.village_duels(recipient,created_at desc);
create function jp_private.village_duel(p_action text,p_session uuid,p_target uuid default null,p_id uuid default null,p_game text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); ts timestamptz:=clock_timestamp(); otherid uuid; d jp_private.village_duels%rowtype; rows jsonb;
begin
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
end; $$;
revoke all on function jp_private.village_duel(text,uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function jp_private.village_duel(text,uuid,uuid,uuid,text) to authenticated;
create function public.jp_village_duel(p_action text,p_session uuid,p_target uuid default null,p_id uuid default null,p_game text default null)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_duel(p_action,p_session,p_target,p_id,p_game) $$;
revoke all on function public.jp_village_duel(text,uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.jp_village_duel(text,uuid,uuid,uuid,text) to authenticated;
