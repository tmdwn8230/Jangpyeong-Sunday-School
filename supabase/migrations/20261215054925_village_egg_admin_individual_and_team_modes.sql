alter table jp_private.village_egg_match drop constraint village_egg_match_mode_check, add constraint village_egg_match_mode_check check(mode in ('class','class_team','duel','team'));
CREATE OR REPLACE FUNCTION jp_private.village_egg_match_api(p_action text, p_match uuid DEFAULT NULL::uuid, p_mode text DEFAULT NULL::text, p_peer uuid DEFAULT NULL::uuid, p_egg integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); own record; season text:=jp_private.village_egg_mode((clock_timestamp() at time zone 'Asia/Seoul')::date); admin boolean; m jp_private.village_egg_match%rowtype; peer uuid; px numeric; py numeric; n int; rows jsonb; eggs jsonb:='[]'; board jsonb:='[]'; contacts jsonb:='[]';
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501';end if;
 select * into own from jp_private.chat_member(me);
 if not found or own.role not in ('student','teacher','guardian') or jp_private.village_restricted(me,'access') then raise exception 'denied' using errcode='42501';end if;
 admin:=own.role='teacher' and coalesce(own.teacher_slot in ('priest','vice'),false);
 if season='off' then return jsonb_build_object('enabled',false);end if;
 if p_action is null or p_action not in ('state','create','invite','join','accept','decline','cancel','start','egg') then raise exception 'invalid action' using errcode='22023';end if;
 select x*1.75,y*1.75 into px,py from jp_private.village_presence where user_id=me and seen_at>clock_timestamp()-interval '8 seconds';
 if p_action<>'state' then
 if px is null then raise exception 'enter plaza' using errcode='22023';end if;
 perform pg_advisory_xact_lock(138,1);
 if p_action='create' then
 if p_mode is null or (season='class' and (not admin or p_mode not in ('class','class_team'))) or (season='private' and p_mode not in ('duel','team')) then raise exception 'mode unavailable' using errcode='42501';end if;
 if exists(select 1 from jp_private.village_egg_member u join jp_private.village_egg_match g on g.id=u.match_id where u.user_id=me and u.accepted and not g.closed and coalesce(g.ends,g.created_at+interval '10 minutes')>now()) then raise exception 'already in match' using errcode='55000';end if;
 if p_mode in ('class','class_team') and exists(select 1 from jp_private.village_egg_match g where g.mode in ('class','class_team') and not g.closed and coalesce(g.ends,g.created_at+interval '10 minutes')>now()) then raise exception 'class match exists' using errcode='55000';end if;
 insert into jp_private.village_egg_match(host,mode) values(me,p_mode) returning * into m;
 insert into jp_private.village_egg_member values(m.id,me,true,0);p_match:=m.id;
 else
 select * into m from jp_private.village_egg_match where id=p_match and not closed and coalesce(ends,created_at+interval '10 minutes')>now();
 if not found then raise exception 'match expired' using errcode='22023';end if;
 if p_action='invite' then
 if m.host<>me or m.mode in ('class','class_team') or m.starts is not null then raise exception 'denied' using errcode='42501';end if;
 select user_id into peer from jp_private.village_presence where player_id=p_peer and seen_at>now()-interval '8 seconds';
 if peer is null or peer=me or not exists(select 1 from jp_private.chat_member(peer)) or jp_private.village_restricted(peer,'access') or exists(select 1 from jp_private.village_interaction_blocks z where (z.blocker=me and z.blocked=peer) or (z.blocker=peer and z.blocked=me)) then raise exception 'peer unavailable' using errcode='42501';end if;
 select count(*) into n from jp_private.village_egg_member where match_id=m.id;
 if n >= (case when m.mode='duel' then 2 else 12 end) then raise exception 'match full' using errcode='55000';end if;
 insert into jp_private.village_egg_member(match_id,user_id) values(m.id,peer) on conflict do nothing;
 elsif p_action in ('join','accept') then
 if m.starts is not null or (p_action='join' and (m.mode not in ('class','class_team') or season<>'class')) or (p_action='accept' and not exists(select 1 from jp_private.village_egg_member where match_id=m.id and user_id=me)) then raise exception 'denied' using errcode='42501';end if;
 if exists(select 1 from jp_private.village_egg_member u join jp_private.village_egg_match g on g.id=u.match_id where u.user_id=me and u.accepted and g.id<>m.id and not g.closed and coalesce(g.ends,g.created_at+interval '10 minutes')>now()) then raise exception 'already in match' using errcode='55000';end if;
 if exists(select 1 from jp_private.village_egg_member u join jp_private.village_interaction_blocks z on (z.blocker=me and z.blocked=u.user_id) or (z.blocker=u.user_id and z.blocked=me) where u.match_id=m.id) then raise exception 'peer unavailable' using errcode='42501';end if;
 insert into jp_private.village_egg_member(match_id,user_id,accepted) values(m.id,me,true) on conflict(match_id,user_id) do update set accepted=true;
 elsif p_action='decline' then
 if m.host=me or m.starts is not null then raise exception 'denied' using errcode='42501';end if;
 delete from jp_private.village_egg_member where match_id=m.id and user_id=me;
 elsif p_action='cancel' then
 if m.host<>me or m.starts is not null then raise exception 'denied' using errcode='42501';end if;
 update jp_private.village_egg_match set closed=true where id=m.id;
 elsif p_action='start' then
 if m.host<>me or m.starts is not null or (season='class' and (not admin or m.mode not in ('class','class_team'))) or (season='private' and m.mode in ('class','class_team')) then raise exception 'denied' using errcode='42501';end if;
 select count(*) into n from jp_private.village_egg_member u join jp_private.village_presence v on v.user_id=u.user_id where u.match_id=m.id and u.accepted and v.seen_at>now()-interval '8 seconds' and not jp_private.village_restricted(u.user_id,'access');
 if n < (case when m.mode in ('team','class_team') then 4 else 2 end) or (m.mode='duel' and n<>2) or (m.mode in ('team','class_team') and n%2<>0) then raise exception 'need ready online participants' using errcode='22023';end if;
 delete from jp_private.village_egg_member u where u.match_id=m.id and (not u.accepted or not exists(select 1 from jp_private.village_presence v where v.user_id=u.user_id and v.seen_at>now()-interval '8 seconds') or jp_private.village_restricted(u.user_id,'access'));
 if m.mode in ('team','class_team') then update jp_private.village_egg_member u set team=z.team from (select user_id,1+(row_number() over(order by random())%2)::int as team from jp_private.village_egg_member where match_id=m.id) z where u.match_id=m.id and u.user_id=z.user_id;end if;
 update jp_private.village_egg_match set starts=now()+interval '3 seconds',ends=now()+interval '183 seconds' where id=m.id;
 insert into jp_private.village_egg_pick(match_id,egg,x,y) select m.id,row_number() over()::int,x,y from (select x,y from generate_series(610,2070,50) x cross join generate_series(500,1300,45) y where not(x between 1209 and 1479 and y between 655 and 865) order by random() limit 120) q;
 elsif p_action='egg' then
 if m.starts is null or now()<m.starts or not exists(select 1 from jp_private.village_egg_member where match_id=m.id and user_id=me and accepted) then raise exception 'denied' using errcode='42501';end if;
 update jp_private.village_egg_pick set picker=me,picked_at=now() where match_id=m.id and egg=p_egg and picked_at is null and (px-x)^2+(py-y)^2<=85^2;
 end if;
 end if;
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',g.id,'mode',g.mode,'host',g.host=me,'label',coalesce((select label from jp_private.chat_member(g.host)),'참가자'),'accepted',coalesce(u.accepted,false),'invited',u.user_id is not null,'count',(select count(*) from jp_private.village_egg_member w where w.match_id=g.id and w.accepted),'phase',case when g.starts is null then 'waiting' when now()<g.starts then 'countdown' when now()<g.ends then 'playing' else 'finished' end) order by g.created_at desc),'[]'::jsonb) into rows from jp_private.village_egg_match g left join jp_private.village_egg_member u on u.match_id=g.id and u.user_id=me where not g.closed and (u.user_id is not null or (g.mode in ('class','class_team') and g.starts is null and season='class')) and coalesce(g.ends+interval '15 minutes',g.created_at+interval '10 minutes')>now();
 select g.* into m from jp_private.village_egg_match g join jp_private.village_egg_member u on u.match_id=g.id where u.user_id=me and u.accepted and not g.closed and coalesce(g.ends+interval '15 minutes',g.created_at+interval '10 minutes')>now() order by (coalesce(g.ends,g.created_at+interval '10 minutes')>now()) desc,g.created_at desc limit 1;
 if found then
 if now() between m.starts and m.ends then select coalesce(jsonb_agg(jsonb_build_object('id',egg,'x',x,'y',y)),'[]'::jsonb) into eggs from jp_private.village_egg_pick where match_id=m.id and picked_at is null;end if;
 select coalesce(jsonb_agg(jsonb_build_object('label',q.label,'score',q.score,'team',q.team,'mine',q.mine) order by q.score desc),'[]'::jsonb) into board from (select coalesce((select label from jp_private.chat_member(u.user_id)),'참가자') label,u.team,u.user_id=me mine,count(k.egg) score from jp_private.village_egg_member u left join jp_private.village_egg_pick k on k.match_id=u.match_id and k.picker=u.user_id where u.match_id=m.id and u.accepted group by u.user_id,u.team) q;
 if m.host=me and m.starts is null and m.mode not in ('class','class_team') then select coalesce(jsonb_agg(jsonb_build_object('id',v.player_id,'label',c.label)),'[]'::jsonb) into contacts from jp_private.village_presence v cross join lateral jp_private.chat_member(v.user_id) c where v.user_id<>me and v.seen_at>now()-interval '8 seconds' and not jp_private.village_restricted(v.user_id,'access') and not exists(select 1 from jp_private.village_egg_member u where u.match_id=m.id and u.user_id=v.user_id) and not exists(select 1 from jp_private.village_interaction_blocks z where (z.blocker=me and z.blocked=v.user_id) or (z.blocker=v.user_id and z.blocked=me));end if;
 end if;
 return jsonb_build_object('enabled',true,'special',season='class','admin',admin,'matches',rows,'id',m.id,'mode',m.mode,'host',m.host=me,'phase',case when m.id is null then null when m.starts is null then 'waiting' when now()<m.starts then 'countdown' when now()<m.ends then 'playing' else 'finished' end,'remaining',case when m.starts>now() then ceil(extract(epoch from m.starts-now())) else greatest(0,ceil(extract(epoch from m.ends-now()))) end,'eggs',eggs,'board',board,'contacts',contacts);
end;$function$;
;
