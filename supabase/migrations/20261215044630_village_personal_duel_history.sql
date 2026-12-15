create index if not exists village_duels_sender_history on jp_private.village_duels(sender,updated_at desc) where state='accepted';
create index if not exists village_duels_recipient_history on jp_private.village_duels(recipient,updated_at desc) where state='accepted';
create function jp_private.village_history(p_period text default 'all',p_game text default 'all') returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid:=auth.uid(); since timestamptz; summary jsonb; recent jsonb;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or not exists(select 1 from jp_private.chat_member(me)) or jp_private.village_restricted(me,'access') then raise exception 'denied' using errcode='42501';end if;
 if p_period is null or p_period not in ('all','day','week','month') or p_game is null or p_game not in ('all','ox','memory','bible-puzzle','rhythm') then raise exception 'invalid filter' using errcode='22023';end if;
 since:=case p_period when 'day' then date_trunc('day',now() at time zone 'Asia/Seoul') at time zone 'Asia/Seoul' when 'week' then date_trunc('week',now() at time zone 'Asia/Seoul') at time zone 'Asia/Seoul' when 'month' then date_trunc('month',now() at time zone 'Asia/Seoul') at time zone 'Asia/Seoul' else '-infinity'::timestamptz end;
 with finished as materialized (
 select d.id,d.game,case when d.sender=me then d.recipient else d.sender end peer,
 case d.game when 'ox' then o.starts_at+interval '100 seconds' when 'bible-puzzle' then z.starts_at+interval '50 seconds' when 'rhythm' then r.starts_at+interval '32 seconds' when 'memory' then case when x.completed_at is not null and y.completed_at is not null then least(m.starts_at+interval '90 seconds',greatest(x.completed_at,y.completed_at)) else m.starts_at+interval '90 seconds' end end ended_at,
 jp_private.village_prize_winner(d.id) winner
 from jp_private.village_duels d
 left join jp_private.village_ox_matches o on o.duel_id=d.id
 left join jp_private.village_puzzle_matches z on z.duel_id=d.id
 left join jp_private.village_rhythm_matches r on r.duel_id=d.id
 left join jp_private.village_memory_matches m on m.duel_id=d.id
 left join jp_private.village_memory_players x on x.duel_id=d.id and x.player=d.sender
 left join jp_private.village_memory_players y on y.duel_id=d.id and y.player=d.recipient
 where d.state='accepted' and me in(d.sender,d.recipient) and (p_game='all' or d.game=p_game) and jp_private.village_duel_finished(d.id)
 ), filtered as materialized (select *,case when winner=me then 'win' when winner is null then 'draw' else 'lose' end result from finished where ended_at>=since and ended_at<=now())
 select jsonb_build_object('total',count(*),'wins',count(*) filter(where result='win'),'losses',count(*) filter(where result='lose'),'draws',count(*) filter(where result='draw')),
 (select coalesce(jsonb_agg(jsonb_build_object('game',v.game,'date',v.ended_at,'result',v.result,'opponent',case when exists(select 1 from jp_private.village_interaction_blocks b where (b.blocker=me and b.blocked=v.peer) or (b.blocker=v.peer and b.blocked=me)) then '친구' else coalesce((select label from jp_private.chat_member(v.peer)),'이전 회원') end,'reward',coalesce((select p.amount from jp_private.village_priest_prizes p join public.jp_memberships a on a.user_id=me where p.duel_id=v.id and ((a.role='student' and a.student_id=p.student_id) or (a.role='guardian' and p.guardian_id=me))),0)) order by v.ended_at desc,v.id),'[]'::jsonb) from (select * from filtered order by ended_at desc,id limit 50)v)
 into summary,recent from filtered;
 return jsonb_build_object('summary',summary,'recent',recent);
end; $$;
revoke all on function jp_private.village_history(text,text) from public,anon,authenticated;
grant execute on function jp_private.village_history(text,text) to authenticated;
create function public.jp_village_history(p_period text default 'all',p_game text default 'all') returns jsonb language sql stable security invoker set search_path='' as $$select jp_private.village_history(p_period,p_game)$$;
revoke all on function public.jp_village_history(text,text) from public,anon,authenticated;
grant execute on function public.jp_village_history(text,text) to authenticated;
