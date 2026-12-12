-- =====================================================================
-- 진우볼링 명단 사이트 · 2차 마이그레이션
--   1) 역할에 'officer'(상주회장·이사) 추가
--   2) officer 는 admin 과 거의 같은 권한 (명단·제목·사진·클럽추가 전체)
--   3) 클럽장은 자기 클럽 이름으로 팀을 하나 더 만들 수 있음 (임팩트 → 임팩트 2팀)
-- SQL Editor 에서 한 번 실행. 여러 번 실행해도 안전.
-- =====================================================================

-- 1) 역할 체크 제약에 officer 추가
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('admin', 'officer', 'captain', 'member'));

-- 2) '임원' 판정 함수 (admin + officer)
create or replace function public.is_staff()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select p.role in ('admin', 'officer') from public.profiles p where p.id = auth.uid()), false);
$$;
grant execute on function public.is_staff() to anon, authenticated;

-- 3) roster_data : 임원은 전체, 클럽장은 자기 클럽(+ 자기 클럽 이름으로 시작하는 팀)
drop policy if exists roster_insert on public.roster_data;
drop policy if exists roster_update on public.roster_data;
drop policy if exists roster_delete on public.roster_data;

create policy roster_insert on public.roster_data
  for insert to authenticated
  with check (
    public.is_staff()
    or (public.my_club() <> ''
        and (id = 'club:' || public.my_club()
             or id like 'club:' || public.my_club() || '%'))
  );

create policy roster_update on public.roster_data
  for update to authenticated
  using (
    public.is_staff()
    or (public.my_club() <> ''
        and (id = 'club:' || public.my_club()
             or id like 'club:' || public.my_club() || '%'))
  )
  with check (
    public.is_staff()
    or (public.my_club() <> ''
        and (id = 'club:' || public.my_club()
             or id like 'club:' || public.my_club() || '%'))
  );

create policy roster_delete on public.roster_data
  for delete to authenticated using (public.is_staff());

-- 4) photos 삭제 : 임원도 가능
drop policy if exists photos_delete on public.photos;
create policy photos_delete on public.photos
  for delete to authenticated
  using (auth.uid() = user_id or public.is_staff());

-- 5) Storage 사진 삭제 : 임원도 가능
drop policy if exists bowling_photos_delete on storage.objects;
create policy bowling_photos_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'bowling-photos'
         and (owner::text = auth.uid()::text or public.is_staff()));

-- 6) 확인
select role, count(*) from public.profiles group by role order by role;
