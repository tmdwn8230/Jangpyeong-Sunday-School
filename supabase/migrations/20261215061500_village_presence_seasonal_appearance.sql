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
 select coalesce(jsonb_agg(jsonb_build_object('id',p.player_id,'x',p.x,'y',p.y,'face',p.face,'avatar_role',p.avatar_role,'equipment',p.equipment)),'[]'::jsonb) into result
 from (select v.player_id,v.x,v.y,v.face,case when m.role='teacher' and m.teacher_slot='priest' then 'priest' else m.role end as avatar_role,
 coalesce((select jsonb_object_agg(eq.slot,eq.item_id) from jp_private.village_seasonal_equipment eq where eq.user_id=v.user_id and exists(select 1 from jp_private.village_shop_purchases k where k.item_id=eq.item_id and ((m.role='student' and k.student_id=m.student_id) or (m.role='guardian' and k.guardian_id=v.user_id) or (m.role='teacher' and k.teacher_id=v.user_id)))),'{}'::jsonb) as equipment
 from jp_private.village_presence v join public.jp_memberships m on m.user_id=v.user_id and m.active and m.role in ('student','teacher','guardian') where v.user_id<>me and v.seen_at>=ts-interval '12 seconds' order by v.seen_at desc limit 100) p;
 return result;
end; $function$;
;
