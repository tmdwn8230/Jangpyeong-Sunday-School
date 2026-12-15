alter table jp_private.village_priest_prizes add constraint village_prize_amount_100_500 check (amount between 100 and 500);
CREATE OR REPLACE FUNCTION jp_private.village_priest_reward(p_action text, p_duel uuid DEFAULT NULL::uuid, p_amount integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); own record; d jp_private.village_duels%rowtype; winner uuid; sid uuid; gid uuid; winner_role text; rows jsonb; today date:=(now() at time zone 'Asia/Seoul')::date; mytotal bigint; today_paid boolean;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501';end if;
 select * into own from jp_private.chat_member(me);
 if not found then raise exception 'denied' using errcode='42501';end if;
 if p_action='mine' then
  if own.role not in ('student','guardian') then raise exception 'denied' using errcode='42501';end if;
  if own.role='student' then select student_id into sid from public.jp_memberships where user_id=me and active and role='student';else gid:=me;end if;
  select coalesce(sum(r.amount),0)::bigint,coalesce(bool_or((r.issued_at at time zone 'Asia/Seoul')::date=today),false) into mytotal,today_paid from jp_private.village_priest_prizes r where (sid is not null and r.student_id=sid) or (gid is not null and r.guardian_id=gid);
  return jsonb_build_object('total',mytotal,'today_paid',today_paid);
 end if;
 if own.role<>'teacher' or own.teacher_slot is distinct from 'priest' then raise exception 'denied' using errcode='42501';end if;
 if p_action='award' then
  if p_amount is null or p_amount not between 100 and 500 then raise exception 'invalid amount' using errcode='22023';end if;
  select * into d from jp_private.village_duels where id=p_duel and me in(sender,recipient) and state='accepted' for update;
  if d.id is null then raise exception 'unavailable' using errcode='42501';end if;
  winner:=jp_private.village_prize_winner(d.id);
  if winner is null or winner=me then raise exception 'not eligible' using errcode='42501';end if;
  select role into winner_role from jp_private.chat_member(winner) where role in ('student','guardian');
  if winner_role is null then raise exception 'not eligible' using errcode='42501';end if;
  if winner_role='student' then select student_id into sid from public.jp_memberships where user_id=winner and active and role='student';if sid is null then raise exception 'not eligible' using errcode='42501';end if;else gid:=winner;end if;
  insert into jp_private.village_priest_prizes(duel_id,student_id,guardian_id,issued_by,amount) values(d.id,sid,gid,me,p_amount) on conflict do nothing;
  if not found then raise exception 'already awarded or daily limit' using errcode='23505';end if;
 elsif p_action is distinct from 'list' then raise exception 'invalid action' using errcode='22023';end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',v.id,'game',v.game,'student',v.name,'baptism',v.baptism_name,'role',v.role,'amount',v.amount,'issued_at',v.issued_at,'date',v.updated_at,'daily_paid',v.daily_paid) order by v.updated_at desc),'[]'::jsonb) into rows
 from (select d.id,d.game,d.updated_at,m.role,coalesce(st.name,a.name,'회원') name,coalesce(nullif(st.baptism_name,''),a.baptism_name,'') baptism_name,r.amount,r.issued_at,
 exists(select 1 from jp_private.village_priest_prizes paid where (paid.issued_at at time zone 'Asia/Seoul')::date=today and ((m.role='student' and paid.student_id=m.student_id) or (m.role='guardian' and paid.guardian_id=m.user_id))) daily_paid
 from jp_private.village_duels d cross join lateral (select jp_private.village_prize_winner(d.id) as uid) w
 join public.jp_memberships m on m.user_id=w.uid and m.active and m.role in ('student','guardian')
 cross join lateral jp_private.chat_member(m.user_id) member
 left join public.jp_students st on st.id=m.student_id and st.active
 left join public.jp_applications a on a.user_id=m.user_id
 left join jp_private.village_priest_prizes r on r.duel_id=d.id
 where me in(d.sender,d.recipient) and w.uid<>me and d.state='accepted' order by d.updated_at desc limit 100) v;
 return jsonb_build_object('eligible',rows);
end; $function$;
