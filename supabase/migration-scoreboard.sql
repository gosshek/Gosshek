-- =====================================================================
-- 진우볼링 명단 사이트 · 8차 마이그레이션 — 🏆 실시간 3인조 점수·순위판
--   1) public.score_entries : 팀별 점수·개인 핸디 저장 (팀 1개 = 행 1개)
--   2) Realtime publication(supabase_realtime)에 추가 → 누가 저장하면
--      접속 중인 모든 화면의 순위가 새로고침 없이 다시 정렬됩니다.
--   3) RLS : 조회는 누구나(anon 포함), 입력·수정·삭제는 관리자(admin)와
--      상주임원(officer)만 = public.is_staff()
--   4) public.set_scoreboard_config(scope, games) : 순위 묶음·게임 수를
--      site_config 한 행의 config.scoreboard 에만 안전하게 합쳐 저장하는
--      함수 (상주임원도 자기 화면에서 설정을 바꿀 수 있게, 나머지 설정은
--      건드리지 않음)
-- SQL Editor 에서 한 번 실행. 여러 번 실행해도 안전합니다.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) 점수 표
--    team_key  : 'g1:피닉스' 처럼 조 + 클럽명 (3인조 명단 roster_data 의
--                club:<클럽> × 1/2/3조 와 1:1로 맞춥니다)
--    players   : [{ "name": "정석근", "handicap": 3,
--                   "g1": 237, "g2": 223, "g3": 219 }, ...]
--                점수는 숫자 또는 null(미입력). 핸디는 게임마다 한 번씩 더합니다.
-- ---------------------------------------------------------------------
create table if not exists public.score_entries (
  team_key    text primary key,
  group_no    integer not null check (group_no in (1, 2, 3)),
  team_name   text not null default '',
  players     jsonb not null default '[]'::jsonb,
  updated_by  uuid references auth.users(id) on delete set null default auth.uid(),
  author_name text,
  updated_at  timestamptz not null default now()
);

create index if not exists score_entries_group_idx on public.score_entries (group_no);

-- 수정 시각 자동 갱신 (roster_data 와 같은 함수)
drop trigger if exists score_touch on public.score_entries;
create trigger score_touch
  before update on public.score_entries
  for each row execute function public.touch_updated_at();

alter table public.score_entries enable row level security;

drop policy if exists score_entries_select on public.score_entries;
drop policy if exists score_entries_insert on public.score_entries;
drop policy if exists score_entries_update on public.score_entries;
drop policy if exists score_entries_delete on public.score_entries;

-- 조회: 로그인 없이도 누구나 (명단과 같은 공개 범위)
create policy score_entries_select on public.score_entries
  for select to anon, authenticated using (true);

-- 입력·수정·삭제: 관리자 + 상주임원(이사)만
create policy score_entries_insert on public.score_entries
  for insert to authenticated with check (public.is_staff());

create policy score_entries_update on public.score_entries
  for update to authenticated
  using (public.is_staff()) with check (public.is_staff());

create policy score_entries_delete on public.score_entries
  for delete to authenticated using (public.is_staff());

grant select on public.score_entries to anon, authenticated;
grant insert, update, delete on public.score_entries to authenticated;

-- ---------------------------------------------------------------------
-- 2) Realtime : 이 표가 바뀌면 접속 중인 화면에 바로 알립니다
-- ---------------------------------------------------------------------
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'score_entries'
  ) then
    alter publication supabase_realtime add table public.score_entries;
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 3) 순위 묶음(scope)·게임 수 저장 함수
--    scope : '12_3' = 1·2조 통합 + 3조 따로 (기본)
--            'each' = 1조·2조·3조 각각
--            'all'  = 전체 통합
--    p_games         : 3인조 게임 수 (2 또는 3)
--    p_scotch_games  : 2인조 스카치 게임 수 (1~3, 기본 2)
--    p_mixed_games   : 혼성(나인핀) 게임 수 (1~3, 기본 1)
--    site_config 행의 다른 설정(탭·정원·요강 등)은 그대로 두고
--    config.scoreboard 값만 합쳐서 저장합니다.
-- ---------------------------------------------------------------------
drop function if exists public.set_scoreboard_config(text, integer);

create or replace function public.set_scoreboard_config(
  p_scope text,
  p_games integer,
  p_scotch_games integer default null,
  p_mixed_games integer default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_scope    text;
  v_games    integer;
  v_scotch   integer;
  v_mixed    integer;
  v_board    jsonb;
  v_name     text;
begin
  if not public.is_staff() then
    raise exception '상주임원(이사)·관리자만 순위 설정을 바꿀 수 있어요.'
      using errcode = '42501';
  end if;

  v_scope := case when p_scope in ('12_3', 'each', 'all') then p_scope else '12_3' end;
  v_games := case when p_games = 3 then 3 else 2 end;
  v_scotch := case when p_scotch_games in (1, 2, 3) then p_scotch_games else 2 end;
  v_mixed := case when p_mixed_games in (1, 2, 3) then p_mixed_games else 1 end;
  v_name := (select display_name from public.profiles where id = auth.uid());
  v_board := jsonb_build_object(
    'scope', v_scope,
    'games', v_games,
    'scotchGames', v_scotch,
    'mixedGames', v_mixed
  );

  update public.roster_data
     set data = coalesce(data, '{}'::jsonb)
                || jsonb_build_object(
                     'config',
                     coalesce(data -> 'config', '{}'::jsonb)
                       || jsonb_build_object('scoreboard', v_board)
                   ),
         updated_by  = auth.uid(),
         author_name = coalesce(v_name, author_name)
   where id = 'site_config';

  if not found then
    insert into public.roster_data (id, data, updated_by, author_name)
    values ('site_config', jsonb_build_object('config', jsonb_build_object('scoreboard', v_board)), auth.uid(), v_name)
    on conflict (id) do update
      set data = coalesce(public.roster_data.data, '{}'::jsonb)
                 || jsonb_build_object(
                      'config',
                      coalesce(public.roster_data.data -> 'config', '{}'::jsonb)
                        || jsonb_build_object('scoreboard', v_board)
                    ),
          updated_by  = auth.uid(),
          author_name = coalesce(v_name, public.roster_data.author_name);
  end if;

  return v_board;
end $$;

grant execute on function public.set_scoreboard_config(text, integer, integer, integer) to authenticated;

-- ---------------------------------------------------------------------
-- 4) 확인 (읽기 전용)
-- ---------------------------------------------------------------------
select 'score_entries rows' as check_item, count(*)::text as value from public.score_entries
union all
select 'score_entries 정책 수', count(*)::text from pg_policies
  where schemaname = 'public' and tablename = 'score_entries'
union all
select 'realtime 등록', coalesce((
  select 'O' from pg_publication_tables
  where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'score_entries'
), 'X')
union all
select 'set_scoreboard_config()' as check_item, case when exists (
  select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'set_scoreboard_config'
) then 'O' else 'X' end as value
union all
select 'roster_data rows', count(*)::text from public.roster_data
union all
select 'profiles rows', count(*)::text from public.profiles;
