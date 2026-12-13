-- =====================================================================
-- 진우볼링 명단 사이트 · 10차 마이그레이션
--   일반 회원은 모니터링(보기) 전용, 클럽장은 접수 메뉴 전체 기본 허용
--
--   요청: "일반회원은 모니터링 보는거만 가능하고 / 클럽장은 자기클럽 접수처는 다 가능하게"
--
--   바뀌는 것 (함수 menu_allowed() 한 곳):
--     · member    : 언제나 false — perms 에 true 가 남아 있어도 명단 쓰기 불가
--                   (방명록·추가접수처럼 별도 테이블로 된 ‘누구나 쓰는 게시판’ 정책은 그대로)
--     · captain   : 접수 메뉴(trio12·trio3·mixed·scotch·custom_*) 전체 기본 허용
--                   perms 에 false 를 넣은 메뉴만 차단 (예전엔 3인조만 기본 허용이었음)
--                   소속 클럽(club_name)이 비어 있으면 false — 접수처 범위가 없으므로
--     · officer   : 기존과 같음 (기본 허용, perms false 면 차단)
--     · admin     : 항상 허용
--   자기 클럽 범위 제한은 RLS 정책(6차)의 my_club() 검사가 그대로 합니다.
--     · 3인조: id = 'club:<내클럽>' 또는 'club:<내클럽>%' 행만 추가·수정, 삭제도 같은 범위
--     · 혼성·스카치·커스텀: 클럽장도 메뉴 권한이 있으면 쓰되, 화면이 저장 직전 최신 DB를
--       다시 읽어 다른 클럽 몫은 그대로 두고 내 클럽 몫만 합쳐 저장합니다(mergeCaptainMixed 등)
--
--   ⚠️ 5차·7차 파일의 함수 정의를 덮어씁니다. 함수는 이 파일(10차)을 쓰세요.
--   SQL Editor 에서 한 번 실행. 여러 번 실행해도 안전. (profiles·roster 데이터는 건드리지 않습니다)
-- =====================================================================

-- 1) 메뉴 권한 판정 함수 ---------------------------------------------
create or replace function public.menu_allowed(k text)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_role  text;
  v_perms jsonb;
  v_club  text;
  v_val   text;
begin
  select p.role, coalesce(p.perms, '{}'::jsonb), coalesce(btrim(p.club_name), '')
    into v_role, v_perms, v_club
    from public.profiles p
   where p.id = auth.uid();

  if v_role is null then
    return false;
  end if;

  /* 관리자: 항상 허용 */
  if v_role = 'admin' then
    return true;
  end if;

  /* 일반 회원: 모니터링(보기) 전용 — 편집 메뉴는 항상 차단 */
  if v_role = 'member' then
    return false;
  end if;

  /* 클럽장은 소속 클럽이 있어야 접수처 역할을 할 수 있음 */
  if v_role = 'captain' and v_club = '' then
    return false;
  end if;

  v_val := v_perms->>k;
  if v_val is null and k in ('trio12', 'trio3') then
    v_val := v_perms->>'trio';   -- 예전 한 덩어리 키 호환
  end if;

  /* 상주임원·클럽장: 접수 메뉴 전체 기본 허용 (perms 에 false 로 끈 메뉴만 차단) */
  if v_role in ('officer', 'captain') then
    return coalesce(v_val, 'true') <> 'false';
  end if;

  /* 그 밖의 역할: 명시적으로 허용한 메뉴만 */
  return coalesce(v_val, 'false') = 'true';
end
$$;

grant execute on function public.menu_allowed(text) to anon, authenticated;

-- 2) 확인 (읽기 전용) --------------------------------------------------
select pg_get_functiondef('public.menu_allowed(text)'::regprocedure) as def;

-- 계정별 현재 역할·소속·권한 (menu_allowed 판정의 입력값)
select display_name, role, club_name, perms from public.profiles order by created_at;

-- roster_data 쓰기 정책 목록 (자기 클럽 범위 검사가 그대로인지 확인)
select policyname, cmd from pg_policies
 where schemaname = 'public' and tablename = 'roster_data'
 order by cmd, policyname;
