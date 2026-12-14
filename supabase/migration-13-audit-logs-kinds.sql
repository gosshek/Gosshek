-- =====================================================================
-- 진우볼링 상주클럽 · 13차 마이그레이션 (📜 로그 전면 개편 · 접속/수정/등록)
--   1) audit_logs.kind 추가 : access(접속) / edit(수정) / register(등록)
--   2) 앱이 아니라 서버가 직접 남기는 로그 (앱이 꺼져 있어도, 누가 눌러도 기록)
--        · 회원가입            → 등록   (profiles INSERT)
--        · 추가접수 신청        → 등록   (extra_applications INSERT)
--        · 방명록 글            → 등록   (guestbook INSERT)
--        · 점수 입력·수정       → 수정   (score_entries INSERT/UPDATE)
--        · 공지 등록·수정·삭제  → 수정   (notices)
--   3) 읽기는 지금처럼 관리자만 / 쓰기는 로그인한 사람 본인 이름으로만
--   4) 날짜·이름 검색용 인덱스
-- SQL Editor 에서 한 번 실행하세요. 여러 번 실행해도 안전합니다.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) kind 열 (접속/수정/등록) — 기존 기록은 모두 '수정'으로 채웁니다
-- ---------------------------------------------------------------------
alter table public.audit_logs add column if not exists kind text;
update public.audit_logs set kind = 'edit' where kind is null or btrim(kind) = '';
alter table public.audit_logs alter column kind set default 'edit';
alter table public.audit_logs alter column kind set not null;
alter table public.audit_logs drop constraint if exists audit_logs_kind_check;
alter table public.audit_logs add constraint audit_logs_kind_check
  check (kind in ('access', 'edit', 'register'));

create index if not exists audit_logs_time_idx on public.audit_logs (created_at desc);
create index if not exists audit_logs_kind_time_idx on public.audit_logs (kind, created_at desc);
create index if not exists audit_logs_name_idx on public.audit_logs (user_name text_pattern_ops);

-- ---------------------------------------------------------------------
-- 2) 로그를 남긴 사람은 서버가 정합니다
--    · 앱에서 넣는 로그(접속·수정)   → auth.uid() 기준으로 서버가 채움 (사칭 방지)
--    · 서버 트리거가 넣는 로그        → 이미 채운 값을 그대로 둔다
-- ---------------------------------------------------------------------
create or replace function public.fill_audit_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if coalesce(current_setting('jinwoo.audit_writer', true), '') = 'server' then
    return new;
  end if;
  new.user_id   := auth.uid();
  new.user_name := null;
  new.user_club := null;
  new.user_role := null;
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

-- 서버 쪽(트리거)에서 로그 한 줄 쓰기 — 실패해도 원래 작업은 막지 않습니다
create or replace function public.write_server_audit(
  p_kind text, p_action text, p_target text, p_summary text,
  p_user_id uuid, p_user_name text, p_user_club text, p_user_role text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform set_config('jinwoo.audit_writer', 'server', true);
  begin
    insert into public.audit_logs (kind, user_id, user_name, user_club, user_role, action, target, summary)
    values (p_kind, p_user_id, nullif(btrim(coalesce(p_user_name, '')), ''),
            coalesce(p_user_club, ''), coalesce(p_user_role, ''),
            p_action, coalesce(p_target, ''), p_summary);
  exception when others then
    null;   -- 로그를 못 남겨도 실제 저장·신청은 그대로 진행
  end;
  perform set_config('jinwoo.audit_writer', '', true);
end
$$;

-- ---------------------------------------------------------------------
-- 3) 회원가입 → 등록 로그
-- ---------------------------------------------------------------------
create or replace function public.audit_profile_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_role text;
begin
  v_role := case new.role when 'admin' then '관리자' when 'captain' then '클럽장'
                           when 'officer' then '상주임원' else '회원' end;
  perform public.write_server_audit(
    'register', '회원가입', coalesce(new.display_name, ''),
    '[가입] ' || coalesce(nullif(btrim(new.display_name), ''), '이름 없음')
      || case when coalesce(new.club_name, '') <> '' then ' · ' || new.club_name else '' end
      || ' · ' || v_role,
    new.id, coalesce(nullif(btrim(new.display_name), ''), '이름 없음'),
    coalesce(new.club_name, ''), coalesce(new.role, 'member'));
  return new;
end
$$;

drop trigger if exists audit_profile_insert on public.profiles;
create trigger audit_profile_insert
  after insert on public.profiles
  for each row execute function public.audit_profile_insert();

-- ---------------------------------------------------------------------
-- 4) 추가접수 신청 → 등록 로그
-- ---------------------------------------------------------------------
create or replace function public.audit_extra_application()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_players text;
begin
  v_players := concat_ws(', ',
    nullif(btrim(coalesce(new.p1, '')), ''),
    nullif(btrim(coalesce(new.p2, '')), ''),
    nullif(btrim(coalesce(new.p3, '')), ''));
  perform public.write_server_audit(
    'register', '추가접수', coalesce(new.club_name, ''),
    '[추가접수] ' || new.team_no || '조 · ' || new.club_name
      || coalesce(' · ' || v_players, '')
      || ' (신청 ' || coalesce(nullif(btrim(new.applicant), ''), '이름 없음') || ')',
    null, coalesce(nullif(btrim(new.applicant), ''), '신청자'),
    coalesce(new.club_name, ''), 'guest');
  return new;
