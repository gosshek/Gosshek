-- =====================================================================
-- 진우볼링 명단 사이트 · 7차 마이그레이션
--   클럽장(captain)의 3인조 저장 권한 기본값을 화면과 맞춥니다.
--
--   문제: 화면(index.html · permAllows)은 "클럽장이면 3인조(trio12·trio3) 편집 기본 허용,
--         perms 에 false 를 넣었을 때만 차단"으로 동작하는데,
--         DB 함수 menu_allowed() 는 클럽장의 3인조를 기본 '차단'으로 판정했습니다.
--         → 새 클럽장 계정(perms = {})을 만들면 편집창은 열리는데 저장이 403(RLS)으로 막힘.
--
--   고침: menu_allowed() 한 곳만 바꿉니다. 정책(RLS)은 그대로.
--     · admin    : 항상 허용
--     · officer  : 기본 허용 (perms 에 false 면 차단)              — 기존과 같음
--     · captain  : 3인조(trio12·trio3)만 기본 허용 (false 면 차단)
--                  혼성(mixed)·스카치(scotch)·새 메뉴(custom_*)는 perms 에 true 가 있어야 허용 — 기존과 같음
--                  자기 클럽 범위 제한은 정책의 my_club() 검사가 그대로 합니다.
--     · member   : perms 에 true 가 있을 때만 허용                 — 기존과 같음
--     예전 설정({trio:true/false})도 새 키(trio12/trio3)로 읽어 줍니다.
--
--   ⚠️ 이 파일은 5차(migration-admin-delete-dynamic-menu-perms.sql)의 함수 정의를 덮어씁니다.
--      5차 파일을 다시 실행하면 클럽장 기본값이 '차단'으로 되돌아가니, 함수는 이 파일을 쓰세요.
--   ⚠️ 10차(migration-member-readonly-captain-all-menus.sql)에서 menu_allowed() 가 다시 바뀌었습니다.
--      이제 클럽장은 3인조뿐 아니라 접수 메뉴 전체가 기본 허용이고, 일반 회원은 무조건 차단입니다.
--      함수는 10차 파일을 쓰세요. (이 파일을 다시 실행하면 클럽장이 3인조만 허용으로 돌아갑니다)
--   SQL Editor 에서 한 번 실행. 여러 번 실행해도 안전. (데이터는 건드리지 않습니다)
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
  v_role text;
  v_perms jsonb;
  v_val text;
begin
  select p.role, coalesce(p.perms, '{}'::jsonb)
    into v_role, v_perms
    from public.profiles p
   where p.id = auth.uid();

  if v_role is null then
    return false;
  end if;
  if v_role = 'admin' then
    return true;
  end if;

  v_val := v_perms->>k;
  if v_val is null and k in ('trio12', 'trio3') then
    v_val := v_perms->>'trio';   -- 예전 한 덩어리 키 호환
  end if;

  if v_role = 'officer' then
    return coalesce(v_val, 'true') <> 'false';
  end if;

  -- 클럽장: 3인조만 기본 허용 (화면 permAllows 와 같은 규칙)
  if v_role = 'captain' and k in ('trio12', 'trio3') then
    return coalesce(v_val, 'true') <> 'false';
  end if;

  return coalesce(v_val, 'false') = 'true';
end
$$;

grant execute on function public.menu_allowed(text) to anon, authenticated;

-- 2) 확인 : 함수 정의 + 현재 계정별 권한 (읽기 전용) --------------------
select pg_get_functiondef('public.menu_allowed(text)'::regprocedure) as def;
select display_name, role, club_name, perms from public.profiles order by created_at;

--
-- 3) 역할별 동작 점검은 work/menu-allowed-verify.sql 을 쓰세요.
--    (한 트랜잭션 안에서 perms 를 잠깐 바꿔 32가지 경우를 확인하고 ROLLBACK 합니다)
--
