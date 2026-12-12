-- =====================================================================
-- 진우볼링 명단 사이트 · 3차 마이그레이션 (메뉴별 편집 권한)
--   1) profiles.perms (jsonb) — 키: trio / mixed / scotch (각각 boolean)
--   2) roster_data RLS 를 메뉴별로 정교화
--        - admin·officer : 모든 행
--        - club:<내클럽>% : 클럽장(기본 3인조, perms.trio=false 면 차단)
--        - mixed         : perms.mixed = true 인 사람만
--        - scotch        : perms.scotch = true 인 사람만 (클럽장이라도 기본은 불가)
--   3) 역할·권한 변경은 관리자만 (가드 트리거 보강)
-- SQL Editor 에서 한 번 실행. 여러 번 실행해도 안전.
-- =====================================================================

-- 1) perms 컬럼 + 컬럼 권한 (읽기: 로그인 회원, 쓰기: 관리자만 트리거로 제한)
alter table public.profiles add column if not exists perms jsonb not null default '{}'::jsonb;
grant select (perms) on public.profiles to authenticated;
grant update (perms) on public.profiles to authenticated;

-- 2) 내 권한 읽기 함수 (RLS 안에서 사용)
create or replace function public.my_perms()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select p.perms from public.profiles p where p.id = auth.uid()), '{}'::jsonb);
$$;
grant execute on function public.my_perms() to anon, authenticated;

-- 3) 역할·권한 가드: 관리자만 role / perms 변경 가능
create or replace function public.guard_profile_role()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.id is distinct from old.id then
    raise exception 'profile id cannot be changed';
  end if;
  if not public.is_admin() then
    if new.role is distinct from old.role then
      raise exception 'only admin can change role';
    end if;
    if new.perms is distinct from old.perms then
      raise exception 'only admin can change permissions';
    end if;
  end if;
  if old.role = 'admin' and new.role <> 'admin' then
    if (select count(*) from public.profiles where role = 'admin' and id <> old.id) = 0 then
      raise exception 'cannot demote the last admin';
    end if;
  end if;
  return new;
end $$;

-- 4) roster_data : 메뉴별 쓰기 정책
drop policy if exists roster_insert on public.roster_data;
drop policy if exists roster_update on public.roster_data;

create policy roster_insert on public.roster_data
  for insert to authenticated
  with check (
    public.is_staff()
    or (id = 'mixed'  and public.my_perms()->>'mixed'  = 'true')
    or (id = 'scotch' and public.my_perms()->>'scotch' = 'true')
    or (
      public.my_club() <> ''
      and (id = 'club:' || public.my_club() or id like 'club:' || public.my_club() || '%')
      and (
        (public.my_role() = 'captain' and coalesce(public.my_perms()->>'trio', 'true') <> 'false')
        or public.my_perms()->>'trio' = 'true'
      )
    )
  );

create policy roster_update on public.roster_data
  for update to authenticated
  using (
    public.is_staff()
    or (id = 'mixed'  and public.my_perms()->>'mixed'  = 'true')
    or (id = 'scotch' and public.my_perms()->>'scotch' = 'true')
    or (
      public.my_club() <> ''
      and (id = 'club:' || public.my_club() or id like 'club:' || public.my_club() || '%')
      and (
        (public.my_role() = 'captain' and coalesce(public.my_perms()->>'trio', 'true') <> 'false')
        or public.my_perms()->>'trio' = 'true'
      )
    )
  )
  with check (
    public.is_staff()
    or (id = 'mixed'  and public.my_perms()->>'mixed'  = 'true')
    or (id = 'scotch' and public.my_perms()->>'scotch' = 'true')
    or (
      public.my_club() <> ''
      and (id = 'club:' || public.my_club() or id like 'club:' || public.my_club() || '%')
      and (
        (public.my_role() = 'captain' and coalesce(public.my_perms()->>'trio', 'true') <> 'false')
        or public.my_perms()->>'trio' = 'true'
      )
    )
  );

-- 확인
select policyname, cmd from pg_policies where schemaname = 'public' and tablename = 'roster_data' order by policyname;
select display_name, role, club_name, perms from public.profiles order by created_at;
