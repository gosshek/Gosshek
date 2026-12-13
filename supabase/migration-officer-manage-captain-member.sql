-- =====================================================================
-- 진우볼링 명단 사이트 · 9차 마이그레이션
--   상주임원(officer)이 가입한 사람을 '클럽장(captain)' 또는 '일반(member)'으로 바꿀 수 있게
--
--   · 관리자(admin)    : 지금처럼 모든 계정의 역할·소속 클럽·편집 메뉴 변경
--   · 상주임원(officer): '회원'/'클럽장' 계정만 → '회원' 또는 '클럽장'으로 변경
--                        (소속 클럽·편집 메뉴 포함). 관리자·상주임원 계정은 읽기만.
--                        자기 자신을 포함해 admin/officer 로 올리는 시도는 DB가 거부.
--                        계정 삭제(RPC admin_delete_user)는 계속 관리자 전용.
--   · 클럽장·일반 회원 : 역할·편집 메뉴 변경 불가(기존 그대로)
-- SQL Editor 에서 한 번 실행. 여러 번 실행해도 안전.
-- =====================================================================

-- 1) '상주임원인가' 판정 함수 -------------------------------------------
create or replace function public.is_officer()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select p.role = 'officer' from public.profiles p where p.id = auth.uid()), false);
$$;
grant execute on function public.is_officer() to anon, authenticated;

-- 2) profiles UPDATE 정책 — 상주임원용 정책 한 줄 --------------------------
--    USING     : 지금 행의 역할이 회원/클럽장일 때만 보인다
--                → 관리자·상주임원 행은 상주임원에게 아예 보이지 않아 수정 불가
--    WITH CHECK : 바뀐 뒤에도 역할이 회원/클럽장이어야 한다
--                → admin/officer 로 승격하는 UPDATE 는 403
drop policy if exists profiles_update_officer on public.profiles;
create policy profiles_update_officer on public.profiles
  for update to authenticated
  using (public.is_officer() and role in ('member', 'captain'))
  with check (public.is_officer() and role in ('member', 'captain'));

-- 3) guard_profile_role() 트리거 — DB 레벨 최종 방어선 ----------------------
--    (RLS 를 우회하는 경로가 생겨도 역할 승격·임원 계정 수정은 여기서 막힙니다)
create or replace function public.guard_profile_role()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.id is distinct from old.id then
    raise exception 'profile id cannot be changed';
  end if;

  if not public.is_admin() then
    if public.is_officer() then
      /* 상주임원: 회원·클럽장 → 회원·클럽장 사이의 변경만 허용.
         소속 클럽·편집 메뉴도 같은 대상에게만.
         관리자·임원 계정이거나 admin/officer 로 승격하는 변경은 무조건 차단. */
      if (new.role      is distinct from old.role)
      or (new.perms     is distinct from old.perms)
      or (new.club_name is distinct from old.club_name) then
        if old.role not in ('member', 'captain')
        or new.role not in ('member', 'captain') then
          raise exception 'officer can only manage member/captain accounts'
            using errcode = '42501';
        end if;
      end if;
    else
      /* 클럽장·일반 회원: 역할·편집 메뉴 변경 불가 (기존 규칙 그대로) */
      if new.role is distinct from old.role then
        raise exception 'only admin can change role' using errcode = '42501';
      end if;
      if new.perms is distinct from old.perms then
        raise exception 'only admin can change permissions' using errcode = '42501';
      end if;
      if old.role in ('admin', 'officer') or new.role in ('admin', 'officer') then
        raise exception 'only admin can change staff accounts' using errcode = '42501';
      end if;
    end if;
  end if;

  /* 마지막 관리자는 강등 금지 (기존 규칙 그대로) */
  if old.role = 'admin' and new.role <> 'admin' then
    if (select count(*) from public.profiles where role = 'admin' and id <> old.id) = 0 then
      raise exception 'cannot demote the last admin';
    end if;
  end if;

  return new;
end $$;

drop trigger if exists guard_profile_role on public.profiles;
create trigger guard_profile_role
  before update on public.profiles
  for each row execute function public.guard_profile_role();

-- 4) 확인 (읽기 전용) ------------------------------------------------------
select policyname, cmd, qual, with_check
  from pg_policies
 where schemaname = 'public' and tablename = 'profiles'
 order by policyname;

select display_name, role, club_name, perms
  from public.profiles
 order by created_at;
