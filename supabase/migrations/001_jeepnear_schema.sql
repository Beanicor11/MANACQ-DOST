-- ============================================================================
-- JeepNear: Real-Time GPS-Based Jeepney Availability & Location Monitoring
-- Target Area: Bacolod City, Negros Occidental
-- Roles: commuter, driver, admin
-- ============================================================================

create extension if not exists pgcrypto;

-- ----------------------------------------------------------------------------
-- 1. PROFILES (User Accounts)
-- ----------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text unique not null,
  full_name text not null,
  phone text,
  role text not null default 'commuter'
    check (role in ('commuter', 'driver', 'admin')),
  active boolean not null default true,
  last_seen_at timestamptz,
  created_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 2. ROUTES (Bacolod City Jeepney Routes)
-- ----------------------------------------------------------------------------
create table if not exists public.routes (
  id uuid primary key default gen_random_uuid(),
  code text unique not null,
  name text not null,
  origin text not null,
  destination text not null,
  color_hex text not null default '#0F766E',
  waypoints jsonb not null default '[]'::jsonb,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 3. DESIGNATED STOPS
-- ----------------------------------------------------------------------------
create table if not exists public.stops (
  id uuid primary key default gen_random_uuid(),
  route_id uuid not null references public.routes(id) on delete cascade,
  name text not null,
  lat double precision not null,
  lng double precision not null,
  sequence_order int not null default 1,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 4. JEEPNEY UNITS
-- ----------------------------------------------------------------------------
create table if not exists public.jeepney_units (
  id uuid primary key default gen_random_uuid(),
  plate_number text unique not null,
  body_number text not null,
  route_id uuid references public.routes(id) on delete set null,
  driver_id uuid references public.profiles(id) on delete set null,
  capacity int not null default 20,
  status text not null default 'active'
    check (status in ('active', 'maintenance', 'inactive')),
  created_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 5. DRIVER LIVE LOCATIONS
-- ----------------------------------------------------------------------------
create table if not exists public.driver_locations (
  driver_id uuid primary key references public.profiles(id) on delete cascade,
  unit_id uuid references public.jeepney_units(id) on delete set null,
  route_id uuid references public.routes(id) on delete set null,
  lat double precision not null,
  lng double precision not null,
  heading double precision not null default 0,
  speed_kph double precision not null default 0,
  is_on_duty boolean not null default false,
  seat_status text not null default 'available'
    check (seat_status in ('available', 'full')),
  available_seats int not null default 12 check (available_seats >= 0),
  waiting_minutes int not null default 0 check (waiting_minutes >= 0),
  updated_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 6. COMMUTER WAITING SIGNALS AT DESIGNATED STOPS
-- ----------------------------------------------------------------------------
create table if not exists public.waiting_signals (
  id uuid primary key default gen_random_uuid(),
  commuter_id uuid not null references public.profiles(id) on delete cascade,
  stop_id uuid not null references public.stops(id) on delete cascade,
  route_id uuid not null references public.routes(id) on delete cascade,
  lat double precision not null,
  lng double precision not null,
  passenger_count int not null default 1 check (passenger_count between 1 and 10),
  status text not null default 'waiting'
    check (status in ('waiting', 'boarded', 'cancelled', 'expired')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '15 minutes')
);

-- ----------------------------------------------------------------------------
-- 7. DRIVER ACCOUNT REQUESTS (Admin Verification & Approval)
-- ----------------------------------------------------------------------------
create table if not exists public.driver_applications (
  id uuid primary key default gen_random_uuid(),
  full_name text not null,
  email text not null,
  phone text not null,
  license_number text not null,
  franchise_number text not null,
  plate_number text not null,
  body_number text not null,
  operator_name text,
  route_id uuid references public.routes(id) on delete set null,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected')),
  admin_notes text,
  created_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 8. NOTIFICATIONS
-- ----------------------------------------------------------------------------
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.profiles(id) on delete cascade,
  title text not null,
  body text not null,
  category text not null default 'system',
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 8. HELPER FUNCTIONS & TRIGGERS
-- ----------------------------------------------------------------------------
create or replace function public.current_user_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select role from public.profiles where id = auth.uid();
$$;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  requested_role text;
begin
  requested_role := coalesce(new.raw_user_meta_data ->> 'role', 'commuter');
  if requested_role not in ('commuter', 'driver', 'admin') then
    requested_role := 'commuter';
  end if;

  insert into public.profiles (id, email, full_name, phone, role)
  values (
    new.id,
    coalesce(new.email, ''),
    coalesce(nullif(new.raw_user_meta_data ->> 'full_name', ''), split_part(coalesce(new.email, 'user'), '@', 1)),
    new.raw_user_meta_data ->> 'phone',
    requested_role
  )
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ----------------------------------------------------------------------------
-- 9. ROW LEVEL SECURITY (RLS)
-- ----------------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.routes enable row level security;
alter table public.stops enable row level security;
alter table public.jeepney_units enable row level security;
alter table public.driver_locations enable row level security;
alter table public.waiting_signals enable row level security;
alter table public.driver_applications enable row level security;
alter table public.notifications enable row level security;

-- Profiles
create policy "Users can view own profile"
  on public.profiles for select
  using (auth.uid() = id or public.current_user_role() = 'admin');

create policy "Users can update own profile presence"
  on public.profiles for update
  using (auth.uid() = id or public.current_user_role() = 'admin')
  with check (auth.uid() = id or public.current_user_role() = 'admin');

create policy "Admins can insert profiles"
  on public.profiles for insert
  with check (public.current_user_role() = 'admin' or auth.uid() = id);

-- Routes & Stops (readable by all authenticated users, writable by admins)
create policy "Authenticated users read routes"
  on public.routes for select
  using (auth.role() = 'authenticated');

create policy "Admins manage routes"
  on public.routes for all
  using (public.current_user_role() = 'admin')
  with check (public.current_user_role() = 'admin');

create policy "Authenticated users read stops"
  on public.stops for select
  using (auth.role() = 'authenticated');

create policy "Admins manage stops"
  on public.stops for all
  using (public.current_user_role() = 'admin')
  with check (public.current_user_role() = 'admin');

-- Jeepney Units
create policy "Authenticated users read units"
  on public.jeepney_units for select
  using (auth.role() = 'authenticated');

create policy "Admins manage units"
  on public.jeepney_units for all
  using (public.current_user_role() = 'admin')
  with check (public.current_user_role() = 'admin');

-- Driver Locations
create policy "Authenticated users read active driver locations"
  on public.driver_locations for select
  using (auth.role() = 'authenticated');

create policy "Drivers update own location"
  on public.driver_locations for all
  using (auth.uid() = driver_id or public.current_user_role() = 'admin')
  with check (auth.uid() = driver_id or public.current_user_role() = 'admin');

-- Waiting Signals
create policy "Authenticated users read waiting signals"
  on public.waiting_signals for select
  using (auth.role() = 'authenticated');

create policy "Commuters create own waiting signals"
  on public.waiting_signals for insert
  with check (auth.uid() = commuter_id);

create policy "Commuters drivers admins update waiting signals"
  on public.waiting_signals for update
  using (
    auth.uid() = commuter_id
    or public.current_user_role() in ('driver', 'admin')
  );

-- Driver Applications (anyone can submit a request; admins review & approve)
create policy "Anyone can submit driver application"
  on public.driver_applications for insert
  with check (status = 'pending');

create policy "Admins manage driver applications"
  on public.driver_applications for all
  using (public.current_user_role() = 'admin')
  with check (public.current_user_role() = 'admin');

-- Notifications
create policy "Users read own notifications"
  on public.notifications for select
  using (auth.uid() = user_id or public.current_user_role() = 'admin');

create policy "Users update own notifications"
  on public.notifications for update
  using (auth.uid() = user_id or public.current_user_role() = 'admin');

create policy "Admins insert notifications"
  on public.notifications for insert
  with check (public.current_user_role() = 'admin' or auth.uid() = user_id);

-- ----------------------------------------------------------------------------
-- 10. REALTIME PUBLICATION
-- ----------------------------------------------------------------------------
do $$
begin
  alter publication supabase_realtime add table public.driver_locations;
exception when duplicate_object then null;
end $$;

do $$
begin
  alter publication supabase_realtime add table public.waiting_signals;
exception when duplicate_object then null;
end $$;

-- ----------------------------------------------------------------------------
-- 11. SEED DATA: BACOLOD CITY ROUTES & DESIGNATED STOPS
-- ----------------------------------------------------------------------------
insert into public.routes (code, name, origin, destination, color_hex, waypoints)
values
  (
    'BATA-LIB',
    'Bata – Libertad',
    'Bata Terminal',
    'Libertad Public Market',
    '#0F766E',
    '[[10.7082,122.9612],[10.6968,122.9585],[10.6845,122.9554],[10.6765,122.9509],[10.6682,122.9488],[10.6601,122.9472]]'::jsonb
  ),
  (
    'MAND-LIB',
    'Mandalagan – Libertad',
    'Mandalagan',
    'Libertad Public Market',
    '#0284C7',
    '[[10.6989,122.9650],[10.6892,122.9598],[10.6801,122.9542],[10.6765,122.9509],[10.6675,122.9491],[10.6601,122.9472]]'::jsonb
  ),
  (
    'HOME-CM',
    'Homesite – Central Market',
    'Homesite',
    'Bacolod Central Market',
    '#D97706',
    '[[10.6695,122.9788],[10.6718,122.9695],[10.6739,122.9602],[10.6749,122.9522],[10.6725,122.9478]]'::jsonb
  ),
  (
    'FORT-CM',
    'Fortune Towne – Central Market',
    'Fortune Towne',
    'Bacolod Central Market',
    '#7C3AED',
    '[[10.6762,122.9875],[10.6758,122.9752],[10.6751,122.9635],[10.6745,122.9531],[10.6725,122.9478]]'::jsonb
  ),
  (
    'SUM-CM',
    'Sum-ag – Central Market',
    'Sum-ag Terminal',
    'Bacolod Central Market',
    '#DC2626',
    '[[10.6145,122.9298],[10.6312,122.9365],[10.6488,122.9428],[10.6601,122.9472],[10.6725,122.9478]]'::jsonb
  ),
  (
    'EROR-LIB',
    'Eroreco – Libertad',
    'Eroreco',
    'Libertad Public Market',
    '#059669',
    '[[10.6868,122.9710],[10.6812,122.9634],[10.6765,122.9509],[10.6685,122.9485],[10.6601,122.9472]]'::jsonb
  ),
  (
    'BAC-TAL',
    'Bacolod – Talisay',
    'Capitol Lagoon (Bacolod)',
    'Talisay Public Plaza',
    '#0D9488',
    '[[10.67661,122.95064],[10.67848,122.95402],[10.68457,122.95655],[10.68930,122.95849],[10.69152,122.95712],[10.69423,122.96048],[10.69741,122.96174],[10.70122,122.96223],[10.70810,122.96238],[10.71266,122.96182],[10.71856,122.96098],[10.72445,122.96240],[10.72982,122.96419],[10.73420,122.96577],[10.73682,122.96741]]'::jsonb
  ),
  (
    'BAC-SIL',
    'Bacolod – Talisay – Silay',
    'Bacolod Northbound / Bata',
    'Silay Public Plaza',
    '#2563EB',
    '[[10.67661,122.95064],[10.67848,122.95402],[10.68457,122.95655],[10.68930,122.95849],[10.69498,122.96078],[10.70010,122.96220],[10.70895,122.96216],[10.71266,122.96182],[10.71728,122.96117],[10.72063,122.96102],[10.72680,122.96329],[10.73152,122.96477],[10.73698,122.96675],[10.74271,122.96888],[10.74816,122.97129],[10.75019,122.97035],[10.75586,122.96854],[10.76219,122.96722],[10.76867,122.96670],[10.77766,122.96603],[10.78120,122.96725],[10.78498,122.96909],[10.78856,122.97076],[10.79242,122.97260],[10.79601,122.97431],[10.79949,122.97622]]'::jsonb
  )
on conflict (code) do nothing;

-- Seed Designated Stops for Bata - Libertad
insert into public.stops (route_id, name, lat, lng, sequence_order)
select r.id, s.name, s.lat, s.lng, s.seq
from public.routes r
cross join (
  values
    ('Bata Flyover Stop', 10.7082, 122.9612, 1),
    ('Robinsons Place Bacolod', 10.6915, 122.9571, 2),
    ('Lacson – Capitol Lagoon', 10.6765, 122.9509, 3),
    ('Bacolod Public Plaza', 10.6725, 122.9478, 4),
    ('Libertad Public Market', 10.6601, 122.9472, 5)
) as s(name, lat, lng, seq)
where r.code = 'BATA-LIB'
  and not exists (select 1 from public.stops st where st.route_id = r.id and st.name = s.name);

-- Seed Designated Stops for Mandalagan - Libertad
insert into public.stops (route_id, name, lat, lng, sequence_order)
select r.id, s.name, s.lat, s.lng, s.seq
from public.routes r
cross join (
  values
    ('Mandalagan – Bangga Ramos', 10.6989, 122.9650, 1),
    ('USLS / La Salle Stop', 10.6801, 122.9542, 2),
    ('Capitol Lagoon Stop', 10.6765, 122.9509, 3),
    ('Libertad Public Market', 10.6601, 122.9472, 4)
) as s(name, lat, lng, seq)
where r.code = 'MAND-LIB'
  and not exists (select 1 from public.stops st where st.route_id = r.id and st.name = s.name);

-- Seed Designated Stops for Homesite - Central Market
insert into public.stops (route_id, name, lat, lng, sequence_order)
select r.id, s.name, s.lat, s.lng, s.seq
from public.routes r
cross join (
  values
    ('Homesite Terminal', 10.6695, 122.9788, 1),
    ('Lopues East Stop', 10.6725, 122.9652, 2),
    ('New Government Center (NGC)', 10.6739, 122.9602, 3),
    ('Bacolod Central Market', 10.6725, 122.9478, 4)
) as s(name, lat, lng, seq)
where r.code = 'HOME-CM'
  and not exists (select 1 from public.stops st where st.route_id = r.id and st.name = s.name);

-- Seed Designated Stops for Fortune Towne - Central Market
insert into public.stops (route_id, name, lat, lng, sequence_order)
select r.id, s.name, s.lat, s.lng, s.seq
from public.routes r
cross join (
  values
    ('Fortune Towne Terminal', 10.6762, 122.9875, 1),
    ('Burgos – Circumferential', 10.6758, 122.9752, 2),
    ('Burgos Public Market', 10.6751, 122.9635, 3),
    ('Bacolod Central Market', 10.6725, 122.9478, 4)
) as s(name, lat, lng, seq)
where r.code = 'FORT-CM'
  and not exists (select 1 from public.stops st where st.route_id = r.id and st.name = s.name);

-- Seed Designated Stops for Sum-ag - Central Market
insert into public.stops (route_id, name, lat, lng, sequence_order)
select r.id, s.name, s.lat, s.lng, s.seq
from public.routes r
cross join (
  values
    ('Sum-ag Public Market', 10.6145, 122.9298, 1),
    ('Singcang Airport Crossing', 10.6488, 122.9428, 2),
    ('Libertad – Araneta', 10.6601, 122.9472, 3),
    ('Bacolod Central Market', 10.6725, 122.9478, 4)
) as s(name, lat, lng, seq)
where r.code = 'SUM-CM'
  and not exists (select 1 from public.stops st where st.route_id = r.id and st.name = s.name);

-- Seed Designated Stops for Eroreco - Libertad
insert into public.stops (route_id, name, lat, lng, sequence_order)
select r.id, s.name, s.lat, s.lng, s.seq
from public.routes r
cross join (
  values
    ('Eroreco Subdivision Gate', 10.6868, 122.9710, 1),
    ('Riverside Medical Stop', 10.6812, 122.9634, 2),
    ('Capitol Lagoon Stop', 10.6765, 122.9509, 3),
    ('Libertad Public Market', 10.6601, 122.9472, 4)
) as s(name, lat, lng, seq)
where r.code = 'EROR-LIB'
  and not exists (select 1 from public.stops st where st.route_id = r.id and st.name = s.name);

-- Seed Designated Stops for Bacolod - Talisay
insert into public.stops (route_id, name, lat, lng, sequence_order)
select r.id, s.name, s.lat, s.lng, s.seq
from public.routes r
cross join (
  values
    ('Capitol Lagoon – Lacson', 10.6765, 122.9509, 1),
    ('Bata Flyover Stop', 10.7082, 122.9612, 2),
    ('Talisay North Point Crossing', 10.72445, 122.96240, 3),
    ('Talisay Public Plaza / Market', 10.736976, 122.966754, 4),
    ('Jorex (Capitan Sabi St.)', 10.740070, 122.967863, 5),
    ('Carlos Hilado Memorial State University (CHMSU)', 10.742710, 122.968880, 6)
) as s(name, lat, lng, seq)
where r.code = 'BAC-TAL'
  and not exists (select 1 from public.stops st where st.route_id = r.id and st.name = s.name);

-- Seed Designated Stops for Bacolod - Talisay - Silay
insert into public.stops (route_id, name, lat, lng, sequence_order)
select r.id, s.name, s.lat, s.lng, s.seq
from public.routes r
cross join (
  values
    ('Bacolod Northbound / Bata', 10.7082, 122.9612, 1),
    ('Talisay Public Plaza', 10.736976, 122.966754, 2),
    ('Jorex (Capitan Sabi St.)', 10.740070, 122.967863, 3),
    ('Carlos Hilado Memorial State University (CHMSU)', 10.742710, 122.968880, 4),
    ('Silay Airport Access Crossing', 10.78856, 122.97076, 5),
    ('Silay Public Plaza / Market', 10.79949, 122.97622, 6),
    ('Teresita Jalandoni Hospital (Silay)', 10.807315, 122.978438, 7)
) as s(name, lat, lng, seq)
where r.code = 'BAC-SIL'
  and not exists (select 1 from public.stops st where st.route_id = r.id and st.name = s.name);
