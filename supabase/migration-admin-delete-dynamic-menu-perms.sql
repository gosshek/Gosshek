-- =====================================================================
-- 진우볼링 명단 사이트 · 5차 마이그레이션
--   ⚠️ 6차(migration-captain-delete-own-club.sql)에서 삭제 정책이 바뀌었습니다.
--      이 파일을 다시 실행하면 삭제가 관리자 전용으로 되돌아가니, 삭제 권한은 6차 파일을 쓰세요.
--   ⚠️ 7차(migration-captain-default-trio-perms.sql)에서 menu_allowed() 가 바뀌었습니다.
--      이 파일을 다시 실행하면 클럽장 3인조 권한이 다시 '기본 차단'으로 돌아가니, 함수는 7차 파일을 쓰세요.
--   1) 삭제는 관리자(admin)만 — roster_data / photos / Storage(bowling-photos)
--        · 상주임원(officer)·클럽장(captain)은 DELETE 불가
--        · 클럽장이 팀 이름을 바꾸는 것(=옛 행 삭제)도 막히므로, 화면에서는
--          관리자가 아닌 사람의 클럽/팀 이름 칸을 잠급니다(index.html).
--   2) 메뉴별 편집 권한을 ⚙️ 대회설정의 탭 목록에 맞춰 동적으로:
--        trio12(3인조 1·2조) / trio3(3인조 3조) / mixed(혼성) / scotch(스카치) / custom_<id>(새 메뉴)
--        · 관리자(admin)  : 항상 허용
--        · 상주임원       : 기본 허용(perms 에서 false 로 끄면 차단)
--        · 클럽장         : 3인조만 기본 허용(false 로 끄면 차단)
--        · 그 외          : perms 에 true 가 있을 때만 허용
--      예전 설정({trio:true})도 새 키(trio12/trio3)로 읽어 줍니다.
-- SQL Editor 에서 한 번 실행. 여러 번 실행해도 안전.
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
  return coalesce(v_val, 'false') = 'true';
end
$$;

grant execute on function public.menu_allowed(text) to anon, authenticated;

-- 2) roster_data : 쓰기(추가·수정)는 메뉴 권한대로, 삭제는 관리자만 ------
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
  );

-- 삭제는 오직 관리자
create policy roster_delete on public.roster_data
  for delete to authenticated using (public.is_admin());

-- 3) photos / Storage : 삭제는 관리자만 --------------------------------
drop policy if exists photos_delete on public.photos;
create policy photos_delete on public.photos
  for delete to authenticated using (public.is_admin());

drop policy if exists bowling_photos_delete on storage.objects;
create policy bowling_photos_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'bowling-photos' and public.is_admin());

-- 4) 확인 -------------------------------------------------------------
select policyname, cmd from pg_policies
 where schemaname = 'public' and tablename = 'roster_data'
 order by cmd, policyname;

select policyname, cmd from pg_policies
 where schemaname = 'public' and tablename = 'photos'
 order by cmd, policyname;

select display_name, role, club_name, perms from public.profiles order by created_at;
