create or replace function jp_private.chat_member(p_user uuid) returns table(uid uuid,role text,class_id smallint,label text,teacher_slot text) language sql stable security definer set search_path='' as $$
select m.user_id,m.role,case when m.role='teacher' then t.class_id when m.role='student' then s.class_id end,
concat_ws(' ',coalesce(nullif(btrim(case when m.role='student' then s.name else a.name end),''),case m.role when 'teacher' then '교사' when 'student' then '학생' else '학부모' end),nullif(btrim(case when m.role='student' then coalesce(nullif(btrim(s.baptism_name),''),a.baptism_name) else a.baptism_name end),''),case when m.role='teacher' and m.teacher_slot='priest' then '신부님' when m.role='teacher' then '선생님' end),m.teacher_slot
from public.jp_memberships m join auth.users u on u.id=m.user_id
left join public.jp_teacher_slots t on t.id=m.teacher_slot left join public.jp_students s on s.id=m.student_id
left join public.jp_applications a on a.user_id=m.user_id
where m.user_id=p_user and m.active and u.email_confirmed_at is not null and (u.banned_until is null or u.banned_until<=now()) and not coalesce(u.is_anonymous,false)
and (m.role='teacher' or (m.role='student' and s.active) or (m.role='guardian' and exists(select 1 from public.jp_guardian_links g join public.jp_students st on st.id=g.student_id and st.active where g.guardian_id=m.user_id)))
$$;
-- Refresh display labels of existing messages for currently approved members; preserve messages and departed authors.
update public.jp_chat_messages m set author_label=x.label from (select distinct author_id from public.jp_chat_messages) a cross join lateral jp_private.chat_member(a.author_id) x where m.author_id=x.uid and m.author_label is distinct from x.label;
