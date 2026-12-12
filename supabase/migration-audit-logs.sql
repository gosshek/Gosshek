-- =====================================================================
-- 진우볼링 명단 사이트 · 5차 마이그레이션 (📜 수정 로그)
--   1) public.audit_logs : 누가·언제·무엇을 바꿨는지 한 줄씩 기록
--   2) RLS : 로그인한 사람은 본인 user_id 로만 INSERT, SELECT 는 admin 만
--   3) BEFORE INSERT 트리거가 user_id/이름·소속·역할을 서버에서 채웁니다
--      (앱이 보낸 값으로 사칭할 수 없게)
-- SQL Editor 에서 한 번 실행. 여러 번 실행해도 안전.
-- =====================================================================

create table if not exists public.audit_logs (
  id          bigserial primary key,
  created_at  timestamptz not null default now(),
  user_id     uuid,
  user_name   text,
  user_club   text,
  user_role   text,
  action      text,
  target      text,
  summary     text
);

alter table public.audit_logs enable row level security;

create index if not exists audit_logs_created_idx on public.audit_logs (created_at desc);

-- 로그를 남긴 사람은 서버가 정합니다 (auth.uid() → profiles)
create or replace function public.fill_audit_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.user_id := auth.uid();
  select p.display_name, p.club_name, p.role
    into new.user_name, new.user_club, new.user_role
    from public.profiles p
   where p.id = auth.uid();
  return new;
end
$$;

drop trigger if exists audit_fill_user on public.audit_logs;
create trigger audit_fill_user
  before insert on public.audit_logs
  for each row execute function public.fill_audit_user();

-- 쓰기: 로그인한 사람이 자기 이름으로만
drop policy if exists audit_insert on public.audit_logs;
create policy audit_insert on public.audit_logs
  for insert to authenticated
  with check (auth.uid() is not null and user_id = auth.uid());

-- 읽기: 관리자만
drop policy if exists audit_select on public.audit_logs;
create policy audit_select on public.audit_logs
  for select to authenticated
  using (public.is_admin());

grant insert, select on public.audit_logs to authenticated;
grant usage, select on sequence public.audit_logs_id_seq to authenticated;

-- 확인
select policyname, cmd from pg_policies where tablename = 'audit_logs' order by policyname;
