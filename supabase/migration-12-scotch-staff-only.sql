-- =====================================================================
-- 진우볼링 명단 사이트 · 12차 마이그레이션 (2026-12-14)
--   🔒 2인조 스카치 명단은 관리자(admin)·상주임원(officer)만 저장할 수 있게 잠급니다.
--
--   증상: 클럽장(captain) 계정에서 2인조 스카치 탭의 전체 명단 편집창이 열려
--         다른 클럽 선수·마감일까지 고칠 수 있었습니다.
--   원인: 11차 정책이 `id = 'scotch' and public.menu_allowed('scotch')` 로 열어 두었고,
--         menu_allowed('scotch') 는 클럽장에게 기본 허용(true)이었습니다.
--
--   바뀌는 규칙 (roster_data 한 테이블 · insert/update 만)
--     · admin / officer : 지금과 똑같이 모든 key 100% 가능 (is_staff())
--     · captain         : 자기 클럽(club:<내클럽>, club:<내클럽>…팀, del:<내클럽>…)만
--                         → id='scotch' 는 저장·수정 불가 (RLS 거부)
--     · member          : 쓰기 불가
--     · 삭제(delete) 정책은 11차 그대로 (스카치는 삭제 UI 자체가 없습니다)
--
--   SQL Editor 에서 한 번 실행. 여러 번 실행해도 안전. (데이터는 건드리지 않음)
-- =====================================================================

drop policy if exists roster_insert on public.roster_data;
create policy roster_insert on public.roster_data
  for insert to authenticated
  with check (
    public.is_staff()
    or (id = 'mixed'  and public.menu_allowed('mixed'))
    or (left(id, 7) = 'custom_' and public.menu_allowed(id))
    or (
      public.my_club() <> ''
      and (public.menu_allowed('trio12') or public.menu_allowed('trio3'))
      and (
        id = 'club:' || public.my_club()
        or id like 'club:' || public.my_club() || '%'
        or id like 'del:'  || public.my_club() || '%'
      )
    )
  );

drop policy if exists roster_update on public.roster_data;
create policy roster_update on public.roster_data
  for update to authenticated
  using (
    public.is_staff()
    or (id = 'mixed'  and public.menu_allowed('mixed'))
    or (left(id, 7) = 'custom_' and public.menu_allowed(id))
    or (
      public.my_club() <> ''
      and (public.menu_allowed('trio12') or public.menu_allowed('trio3'))
      and (
        id = 'club:' || public.my_club()
        or id like 'club:' || public.my_club() || '%'
        or id like 'del:'  || public.my_club() || '%'
      )
    )
  )
  with check (
    public.is_staff()
    or (id = 'mixed'  and public.menu_allowed('mixed'))
    or (left(id, 7) = 'custom_' and public.menu_allowed(id))
    or (
      public.my_club() <> ''
      and (public.menu_allowed('trio12') or public.menu_allowed('trio3'))
      and (
        id = 'club:' || public.my_club()
        or id like 'club:' || public.my_club() || '%'
        or id like 'del:'  || public.my_club() || '%'
      )
    )
  );

-- 확인 (읽기 전용)
select policyname, cmd, qual, with_check
  from pg_policies
 where schemaname = 'public' and tablename = 'roster_data'
 order by cmd, policyname;
