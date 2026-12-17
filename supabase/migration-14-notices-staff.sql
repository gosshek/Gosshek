-- =====================================================================
-- 14차: 📢 공지사항 작성·수정·삭제를 상주임원(is_staff)에게도 허용
-- 프로젝트: jinwoo-bowling (xcfeppwchecuoemxngkv)
-- Supabase SQL Editor 에서 실행합니다. (여러 번 실행해도 안전)
--
--   notices 의 insert / update / delete RLS 정책을 is_admin() → is_staff() 로 바꿉니다.
--   (is_staff() = profiles.role in ('admin','officer') — 관리자 + 상주임원)
--   읽기(select)는 지금처럼 누구나 가능합니다.
-- =====================================================================

drop policy if exists notices_insert on public.notices;
create policy notices_insert on public.notices
  for insert to authenticated with check (public.is_staff());

drop policy if exists notices_update on public.notices;
create policy notices_update on public.notices
  for update to authenticated using (public.is_staff()) with check (public.is_staff());

drop policy if exists notices_delete on public.notices;
create policy notices_delete on public.notices
  for delete to authenticated using (public.is_staff());

-- 확인
select policyname, cmd, roles, qual, with_check
from pg_policies
where schemaname = 'public' and tablename = 'notices'
order by cmd;