end
$$;

drop trigger if exists audit_extra_application on public.extra_applications;
create trigger audit_extra_application
  after insert on public.extra_applications
  for each row execute function public.audit_extra_application();

-- ---------------------------------------------------------------------
-- 5) 방명록 글 → 등록 로그
-- ---------------------------------------------------------------------
create or replace function public.audit_guestbook_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.write_server_audit(
    'register', '방명록', coalesce(new.club, ''),
    '[방명록] ' || coalesce(nullif(btrim(new.name), ''), '이름 없음')
      || coalesce(' (' || new.club || ')', '') || ' — '
      || left(regexp_replace(coalesce(new.message, ''), '[[:space:]]+', ' ', 'g'), 40),
    null, coalesce(nullif(btrim(new.name), ''), '이름 없음'), coalesce(new.club, ''), 'guest');
  return new;
end
$$;

drop trigger if exists audit_guestbook_insert on public.guestbook;
create trigger audit_guestbook_insert
  after insert on public.guestbook
  for each row execute function public.audit_guestbook_insert();

-- ---------------------------------------------------------------------
-- 6) 점수 입력·수정 → 수정 로그 (지우기는 앱에서 한 줄로 남깁니다)
-- ---------------------------------------------------------------------
create or replace function public.audit_score_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row public.score_entries;
  v_names text;
  v_who record;
  v_action text;
begin
  v_row := new;
  v_action := case when tg_op = 'INSERT' then '점수 입력' else '점수 수정' end;
  select string_agg(coalesce(nullif(btrim(p->>'name'), ''), '이름 없음'), ', ')
    into v_names
    from jsonb_array_elements(coalesce(v_row.players, '[]'::jsonb)) p;
  select p.display_name, p.club_name, p.role into v_who
    from public.profiles p
   where p.id = coalesce(v_row.updated_by, auth.uid());
  perform public.write_server_audit(
    'edit', v_action, coalesce(v_row.team_name, ''),
    '[' || v_row.group_no || '조] ' || coalesce(v_row.team_name, '')
      || coalesce(' — ' || v_names, ''),
    coalesce(v_row.updated_by, auth.uid()),
    coalesce(v_who.display_name, v_row.author_name, '알 수 없음'),
    coalesce(v_who.club_name, ''), coalesce(v_who.role, ''));
  return null;
end
$$;

drop trigger if exists audit_score_change on public.score_entries;
create trigger audit_score_change
  after insert or update on public.score_entries
  for each row execute function public.audit_score_change();

-- ---------------------------------------------------------------------
-- 7) 공지 등록·수정·삭제 → 수정 로그
-- ---------------------------------------------------------------------
create or replace function public.audit_notice_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row public.notices;
  v_who record;
  v_action text;
begin
  v_row := case when tg_op = 'DELETE' then old else new end;
  v_action := case when tg_op = 'INSERT' then '공지 등록'
                   when tg_op = 'UPDATE' then '공지 수정'
                   else '공지 삭제' end;
  select p.display_name, p.club_name, p.role into v_who
    from public.profiles p where p.id = auth.uid();
  perform public.write_server_audit(
    'edit', v_action, coalesce(v_row.title, ''),
    '[공지] ' || coalesce(v_row.title, '') || case when v_row.important then ' (중요)' else '' end,
    auth.uid(), coalesce(v_who.display_name, v_row.author_name, '알 수 없음'),
    coalesce(v_who.club_name, ''), coalesce(v_who.role, ''));
  return null;
end
$$;

drop trigger if exists audit_notice_change on public.notices;
create trigger audit_notice_change
  after insert or update or delete on public.notices
  for each row execute function public.audit_notice_change();

-- ---------------------------------------------------------------------
-- 8) 권한 확인 (지금과 같아야 정상)
--    audit_insert : 로그인한 사람이 자기 이름으로만 INSERT
--    audit_select : 관리자만 SELECT
-- ---------------------------------------------------------------------
drop policy if exists audit_insert on public.audit_logs;
create policy audit_insert on public.audit_logs
  for insert to authenticated
  with check (auth.uid() is not null and user_id = auth.uid());

drop policy if exists audit_select on public.audit_logs;
create policy audit_select on public.audit_logs
  for select to authenticated using (public.is_admin());

grant insert, select on public.audit_logs to authenticated;
grant usage, select on sequence public.audit_logs_id_seq to authenticated;

-- 확인
select kind, count(*) as rows, max(created_at) as latest
  from public.audit_logs group by kind order by kind;
select tgname, tgrelid::regclass::text as tbl
  from pg_trigger
 where not tgisinternal and tgname like 'audit%'
 order by 1;
