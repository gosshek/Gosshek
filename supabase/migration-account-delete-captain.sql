-- =====================================================================
-- 진우볼링 명단 사이트 · 4차 마이그레이션
--   1) 계정 삭제 RPC: public.admin_delete_user(uuid)
--        - 호출자가 admin 인지 검증 → auth.users 에서 삭제(profiles 는 cascade)
--        - 자기 자신·마지막 관리자는 삭제 금지
--   2) roster_data.delete 정책: 클럽장도 자기 클럽 팀 행은 삭제 가능
--        (클럽장이 실수로 만든 '임팩트 2팀' 같은 팀을 지우거나 이름을 바꿀 때 필요)
--        기본 클럽 행(id = 'club:<내클럽>')은 클럽장이 지울 수 없음
-- SQL Editor 에서 한 번 실행. 여러 번 실행해도 안전.
-- =====================================================================

-- 1) 계정 삭제 RPC ---------------------------------------------------
create or replace function public.admin_delete_user(target_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_role   text;
  v_admins int;
begin
  if not public.is_admin() then
    raise exception 'only admin can delete users' using errcode = '42501';
  end if;

  if target_user_id = auth.uid() then
    raise exception 'cannot delete yourself';
  end if;

  select role into v_role from public.profiles where id = target_user_id;
  if v_role is null then
    raise exception 'user not found';
  end if;

  if v_role = 'admin' then
    select count(*) into v_admins
      from public.profiles
     where role = 'admin' and id <> target_user_id;
    if v_admins = 0 then
      raise exception 'cannot delete the last admin';
    end if;
  end if;

  -- profiles.id 는 auth.users(id) on delete cascade 로 함께 지워집니다.
  delete from auth.users where id = target_user_id;
end
$$;

revoke all on function public.admin_delete_user(uuid) from public;
grant execute on function public.admin_delete_user(uuid) to authenticated;

-- 2) roster_data delete 정책 (클럽장: 자기 클럽 팀 행만) -------------
drop policy if exists roster_delete on public.roster_data;

create policy roster_delete on public.roster_data
  for delete to authenticated
  using (
    public.is_staff()
    or (
      public.my_club() <> ''
      and id like 'club:' || public.my_club() || '%'
      and id <> 'club:' || public.my_club()
      and (
        (public.my_role() = 'captain' and coalesce(public.my_perms()->>'trio', 'true') <> 'false')
        or public.my_perms()->>'trio' = 'true'
      )
    )
  );

-- 확인
select proname, prosecdef from pg_proc where proname = 'admin_delete_user';
select policyname, cmd from pg_policies where schemaname = 'public' and tablename = 'roster_data' order by policyname;
