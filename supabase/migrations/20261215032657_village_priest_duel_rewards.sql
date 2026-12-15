create table jp_private.village_priest_prizes(
 duel_id uuid primary key references jp_private.village_duels(id) on delete restrict,
 student_id uuid not null references public.jp_students(id) on delete restrict,
 issued_by uuid references auth.users(id) on delete set null,
 amount integer not null check(amount between 1 and 1000),
 issued_at timestamptz not null default now()
);
alter table jp_private.village_priest_prizes enable row level security;
revoke all on jp_private.village_priest_prizes from public,anon,authenticated;
create index village_priest_prizes_student_idx on jp_private.village_priest_prizes(student_id);
create function jp_private.village_prize_winner(p_duel uuid)
returns uuid language plpgsql stable security invoker set search_path='' as $$
declare d jp_private.village_duels%rowtype; ox_start timestamptz; mem_start timestamptz; a integer; b integer; x jp_private.village_memory_players%rowtype; y jp_private.village_memory_players%rowtype;
begin
 select * into d from jp_private.village_duels where id=p_duel and state='accepted';
 if d.id is null then return null;end if;
 if d.game='ox' then
  select starts_at into ox_start from jp_private.village_ox_matches where duel_id=d.id;
  if ox_start is null or now()<ox_start+interval '100 seconds' then return null;end if;
  select count(*) filter(where correct and player=d.sender),count(*) filter(where correct and player=d.recipient) into a,b from jp_private.village_ox_answers where duel_id=d.id;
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
end; $$;
revoke all on function jp_private.village_prize_winner(uuid) from public,anon,authenticated;
create function jp_private.village_priest_reward(p_action text,p_duel uuid default null,p_amount integer default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); d jp_private.village_duels%rowtype; winner uuid; sid uuid; rows jsonb;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or not exists(select 1 from jp_private.chat_member(me) where role='teacher' and teacher_slot='priest') then raise exception 'denied' using errcode='42501';end if;
 if p_action='award' then
  if p_amount is null or p_amount not between 1 and 1000 then raise exception 'invalid amount' using errcode='22023';end if;
  select * into d from jp_private.village_duels where id=p_duel and me in(sender,recipient) and state='accepted' for update;
  if d.id is null then raise exception 'unavailable' using errcode='42501';end if;
  winner:=jp_private.village_prize_winner(d.id);
  if winner is null or winner=me or not exists(select 1 from jp_private.chat_member(winner) where role='student') then raise exception 'not eligible' using errcode='42501';end if;
  select student_id into sid from public.jp_memberships where user_id=winner and active and role='student';
  if sid is null then raise exception 'not eligible' using errcode='42501';end if;
  insert into jp_private.village_priest_prizes(duel_id,student_id,issued_by,amount) values(d.id,sid,me,p_amount) on conflict do nothing;
  if not found then raise exception 'already awarded' using errcode='23505';end if;
 elsif p_action is distinct from 'list' then raise exception 'invalid action' using errcode='22023';end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',v.id,'game',v.game,'student',v.name,'baptism',v.baptism_name,'amount',v.amount,'issued_at',v.issued_at,'date',v.updated_at) order by v.updated_at desc),'[]'::jsonb) into rows
 from (select d.id,d.game,d.updated_at,st.name,st.baptism_name,r.amount,r.issued_at from jp_private.village_duels d cross join lateral (select jp_private.village_prize_winner(d.id) as uid) w join public.jp_memberships m on m.user_id=w.uid and m.active and m.role='student' join public.jp_students st on st.id=m.student_id and st.active left join jp_private.village_priest_prizes r on r.duel_id=d.id where me in(d.sender,d.recipient) and w.uid<>me and d.state='accepted' order by d.updated_at desc limit 100) v;
 return jsonb_build_object('eligible',rows);
end; $$;
revoke all on function jp_private.village_priest_reward(text,uuid,integer) from public,anon,authenticated;
grant execute on function jp_private.village_priest_reward(text,uuid,integer) to authenticated;
create function public.jp_village_priest_reward(p_action text,p_duel uuid default null,p_amount integer default null)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_priest_reward(p_action,p_duel,p_amount) $$;
revoke all on function public.jp_village_priest_reward(text,uuid,integer) from public,anon,authenticated;
grant execute on function public.jp_village_priest_reward(text,uuid,integer) to authenticated;
create function jp_private.village_prize_totals() returns table(student_id uuid,amount bigint)
language sql stable security definer set search_path='' as $$ select r.student_id,sum(r.amount)::bigint from jp_private.village_priest_prizes r where jp_private.is_teacher() group by r.student_id $$;
revoke all on function jp_private.village_prize_totals() from public,anon,authenticated;
grant execute on function jp_private.village_prize_totals() to authenticated;
create or replace view public.jp_talent_totals with(security_invoker=true) as
select t.student_id,sum(t.amount)::bigint total from (
 select a.student_id,a.reward::bigint amount from public.jp_attendance a
 union all select l.recipient_student,l.reward::bigint from public.jp_liturgy l where l.recipient_student is not null
 union all select g.student_id,max(g.reward)::bigint from public.jp_legion g where g.status='present' group by g.student_id,g.meeting_date
 union all select r.student_id,r.amount from jp_private.village_prize_totals() r
) t where (select jp_private.is_teacher()) group by t.student_id;
create or replace function jp_private.my_talent()
returns table(student_id uuid,total bigint) language sql stable security definer set search_path='' as $$
select t.student_id,sum(t.amount)::bigint from (
 select a.student_id,a.reward::bigint amount from public.jp_attendance a
 union all select l.recipient_student,l.reward::bigint from public.jp_liturgy l where l.recipient_student is not null
 union all select g.student_id,max(g.reward)::bigint from public.jp_legion g where g.status='present' group by g.student_id,g.meeting_date
 union all select r.student_id,r.amount::bigint from jp_private.village_priest_prizes r
) t where (select jp_private.is_member()) and jp_private.can_read_student(t.student_id) group by t.student_id
$$;
