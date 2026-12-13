-- =====================================================================
-- 진우볼링 명단 사이트 · 6차 마이그레이션
--   ⚠️ 11차(migration-officer-full-access.sql)에서 roster_data 의 insert/update/delete 정책이
--      다시 바뀌었습니다(상주임원 전체 클럽·전체 메뉴 허용). 이 파일을 다시 실행하면
--      상주임원이 타 클럽 명단을 저장할 때 다시 403 이 나므로, 정책은 11차 파일을 쓰세요.
--   명단(3인조 팀) 삭제 권한을 다시 ‘등록한 사람’에게 돌려줍니다.
--     · 관리자(admin)            : 모든 클럽·팀 삭제 가능
--     · 상주임원(officer)        : 3인조 편집 권한이 있으면 모든 클럽·팀 삭제 가능
--     · 클럽장(captain)          : 자기 클럽 행(id = 'club:<내클럽>')과
--                                  자기 클럽 이름으로 시작하는 팀('club:임팩트 2팀')만 삭제 가능
--                                  (타 클럽 행은 여전히 삭제 불가)
--     · 일반 회원(member)        : 삭제 불가
--   기본 클럽을 지우면 화면이 다시 만들어 내지 않도록 ‘del:<클럽>’ 표시 행을 쓰므로,
--   클럽장도 자기 클럽 범위의 'del:' 행은 만들고 지울 수 있게 함께 열어 줍니다.
-- SQL Editor 에서 한 번 실행. 여러 번 실행해도 안전.
-- =====================================================================

-- 1) roster_data : 추가·수정(메뉴 권한대로) + 클럽장 자기 클럽 'del:' 표시 ------
drop policy if exists roster_insert on public.roster_data;
drop policy if exists roster_update on public.roster_data;
drop policy if exists roster_delete on public.roster_data;

create policy roster_insert on public.roster_data
  for insert to authenticated
  with check (
    public.is_admin()
    or (id = 'mixed'  and public.menu_allowed('mixed'))
    or (id = 'scotch' and public.menu_allowed('scotch'))
    or (left(id, 7) = 'custom_' and public.menu_allowed(id))
    or ((id = 'meta' or id = 'site_config' or id like 'del:%') and public.is_staff())
    or (
      public.my_club() <> ''
      and (id = 'club:' || public.my_club() or id like 'club:' || public.my_club() || '%')
      and (public.menu_allowed('trio12') or public.menu_allowed('trio3'))
    )
    or (
      public.my_club() <> ''
      and id like 'del:' || public.my_club() || '%'
      and (public.menu_allowed('trio12') or public.menu_allowed('trio3'))
    )
  );

create policy roster_update on public.roster_data
  for update to authenticated
  using (
    public.is_admin()
    or (id = 'mixed'  and public.menu_allowed('mixed'))
    or (id = 'scotch' and public.menu_allowed('scotch'))
    or (left(id, 7) = 'custom_' and public.menu_allowed(id))
    or ((id = 'meta' or id = 'site_config' or id like 'del:%') and public.is_staff())
    or (
      public.my_club() <> ''
      and (id = 'club:' || public.my_club() or id like 'club:' || public.my_club() || '%')
      and (public.menu_allowed('trio12') or public.menu_allowed('trio3'))
    )
    or (
      public.my_club() <> ''
      and id like 'del:' || public.my_club() || '%'
      and (public.menu_allowed('trio12') or public.menu_allowed('trio3'))
    )
  )
  with check (
    public.is_admin()
    or (id = 'mixed'  and public.menu_allowed('mixed'))
    or (id = 'scotch' and public.menu_allowed('scotch'))
    or (left(id, 7) = 'custom_' and public.menu_allowed(id))
    or ((id = 'meta' or id = 'site_config' or id like 'del:%') and public.is_staff())
    or (
      public.my_club() <> ''
      and (id = 'club:' || public.my_club() or id like 'club:' || public.my_club() || '%')
      and (public.menu_allowed('trio12') or public.menu_allowed('trio3'))
    )
    or (
      public.my_club() <> ''
      and id like 'del:' || public.my_club() || '%'
      and (public.menu_allowed('trio12') or public.menu_allowed('trio3'))
    )
  );

-- 2) 삭제 : 관리자 전체 / 상주임원 전체(3인조 권한) / 클럽장 자기 클럽 팀만 ----
create policy roster_delete on public.roster_data
  for delete to authenticated
  using (
    public.is_admin()
    or (
      public.my_role() = 'officer'
      and (public.menu_allowed('trio12') or public.menu_allowed('trio3'))
    )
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

-- 3) 확인 -------------------------------------------------------------
select policyname, cmd, qual
  from pg_policies
 where schemaname = 'public' and tablename = 'roster_data'
 order by cmd, policyname;

select display_name, role, club_name, perms from public.profiles order by created_at;
