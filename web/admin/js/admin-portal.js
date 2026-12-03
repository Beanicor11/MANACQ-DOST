(function () {
  const cfg = window.JEEPNEAR_CONFIG || {};
  const hasSupabase = Boolean(cfg.SUPABASE_URL && cfg.SUPABASE_PUBLISHABLE_KEY);
  const sb = hasSupabase
    ? window.supabase.createClient(cfg.SUPABASE_URL, cfg.SUPABASE_PUBLISHABLE_KEY)
    : null;

  const state = {
    profiles: [],
    routes: [],
    stops: [],
    units: [],
    driverLocations: [],
    waitingSignals: [],
    driverApplications: [],
  };

  let map = null;
  let baseLayer = null;
  let labelLayer = null;
  let mapLayerGroup = null;
  let demoTimer = null;

  function seedDemoState() {
    state.profiles = [
      {
        id: 'demo-commuter-1',
        full_name: 'Maria Santos',
        email: 'commuter@jeepnear.ph',
        role: 'commuter',
        active: true,
        last_seen_at: new Date().toISOString(),
      },
      {
        id: 'demo-commuter-2',
        full_name: 'Ana Lopez',
        email: 'ana.lopez@jeepnear.ph',
        role: 'commuter',
        active: true,
        last_seen_at: new Date(Date.now() - 120000).toISOString(),
      },
      {
        id: 'demo-driver-1',
        full_name: 'Juan Dela Cruz',
        email: 'driver@jeepnear.ph',
        role: 'driver',
        active: true,
        last_seen_at: new Date().toISOString(),
      },
      {
        id: 'demo-driver-2',
        full_name: 'Pedro Reyes',
        email: 'pedro.reyes@jeepnear.ph',
        role: 'driver',
        active: true,
        last_seen_at: new Date().toISOString(),
      },
      {
        id: 'demo-driver-5',
        full_name: 'Lito Navarro',
        email: 'lito.navarro@jeepnear.ph',
        role: 'driver',
        active: true,
        last_seen_at: new Date().toISOString(),
      },
      {
        id: 'demo-driver-6',
        full_name: 'Bong Bautista',
        email: 'bong.bautista@jeepnear.ph',
        role: 'driver',
        active: true,
        last_seen_at: new Date().toISOString(),
      },
      {
        id: 'demo-admin-1',
        full_name: 'Bacolod Transit Admin',
        email: 'admin@jeepnear.ph',
        role: 'admin',
        active: true,
        last_seen_at: new Date().toISOString(),
      },
    ];

    state.routes = [
      {
        id: 'route-bata',
        code: 'BATA-LIB',
        name: 'Bata – Libertad',
        origin: 'Bata Terminal',
        destination: 'Libertad Public Market',
        color_hex: '#0F766E',
        waypoints: [
          [10.70780, 122.96178],
          [10.70659, 122.96234],
          [10.69802, 122.96197],
          [10.69152, 122.95712],
          [10.67661, 122.95064],
          [10.67257, 122.94770],
          [10.66015, 122.94710],
        ],
      },
      {
        id: 'route-mand',
        code: 'MAND-LIB',
        name: 'Mandalagan – Libertad',
        origin: 'Mandalagan',
        destination: 'Libertad Public Market',
        color_hex: '#0284C7',
        waypoints: [
          [10.69885, 122.96517],
          [10.69605, 122.96122],
          [10.68012, 122.95421],
          [10.67661, 122.95064],
          [10.66015, 122.94710],
        ],
      },
      {
        id: 'route-home',
        code: 'HOME-CM',
        name: 'Homesite – Central Market',
        origin: 'Homesite',
        destination: 'Bacolod Central Market',
        color_hex: '#D97706',
        waypoints: [
          [10.66954, 122.97881],
          [10.67146, 122.96837],
          [10.67374, 122.96021],
          [10.67257, 122.94770],
        ],
      },
      {
        id: 'route-sumag',
        code: 'SUM-CM',
        name: 'Sum-ag – Central Market',
        origin: 'Sum-ag Terminal',
        destination: 'Bacolod Central Market',
        color_hex: '#DC2626',
        waypoints: [
          [10.61472, 122.92986],
          [10.63030, 122.92763],
          [10.64878, 122.94267],
          [10.66015, 122.94710],
          [10.67257, 122.94770],
        ],
      },
      {
        id: 'route-talisay',
        code: 'BAC-TAL',
        name: 'Bacolod – Talisay',
        origin: 'Capitol Lagoon (Bacolod)',
        destination: 'Talisay Public Plaza',
        color_hex: '#0D9488',
        waypoints: [
          [10.67661, 122.95064],
          [10.68457, 122.95655],
          [10.69152, 122.95712],
          [10.69741, 122.96174],
          [10.70810, 122.96238],
          [10.71856, 122.96098],
          [10.72445, 122.96240],
          [10.736976, 122.966754],
          [10.740070, 122.967863],
          [10.742710, 122.968880],
        ],
        return_waypoints: [
          [10.742710, 122.968880],
          [10.736976, 122.966754],
          [10.724000, 122.962100],
          [10.712000, 122.961700],
          [10.707800, 122.961780],
          [10.691520, 122.957120],
          [10.676610, 122.950640],
        ],
      },
      {
        id: 'route-silay',
        code: 'BAC-SIL',
        name: 'Bacolod – Talisay – Silay',
        origin: 'Bacolod Northbound / Bata',
        destination: 'Silay Public Plaza',
        color_hex: '#2563EB',
        waypoints: [
          [10.67661, 122.95064],
          [10.68457, 122.95655],
          [10.69498, 122.96078],
          [10.70895, 122.96216],
          [10.72063, 122.96102],
          [10.736976, 122.966754],
          [10.740070, 122.967863],
          [10.742710, 122.968880],
          [10.74816, 122.97129],
          [10.75586, 122.96854],
          [10.76867, 122.96670],
          [10.77766, 122.96603],
          [10.78856, 122.97076],
          [10.79949, 122.97622],
          [10.807315, 122.978438],
        ],
        return_waypoints: [
          [10.807315, 122.978438],
          [10.799490, 122.976220],
          [10.788560, 122.970760],
          [10.768670, 122.966700],
          [10.748160, 122.971290],
          [10.742710, 122.968880],
          [10.736976, 122.966754],
          [10.720630, 122.961020],
          [10.707800, 122.961780],
          [10.676610, 122.950640],
        ],
      },
    ];

    state.stops = [
      { id: 's1', route_id: 'route-bata', name: 'Bata Flyover Stop', lat: 10.7082, lng: 122.9612 },
      { id: 's2', route_id: 'route-bata', name: 'Lacson – Capitol Lagoon', lat: 10.6765, lng: 122.9509 },
      { id: 's3', route_id: 'route-bata', name: 'Libertad Public Market', lat: 10.6601, lng: 122.9472 },
      { id: 's4', route_id: 'route-mand', name: 'USLS / La Salle Stop', lat: 10.6801, lng: 122.9542 },
      { id: 's5', route_id: 'route-home', name: 'New Government Center (NGC)', lat: 10.6739, lng: 122.9602 },
      { id: 's5b', route_id: 'route-sumag', name: 'Singcang Airport Crossing', lat: 10.6488, lng: 122.9428 },
      { id: 's6', route_id: 'route-talisay', name: 'Talisay North Point Crossing', lat: 10.72445, lng: 122.96240 },
      { id: 's7', route_id: 'route-talisay', name: 'Talisay Public Plaza / Market', lat: 10.736976, lng: 122.966754 },
      { id: 's7b', route_id: 'route-talisay', name: 'Jorex (Capitan Sabi St.)', lat: 10.740070, lng: 122.967863 },
      { id: 's7c', route_id: 'route-talisay', name: 'Carlos Hilado Memorial State University (CHMSU)', lat: 10.742710, lng: 122.968880 },
      { id: 's8', route_id: 'route-silay', name: 'Silay Airport Access Crossing', lat: 10.78856, lng: 122.97076 },
      { id: 's9', route_id: 'route-silay', name: 'Silay Public Plaza / Market', lat: 10.79949, lng: 122.97622 },
      { id: 's10', route_id: 'route-silay', name: 'Teresita Jalandoni Hospital (Silay)', lat: 10.807315, lng: 122.978438 },
    ];

    state.units = [
      { id: 'u1', body_number: 'JN-101', plate_number: 'FWE-412', route_id: 'route-bata', driver_id: 'demo-driver-1', status: 'active' },
      { id: 'u2', body_number: 'JN-104', plate_number: 'FVG-829', route_id: 'route-mand', driver_id: 'demo-driver-2', status: 'active' },
      { id: 'u5', body_number: 'JN-401', plate_number: 'FNE-701', route_id: 'route-talisay', driver_id: 'demo-driver-5', status: 'active' },
      { id: 'u6', body_number: 'JN-501', plate_number: 'FNS-882', route_id: 'route-silay', driver_id: 'demo-driver-6', status: 'active' },
    ];

    state.driverLocations = [
      { driver_id: 'demo-driver-1', route_id: 'route-bata', lat: 10.6845, lng: 122.9554, is_on_duty: true, seat_status: 'available', available_seats: 12, waiting_minutes: 0 },
      { driver_id: 'demo-driver-2', route_id: 'route-mand', lat: 10.6801, lng: 122.9542, is_on_duty: true, seat_status: 'available', available_seats: 5, waiting_minutes: 0 },
      { driver_id: 'demo-driver-5', route_id: 'route-talisay', lat: 10.72445, lng: 122.96240, is_on_duty: true, seat_status: 'available', available_seats: 9, waiting_minutes: 5 },
      { driver_id: 'demo-driver-6', route_id: 'route-silay', lat: 10.807315, lng: 122.978438, is_on_duty: true, seat_status: 'available', available_seats: 12, waiting_minutes: 10 },
    ];

    state.waitingSignals = [
      { id: 'w1', route_id: 'route-bata', stop_id: 's2', lat: 10.6765, lng: 122.9509, passenger_count: 2, status: 'waiting' },
      { id: 'w2', route_id: 'route-talisay', stop_id: 's7b', lat: 10.740070, lng: 122.967863, passenger_count: 2, status: 'waiting' },
      { id: 'w3', route_id: 'route-talisay', stop_id: 's7c', lat: 10.742710, lng: 122.968880, passenger_count: 5, status: 'waiting' },
      { id: 'w4', route_id: 'route-silay', stop_id: 's10', lat: 10.807315, lng: 122.978438, passenger_count: 3, status: 'waiting' },
    ];

    state.driverApplications = [
      {
        id: 'app-1',
        full_name: 'Roberto Aguilar',
        email: 'roberto.aguilar@jeepnear.ph',
        phone: '0917-882-3310',
        license_number: 'F02-19-008742',
        franchise_number: 'VI-2024-01124',
        plate_number: 'FWE-778',
        body_number: 'JN-505',
        operator_name: 'Silay-Bacolod Transport Coop',
        route_id: 'route-silay',
        status: 'pending',
      },
    ];
  }

  async function ensureAdminSession() {
    if (!sb) return true;
    const { data } = await sb.auth.getSession();
    if (!data.session) {
      window.location.href = 'login.html';
      return false;
    }
    const { data: profile } = await sb
      .from('profiles')
      .select('role, active')
      .eq('id', data.session.user.id)
      .maybeSingle();
    if (!profile || profile.role !== 'admin' || profile.active === false) {
      await sb.auth.signOut();
      window.location.href = 'login.html';
      return false;
    }
    return true;
  }

  async function loadAllData() {
    if (!sb) {
      document.getElementById('mode-badge').textContent = 'Bacolod Pilot Demo';
      if (state.profiles.length === 0) seedDemoState();
      populateRouteFilter();
      renderAll();
      startDemoTicker();
      return;
    }

    const ok = await ensureAdminSession();
    if (!ok) return;

    document.getElementById('mode-badge').textContent = 'Live Supabase';
    const [p, r, s, u, d, w, apps] = await Promise.all([
      sb.from('profiles').select('*').order('created_at', { ascending: false }),
      sb.from('routes').select('*').order('name'),
      sb.from('stops').select('*').order('sequence_order'),
      sb.from('jeepney_units').select('*').order('body_number'),
      sb.from('driver_locations').select('*'),
      sb
        .from('waiting_signals')
        .select('*')
        .eq('status', 'waiting')
        .gt('expires_at', new Date().toISOString()),
      sb.from('driver_applications').select('*').order('created_at', { ascending: false }),
    ]);

    state.profiles = p.data || [];
    state.routes = r.data || [];
    state.stops = s.data || [];
    state.units = u.data || [];
    state.driverLocations = d.data || [];
    state.waitingSignals = w.data || [];
    state.driverApplications = apps.data || [];
    populateRouteFilter();
    renderAll();
  }

  function startDemoTicker() {
    if (demoTimer || sb) return;
    let step = 0;
    demoTimer = setInterval(() => {
      step += 1;
      for (const d of state.driverLocations) {
        if (!d.is_on_duty || d.driver_id === 'demo-driver-6') continue;
        const route = state.routes.find((r) => r.id === d.route_id);
        if (!route || !Array.isArray(route.waypoints) || route.waypoints.length === 0) continue;
        const pt = route.waypoints[step % route.waypoints.length];
        d.lat = pt[0];
        d.lng = pt[1];
      }
      renderMap();
    }, 2500);
  }

  function populateRouteFilter() {
    const sel = document.getElementById('admin-route-filter');
    if (!sel) return;
    const prev = sel.value || 'all';
    sel.innerHTML =
      '<option value="all">All Routes</option>' +
      state.routes.map((r) => `<option value="${r.id}">${r.name}</option>`).join('');
    sel.value = state.routes.some((r) => r.id === prev) ? prev : 'all';
  }

  function setMapStyle(style) {
    if (!map) return;
    if (baseLayer) map.removeLayer(baseLayer);
    if (labelLayer) {
      map.removeLayer(labelLayer);
      labelLayer = null;
    }

    if (style === 'satellite') {
      baseLayer = L.tileLayer(
        'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
        { attribution: '&copy; Esri' }
      ).addTo(map);
      labelLayer = L.tileLayer(
        'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}'
      ).addTo(map);
    } else if (style === 'streets') {
      baseLayer = L.tileLayer(
        'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
        { attribution: '&copy; CARTO &copy; OpenStreetMap' }
      ).addTo(map);
    } else {
      baseLayer = L.tileLayer(
        'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
        { attribution: '&copy; Esri' }
      ).addTo(map);
    }
  }

  function initMap() {
    map = L.map('admin-map').setView([10.715, 122.962], 12);
    setMapStyle('osm');
    mapLayerGroup = L.layerGroup().addTo(map);
  }

  function renderMap() {
    if (!map || !mapLayerGroup) return;
    mapLayerGroup.clearLayers();

    const routeFilter = document.getElementById('admin-route-filter')?.value || 'all';

    for (const r of state.routes) {
      if (routeFilter !== 'all' && r.id !== routeFilter) continue;
      if (Array.isArray(r.waypoints) && r.waypoints.length > 1) {
        L.polyline(r.waypoints, {
          color: r.color_hex || '#0F766E',
          weight: 7,
          opacity: 0.9,
          lineCap: 'round',
          lineJoin: 'round',
        })
          .bindPopup(`<b>${r.name}</b><br>${r.origin} → ${r.destination}`)
          .addTo(mapLayerGroup);
      }
      if (Array.isArray(r.return_waypoints) && r.return_waypoints.length > 1) {
        L.polyline(r.return_waypoints, {
          color: r.color_hex || '#0F766E',
          weight: 7,
          opacity: 0.9,
          lineCap: 'round',
          lineJoin: 'round',
        }).addTo(mapLayerGroup);
      }
    }

    for (const s of state.stops) {
      if (routeFilter !== 'all' && s.route_id !== routeFilter) continue;
      const totalAtStop = state.waitingSignals
        .filter((w) => w.status === 'waiting' && w.stop_id === s.id)
        .reduce((acc, w) => acc + (w.passenger_count || 1), 0);

      L.circleMarker([s.lat, s.lng], {
        radius: 6,
        color: '#0F766E',
        weight: 2,
        fillColor: totalAtStop > 0 ? '#D97706' : '#ffffff',
        fillOpacity: 1,
      })
        .bindPopup(`<b>${s.name}</b><br>Total waiting: ${totalAtStop} commuters`)
        .addTo(mapLayerGroup);
    }

    const jeepIcon = L.icon({
      iconUrl: 'assets/jeepney_icon.png',
      iconSize: [44, 26],
      iconAnchor: [22, 13],
      popupAnchor: [0, -13],
    });

    for (const d of state.driverLocations) {
      if (!d.is_on_duty) continue;
      if (routeFilter !== 'all' && d.route_id !== routeFilter) continue;
      const driver = state.profiles.find((p) => p.id === d.driver_id);
      const route = state.routes.find((r) => r.id === d.route_id);
      const seatsLabel =
        d.seat_status === 'full' || d.available_seats === 0
          ? 'Full'
          : `${d.available_seats ?? 12} seats available`;
      const waitLabel =
        d.waiting_minutes > 0 ? `<br>Wait time: ${d.waiting_minutes} min` : '';

      L.marker([d.lat, d.lng], { icon: jeepIcon })
        .bindPopup(
          `<b>${driver ? driver.full_name : 'Driver'}</b><br>Route: ${
            route ? route.name : 'Unassigned'
          }<br>Seats: ${seatsLabel}${waitLabel}`
        )
        .addTo(mapLayerGroup);
    }
  }

  function renderKpis() {
    document.getElementById('kpi-users').textContent = state.profiles.length;
    document.getElementById('kpi-drivers').textContent = state.profiles.filter(
      (p) => p.role === 'driver'
    ).length;
    document.getElementById('kpi-waiting').textContent = state.profiles.filter(
      (p) => p.role === 'commuter'
    ).length;
    document.getElementById('kpi-routes').textContent = state.routes.length;
  }

  function renderUsers() {
    const query = (document.getElementById('user-search').value || '').toLowerCase();
    const roleFilter = document.getElementById('user-role-filter').value;
    const tbody = document.getElementById('users-tbody');

    const filtered = state.profiles.filter((u) => {
      const matchRole = roleFilter === 'all' || u.role === roleFilter;
      const matchQuery =
        !query ||
        (u.full_name || '').toLowerCase().includes(query) ||
        (u.email || '').toLowerCase().includes(query);
      return matchRole && matchQuery;
    });

    tbody.innerHTML = filtered
      .map((u) => {
        const statusBadge =
          u.active !== false
            ? '<span class="badge badge-green">Active</span>'
            : '<span class="badge badge-red">Disabled</span>';
        const roleBadge =
          u.role === 'admin'
            ? '<span class="badge badge-blue">Admin</span>'
            : u.role === 'driver'
            ? '<span class="badge badge-amber">Driver</span>'
            : '<span class="badge badge-green">Commuter</span>';
        const lastSeen = u.last_seen_at
          ? new Date(u.last_seen_at).toLocaleString()
          : '—';

        return `
          <tr>
            <td><strong>${u.full_name}</strong></td>
            <td>${u.email}</td>
            <td>${roleBadge}</td>
            <td>${statusBadge}</td>
            <td>${lastSeen}</td>
            <td>
              <button
                class="btn btn-sm ${u.active !== false ? 'btn-danger' : 'btn-success'}"
                data-toggle-user="${u.id}"
                data-next-active="${u.active === false}"
              >
                ${u.active !== false ? 'Deactivate' : 'Activate'}
              </button>
            </td>
          </tr>
        `;
      })
      .join('');

    tbody.querySelectorAll('[data-toggle-user]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        const id = btn.getAttribute('data-toggle-user');
        const nextActive = btn.getAttribute('data-next-active') === 'true';
        if (sb) {
          await sb.from('profiles').update({ active: nextActive }).eq('id', id);
          await loadAllData();
        } else {
          const target = state.profiles.find((p) => p.id === id);
          if (target) target.active = nextActive;
          renderAll();
        }
      });
    });
  }

  function renderUnits() {
    const routeSelect = document.getElementById('unit-route');
    routeSelect.innerHTML = state.routes
      .map((r) => `<option value="${r.id}">${r.name}</option>`)
      .join('');

    const driverSelect = document.getElementById('unit-driver');
    const drivers = state.profiles.filter((p) => p.role === 'driver');
    driverSelect.innerHTML =
      '<option value="">Unassigned Driver</option>' +
      drivers.map((d) => `<option value="${d.id}">${d.full_name}</option>`).join('');

    const tbody = document.getElementById('units-tbody');
    tbody.innerHTML = state.units
      .map((u) => {
        const route = state.routes.find((r) => r.id === u.route_id);
        const driver = state.profiles.find((p) => p.id === u.driver_id);
        return `
          <tr>
            <td><strong>${u.body_number}</strong></td>
            <td>${u.plate_number}</td>
            <td>${route ? route.name : 'Unassigned'}</td>
            <td>${driver ? driver.full_name : 'Unassigned'}</td>
            <td><span class="badge ${u.status === 'active' ? 'badge-green' : 'badge-amber'}">${u.status}</span></td>
            <td>
              <button class="btn btn-sm btn-secondary" data-cycle-unit="${u.id}">
                Toggle Status
              </button>
            </td>
          </tr>
        `;
      })
      .join('');

    tbody.querySelectorAll('[data-cycle-unit]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        const id = btn.getAttribute('data-cycle-unit');
        const unit = state.units.find((u) => u.id === id);
        if (!unit) return;
        const nextStatus = unit.status === 'active' ? 'maintenance' : 'active';
        if (sb) {
          await sb.from('jeepney_units').update({ status: nextStatus }).eq('id', id);
          await loadAllData();
        } else {
          unit.status = nextStatus;
          renderAll();
        }
      });
    });
  }

  function renderRoutes() {
    const tbody = document.getElementById('routes-tbody');
    tbody.innerHTML = state.routes
      .map((r) => {
        const routeStops = state.stops.filter((s) => s.route_id === r.id);
        return `
          <tr>
            <td><span class="badge badge-blue">${r.code}</span></td>
            <td><strong>${r.name}</strong></td>
            <td>${r.origin}</td>
            <td>${r.destination}</td>
            <td>${routeStops.map((s) => s.name).join(' • ') || '—'}</td>
          </tr>
        `;
      })
      .join('');
  }

  function renderDriverRequests() {
    const tbody = document.getElementById('driver-requests-tbody');
    if (!tbody) return;
    tbody.innerHTML = state.driverApplications
      .map((a) => {
        const route = state.routes.find((r) => r.id === a.route_id);
        const badge =
          a.status === 'approved'
            ? '<span class="badge badge-green">Approved</span>'
            : a.status === 'rejected'
            ? '<span class="badge badge-red">Rejected</span>'
            : '<span class="badge badge-amber">Pending</span>';
        const actions =
          a.status === 'pending'
            ? `<button class="btn btn-sm btn-success" data-app-action="approved" data-app-id="${a.id}">Approve</button>
               <button class="btn btn-sm btn-danger" data-app-action="rejected" data-app-id="${a.id}">Reject</button>`
            : '—';

        return `
          <tr>
            <td><strong>${a.full_name}</strong><br><span style="color:var(--muted);font-size:12px;">${a.operator_name || 'Independent'}</span></td>
            <td>${a.email}<br><span style="color:var(--muted);font-size:12px;">${a.phone}</span></td>
            <td><code>${a.license_number}</code></td>
            <td><code>${a.franchise_number}</code></td>
            <td>${a.plate_number} / ${a.body_number}</td>
            <td>${route ? route.name : '—'}</td>
            <td>${badge}</td>
            <td>${actions}</td>
          </tr>
        `;
      })
      .join('');

    tbody.querySelectorAll('[data-app-action]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        const id = btn.getAttribute('data-app-id');
        const nextStatus = btn.getAttribute('data-app-action');
        const app = state.driverApplications.find((x) => x.id === id);
        if (!app) return;

        if (sb) {
          await sb.from('driver_applications').update({ status: nextStatus }).eq('id', id);
          if (nextStatus === 'approved') {
            await sb.from('jeepney_units').insert({
              plate_number: app.plate_number,
              body_number: app.body_number,
              route_id: app.route_id,
              status: 'active',
            });
          }
          await loadAllData();
        } else {
          app.status = nextStatus;
          if (nextStatus === 'approved') {
            const newDriverId = `driver-${Date.now()}`;
            state.profiles.unshift({
              id: newDriverId,
              full_name: app.full_name,
              email: app.email,
              role: 'driver',
              active: true,
              last_seen_at: new Date().toISOString(),
            });
            state.units.push({
              id: `u-${Date.now()}`,
              body_number: app.body_number,
              plate_number: app.plate_number,
              route_id: app.route_id,
              driver_id: newDriverId,
              status: 'active',
            });
          }
          renderAll();
        }
      });
    });
  }

  function renderAll() {
    renderKpis();
    renderMap();
    renderUsers();
    renderDriverRequests();
    renderUnits();
    renderRoutes();
  }

  // Navigation switching
  document.querySelectorAll('.nav-btn').forEach((btn) => {
    btn.addEventListener('click', () => {
      document.querySelectorAll('.nav-btn').forEach((b) => b.classList.remove('active'));
      document.querySelectorAll('.section-panel').forEach((p) => p.classList.remove('active'));
      btn.classList.add('active');
      const sec = btn.getAttribute('data-section');
      document.getElementById(`section-${sec}`).classList.add('active');
      if (sec === 'overview' && map) {
        setTimeout(() => map.invalidateSize(), 150);
      }
    });
  });

  document.getElementById('user-search').addEventListener('input', renderUsers);
  document.getElementById('user-role-filter').addEventListener('change', renderUsers);
  document.getElementById('refresh-btn').addEventListener('click', loadAllData);
  document.getElementById('admin-route-filter').addEventListener('change', renderMap);
  document.getElementById('admin-map-style').addEventListener('change', (e) => {
    setMapStyle(e.target.value);
  });

  document.getElementById('add-unit-form').addEventListener('submit', async (e) => {
    e.preventDefault();
    const bodyNumber = document.getElementById('unit-body').value.trim();
    const plateNumber = document.getElementById('unit-plate').value.trim();
    const routeId = document.getElementById('unit-route').value;
    const driverId = document.getElementById('unit-driver').value || null;

    if (sb) {
      await sb.from('jeepney_units').insert({
        body_number: bodyNumber,
        plate_number: plateNumber,
        route_id: routeId,
        driver_id: driverId,
        status: 'active',
      });
      await loadAllData();
    } else {
      state.units.push({
        id: `u-${Date.now()}`,
        body_number: bodyNumber,
        plate_number: plateNumber,
        route_id: routeId,
        driver_id: driverId,
        status: 'active',
      });
      renderAll();
    }
    e.target.reset();
  });

  document.getElementById('add-route-form').addEventListener('submit', async (e) => {
    e.preventDefault();
    const code = document.getElementById('route-code').value.trim().toUpperCase();
    const name = document.getElementById('route-name').value.trim();
    const origin = document.getElementById('route-origin').value.trim();
    const destination = document.getElementById('route-dest').value.trim();
    const colorHex = document.getElementById('route-color').value || '#0F766E';

    if (sb) {
      await sb.from('routes').insert({
        code,
        name,
        origin,
        destination,
        color_hex: colorHex,
      });
      await loadAllData();
    } else {
      state.routes.push({
        id: `route-${Date.now()}`,
        code,
        name,
        origin,
        destination,
        color_hex: colorHex,
        waypoints: [],
      });
      populateRouteFilter();
      renderAll();
    }
    e.target.reset();
  });

  document.getElementById('sign-out-btn').addEventListener('click', async () => {
    localStorage.removeItem('jeepnear_admin_demo');
    if (sb) await sb.auth.signOut();
    window.location.href = 'login.html';
  });

  initMap();
  loadAllData();
})();
