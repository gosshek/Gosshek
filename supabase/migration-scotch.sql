-- =====================================================================
-- 진우볼링 명단 사이트 · 3차 마이그레이션
--   1) 클럽장(captain)도 2인조 스카치 명단(roster_data.id = 'scotch')을 저장할 수 있게
--   2) 기존 클럽 정책(club:<내클럽>%)은 그대로 유지, 일반 member 는 계속 읽기만 가능
-- SQL Editor 에서 한 번 실행. 여러 번 실행해도 안전.
-- =====================================================================

drop policy if exists roster_insert on public.roster_data;
drop policy if exists roster_update on public.roster_data;

-- INSERT : 임원(admin·officer)은 전체 / 클럽장은 자기 클럽(+ 자기 클럽 팀) + 'scotch'
create policy roster_insert on public.roster_data
  for insert to authenticated
  with check (
    public.is_staff()
    or (public.my_club() <> ''
        and (id = 'club:' || public.my_club()
             or id like 'club:' || public.my_club() || '%'
             or id = 'scotch'))
  );

-- UPDATE : 위와 같은 범위
create policy roster_update on public.roster_data
  for update to authenticated
  using (
    public.is_staff()
    or (public.my_club() <> ''
        and (id = 'club:' || public.my_club()
             or id like 'club:' || public.my_club() || '%'
             or id = 'scotch'))
  )
  with check (
    public.is_staff()
    or (public.my_club() <> ''
        and (id = 'club:' || public.my_club()
             or id like 'club:' || public.my_club() || '%'
             or id = 'scotch'))
  );

-- 확인 : 정책 목록과 현재 행
select policyname, cmd, qual, with_check
from pg_policies
where schemaname = 'public' and tablename = 'roster_data'
order by policyname;

select id, author_name, updated_at from public.roster_data order by id;
