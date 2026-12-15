begin;
create table jp_private.village_presence (
 user_id uuid primary key references auth.users(id) on delete cascade,
 player_id uuid not null unique default gen_random_uuid(),
 x integer not null check(x between 0 and 1536),
 y integer not null check(y between 0 and 1024),
 face text not null check(face in ('down','up','left','right')),
 seen_at timestamptz not null default now()
);
alter table jp_private.village_presence enable row level security;
revoke all on table jp_private.village_presence from public,anon,authenticated;
create index village_presence_seen_idx on jp_private.village_presence(seen_at);
create function jp_private.village_pulse(p_x integer,p_y integer,p_face text,p_leave boolean default false)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); ts timestamptz:=clock_timestamp(); result jsonb;
begin
 if me is null or coalesce((select auth.jwt())->>'is_anonymous','false')<>'false' or not exists(select 1 from public.jp_memberships m where m.user_id=me and m.active and m.role in ('student','teacher')) then raise exception 'not authorized' using errcode='42501'; end if;
 if p_leave is true then delete from jp_private.village_presence where user_id=me; return '[]'::jsonb; end if;
 if p_x is null or p_y is null or p_face is null or p_x not between 0 and 1536 or p_y not between 0 and 1024 or p_face not in ('down','up','left','right') then raise exception 'invalid position' using errcode='22023'; end if;
 insert into jp_private.village_presence(user_id,x,y,face,seen_at) values(me,p_x,p_y,p_face,ts)
 on conflict(user_id) do update set x=excluded.x,y=excluded.y,face=excluded.face,seen_at=excluded.seen_at,
 player_id=case when jp_private.village_presence.seen_at<ts-interval '12 seconds' then gen_random_uuid() else jp_private.village_presence.player_id end
 where jp_private.village_presence.seen_at<ts-interval '600 milliseconds';
 delete from jp_private.village_presence where seen_at<ts-interval '30 seconds';
 select coalesce(jsonb_agg(jsonb_build_object('id',p.player_id,'x',p.x,'y',p.y,'face',p.face)),'[]'::jsonb) into result
 from (select v.player_id,v.x,v.y,v.face from jp_private.village_presence v join public.jp_memberships m on m.user_id=v.user_id and m.active and m.role in ('student','teacher') where v.user_id<>me and v.seen_at>=ts-interval '12 seconds' order by v.seen_at desc limit 100) p;
 return result;
end; $$;
revoke all on function jp_private.village_pulse(integer,integer,text,boolean) from public,anon,authenticated;
grant execute on function jp_private.village_pulse(integer,integer,text,boolean) to authenticated;
create function public.jp_village_pulse(p_x integer,p_y integer,p_face text,p_leave boolean default false)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_pulse(p_x,p_y,p_face,p_leave) $$;
revoke all on function public.jp_village_pulse(integer,integer,text,boolean) from public,anon,authenticated;
grant execute on function public.jp_village_pulse(integer,integer,text,boolean) to authenticated;
commit;
