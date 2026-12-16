-- Approved members may see only the display names of assigned class teachers.
create function jp_private.class_teacher_display()
returns table(class_id smallint, teacher_role text, teacher_name text)
language sql stable security definer set search_path='' as $$
  select s.class_id, s.label, cm.label
  from public.jp_teacher_slots s
  left join public.jp_memberships m on m.teacher_slot=s.id and m.role='teacher' and m.active
  left join lateral jp_private.chat_member(m.user_id) cm on cm.role='teacher'
  where s.class_id is not null and s.id in ('A','B','C','D','E','F','G')
    and auth.uid() is not null and exists(select 1 from jp_private.chat_member(auth.uid()))
  order by s.class_id, s.id
$$;
revoke all on function jp_private.class_teacher_display() from public,anon,authenticated;
grant execute on function jp_private.class_teacher_display() to authenticated;
create function public.jp_class_teacher_display()
returns table(class_id smallint, teacher_role text, teacher_name text)
language sql stable security invoker set search_path='' as $$
  select * from jp_private.class_teacher_display()
$$;
revoke all on function public.jp_class_teacher_display() from public,anon,authenticated;
grant execute on function public.jp_class_teacher_display() to authenticated;
