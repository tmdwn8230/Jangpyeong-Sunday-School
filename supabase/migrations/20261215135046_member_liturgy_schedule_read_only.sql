create function jp_private.member_liturgy_schedule(p_month date)
returns table(service_date date,mass text,role text,slot smallint,assigned_name text)
language sql stable security definer set search_path='' as $$
 select l.service_date,l.mass,l.role,l.slot,coalesce(nullif(s.name,''),nullif(a.name,''),'배정자')
 from public.jp_liturgy l
 left join public.jp_students s on l.assigned='s:'||s.id::text
 left join public.jp_applications a on l.assigned='t:'||a.user_id::text
 where (select auth.uid()) is not null and (select jp_private.is_member())
 and p_month=date_trunc('month',p_month)::date and p_month between date '2000-01-01' and date '2100-01-01'
 and l.service_date>=p_month and l.service_date<(p_month+interval '1 month')::date
 and l.mass='주일학교 미사'
 order by l.service_date,l.role,l.slot
$$;
revoke all on function jp_private.member_liturgy_schedule(date) from public,anon,authenticated;
grant execute on function jp_private.member_liturgy_schedule(date) to authenticated;
create function public.jp_member_liturgy_schedule(p_month date)
returns table(service_date date,mass text,role text,slot smallint,assigned_name text)
language sql stable security invoker set search_path='' as $$
 select * from jp_private.member_liturgy_schedule(p_month)
$$;
revoke all on function public.jp_member_liturgy_schedule(date) from public,anon,authenticated;
grant execute on function public.jp_member_liturgy_schedule(date) to authenticated;