-- =====================================================================
-- 진우볼링 명단 사이트 · 11차 마이그레이션
--   🚨 상주임원(officer)이 ‘모든 클럽 · 모든 메뉴’ 명단을 추가·수정·삭제할 수 있게
--
--   증상: 상주임원(이사) 계정으로 다른 클럽(나포리·브루클린 등) 3인조 명단을 고치고
--         저장하면 "권한이 없어요"(RLS 42501) 오류.
--
--   원인: 6차 마이그레이션의 roster_insert / roster_update 정책이
--         관리자는 public.is_admin() 으로 통과시키지만, 상주임원은
--         my_club() 검사(클럽장용)에만 걸려 있어서 ‘내 소속 클럽’이 아닌
--         club:<다른 클럽> 행을 쓰지 못했습니다.
--         (혼성·스카치·커스텀 메뉴는 menu_allowed() 가 officer 를 허용해 정상,
--          삭제는 6차에서 이미 officer 전체 허용)
--
--   바뀌는 규칙 (roster_data 한 테이블):
--     · admin / officer(상주임원) : 모든 key(club:*, mixed, scotch, custom_*,
--                                    meta, site_config, del:*) 추가·수정·삭제 100%
--                                   → 어떤 클럽 제한도 없습니다.
--     · captain(클럽장)          : 자기 클럽(club:<내클럽>, club:<내클럽>…팀,
--                                   del:<내클럽>…)만, 접수 메뉴 권한이 있을 때
--                                   (3인조·혼성·스카치·커스텀 메뉴 권한 규칙은 그대로)
--     · member(일반 회원)        : 쓰기 불가 (모니터링 전용 — menu_allowed 가 false)
--
--   ⚠️ 이 파일은 6차(migration-captain-delete-own-club.sql)의 roster_data 정책을
--      덮어씁니다. 6차 파일을 다시 실행하면 상주임원 타 클럽 저장이 막히므로,
--      roster_data 쓰기 정책은 이 파일(11차)을 기준으로 쓰세요.
--   SQL Editor 에서 한 번 실행. 여러 번 실행해도 안전.
--   (profiles·roster_data 의 실제 명단 데이터는 건드리지 않습니다 — 정책만 교체)
-- =====================================================================

-- 1) 추가(INSERT) ------------------------------------------------------
--    admin·officer 는 is_staff() 한 줄로 모든 key 통과.
--    그 아래는 클럽장(자기 클럽)·메뉴 권한자용 기존 규칙 그대로.
drop policy if exists roster_insert on public.roster_data;
create policy roster_insert on public.roster_data
  for insert to authenticated
  with check (
    public.is_staff()
    or (id = 'mixed'  and public.menu_allowed('mixed'))
    or (id = 'scotch' and public.menu_allowed('scotch'))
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

-- 2) 수정(UPDATE) ------------------------------------------------------
drop policy if exists roster_update on public.roster_data;
create policy roster_update on public.roster_data
  for update to authenticated
  using (
    public.is_staff()
    or (id = 'mixed'  and public.menu_allowed('mixed'))
    or (id = 'scotch' and public.menu_allowed('scotch'))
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
    or (id = 'scotch' and public.menu_allowed('scotch'))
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

-- 3) 삭제(DELETE) ------------------------------------------------------
--    admin·officer : 모든 key
--    클럽장        : 자기 클럽 행·팀·del: 표시만 (타 클럽 삭제 불가)
drop policy if exists roster_delete on public.roster_data;
create policy roster_delete on public.roster_data
  for delete to authenticated
  using (
    public.is_staff()
    or (
      public.my_role() = 'captain'
      and public.my_club() <> ''
      and (public.menu_allowed('trio12') or public.menu_allowed('trio3'))
      and (
        id like 'club:' || public.my_club() || '%'
        or id like 'del:' || public.my_club() || '%'
      )
    )
  );

-- 4) 확인 (읽기 전용) --------------------------------------------------
select policyname, cmd, qual, with_check
  from pg_policies
 where schemaname = 'public' and tablename = 'roster_data'
 order by cmd, policyname;

select display_name, role, club_name, perms
  from public.profiles
 order by created_at;
