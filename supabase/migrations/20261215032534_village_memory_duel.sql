create table jp_private.village_memory_matches(
 duel_id uuid primary key references jp_private.village_duels(id) on delete cascade,
 board integer[] not null check(cardinality(board)=12),
 sender_ready boolean not null default false, recipient_ready boolean not null default false,
 starts_at timestamptz, created_at timestamptz not null default now()
);
create table jp_private.village_memory_players(
 duel_id uuid not null references jp_private.village_memory_matches(duel_id) on delete cascade,
 player uuid not null references auth.users(id) on delete cascade,
 matched integer[] not null default '{}', first_pick integer, second_pick integer,
 reveal_until timestamptz, attempts integer not null default 0, completed_at timestamptz,
 primary key(duel_id,player)
);
alter table jp_private.village_memory_matches enable row level security;
alter table jp_private.village_memory_players enable row level security;
revoke all on jp_private.village_memory_matches,jp_private.village_memory_players from public,anon,authenticated;
create function jp_private.village_memory_visible(p_board integer[],p_matched integer[],p_first integer,p_second integer)
returns jsonb language sql immutable set search_path='' as $$
 select jsonb_agg(jsonb_build_object('position',i,'matched',i=any(p_matched),'symbol',case when i=any(p_matched) or i=p_first or i=p_second then p_board[i] else null end) order by i) from generate_series(1,12) i
$$;
revoke all on function jp_private.village_memory_visible(integer[],integer[],integer,integer) from public,anon,authenticated;
create function jp_private.village_memory(p_action text,p_session uuid,p_duel uuid,p_card integer default null)
returns jsonb language plpgsql security definer set search_path='' as $$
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
  return jsonb_build_object('phase','finished','mine',mypairs,'theirs',theirpairs,'attempts',mine.attempts,'result',result);
 end if;
 return jsonb_build_object('phase','playing','remaining',ceil(extract(epoch from deadline-ts))::integer,'mine',mypairs,'theirs',theirpairs,'attempts',mine.attempts,'completed',mine.completed_at is not null,'locked',mine.reveal_until is not null,'cards',jp_private.village_memory_visible(m.board,mine.matched,mine.first_pick,mine.second_pick));
end; $$;
revoke all on function jp_private.village_memory(text,uuid,uuid,integer) from public,anon,authenticated;
grant execute on function jp_private.village_memory(text,uuid,uuid,integer) to authenticated;
create function public.jp_village_memory(p_action text,p_session uuid,p_duel uuid,p_card integer default null)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_memory(p_action,p_session,p_duel,p_card) $$;
revoke all on function public.jp_village_memory(text,uuid,uuid,integer) from public,anon,authenticated;
grant execute on function public.jp_village_memory(text,uuid,uuid,integer) to authenticated;
