-- =====================================================================
-- ⚙️ 대회설정(site_config) · 새 메뉴 데이터(custom_<id>)
-- =====================================================================
-- 이 기능은 새 테이블을 만들지 않고 roster_data 의 기존 행을 그대로 씁니다.
--   id = 'site_config'  → { config: { title, subtitle, year, quarter, baseDate,
--                          deadline, caps:{g1,g2,g3,scotch}, scotchDeadline,
--                          tabs:[...], guide:{...} } }
--   id = 'custom_<id>'  → 관리자가 ⚙️ 대회설정에서 추가한 메뉴의 명단
--                          (팀전 teams[] / 개인전 players[] / 2인조 teams[] / 안내 body)
--
-- 기존 RLS(schema.sql)가 그대로 보장합니다:
--   · SELECT  : anon, authenticated 모두 허용  → 방문자는 설정을 읽어 화면을 그립니다
--   · INSERT/UPDATE : admin 전체 / 클럽장은 club:<내 클럽> 행만 → site_config 는 admin 만 수정
--   · DELETE  : admin
-- 추가 마이그레이션이 필요 없습니다. 아래는 상태 확인용 쿼리입니다.
-- =====================================================================

select policyname, cmd, qual
from pg_policies
where schemaname = 'public' and tablename = 'roster_data'
order by cmd, policyname;

-- 확인 예시
-- select id, updated_at, author_name from public.roster_data where id = 'site_config';
