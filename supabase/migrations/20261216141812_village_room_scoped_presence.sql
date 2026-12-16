-- Ephemeral, room-scoped presence for existing authorized personal-room visits.
create table jp_private.village_room_presence (
 user_id uuid primary key references public.jp_memberships(user_id) on delete cascade,
 room_owner uuid not null references public.jp_memberships(user_id) on delete cascade,
 session_id uuid not null,
 visit_id uuid,
 x integer not null check(x between 130 and 1406),
 y integer not null check(y between 317 and 818),
 face text not null check(face in ('down','up','left','right')),
 avatar_variant text not null,
 seen_at timestamptz not null default clock_timestamp()
);
create index village_room_presence_scope_idx on jp_private.village_room_presence(room_owner,seen_at desc);
create index village_room_presence_expiry_idx on jp_private.village_room_presence(seen_at);
alter table jp_private.village_room_presence enable row level security;
revoke all on jp_private.village_room_presence from public,anon,authenticated;

create function jp_private.village_room_pulse(p_session uuid,p_visit uuid,p_x integer,p_y integer,p_face text,p_variant text,p_leave boolean default false)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); ts timestamptz:=clock_timestamp(); myself record; visit jp_private.village_room_visits%rowtype; owner_id uuid; variant text; result jsonb; public_room boolean;
begin
 if me is null or p_session is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' then raise exception 'denied' using errcode='42501';end if;
 if p_leave is true then
  delete from jp_private.village_room_presence p where p.user_id=me and p.session_id=p_session and p.visit_id is not distinct from p_visit;
  return jsonb_build_object('active',false,'peers','[]'::jsonb);
 end if;
 select * into myself from jp_private.chat_member(me);
 if not found or jp_private.village_restricted(me,'access') then raise exception 'denied' using errcode='42501';end if;
 if p_x is null or p_y is null or p_x not between 130 and 1406 or p_y not between 317 and 818 or p_face is null or p_face not in ('down','up','left','right')
 then raise exception 'invalid position' using errcode='22023';end if;
 if not exists(select 1 from jp_private.village_social_presence s where s.user_id=me and s.session_id=p_session and s.scene='room' and s.seen_at>=ts-interval '35 seconds')
 then return jsonb_build_object('active',false,'reason','scene','peers','[]'::jsonb);end if;
 if p_visit is null then
  if exists(select 1 from jp_private.village_room_visits v where v.visitor=me and v.session_id=p_session and v.seen_at>=ts-interval '35 seconds')
  then return jsonb_build_object('active',false,'reason','scene','peers','[]'::jsonb);end if;
  owner_id:=me;
 else
  select * into visit from jp_private.village_room_visits v where v.visitor=me and v.session_id=p_session and v.visit_id=p_visit and v.seen_at>=ts-interval '35 seconds';
  if not found or not jp_private.village_room_allowed(me,visit.host)
    or not coalesce((select is_public from jp_private.village_room_privacy where user_id=visit.host),true)
    or not exists(select 1 from jp_private.village_social_presence s where s.user_id=visit.host and s.seen_at>=ts-interval '35 seconds')
  then
   delete from jp_private.village_room_presence p where p.user_id=me and p.session_id=p_session and p.visit_id=p_visit;
   return jsonb_build_object('active',false,'reason','visit','peers','[]'::jsonb);
  end if;
  owner_id:=visit.host;
 end if;
 public_room:=coalesce((select is_public from jp_private.village_room_privacy where user_id=owner_id),true);
 variant:=case when myself.role='student' then case when p_variant='skirt' then 'skirt' else 'trousers' end
  when myself.role='teacher' and myself.teacher_slot='priest' then 'priest'
  when p_variant in ('purple-wave','brown-bun','black-beret','pink-braids','black-hood','blond-bow','silver-headset') then p_variant else 'purple-wave' end;
 insert into jp_private.village_room_presence(user_id,room_owner,session_id,visit_id,x,y,face,avatar_variant,seen_at)
 values(me,owner_id,p_session,p_visit,p_x,p_y,p_face,variant,ts)
 on conflict(user_id) do update set room_owner=excluded.room_owner,session_id=excluded.session_id,visit_id=excluded.visit_id,x=excluded.x,y=excluded.y,face=excluded.face,avatar_variant=excluded.avatar_variant,seen_at=excluded.seen_at
 where jp_private.village_room_presence.session_id is distinct from excluded.session_id
 or jp_private.village_room_presence.visit_id is distinct from excluded.visit_id or jp_private.village_room_presence.room_owner is distinct from excluded.room_owner
 or jp_private.village_room_presence.seen_at<ts-interval '600 milliseconds';
 delete from jp_private.village_room_presence where seen_at<ts-interval '30 seconds';
 -- Every returned member must still have a live social session in this room, an active membership,
 -- and (for visitors) a valid visit and current privacy/interaction permissions.
 select coalesce(jsonb_agg(jsonb_build_object('id',q.contact_id,'label',q.label,'x',q.x,'y',q.y,'face',q.face,'avatar_role',q.avatar_role,'avatar_variant',q.avatar_variant,'equipment',q.equipment,'host',q.user_id=owner_id) order by q.seen_at desc),'[]'::jsonb)
 into result from (
   select p.user_id,p.x,p.y,p.face,p.avatar_variant,p.seen_at,s.contact_id,s.label,
     case when m.role='teacher' and m.teacher_slot='priest' then 'priest' else m.role end as avatar_role,
     coalesce((select jsonb_object_agg(eq.slot,eq.item_id) from jp_private.village_seasonal_equipment eq where eq.user_id=p.user_id
       and exists(select 1 from jp_private.village_shop_purchases k where k.item_id=eq.item_id and
        ((m.role='student' and k.student_id=m.student_id) or (m.role='guardian' and k.guardian_id=p.user_id) or (m.role='teacher' and k.teacher_id=p.user_id)))),'{}'::jsonb) as equipment
   from jp_private.village_room_presence p
   join jp_private.village_social_presence s on s.user_id=p.user_id and s.session_id=p.session_id and s.scene='room' and s.seen_at>=ts-interval '35 seconds'
   join public.jp_memberships m on m.user_id=p.user_id and m.active
   where public_room and p.room_owner=owner_id and p.user_id<>me and p.seen_at>=ts-interval '7 seconds'
    and jp_private.village_room_allowed(me,p.user_id)
    and ((p.user_id=owner_id and p.visit_id is null and not exists(select 1 from jp_private.village_room_visits v where v.visitor=p.user_id and v.session_id=p.session_id and v.seen_at>=ts-interval '35 seconds'))
      or (p.user_id<>owner_id and p.visit_id is not null and jp_private.village_room_allowed(p.user_id,owner_id)
       and exists(select 1 from jp_private.village_room_visits v where v.visitor=p.user_id and v.host=owner_id and v.session_id=p.session_id and v.visit_id=p.visit_id and v.seen_at>=ts-interval '35 seconds')))
   order by p.seen_at desc limit 30
 ) q;
 return jsonb_build_object('active',true,'peers',result);
end $$;
revoke all on function jp_private.village_room_pulse(uuid,uuid,integer,integer,text,text,boolean) from public,anon,authenticated;
grant execute on function jp_private.village_room_pulse(uuid,uuid,integer,integer,text,text,boolean) to authenticated;
create function public.jp_village_room_pulse(p_session uuid,p_visit uuid,p_x integer,p_y integer,p_face text,p_variant text,p_leave boolean default false)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_room_pulse(p_session,p_visit,p_x,p_y,p_face,p_variant,p_leave) $$;
revoke all on function public.jp_village_room_pulse(uuid,uuid,integer,integer,text,text,boolean) from public,anon,authenticated;
grant execute on function public.jp_village_room_pulse(uuid,uuid,integer,integer,text,text,boolean) to authenticated;