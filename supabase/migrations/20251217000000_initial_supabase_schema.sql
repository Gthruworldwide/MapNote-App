-- MapNote lean cloud schema (Supabase).
-- Offline-first source of truth remains local Hive.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- Profiles (one row per authenticated user)
-- ---------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text,
  display_name text,
  photo_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

create policy "profiles_select_own"
  on public.profiles for select to authenticated
  using ((select auth.uid()) = id);
create policy "profiles_insert_own"
  on public.profiles for insert to authenticated
  with check ((select auth.uid()) = id);
create policy "profiles_update_own"
  on public.profiles for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);
create policy "profiles_delete_own"
  on public.profiles for delete to authenticated
  using ((select auth.uid()) = id);

-- ---------------------------------------------------------------------------
-- Saved places (user-owned cloud copy / sync)
-- ---------------------------------------------------------------------------
create table if not exists public.places (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null,
  notes text not null default '',
  latitude double precision not null,
  longitude double precision not null,
  created_at timestamptz not null,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  is_pinned boolean not null default false,
  is_hidden boolean not null default false,
  is_locked boolean not null default false,
  is_vaulted boolean not null default false,
  category text not null default 'general',
  is_category_locked boolean not null default false,
  vibe text,
  emoji text,
  metadata jsonb not null default '{}'::jsonb
);

create index if not exists places_user_id_updated_at_idx
  on public.places (user_id, updated_at desc);

alter table public.places enable row level security;

create policy "places_select_own"
  on public.places for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "places_insert_own"
  on public.places for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "places_update_own"
  on public.places for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "places_delete_own"
  on public.places for delete to authenticated
  using ((select auth.uid()) = user_id);

-- ---------------------------------------------------------------------------
-- Quick notes (user-owned)
-- ---------------------------------------------------------------------------
create table if not exists public.quick_notes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  place_id text references public.places (id) on delete set null,
  body text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists quick_notes_user_id_created_at_idx
  on public.quick_notes (user_id, created_at desc);

alter table public.quick_notes enable row level security;

create policy "quick_notes_select_own"
  on public.quick_notes for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "quick_notes_insert_own"
  on public.quick_notes for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "quick_notes_update_own"
  on public.quick_notes for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "quick_notes_delete_own"
  on public.quick_notes for delete to authenticated
  using ((select auth.uid()) = user_id);

-- ---------------------------------------------------------------------------
-- Backup metadata (actual backup payload remains in Google Drive)
-- ---------------------------------------------------------------------------
create table if not exists public.backup_metadata (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  provider text not null default 'google_drive',
  file_name text not null,
  size_bytes bigint,
  place_count integer,
  backed_up_at timestamptz not null default now(),
  checksum text,
  metadata jsonb not null default '{}'::jsonb
);

create index if not exists backup_metadata_user_id_backed_up_at_idx
  on public.backup_metadata (user_id, backed_up_at desc);

alter table public.backup_metadata enable row level security;

create policy "backup_metadata_select_own"
  on public.backup_metadata for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "backup_metadata_insert_own"
  on public.backup_metadata for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "backup_metadata_update_own"
  on public.backup_metadata for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "backup_metadata_delete_own"
  on public.backup_metadata for delete to authenticated
  using ((select auth.uid()) = user_id);

-- ---------------------------------------------------------------------------
-- Shared road hazards / speed cameras
-- ---------------------------------------------------------------------------
create table if not exists public.road_hazards (
  id uuid primary key default gen_random_uuid(),
  hazard_type text not null,
  latitude double precision not null,
  longitude double precision not null,
  speed_limit_kmh integer,
  source text not null default 'community',
  confidence smallint not null default 1,
  is_active boolean not null default true,
  reported_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  metadata jsonb not null default '{}'::jsonb,
  constraint road_hazards_latitude_check check (latitude between -90 and 90),
  constraint road_hazards_longitude_check check (longitude between -180 and 180)
);

create index if not exists road_hazards_active_lat_lng_idx
  on public.road_hazards (is_active, latitude, longitude);

alter table public.road_hazards enable row level security;

create policy "road_hazards_select_active"
  on public.road_hazards for select to anon, authenticated
  using (is_active = true);
create policy "road_hazards_insert_authenticated"
  on public.road_hazards for insert to authenticated
  with check ((select auth.uid()) = reported_by);
create policy "road_hazards_update_own"
  on public.road_hazards for update to authenticated
  using ((select auth.uid()) = reported_by)
  with check ((select auth.uid()) = reported_by);
create policy "road_hazards_delete_own"
  on public.road_hazards for delete to authenticated
  using ((select auth.uid()) = reported_by);
