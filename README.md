# JeepNear: Real-Time GPS-Based Jeepney Availability & Location Monitoring

---

## 1. Project Overview

**JeepNear** is a real-time public transit monitoring prototype developed for **Bacolod City, Negros Occidental** (extending to Talisay and Silay corridors). It connects **Commuters**, **Jeepney Drivers**, and **Transit Administrators** through a Flutter mobile application and a web-based Admin Operations Portal backed by Supabase (PostgreSQL, Auth, and Realtime) and Role-Based Access Control (RBAC).

> Note: This system is a prototype built for demonstration and evaluation purposes. When Supabase credentials are not configured, both the mobile app and web portal automatically run in **Bacolod City Pilot Demo Mode** for offline testing.

---

## 2. System Modules

1. **Commuter Mobile Module** (`lib/commuter/commuter_home.dart`) Tracks live on-duty jeepneys on an interactive map, displays route polylines and designated stops, shows real-time seat availability, detects commuter GPS location, and sends waiting signals at stops or current areas with automatic boarding detection.
2. **Driver Mobile Module** (`lib/driver/driver_home.dart`) Provides driver duty-status toggling, live GPS location sharing, seat status (`available` / `full`) and available seat count updates, stop waiting-time updates, route progression controls, and visibility into commuter waiting signals.
3. **Admin Operations Web Portal** (`web/admin/login.html` / `web/admin/dashboard.html`) Provides a browser-based operations center for live fleet and commuter map monitoring, user account management, driver application review and approval, jeepney unit and driver assignment, and route/stop management.
4. **Authentication, Role Gate & Database Schema** (`lib/auth_gate.dart`, `lib/app_role_gate.dart`, `supabase/migrations/001_jeepnear_schema.sql`) Enforces user authentication, active-account checks, role-based routing (`commuter`, `driver`, `admin`), and PostgreSQL Row Level Security (RLS) across all database tables.

---

## 3. Key Features of Each Module

### Commuter Mobile Module
- Interactive Bacolod City map (`flutter_map` + `latlong2`) showing active routes, designated stops, and live jeepney markers.
- Real-time seat availability (`available` / `full`) and available seat count indicators.
- GPS location detection via `geolocator` and one-tap **Waiting Signal** broadcasting at designated stops or the commuter's current area.
- Automatic boarding detection (`_checkAutoBoarding`) when an active jeepney arrives near a waiting commuter.

### Driver Mobile Module
- On-duty / off-duty toggle (`_toggleDuty`) controlling live visibility on the commuter and admin maps.
- Real-time GPS broadcasting (`_startGpsSharing`) and route simulation/progression (`_advanceAlongRoute`).
- Live passenger capacity updates (`_updateSeatStatus`, `_updateAvailableSeats`) and stop waiting-time updates (`_updateWaitingMinutes`).
- Real-time view of commuter waiting signals along routes.

### Admin Operations Web Portal
- **Live Map & Overview** (`Leaflet.js`): Monitors active jeepney units, routes, stops, and waiting commuters with route filtering and map style switching (OSM, Streets, Satellite & Places).
- **User Account Monitor**: Lists registered commuter, driver, and admin accounts and their active status.
- **Driver Requests**: Reviews pending driver applications (license, franchise, plate/body number, operator, and assigned route).
- **Units & Drivers**: Registers jeepney units and assigns drivers and routes.
- **Routes & Stops**: Creates and manages Bacolod City jeepney routes (including pre-seeded routes such as `BATA-LIB`, `MAND-LIB`, `HOME-CM`, `FORT-CM`, `SUM-CM`, `EROR-LIB`, `BAC-TAL`, and `BAC-SIL`) and designated stops.

---

## 4. Tech Stack & Security

- **Mobile App**: Flutter / Dart (`supabase_flutter`, `flutter_map`, `latlong2`, `geolocator`, `shared_preferences`, `url_launcher`)
- **Admin Web Portal**: HTML, CSS (`web/admin/css/admin.css`), Vanilla JavaScript (`web/admin/js/admin-portal.js`), Leaflet.js, and `@supabase/supabase-js@2`
- **Backend & Realtime**: Supabase (PostgreSQL, Supabase Auth, PostgREST, Realtime publications on `driver_locations` and `waiting_signals`)
- **Security**:
  - Supabase email/password authentication (`signInWithPassword`)
  - Role-Based Access Control (`commuter`, `driver`, `admin`) and `active` account verification in both `AppRoleGate` and `ensureAdminSession()`
  - PostgreSQL Row Level Security (RLS) enabled on all 8 tables (`profiles`, `routes`, `stops`, `jeepney_units`, `driver_locations`, `waiting_signals`, `driver_applications`, `notifications`)

---

## 5. Getting Started

### Database Setup (Supabase)
1. Create a Supabase project and run `supabase/migrations/001_jeepnear_schema.sql` in the SQL Editor to create tables, triggers, RLS policies, realtime publications, and Bacolod City seed routes/stops.

### Running the Flutter Mobile App
- **Demo Mode (no Supabase required):**
  ```bash
  flutter pub get
  flutter run
  ```
- **Live Supabase Mode:**
  ```bash
  flutter run --dart-define=SUPABASE_URL=YOUR_SUPABASE_URL --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_SUPABASE_PUBLISHABLE_KEY
  ```

### Running the Admin Web Portal
1. Optionally set `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` in `web/admin/js/config.js` (leave empty for Demo Mode).
2. Open `web/admin/login.html` via a local web server to sign in and access `web/admin/dashboard.html`.
