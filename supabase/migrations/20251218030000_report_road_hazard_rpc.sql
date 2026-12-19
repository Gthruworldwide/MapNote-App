-- Deduplicated road-hazard report RPC for MapNote.
-- If an active hazard of the same type exists within 30m, increment confidence;
-- otherwise insert a new hazard. Uses auth.uid() when available.

alter table public.road_hazards
  add column if not exists heading double precision;

create or replace function public.report_road_hazard(
  p_hazard_type text,
  p_latitude double precision,
  p_longitude double precision,
  p_heading double precision default null,
  p_max_speed_kmh integer default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid;
  existing_id uuid;
  result_id uuid;
  pt geography;
begin
  uid := auth.uid();
  if uid is null then
    raise exception 'not_authenticated';
  end if;

  if p_hazard_type is null or length(trim(p_hazard_type)) = 0 then
    raise exception 'invalid_hazard_type';
  end if;
  if p_latitude is null or p_longitude is null then
    raise exception 'invalid_location';
  end if;

  pt := ST_SetSRID(ST_MakePoint(p_longitude, p_latitude), 4326)::geography;

  select h.id
    into existing_id
  from public.road_hazards h
  where h.is_active = true
    and h.hazard_type = p_hazard_type
    and ST_DWithin(
      coalesce(h.location, ST_SetSRID(ST_MakePoint(h.longitude, h.latitude), 4326)::geography),
      pt,
      30
    )
  order by ST_Distance(
      coalesce(h.location, ST_SetSRID(ST_MakePoint(h.longitude, h.latitude), 4326)::geography),
      pt
    ) asc
  limit 1
  for update;

  if existing_id is not null then
    update public.road_hazards
    set confidence = least(coalesce(confidence, 1) + 1, 32767),
        updated_at = now(),
        heading = coalesce(p_heading, heading),
        speed_limit_kmh = coalesce(p_max_speed_kmh, speed_limit_kmh),
        reported_by = coalesce(reported_by, uid)
    where id = existing_id
    returning id into result_id;
  else
    insert into public.road_hazards (
      hazard_type,
      latitude,
      longitude,
      heading,
      speed_limit_kmh,
      source,
      confidence,
      is_active,
      reported_by,
      updated_at,
      location
    ) values (
      p_hazard_type,
      p_latitude,
      p_longitude,
      p_heading,
      p_max_speed_kmh,
      'manual',
      1,
      true,
      uid,
      now(),
      pt
    )
    returning id into result_id;
  end if;

  return result_id;
end;
$$;

revoke all on function public.report_road_hazard(text, double precision, double precision, double precision, integer) from public;
grant execute on function public.report_road_hazard(text, double precision, double precision, double precision, integer) to authenticated;
