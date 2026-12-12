-- =====================================================================
-- 진우볼링 명단 사이트 · Supabase 스키마 (로그인 · 권한 · 사진첨부)
-- 프로젝트: jinwoo-bowling (xcfeppwchecuoemxngkv)
-- SQL Editor 에서 한 번 실행하면 됩니다. (여러 번 실행해도 안전)
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0) 공통 도우미 함수 (RLS 재귀 방지용 SECURITY DEFINER)
-- ---------------------------------------------------------------------
create or replace function public.my_role()
returns text language sql stable security definer set search_path = public as $$
  select coalesce((select p.role from public.profiles p where p.id = auth.uid()), 'member');
$$;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select p.role = 'admin' from public.profiles p where p.id = auth.uid()), false);
$$;

create or replace function public.my_club()
returns text language sql stable security definer set search_path = public as $$
  select coalesce((select p.club_name from public.profiles p where p.id = auth.uid()), '');
$$;

grant execute on function public.my_role()  to anon, authenticated;
grant execute on function public.is_admin() to anon, authenticated;
grant execute on function public.my_club()  to anon, authenticated;

-- ---------------------------------------------------------------------
-- 1) profiles : 회원 프로필 + 역할(admin / captain / member)
-- ---------------------------------------------------------------------
create table if not exists public.profiles (
  id           uuid primary key references auth.users(id) on delete cascade,
  email        text,
  display_name text,
  club_name    text,
  role         text not null default 'member' check (role in ('admin','captain','member')),
  created_at   timestamptz not null default now()
);

alter table public.profiles enable row level security;

-- 가입 시 프로필 자동 생성.
--   · gosshek@gmail.com  → 무조건 'admin'
--   · 첫 번째 가입자     → 'admin'
--   · 그 밖의 가입자     → 'member'
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_role text;
begin
  if lower(coalesce(new.email, '')) = 'gosshek@gmail.com' then
    v_role := 'admin';
  elsif not exists (select 1 from public.profiles) then
    v_role := 'admin';
  else
    v_role := 'member';
  end if;

  insert into public.profiles (id, email, display_name, club_name, role)
  values (
    new.id,
    new.email,
    coalesce(nullif(btrim(new.raw_user_meta_data->>'display_name'), ''), split_part(coalesce(new.email, ''), '@', 1)),
    nullif(btrim(new.raw_user_meta_data->>'club_name'), ''),
    v_role
  )
  on conflict (id) do update set email = excluded.email;

  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- 역할(role) 변경은 관리자만, 마지막 관리자는 강등 금지
create or replace function public.guard_profile_role()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.id is distinct from old.id then
    raise exception 'profile id cannot be changed';
  end if;

  if new.role is distinct from old.role and not public.is_admin() then
    raise exception 'only admin can change role';
  end if;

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

-- 읽기: 로그인한 회원만 (이메일 열은 앱에 노출하지 않음)
-- 수정: 본인 프로필(이름·소속 클럽) / 관리자는 전체(역할 포함)
drop policy if exists profiles_select      on public.profiles;
drop policy if exists profiles_update_self on public.profiles;
drop policy if exists profiles_update_admin on public.profiles;

create policy profiles_select on public.profiles
  for select to authenticated using (true);

create policy profiles_update_self on public.profiles
  for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

create policy profiles_update_admin on public.profiles
  for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

revoke select on public.profiles from anon, authenticated;
grant  select (id, display_name, club_name, role, created_at) on public.profiles to authenticated;

revoke insert, update on public.profiles from anon, authenticated;
grant  update (display_name, club_name, role) on public.profiles to authenticated;

-- ---------------------------------------------------------------------
-- 2) roster_data : 명단 즉시 저장소
--    id = 'club:<클럽명>'  → 그 클럽 3인조 명단
--    id = 'meta'           → 제목·부제·연도·분기 (관리자 전용)
-- ---------------------------------------------------------------------
create table if not exists public.roster_data (
  id          text primary key,
  data        jsonb not null default '{}'::jsonb,
  updated_by  uuid references auth.users(id) on delete set null,
  author_name text,
  updated_at  timestamptz not null default now()
);

alter table public.roster_data enable row level security;

create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists roster_touch on public.roster_data;
create trigger roster_touch
  before update on public.roster_data
  for each row execute function public.touch_updated_at();

drop policy if exists roster_select on public.roster_data;
drop policy if exists roster_insert on public.roster_data;
drop policy if exists roster_update on public.roster_data;
drop policy if exists roster_delete on public.roster_data;

create policy roster_select on public.roster_data
  for select to anon, authenticated using (true);

create policy roster_insert on public.roster_data
  for insert to authenticated
  with check (public.is_admin()
             or (public.my_club() <> '' and id = 'club:' || public.my_club()));

create policy roster_update on public.roster_data
  for update to authenticated
  using (public.is_admin()
         or (public.my_club() <> '' and id = 'club:' || public.my_club()))
  with check (public.is_admin()
              or (public.my_club() <> '' and id = 'club:' || public.my_club()));

create policy roster_delete on public.roster_data
  for delete to authenticated using (public.is_admin());

grant select on public.roster_data to anon, authenticated;
grant insert, update, delete on public.roster_data to authenticated;

-- ---------------------------------------------------------------------
-- 3) photos : 사진첩
-- ---------------------------------------------------------------------
create table if not exists public.photos (
  id           uuid primary key default gen_random_uuid(),
  title        text,
  category     text,
  club_name    text,
  image_url    text not null,
  storage_path text,
  user_id      uuid references auth.users(id) on delete set null,
  author_name  text,
  created_at   timestamptz not null default now()
);

alter table public.photos enable row level security;

drop policy if exists photos_select on public.photos;
drop policy if exists photos_insert on public.photos;
drop policy if exists photos_delete on public.photos;

create policy photos_select on public.photos
  for select to anon, authenticated using (true);

create policy photos_insert on public.photos
  for insert to authenticated with check (auth.uid() = user_id);

create policy photos_delete on public.photos
  for delete to authenticated using (auth.uid() = user_id or public.is_admin());

grant select on public.photos to anon, authenticated;
grant insert, delete on public.photos to authenticated;

-- ---------------------------------------------------------------------
-- 4) Storage 버킷 'bowling-photos' (공개 읽기)
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('bowling-photos', 'bowling-photos', true)
on conflict (id) do update set public = true;

drop policy if exists bowling_photos_read   on storage.objects;
drop policy if exists bowling_photos_insert on storage.objects;
drop policy if exists bowling_photos_delete on storage.objects;

create policy bowling_photos_read on storage.objects
  for select to anon, authenticated using (bucket_id = 'bowling-photos');

create policy bowling_photos_insert on storage.objects
  for insert to authenticated with check (bucket_id = 'bowling-photos');

create policy bowling_photos_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'bowling-photos'
         and (owner::text = auth.uid()::text or public.is_admin()));

-- ---------------------------------------------------------------------
-- 5) 확인용
-- ---------------------------------------------------------------------
select 'profiles' as table_name, count(*) as rows from public.profiles
union all select 'roster_data', count(*) from public.roster_data
union all select 'photos', count(*) from public.photos
union all select 'bucket bowling-photos', count(*) from storage.buckets where id = 'bowling-photos';
