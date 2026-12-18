-- PostGIS nearby-hazards RPC for driver cockpit proximity alerts.
-- Keeps local migrations in sync with the live Supabase database.

create extension if not exists postgis;

alter table public.road_hazards
  add column if not exists location geography(Point, 4326);

-- Backfill location for existing rows (and keep future inserts consistent).
update public.road_hazards
set location = ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography
where location is null
  and latitude is not null
  and longitude is not null;

create or replace function public.road_hazards_set_location()
returns trigger
language plpgsql
as $$
begin
  if new.latitude is not null and new.longitude is not null then
    new.location := ST_SetSRID(ST_MakePoint(new.longitude, new.latitude), 4326)::geography;
  else
    new.location := null;
  end if;
  return new;
end;
$$;

drop trigger if exists road_hazards_set_location_trigger on public.road_hazards;
create trigger road_hazards_set_location_trigger
before insert or update of latitude, longitude on public.road_hazards
for each row
execute function public.road_hazards_set_location();

create index if not exists road_hazards_location_gist_idx
  on public.road_hazards using gist (location);

-- Returns active hazards within radius_meters of the given point, closest first.
-- Called by the app as:
--   rpc('get_nearby_hazards', params: {'user_lat': lat, 'user_lng': lng, 'radius_meters': 2000})
create or replace function public.get_nearby_hazards(
  user_lat double precision,
  user_lng double precision,
  radius_meters double precision default 2000
)
returns table (
  id uuid,
  hazard_type text,
  latitude double precision,
  longitude double precision,
  speed_limit_kmh integer,
  source text,
  confidence smallint,
  reported_by uuid,
  created_at timestamptz,
  updated_at timestamptz,
  distance_meters double precision
)
language sql
stable
as $$
  select
    h.id,
    h.hazard_type,
    h.latitude,
    h.longitude,
    h.speed_limit_kmh,
    h.source,
    h.confidence,
    h.reported_by,
    h.created_at,
    h.updated_at,
    ST_Distance(
      coalesce(h.location, ST_SetSRID(ST_MakePoint(h.longitude, h.latitude), 4326)::geography),
      ST_SetSRID(ST_MakePoint(user_lng, user_lat), 4326)::geography
    ) as distance_meters
  from public.road_hazards h
  where h.is_active = true
    and ST_DWithin(
      coalesce(h.location, ST_SetSRID(ST_MakePoint(h.longitude, h.latitude), 4326)::geography),
      ST_SetSRID(ST_MakePoint(user_lng, user_lat), 4326)::geography,
      radius_meters
    )
  order by distance_meters asc;
$$;

grant execute on function public.get_nearby_hazards(double precision, double precision, double precision)
  to anon, authenticated;
