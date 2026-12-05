-- Extended time is recorded apart from the time first requested, so the
-- rider's screen, the invoice, history, and reports can show both.
-- The rider's agreement to the rental rules is saved with the request.
-- Staff are told when a rider's location stops arriving, even when no admin
-- has the map open, and a rider whose phone never sent a location is reported
-- too.
-- Run after 043_cancel_pending_is_cancelled.sql. Safe to re-run.
-- For alerts while the admin site is closed, turn on Cron first
-- (Integrations > Cron in the Supabase dashboard), then run this file.

-- 1. Extended time and consent on the rental -------------------------------

alter table public.rentals
  add column if not exists extended_minutes integer not null default 0,
  add column if not exists consent_accepted_at timestamptz;

do $$
begin
  alter table public.rentals
    add constraint rentals_extended_minutes_not_negative
    check (extended_minutes >= 0);
exception
  when duplicate_object then null;
end $$;

-- The request now carries the rider's agreement. The old three-value form is
-- dropped so the database has one request function; app versions that send
-- three values still work, and their requests are saved without a consent time.
drop function if exists public.request_rental_for_bike(uuid, integer, numeric);

create or replace function public.request_rental_for_bike(
  p_bike_id       uuid,
  p_planned_mins  integer,
  p_rate_per_hour numeric,
  p_consent       boolean default false
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rental_id uuid;
  v_status text;
  v_rate numeric;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;

  if p_planned_mins is null or p_planned_mins < 15 or p_planned_mins > 1440 then
    raise exception 'invalid_planned_minutes';
  end if;

  -- The row locks make two requests from one rider, or two requests for one
  -- bike, run one after the other, so both cannot pass the checks below.
  select verification_status into v_status
  from public.profiles
  where id = auth.uid()
  for update;

  if v_status is distinct from 'verified' then
    raise exception 'kyc_not_verified';
  end if;

  perform 1
  from public.bikes
  where id = p_bike_id and status = 'available'
  for update;

  if not found then
    raise exception 'bike_not_available';
  end if;

  if exists (
    select 1 from public.rentals
    where bike_id = p_bike_id and status in ('pending', 'active')
  ) then
    raise exception 'bike_not_available';
  end if;

  if exists (
    select 1 from public.rentals
    where user_id = auth.uid() and status in ('pending', 'active')
  ) then
    raise exception 'already_has_active_rental';
  end if;

  select rate_per_hour into v_rate
  from public.rental_settings
  where id = 1;

  if v_rate is null or v_rate <= 0 then
    v_rate := 50;
  end if;

  insert into public.rentals (
    bike_id, user_id, status,
    planned_minutes, rate_per_hour, estimated_cost, started_at,
    consent_accepted_at
  ) values (
    p_bike_id, auth.uid(), 'pending',
    p_planned_mins, v_rate,
    round((p_planned_mins::numeric / 60.0) * v_rate, 0),
    now(),
    case when coalesce(p_consent, false) then now() end
  )
  returning id into v_rental_id;

  update public.bikes set status = 'rented' where id = p_bike_id;

  return v_rental_id;
end;
$$;

revoke all on function public.request_rental_for_bike(uuid, integer, numeric, boolean)
  from public, anon;
grant execute on function public.request_rental_for_bike(uuid, integer, numeric, boolean)
  to authenticated;

-- Same checks as 042. Added time is also counted in extended_minutes.
create or replace function public.extend_rental(
  p_rental_id uuid,
  p_extra_mins integer
)
returns void
language plpgsql
security definer
set search_path = public
set row_security = off
as $$
declare
  v_approved_at timestamptz;
  v_planned integer;
  v_rate numeric;
  v_new_mins integer;
  v_cost numeric;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;

  if p_extra_mins is null or p_extra_mins < 15 then
    raise exception 'extra_mins_must_be_at_least_15';
  end if;

  if p_extra_mins > 1440 then
    raise exception 'extra_mins_too_large';
  end if;

  select approved_at, planned_minutes, rate_per_hour
  into v_approved_at, v_planned, v_rate
  from public.rentals
  where id = p_rental_id
    and user_id = auth.uid()
    and status = 'active'
  for update;

  if not found then
    raise exception 'rental_not_active_or_not_owner';
  end if;

  if v_planned is null or v_planned < 1 then
    v_planned := 60;
  end if;
  if v_rate is null or v_rate <= 0 then
    v_rate := 50;
  end if;

  -- Extending after the booked time would bill overtime at the normal rate.
  -- The extra minute covers a slow network or a phone clock that runs late.
  if v_approved_at is not null
     and now() > v_approved_at + ((v_planned + 1) * interval '1 minute') then
    raise exception 'rental_in_overtime';
  end if;

  v_new_mins := v_planned + p_extra_mins;

  if v_approved_at is null then
    v_cost := round((v_new_mins::numeric / 60.0) * v_rate, 0);
  else
    begin
      v_cost := round(
        public.slot_charge(
          v_approved_at,
          v_approved_at + (v_new_mins * interval '1 minute'),
          v_rate
        ),
        0
      );
    exception
      when undefined_function then
        v_cost := round((v_new_mins::numeric / 60.0) * v_rate, 0);
    end;
  end if;

  update public.rentals
  set
    planned_minutes = v_new_mins,
    extended_minutes = coalesce(extended_minutes, 0) + p_extra_mins,
    estimated_cost = v_cost
  where id = p_rental_id
    and user_id = auth.uid()
    and status = 'active';

  if not found then
    raise exception 'extension_not_saved';
  end if;
end;
$$;

revoke all on function public.extend_rental(uuid, integer) from public, anon;
grant execute on function public.extend_rental(uuid, integer) to authenticated;

-- 2. Rider location alerts from the database -------------------------------

-- The phone sets recorded_at, and a phone clock can be minutes off. The
-- database stamps when each point arrived, and alerts use that time.
alter table public.rental_last_location
  add column if not exists received_at timestamptz not null default now();

create or replace function public.rental_last_location_stamp()
returns trigger
language plpgsql
as $$
begin
  new.received_at := now();
  return new;
end;
$$;

drop trigger if exists rental_last_location_stamp on public.rental_last_location;
create trigger rental_last_location_stamp
  before insert or update on public.rental_last_location
  for each row
  execute function public.rental_last_location_stamp();

-- One row per ride that has been reported. A ride is reported again only
-- after a newer point arrived and the location went quiet a second time.
create table if not exists public.rider_offline_alerts (
  rental_id   uuid primary key references public.rentals(id) on delete cascade,
  last_fix_at timestamptz,
  alerted_at  timestamptz not null default now()
);

alter table public.rider_offline_alerts enable row level security;
revoke all on public.rider_offline_alerts from anon, authenticated;

-- Finds active rides with no location for 90 seconds, or no first location
-- two minutes after approval, and puts one alert in every admin inbox.
-- Returns how many rides were reported.
create or replace function public.notify_stale_riders()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer := 0;
  v_secs integer;
  v_age text;
  v_body text;
  rec record;
begin
  delete from public.rider_offline_alerts a
  using public.rentals r
  where r.id = a.rental_id and r.status <> 'active';

  for rec in
    with stale as (
      select
        r.id as rental_id,
        r.user_id,
        r.approved_at,
        l.received_at as last_fix_at,
        nullif(trim(p.username), '') as username,
        coalesce(
          nullif(trim(concat_ws(' ', p.first_name, p.last_name)), ''),
          nullif(trim(p.username), ''),
          'A rider'
        ) as rider,
        coalesce(nullif(trim(b.label), ''), b.code, 'a bike') as bike
      from public.rentals r
      left join public.rental_last_location l on l.rental_id = r.id
      left join public.profiles p on p.id = r.user_id
      left join public.bikes b on b.id = r.bike_id
      where r.status = 'active'
        and r.approved_at is not null
        and (
          (l.received_at is not null
            and l.received_at < now() - interval '90 seconds')
          or (l.received_at is null
            and r.approved_at < now() - interval '2 minutes')
        )
    ),
    fresh as (
      insert into public.rider_offline_alerts as a (rental_id, last_fix_at, alerted_at)
      select s.rental_id, s.last_fix_at, now() from stale s
      on conflict (rental_id) do update
        set last_fix_at = excluded.last_fix_at,
            alerted_at = now()
        where a.last_fix_at is distinct from excluded.last_fix_at
      returning a.rental_id
    )
    select s.*
    from stale s
    join fresh f on f.rental_id = s.rental_id
  loop
    v_secs := greatest(
      0,
      extract(epoch from (now() - coalesce(rec.last_fix_at, rec.approved_at)))::integer
    );
    v_age := case
      when v_secs < 60 then v_secs || 's'
      when v_secs < 3600 then (v_secs / 60) || 'm ' || (v_secs % 60) || 's'
      else (v_secs / 3600) || 'h ' || ((v_secs % 3600) / 60) || 'm'
    end;

    if rec.last_fix_at is null then
      v_body := rec.rider || ' on ' || rec.bike
        || ' has not shared a location since the ride was approved ' || v_age
        || ' ago. GPS may be off, or the phone has no internet.';
    else
      v_body := rec.rider || ' on ' || rec.bike
        || ' has sent no GPS for ' || v_age
        || '. GPS may be off, or the phone lost internet. The last point is still on the map.';
    end if;

    insert into public.notifications (user_id, role_scope, type, title, body, data)
    select
      p.id,
      'admin',
      'rider_offline',
      'Rider location not updating',
      v_body,
      jsonb_strip_nulls(
        jsonb_build_object(
          'rental_id', rec.rental_id,
          'user_id', rec.user_id,
          'username', rec.username
        )
      )
    from public.profiles p
    where p.role = 'admin';

    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;

-- Only the scheduled job and the admin function below may run the check.
revoke all on function public.notify_stale_riders() from public, anon, authenticated;

-- The admin site calls this on a timer, so alerts also arrive when the
-- scheduled job is not set up. Both paths share the same once-per-outage rule.
create or replace function public.report_stale_riders()
returns integer
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'not_admin';
  end if;
  return public.notify_stale_riders();
end;
$$;

revoke all on function public.report_stale_riders() from public, anon;
grant execute on function public.report_stale_riders() to authenticated;

-- 3. Run the check on a schedule -------------------------------------------

-- Scheduling the same job name again replaces the job, so this is safe to
-- re-run. Older databases that cannot schedule in seconds use every minute.
do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise notice 'Cron is off, so alerts only arrive while an admin has the site open. Turn on Cron under Integrations, then run this file again.';
    return;
  end if;

  begin
    execute $job$
      select cron.schedule(
        'qride-rider-offline',
        '30 seconds',
        'select public.notify_stale_riders()'
      )
    $job$;
  exception
    when others then
      execute $job$
        select cron.schedule(
          'qride-rider-offline',
          '* * * * *',
          'select public.notify_stale_riders()'
        )
      $job$;
  end;
end $$;

-- Check afterwards:
--   select column_name from information_schema.columns
--   where table_name = 'rentals'
--     and column_name in ('extended_minutes', 'consent_accepted_at');
-- Expect both names.
--   select jobname, schedule, active from cron.job
--   where jobname = 'qride-rider-offline';
-- Expect one active row (only when Cron is on).
