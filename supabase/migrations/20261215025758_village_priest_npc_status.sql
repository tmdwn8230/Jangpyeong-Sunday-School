create table jp_private.village_priest_state (
 user_id uuid primary key references auth.users(id) on delete cascade,
 seen_at timestamptz,
 appearance jsonb not null default '{}'::jsonb
);
alter table jp_private.village_priest_state enable row level security;
revoke all on table jp_private.village_priest_state from public,anon,authenticated;
create function jp_private.village_priest_status(p_heartbeat boolean default false,p_appearance jsonb default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); priest uuid; result jsonb; ts timestamptz:=clock_timestamp();
begin
 if me is null or coalesce((select auth.jwt())->>'is_anonymous','false')<>'false' or not exists(select 1 from public.jp_memberships m where m.user_id=me and m.active and m.role in ('student','teacher','guardian')) then raise exception 'not authorized' using errcode='42501'; end if;
 select m.user_id into priest from public.jp_memberships m where m.active and m.role='teacher' and m.teacher_slot='priest' limit 1;
 if p_heartbeat is true or p_appearance is not null then
  if priest is distinct from me then raise exception 'not authorized' using errcode='42501'; end if;
  if p_appearance is not null then
   if jsonb_typeof(p_appearance)<>'object' or octet_length(p_appearance::text)>1024 then raise exception 'invalid appearance' using errcode='22023'; end if;
   if (select count(*) from jsonb_object_keys(p_appearance))<>7 or not (
    coalesce(p_appearance->>'hairStyle','') in ('wavy-short','short','side-part','bob','long','braids','bun') and
    coalesce(p_appearance->>'hairColor','') in ('brown','black','chestnut','blond','silver','lavender','pink') and
    coalesce(p_appearance->>'eyeShape','') in ('round','soft','narrow') and
    coalesce(p_appearance->>'eyeColor','') in ('brown','black','purple','blue','green') and
    coalesce(p_appearance->>'skin','') in ('light','peach','warm','brown') and
    coalesce(p_appearance->>'face','') in ('round','soft','oval') and
    coalesce(p_appearance->>'glasses','') in ('none','round')
   ) then raise exception 'invalid appearance' using errcode='22023'; end if;
  end if;
  insert into jp_private.village_priest_state(user_id,seen_at,appearance) values(me,case when p_heartbeat is true then ts else null end,coalesce(p_appearance,'{}'::jsonb))
  on conflict(user_id) do update set seen_at=case when p_heartbeat is true then ts else jp_private.village_priest_state.seen_at end,appearance=coalesce(p_appearance,jp_private.village_priest_state.appearance);
 end if;
 select jsonb_build_object('online',coalesce(s.seen_at>=ts-interval '35 seconds',false),'appearance',coalesce(s.appearance,'{}'::jsonb)) into result from jp_private.village_priest_state s where s.user_id=priest;
 return coalesce(result,jsonb_build_object('online',false,'appearance','{}'::jsonb));
end; $$;
revoke all on function jp_private.village_priest_status(boolean,jsonb) from public,anon,authenticated;
grant execute on function jp_private.village_priest_status(boolean,jsonb) to authenticated;
create function public.jp_village_priest_status(p_heartbeat boolean default false,p_appearance jsonb default null)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_priest_status(p_heartbeat,p_appearance) $$;
revoke all on function public.jp_village_priest_status(boolean,jsonb) from public,anon,authenticated;
grant execute on function public.jp_village_priest_status(boolean,jsonb) to authenticated;
