-- =====================================================================
-- 📝 추가접수 · 게시판(방명록) · 📢 공지사항
-- 프로젝트: jinwoo-bowling (xcfeppwchecuoemxngkv)
-- Supabase SQL Editor 에서 실행합니다. (여러 번 실행해도 안전)
--
--   extra_applications : 추가접수 신청 1건 = 1행 (조·클럽명·선수3·신청자·비고)
--                        · 읽기: 누구나
--                        · 쓰기: 로그인 없이(anon)도 가능  ← 방명록처럼 아무나 신청
--                        · 삭제: 관리자(admin)만
--   guestbook          : 방명록 글 1건 = 1행 (이름·클럽·내용)
--                        · 읽기/쓰기: 누구나 · 삭제: 관리자만
--   notices            : 경기요강 탭의 공지사항/수정사항
--                        · 읽기: 누구나 · 쓰기/수정/삭제: 관리자만
-- =====================================================================

-- 0) updated_at 자동 갱신 함수 (schema.sql 과 동일 · 없으면 만듭니다)
create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

-- ---------------------------------------------------------------------
-- 1) 🎳 추가접수 신청
-- ---------------------------------------------------------------------
create table if not exists public.extra_applications (
  id          uuid primary key default gen_random_uuid(),
  team_no     smallint not null check (team_no between 1 and 3),
  club_name   text not null check (char_length(btrim(club_name)) between 1 and 40),
  p1          text not null default '',
  p2          text not null default '',
  p3          text not null default '',
  applicant   text not null check (char_length(btrim(applicant)) between 1 and 20),
  note        text not null default '',
  created_at  timestamptz not null default now(),
  constraint extra_players_len check (char_length(p1) <= 20 and char_length(p2) <= 20 and char_length(p3) <= 20),
  constraint extra_note_len    check (char_length(note) <= 200)
);

alter table public.extra_applications enable row level security;

drop policy if exists extra_apps_select on public.extra_applications;
drop policy if exists extra_apps_insert on public.extra_applications;
drop policy if exists extra_apps_delete on public.extra_applications;

create policy extra_apps_select on public.extra_applications
  for select to anon, authenticated using (true);

-- 로그인 없이도 신청 (anon 포함)
create policy extra_apps_insert on public.extra_applications
  for insert to anon, authenticated with check (true);

-- 잘못 올라온 신청 정리는 관리자만
create policy extra_apps_delete on public.extra_applications
  for delete to authenticated using (public.is_admin());

grant select on public.extra_applications to anon, authenticated;
grant insert on public.extra_applications to anon, authenticated;
grant delete on public.extra_applications to authenticated;

create index if not exists extra_apps_created_idx on public.extra_applications (created_at desc);

-- ---------------------------------------------------------------------
-- 2) 📖 방명록 (누구나 글쓰기 · 삭제는 관리자만)
-- ---------------------------------------------------------------------
create table if not exists public.guestbook (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (char_length(btrim(name)) between 1 and 20),
  club        text not null default '',
  message     text not null check (char_length(btrim(message)) between 1 and 300),
  created_at  timestamptz not null default now(),
  constraint guestbook_club_len check (char_length(club) <= 30)
);

alter table public.guestbook enable row level security;

drop policy if exists guestbook_select on public.guestbook;
drop policy if exists guestbook_insert on public.guestbook;
drop policy if exists guestbook_delete on public.guestbook;

create policy guestbook_select on public.guestbook
  for select to anon, authenticated using (true);

create policy guestbook_insert on public.guestbook
  for insert to anon, authenticated with check (true);

create policy guestbook_delete on public.guestbook
  for delete to authenticated using (public.is_admin());

grant select on public.guestbook to anon, authenticated;
grant insert on public.guestbook to anon, authenticated;
grant delete on public.guestbook to authenticated;

create index if not exists guestbook_created_idx on public.guestbook (created_at desc);

-- ---------------------------------------------------------------------
-- 3) 📢 공지사항 · 수정사항 (쓰기/수정/삭제는 관리자만)
-- ---------------------------------------------------------------------
create table if not exists public.notices (
  id           uuid primary key default gen_random_uuid(),
  title        text not null check (char_length(btrim(title)) between 1 and 100),
  body         text not null default '',
  important    boolean not null default false,
  author_name  text not null default '',
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  constraint notices_body_len check (char_length(body) <= 2000)
);

alter table public.notices enable row level security;

drop trigger if exists notices_touch on public.notices;
create trigger notices_touch
  before update on public.notices
  for each row execute function public.touch_updated_at();

drop policy if exists notices_select on public.notices;
drop policy if exists notices_insert on public.notices;
drop policy if exists notices_update on public.notices;
drop policy if exists notices_delete on public.notices;

create policy notices_select on public.notices
  for select to anon, authenticated using (true);

create policy notices_insert on public.notices
  for insert to authenticated with check (public.is_admin());

create policy notices_update on public.notices
  for update to authenticated using (public.is_admin()) with check (public.is_admin());

create policy notices_delete on public.notices
  for delete to authenticated using (public.is_admin());

grant select on public.notices to anon, authenticated;
grant insert, update, delete on public.notices to authenticated;

create index if not exists notices_created_idx on public.notices (created_at desc);

-- ---------------------------------------------------------------------
-- 4) ⚡ Realtime — 다른 사람이 쓰면 1초 안에 화면에 반영
-- ---------------------------------------------------------------------
do $$ begin
  alter publication supabase_realtime add table public.extra_applications;
exception when duplicate_object then null; end $$;

do $$ begin
  alter publication supabase_realtime add table public.guestbook;
exception when duplicate_object then null; end $$;

do $$ begin
  alter publication supabase_realtime add table public.notices;
exception when duplicate_object then null; end $$;

-- PostgREST 스키마 캐시 새로고침 (새 표를 바로 읽도록)
notify pgrst, 'reload schema';

-- ---------------------------------------------------------------------
-- 5) 확인
-- ---------------------------------------------------------------------
select 'extra_applications' as table_name, count(*) as rows from public.extra_applications
union all select 'guestbook', count(*) from public.guestbook
union all select 'notices', count(*) from public.notices;

select tablename, policyname, cmd, roles
from pg_policies
where schemaname = 'public' and tablename in ('extra_applications', 'guestbook', 'notices')
order by tablename, cmd, policyname;
