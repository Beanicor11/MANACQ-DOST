import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:jeepnear/models/bacolod_route_paths.dart';
import 'package:jeepnear/models/jeepnear_models.dart';
import 'package:jeepnear/supabase_config.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Unified data repository for JeepNear.
/// Uses Supabase Auth + PostgREST + Realtime when configured, and falls back
/// to an in-memory Bacolod City Pilot dataset for offline testing.
class JeepNearRepository extends ChangeNotifier {
  JeepNearRepository._internal();
  static final JeepNearRepository instance = JeepNearRepository._internal();

  static const LatLng bacolodCenter = LatLng(10.6765, 122.9509);

  UserProfile? _currentProfile;
  bool _loading = false;
  String? _error;

  List<JeepneyRoute> _routes = [];
  List<DesignatedStop> _stops = [];
  List<JeepneyUnit> _units = [];
  List<DriverLocation> _driverLocations = [];
  List<WaitingSignal> _waitingSignals = [];
  final List<DriverApplication> _driverApplications = [];

  Timer? _demoTickTimer;
  RealtimeChannel? _realtimeChannel;
  bool _isDemoPlaying = true;
  final Map<String, int> _demoWaypointIndex = {};
  final Map<String, int> _demoDirection = {};

  UserProfile? get currentProfile => _currentProfile;
  bool get isAuthenticated => _currentProfile != null;
  bool get isLoading => _loading;
  bool get isDemoPlaying => _isDemoPlaying;
  String? get error => _error;

  List<JeepneyRoute> get routes => List.unmodifiable(_routes);
  List<DesignatedStop> get stops => List.unmodifiable(_stops);
  List<JeepneyUnit> get units => List.unmodifiable(_units);
  List<DriverLocation> get activeDrivers =>
      _driverLocations.where((d) => d.isOnDuty).toList(growable: false);
  List<WaitingSignal> get activeWaitingSignals => _waitingSignals
      .where((w) => w.status == 'waiting' && !w.isExpired)
      .toList(growable: false);
  List<DriverApplication> get driverApplications =>
      List.unmodifiable(_driverApplications);

  /// Ensures routes are available for pre-login forms (such as Driver Request).
  Future<void> ensureRoutesLoaded() async {
    if (_routes.isNotEmpty) return;
    await Future<void>.microtask(() {});
    if (SupabaseConfig.isConfigured) {
      try {
        final rows = await Supabase.instance.client
            .from('routes')
            .select()
            .eq('active', true)
            .order('name');
        _routes = (rows as List)
            .map((e) => JeepneyRoute.fromMap(e as Map<String, dynamic>))
            .toList();
        notifyListeners();
        return;
      } catch (_) {}
    }
    _seedDemoData();
    notifyListeners();
  }

  JeepneyRoute? routeById(String? id) {
    if (id == null) return null;
    for (final r in _routes) {
      if (r.id == id) return r;
    }
    return null;
  }

  DesignatedStop? stopById(String? id) {
    if (id == null) return null;
    for (final s in _stops) {
      if (s.id == id) return s;
    }
    return null;
  }

  JeepneyUnit? unitForDriver(String driverId) {
    for (final u in _units) {
      if (u.driverId == driverId) return u;
    }
    return null;
  }

  /// Signs in with Supabase when configured, or with demo accounts in pilot mode.
  Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      if (SupabaseConfig.isConfigured) {
        final client = Supabase.instance.client;
        final cred = await client.auth.signInWithPassword(
          email: email.trim(),
          password: password,
        );
        final uid = cred.user?.id;
        if (uid == null) {
          _loading = false;
          notifyListeners();
          return 'Unable to verify your session.';
        }
        await loadSupabaseProfileAndData(uid);
        _loading = false;
        notifyListeners();
        return null;
      }

      // Demo Pilot Mode login
      await Future<void>.delayed(const Duration(milliseconds: 350));
      final normalized = email.trim().toLowerCase();
      if (normalized.contains('admin')) {
        _currentProfile = UserProfile(
          id: 'demo-admin-1',
          email: normalized,
          fullName: 'Bacolod Transit Admin',
          role: 'admin',
          active: true,
        );
      } else if (normalized.contains('driver')) {
        _currentProfile = UserProfile(
          id: 'demo-driver-1',
          email: normalized,
          fullName: 'Juan Dela Cruz (Driver)',
          phone: '0917-555-0142',
          role: 'driver',
          active: true,
        );
      } else {
        _currentProfile = UserProfile(
          id: 'demo-commuter-1',
          email: normalized.isEmpty ? 'commuter@jeepnear.ph' : normalized,
          fullName: 'Maria Santos (Commuter)',
          phone: '0918-555-0199',
          role: 'commuter',
          active: true,
        );
      }
      _seedDemoData();
      _startDemoSimulation();
      _loading = false;
      notifyListeners();
      return null;
    } on AuthException catch (e) {
      _loading = false;
      _error = e.message;
      notifyListeners();
      return e.message;
    } catch (e) {
      _loading = false;
      _error = e.toString();
      notifyListeners();
      return e.toString();
    }
  }

  /// Registers a new Commuter account.
  Future<String?> registerCommuter({
    required String fullName,
    required String email,
    required String password,
    String? phone,
  }) async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      if (SupabaseConfig.isConfigured) {
        final client = Supabase.instance.client;
        final res = await client.auth.signUp(
          email: email.trim(),
          password: password,
          data: {
            'full_name': fullName.trim(),
            'phone': phone?.trim(),
            'role': 'commuter',
          },
        );
        final uid = res.user?.id;
        if (uid != null && res.session != null) {
          await loadSupabaseProfileAndData(uid);
        }
        _loading = false;
        notifyListeners();
        return null;
      }

      // Demo Pilot Mode registration
      _currentProfile = UserProfile(
        id: 'demo-commuter-${DateTime.now().millisecondsSinceEpoch}',
        email: email.trim(),
        fullName: fullName.trim(),
        phone: phone?.trim(),
        role: 'commuter',
        active: true,
      );
      _seedDemoData();
      _startDemoSimulation();
      _loading = false;
      notifyListeners();
      return null;
    } on AuthException catch (e) {
      _loading = false;
      notifyListeners();
      return e.message;
    } catch (e) {
      _loading = false;
      notifyListeners();
      return e.toString();
    }
  }

  /// Submits a Driver account request with proof/requirements for Admin approval.
  Future<String?> submitDriverApplication({
    required String fullName,
    required String email,
    required String phone,
    required String licenseNumber,
    required String franchiseNumber,
    required String plateNumber,
    required String bodyNumber,
    String? operatorName,
    String? routeId,
  }) async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      if (SupabaseConfig.isConfigured) {
        await Supabase.instance.client.from('driver_applications').insert({
          'full_name': fullName.trim(),
          'email': email.trim(),
          'phone': phone.trim(),
          'license_number': licenseNumber.trim().toUpperCase(),
          'franchise_number': franchiseNumber.trim().toUpperCase(),
          'plate_number': plateNumber.trim().toUpperCase(),
          'body_number': bodyNumber.trim().toUpperCase(),
          'operator_name': operatorName?.trim(),
          'route_id': routeId,
          'status': 'pending',
        });
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        _driverApplications.insert(
          0,
          DriverApplication(
            id: 'app-${DateTime.now().millisecondsSinceEpoch}',
            fullName: fullName.trim(),
            email: email.trim(),
            phone: phone.trim(),
            licenseNumber: licenseNumber.trim().toUpperCase(),
            franchiseNumber: franchiseNumber.trim().toUpperCase(),
            plateNumber: plateNumber.trim().toUpperCase(),
            bodyNumber: bodyNumber.trim().toUpperCase(),
            operatorName: operatorName?.trim(),
            routeId: routeId,
            status: 'pending',
            createdAt: DateTime.now(),
          ),
        );
      }
      _loading = false;
      notifyListeners();
      return null;
    } catch (e) {
      _loading = false;
      notifyListeners();
      return e.toString();
    }
  }

  /// Quick Demo sign-in for pilot testing without typing credentials.
  void signInDemoRole(String role) {
    if (role == 'admin') {
      _currentProfile = const UserProfile(
        id: 'demo-admin-1',
        email: 'admin@jeepnear.ph',
        fullName: 'Bacolod Transit Admin',
        role: 'admin',
        active: true,
      );
    } else if (role == 'driver') {
      _currentProfile = const UserProfile(
        id: 'demo-driver-1',
        email: 'driver@jeepnear.ph',
        fullName: 'Juan Dela Cruz',
        phone: '0917-555-0142',
        role: 'driver',
        active: true,
      );
    } else {
      _currentProfile = const UserProfile(
        id: 'demo-commuter-1',
        email: 'commuter@jeepnear.ph',
        fullName: 'Maria Santos',
        phone: '0918-555-0199',
        role: 'commuter',
        active: true,
      );
    }
    _seedDemoData();
    _startDemoSimulation();
    notifyListeners();
  }

  Future<void> loadSupabaseProfileAndData(String uid) async {
    final client = Supabase.instance.client;
    final profileRow =
        await client.from('profiles').select().eq('id', uid).maybeSingle();
    _currentProfile =
        profileRow != null ? UserProfile.fromMap(profileRow) : null;

    if (_currentProfile == null) return;

    await client
        .from('profiles')
        .update({'last_seen_at': DateTime.now().toIso8601String()})
        .eq('id', uid);

    final routesRows =
        await client.from('routes').select().eq('active', true).order('name');
    _routes = (routesRows as List)
        .map((e) => JeepneyRoute.fromMap(e as Map<String, dynamic>))
        .toList();

    final stopsRows = await client
        .from('stops')
        .select()
        .eq('active', true)
        .order('sequence_order');
    _stops = (stopsRows as List)
        .map((e) => DesignatedStop.fromMap(e as Map<String, dynamic>))
        .toList();

    final unitsRows = await client.from('jeepney_units').select();
    _units = (unitsRows as List)
        .map((e) => JeepneyUnit.fromMap(e as Map<String, dynamic>))
        .toList();

    await refreshLiveTelemetry();
    _subscribeRealtime();
  }

  Future<void> refreshLiveTelemetry() async {
    if (!SupabaseConfig.isConfigured) {
      notifyListeners();
      return;
    }
    final client = Supabase.instance.client;

    final locRows = await client.from('driver_locations').select();
    _driverLocations = (locRows as List)
        .map((e) => DriverLocation.fromMap(e as Map<String, dynamic>))
        .toList();

    final waitRows = await client
        .from('waiting_signals')
        .select()
        .eq('status', 'waiting')
        .gt('expires_at', DateTime.now().toIso8601String())
        .order('created_at', ascending: false);
    _waitingSignals = (waitRows as List)
        .map((e) => WaitingSignal.fromMap(e as Map<String, dynamic>))
        .toList();

    notifyListeners();
  }

  void _subscribeRealtime() {
    if (!SupabaseConfig.isConfigured) return;
    _realtimeChannel?.unsubscribe();
    final client = Supabase.instance.client;
    _realtimeChannel = client
        .channel('jeepnear-live')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'driver_locations',
          callback: (_) => refreshLiveTelemetry(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'waiting_signals',
          callback: (_) => refreshLiveTelemetry(),
        )
        .subscribe();
  }

  /// Commuter: sends a waiting signal at a designated stop or current area.
  Future<void> sendWaitingSignal({
    required DesignatedStop stop,
    int passengerCount = 1,
    LatLng? currentPoint,
    String? areaLabel,
  }) async {
    final user = _currentProfile;
    if (user == null) return;
    final lat = currentPoint?.latitude ?? stop.lat;
    final lng = currentPoint?.longitude ?? stop.lng;
    final label = areaLabel ?? stop.name;

    if (SupabaseConfig.isConfigured) {
      await Supabase.instance.client.from('waiting_signals').insert({
        'commuter_id': user.id,
        'stop_id': stop.id,
        'route_id': stop.routeId,
        'lat': lat,
        'lng': lng,
        'passenger_count': passengerCount,
        'status': 'waiting',
      });
      await refreshLiveTelemetry();
      return;
    }

    // Demo Pilot Mode: replace existing waiting signal for this commuter
    _waitingSignals.removeWhere(
      (w) => w.commuterId == user.id && w.status == 'waiting',
    );
    _waitingSignals.insert(
      0,
      WaitingSignal(
        id: 'wait-${DateTime.now().millisecondsSinceEpoch}',
        commuterId: user.id,
        stopId: stop.id,
        routeId: stop.routeId,
        lat: lat,
        lng: lng,
        passengerCount: passengerCount,
        status: 'waiting',
        createdAt: DateTime.now(),
        expiresAt: DateTime.now().add(const Duration(minutes: 15)),
        commuterName: user.fullName,
        stopName: label,
      ),
    );
    notifyListeners();
  }

  /// Commuter: cancels their active waiting signal.
  Future<void> cancelMyWaitingSignal(String signalId) async {
    if (SupabaseConfig.isConfigured) {
      await Supabase.instance.client
          .from('waiting_signals')
          .update({'status': 'cancelled'})
          .eq('id', signalId);
      await refreshLiveTelemetry();
      return;
    }

    _waitingSignals = _waitingSignals
        .map((w) => w.id == signalId ? w.copyWith(status: 'cancelled') : w)
        .toList();
    notifyListeners();
  }

  /// Driver: marks a waiting commuter signal as boarded.
  Future<void> markCommuterBoarded(String signalId) async {
    if (SupabaseConfig.isConfigured) {
      await Supabase.instance.client
          .from('waiting_signals')
          .update({'status': 'boarded'})
          .eq('id', signalId);
      await refreshLiveTelemetry();
      return;
    }

    _waitingSignals = _waitingSignals
        .map((w) => w.id == signalId ? w.copyWith(status: 'boarded') : w)
        .toList();
    notifyListeners();
  }

  /// Driver: updates live GPS location, duty status, and seat availability.
  Future<void> updateDriverLocation({
    required double lat,
    required double lng,
    required bool isOnDuty,
    required String seatStatus,
    String? routeId,
    double speedKph = 24,
    double? heading,
    int availableSeats = 12,
    int waitingMinutes = 0,
  }) async {
    final user = _currentProfile;
    if (user == null) return;
    final unit = unitForDriver(user.id);
    final effectiveRouteId = routeId ?? unit?.routeId ?? _routes.firstOrNull?.id;
    final idx = _driverLocations.indexWhere((d) => d.driverId == user.id);
    final nextPoint = LatLng(lat, lng);
    final prev = idx >= 0 ? _driverLocations[idx] : null;
    final effectiveHeading = heading ??
        (prev != null && haversineMeters(prev.point, nextPoint) >= 1.5
            ? bearingDegrees(prev.point, nextPoint)
            : (prev?.heading ?? 0));

    if (SupabaseConfig.isConfigured) {
      await Supabase.instance.client.from('driver_locations').upsert({
        'driver_id': user.id,
        'unit_id': unit?.id,
        'route_id': effectiveRouteId,
        'lat': lat,
        'lng': lng,
        'heading': effectiveHeading,
        'speed_kph': speedKph,
        'is_on_duty': isOnDuty,
        'seat_status': seatStatus,
        'available_seats': availableSeats,
        'waiting_minutes': waitingMinutes,
        'updated_at': DateTime.now().toIso8601String(),
      });
      await refreshLiveTelemetry();
      return;
    }

    final updated = DriverLocation(
      driverId: user.id,
      unitId: unit?.id ?? 'unit-1',
      routeId: effectiveRouteId,
      lat: lat,
      lng: lng,
      heading: effectiveHeading,
      speedKph: speedKph,
      isOnDuty: isOnDuty,
      seatStatus: seatStatus,
      availableSeats: availableSeats,
      waitingMinutes: waitingMinutes,
      updatedAt: DateTime.now(),
      bodyNumber: unit?.bodyNumber ?? 'JN-101',
      plateNumber: unit?.plateNumber ?? 'FWE-412',
      driverName: user.fullName,
    );
    if (idx >= 0) {
      _driverLocations[idx] = updated;
    } else {
      _driverLocations.add(updated);
    }
    notifyListeners();
  }

  Future<void> signOut() async {
    _demoTickTimer?.cancel();
    _demoTickTimer = null;
    await _realtimeChannel?.unsubscribe();
    _realtimeChannel = null;

    if (SupabaseConfig.isConfigured) {
      await Supabase.instance.client.auth.signOut();
    }
    _currentProfile = null;
    notifyListeners();
  }

  void _seedDemoData() {
    if (_routes.isNotEmpty) return;

    _routes = const [
      JeepneyRoute(
        id: 'route-bata',
        code: 'BATA-LIB',
        name: 'Bata – Libertad',
        origin: 'Bata Terminal',
        destination: 'Libertad Public Market',
        colorHex: '#0F766E',
        waypoints: BacolodRoutePaths.bata,
      ),
      JeepneyRoute(
        id: 'route-mand',
        code: 'MAND-LIB',
        name: 'Mandalagan – Libertad',
        origin: 'Mandalagan',
        destination: 'Libertad Public Market',
        colorHex: '#0284C7',
        waypoints: BacolodRoutePaths.mand,
      ),
      JeepneyRoute(
        id: 'route-home',
        code: 'HOME-CM',
        name: 'Homesite – Central Market',
        origin: 'Homesite',
        destination: 'Bacolod Central Market',
        colorHex: '#D97706',
        waypoints: BacolodRoutePaths.home,
      ),
      JeepneyRoute(
        id: 'route-sumag',
        code: 'SUM-CM',
        name: 'Sum-ag – Central Market',
        origin: 'Sum-ag Terminal',
        destination: 'Bacolod Central Market',
        colorHex: '#DC2626',
        waypoints: BacolodRoutePaths.sumag,
      ),
      JeepneyRoute(
        id: 'route-talisay',
        code: 'BAC-TAL',
        name: 'Bacolod – Talisay',
        origin: 'Capitol Lagoon (Bacolod)',
        destination: 'Talisay Public Plaza',
        colorHex: '#0D9488',
        waypoints: BacolodRoutePaths.talisay,
        returnWaypoints: BacolodRoutePaths.talisayReturn,
      ),
      JeepneyRoute(
        id: 'route-silay',
        code: 'BAC-SIL',
        name: 'Bacolod – Talisay – Silay',
        origin: 'Bacolod Northbound / Bata',
        destination: 'Silay Public Plaza',
        colorHex: '#2563EB',
        waypoints: BacolodRoutePaths.silay,
        returnWaypoints: BacolodRoutePaths.silayReturn,
      ),
    ];

    _stops = const [
      DesignatedStop(
        id: 'stop-bata-1',
        routeId: 'route-bata',
        name: 'Bata Flyover Stop',
        lat: 10.7082,
        lng: 122.9612,
        sequenceOrder: 1,
      ),
      DesignatedStop(
        id: 'stop-bata-2',
        routeId: 'route-bata',
        name: 'Robinsons Place Bacolod',
        lat: 10.6915,
        lng: 122.9571,
        sequenceOrder: 2,
      ),
      DesignatedStop(
        id: 'stop-bata-3',
        routeId: 'route-bata',
        name: 'Lacson – Capitol Lagoon',
        lat: 10.6765,
        lng: 122.9509,
        sequenceOrder: 3,
      ),
      DesignatedStop(
        id: 'stop-bata-4',
        routeId: 'route-bata',
        name: 'Libertad Public Market',
        lat: 10.6601,
        lng: 122.9472,
        sequenceOrder: 4,
      ),
      DesignatedStop(
        id: 'stop-mand-1',
        routeId: 'route-mand',
        name: 'Mandalagan – Bangga Ramos',
        lat: 10.6989,
        lng: 122.9650,
        sequenceOrder: 1,
      ),
      DesignatedStop(
        id: 'stop-mand-2',
        routeId: 'route-mand',
        name: 'USLS / La Salle Stop',
        lat: 10.6801,
        lng: 122.9542,
        sequenceOrder: 2,
      ),
      DesignatedStop(
        id: 'stop-home-1',
        routeId: 'route-home',
        name: 'Homesite Terminal',
        lat: 10.6695,
        lng: 122.9788,
        sequenceOrder: 1,
      ),
      DesignatedStop(
        id: 'stop-home-2',
        routeId: 'route-home',
        name: 'New Government Center (NGC)',
        lat: 10.6739,
        lng: 122.9602,
        sequenceOrder: 2,
      ),
      DesignatedStop(
        id: 'stop-sumag-1',
        routeId: 'route-sumag',
        name: 'Singcang Airport Crossing',
        lat: 10.6488,
        lng: 122.9428,
        sequenceOrder: 1,
      ),
      DesignatedStop(
        id: 'stop-tal-1',
        routeId: 'route-talisay',
        name: 'Talisay North Point Crossing',
        lat: 10.72445,
        lng: 122.96240,
        sequenceOrder: 1,
      ),
      DesignatedStop(
        id: 'stop-tal-2',
        routeId: 'route-talisay',
        name: 'Talisay Public Plaza / Market',
        lat: 10.736976,
        lng: 122.966754,
        sequenceOrder: 2,
      ),
      DesignatedStop(
        id: 'stop-tal-3',
        routeId: 'route-talisay',
        name: 'Jorex (Capitan Sabi St.)',
        lat: 10.740070,
        lng: 122.967863,
        sequenceOrder: 3,
      ),
      DesignatedStop(
        id: 'stop-tal-4',
        routeId: 'route-talisay',
        name: 'Carlos Hilado Memorial State University (CHMSU)',
        lat: 10.742710,
        lng: 122.968880,
        sequenceOrder: 4,
      ),
      DesignatedStop(
        id: 'stop-sil-1',
        routeId: 'route-silay',
        name: 'Talisay Public Plaza',
        lat: 10.736976,
        lng: 122.966754,
        sequenceOrder: 1,
      ),
      DesignatedStop(
        id: 'stop-sil-1b',
        routeId: 'route-silay',
        name: 'Jorex (Capitan Sabi St.)',
        lat: 10.740070,
        lng: 122.967863,
        sequenceOrder: 2,
      ),
      DesignatedStop(
        id: 'stop-sil-1c',
        routeId: 'route-silay',
        name: 'Carlos Hilado Memorial State University (CHMSU)',
        lat: 10.742710,
        lng: 122.968880,
        sequenceOrder: 3,
      ),
      DesignatedStop(
        id: 'stop-sil-2',
        routeId: 'route-silay',
        name: 'Silay Airport Access Crossing',
        lat: 10.78856,
        lng: 122.97076,
        sequenceOrder: 2,
      ),
      DesignatedStop(
        id: 'stop-sil-3',
        routeId: 'route-silay',
        name: 'Silay Public Plaza / Market',
        lat: 10.79949,
        lng: 122.97622,
        sequenceOrder: 3,
      ),
      DesignatedStop(
        id: 'stop-sil-4',
        routeId: 'route-silay',
        name: 'Teresita Jalandoni Hospital (Silay)',
        lat: 10.807315,
        lng: 122.978438,
        sequenceOrder: 4,
      ),
    ];

    _units = const [
      JeepneyUnit(
        id: 'unit-1',
        plateNumber: 'FWE-412',
        bodyNumber: 'JN-101',
        routeId: 'route-bata',
        driverId: 'demo-driver-1',
      ),
      JeepneyUnit(
        id: 'unit-2',
        plateNumber: 'FVG-829',
        bodyNumber: 'JN-104',
        routeId: 'route-mand',
        driverId: 'demo-driver-2',
      ),
      JeepneyUnit(
        id: 'unit-3',
        plateNumber: 'FHA-203',
        bodyNumber: 'JN-208',
        routeId: 'route-home',
        driverId: 'demo-driver-3',
      ),
      JeepneyUnit(
        id: 'unit-4',
        plateNumber: 'FJK-915',
        bodyNumber: 'JN-305',
        routeId: 'route-sumag',
        driverId: 'demo-driver-4',
      ),
      JeepneyUnit(
        id: 'unit-5',
        plateNumber: 'FNE-701',
        bodyNumber: 'JN-401',
        routeId: 'route-talisay',
        driverId: 'demo-driver-5',
      ),
      JeepneyUnit(
        id: 'unit-6',
        plateNumber: 'FNS-882',
        bodyNumber: 'JN-501',
        routeId: 'route-silay',
        driverId: 'demo-driver-6',
      ),
    ];

    final now = DateTime.now();
    _driverLocations = [
      DriverLocation(
        driverId: 'demo-driver-1',
        unitId: 'unit-1',
        routeId: 'route-bata',
        lat: 10.70659,
        lng: 122.96234,
        speedKph: 24,
        isOnDuty: true,
        seatStatus: 'available',
        updatedAt: now,
        bodyNumber: 'JN-101',
        plateNumber: 'FWE-412',
        driverName: 'Juan Dela Cruz',
      ),
      DriverLocation(
        driverId: 'demo-driver-1b',
        unitId: 'unit-1b',
        routeId: 'route-bata',
        lat: 10.67661,
        lng: 122.95064,
        speedKph: 22,
        isOnDuty: true,
        seatStatus: 'available',
        availableSeats: 5,
        updatedAt: now,
        bodyNumber: 'JN-102',
        plateNumber: 'FWE-419',
        driverName: 'Marco Tan',
      ),
      DriverLocation(
        driverId: 'demo-driver-1c',
        unitId: 'unit-1c',
        routeId: 'route-bata',
        lat: 10.66622,
        lng: 122.94896,
        speedKph: 25,
        isOnDuty: true,
        seatStatus: 'available',
        updatedAt: now,
        bodyNumber: 'JN-103',
        plateNumber: 'FWE-425',
        driverName: 'Rico Gomez',
      ),
      DriverLocation(
        driverId: 'demo-driver-2',
        unitId: 'unit-2',
        routeId: 'route-mand',
        lat: 10.69833,
        lng: 122.96205,
        speedKph: 20,
        isOnDuty: true,
        seatStatus: 'available',
        availableSeats: 5,
        updatedAt: now,
        bodyNumber: 'JN-104',
        plateNumber: 'FVG-829',
        driverName: 'Pedro Reyes',
      ),
      DriverLocation(
        driverId: 'demo-driver-2b',
        unitId: 'unit-2b',
        routeId: 'route-mand',
        lat: 10.67661,
        lng: 122.95064,
        speedKph: 23,
        isOnDuty: true,
        seatStatus: 'available',
        updatedAt: now,
        bodyNumber: 'JN-105',
        plateNumber: 'FVG-835',
        driverName: 'Dante Cruz',
      ),
      DriverLocation(
        driverId: 'demo-driver-3',
        unitId: 'unit-3',
        routeId: 'route-home',
        lat: 10.67146,
        lng: 122.96837,
        speedKph: 26,
        isOnDuty: true,
        seatStatus: 'available',
        updatedAt: now,
        bodyNumber: 'JN-208',
        plateNumber: 'FHA-203',
        driverName: 'Ramon Villanueva',
      ),
      DriverLocation(
        driverId: 'demo-driver-3b',
        unitId: 'unit-3b',
        routeId: 'route-home',
        lat: 10.67124,
        lng: 122.95646,
        speedKph: 21,
        isOnDuty: true,
        seatStatus: 'available',
        availableSeats: 5,
        updatedAt: now,
        bodyNumber: 'JN-209',
        plateNumber: 'FHA-215',
        driverName: 'Joel Ramos',
      ),
      DriverLocation(
        driverId: 'demo-driver-4',
        unitId: 'unit-4',
        routeId: 'route-sumag',
        lat: 10.63030,
        lng: 122.92763,
        speedKph: 28,
        isOnDuty: true,
        seatStatus: 'full',
        availableSeats: 0,
        updatedAt: now,
        bodyNumber: 'JN-305',
        plateNumber: 'FJK-915',
        driverName: 'Carlo Mendoza',
      ),
      DriverLocation(
        driverId: 'demo-driver-4b',
        unitId: 'unit-4b',
        routeId: 'route-sumag',
        lat: 10.66015,
        lng: 122.94710,
        speedKph: 24,
        isOnDuty: true,
        seatStatus: 'available',
        updatedAt: now,
        bodyNumber: 'JN-306',
        plateNumber: 'FJK-922',
        driverName: 'Leo Navarro',
      ),
      DriverLocation(
        driverId: 'demo-driver-5',
        unitId: 'unit-5',
        routeId: 'route-talisay',
        lat: 10.68457,
        lng: 122.95655,
        speedKph: 27,
        isOnDuty: true,
        seatStatus: 'available',
        updatedAt: now,
        bodyNumber: 'JN-401',
        plateNumber: 'FNE-701',
        driverName: 'Lito Navarro',
      ),
      DriverLocation(
        driverId: 'demo-driver-5b',
        unitId: 'unit-5b',
        routeId: 'route-talisay',
        lat: 10.70810,
        lng: 122.96238,
        speedKph: 25,
        isOnDuty: true,
        seatStatus: 'available',
        availableSeats: 5,
        updatedAt: now,
        bodyNumber: 'JN-402',
        plateNumber: 'FNE-714',
        driverName: 'Arnel Flores',
      ),
      DriverLocation(
        driverId: 'demo-driver-5c',
        unitId: 'unit-5c',
        routeId: 'route-talisay',
        lat: 10.72982,
        lng: 122.96419,
        speedKph: 29,
        isOnDuty: true,
        seatStatus: 'available',
        updatedAt: now,
        bodyNumber: 'JN-403',
        plateNumber: 'FNE-728',
        driverName: 'Gerry Diaz',
      ),
      DriverLocation(
        driverId: 'demo-driver-6',
        unitId: 'unit-6',
        routeId: 'route-silay',
        lat: 10.69498,
        lng: 122.96078,
        speedKph: 30,
        isOnDuty: true,
        seatStatus: 'available',
        updatedAt: now,
        bodyNumber: 'JN-501',
        plateNumber: 'FNS-882',
        driverName: 'Bong Bautista',
      ),
      DriverLocation(
        driverId: 'demo-driver-6b',
        unitId: 'unit-6b',
        routeId: 'route-silay',
        lat: 10.74271,
        lng: 122.96888,
        speedKph: 32,
        isOnDuty: true,
        seatStatus: 'available',
        availableSeats: 5,
        updatedAt: now,
        bodyNumber: 'JN-502',
        plateNumber: 'FNS-890',
        driverName: 'Erwin Lim',
      ),
      DriverLocation(
        driverId: 'demo-driver-6c',
        unitId: 'unit-6c',
        routeId: 'route-silay',
        lat: 10.807315,
        lng: 122.978438,
        speedKph: 0,
        isOnDuty: true,
        seatStatus: 'available',
        waitingMinutes: 10,
        updatedAt: now,
        bodyNumber: 'JN-503',
        plateNumber: 'FNS-897',
        driverName: 'Allan Perez (Waiting at Hospital)',
      ),
    ];

    // Stagger starting waypoint indices & directions so jeepneys patrol different spots
    _demoWaypointIndex.addAll({
      'demo-driver-1': 20,
      'demo-driver-1b': 110,
      'demo-driver-1c': 195,
      'demo-driver-2': 25,
      'demo-driver-2b': 115,
      'demo-driver-3': 15,
      'demo-driver-3b': 75,
      'demo-driver-4': 25,
      'demo-driver-4b': 145,
      'demo-driver-5': 30,
      'demo-driver-5b': 140,
      'demo-driver-5c': 250,
      'demo-driver-6': 40,
      'demo-driver-6b': 200,
      'demo-driver-6c': 360,
    });
    _demoDirection.addAll({
      'demo-driver-1c': -1,
      'demo-driver-2b': -1,
      'demo-driver-3b': -1,
      'demo-driver-4b': -1,
      'demo-driver-5b': -1,
      'demo-driver-6b': -1,
    });

    _waitingSignals = [
      WaitingSignal(
        id: 'wait-seed-1',
        commuterId: 'commuter-seed-1',
        stopId: 'stop-bata-3',
        routeId: 'route-bata',
        lat: 10.6765,
        lng: 122.9509,
        passengerCount: 2,
        status: 'waiting',
        createdAt: now.subtract(const Duration(minutes: 2)),
        expiresAt: now.add(const Duration(minutes: 13)),
        commuterName: 'Ana Lopez',
        stopName: 'Lacson – Capitol Lagoon',
      ),
      WaitingSignal(
        id: 'wait-seed-2',
        commuterId: 'commuter-seed-2',
        stopId: 'stop-bata-4',
        routeId: 'route-bata',
        lat: 10.6601,
        lng: 122.9472,
        passengerCount: 1,
        status: 'waiting',
        createdAt: now.subtract(const Duration(minutes: 4)),
        expiresAt: now.add(const Duration(minutes: 11)),
        commuterName: 'Mark Rivera',
        stopName: 'Libertad Public Market',
      ),
      WaitingSignal(
        id: 'wait-seed-3',
        commuterId: 'commuter-seed-3',
        stopId: 'stop-sil-4',
        routeId: 'route-silay',
        lat: 10.807315,
        lng: 122.978438,
        passengerCount: 3,
        status: 'waiting',
        createdAt: now.subtract(const Duration(minutes: 1)),
        expiresAt: now.add(const Duration(minutes: 14)),
        commuterName: 'Carlo Villanueva',
        stopName: 'Teresita Jalandoni Hospital (Silay)',
      ),
      WaitingSignal(
        id: 'wait-seed-4',
        commuterId: 'commuter-seed-4',
        stopId: 'stop-sil-3',
        routeId: 'route-silay',
        lat: 10.79949,
        lng: 122.97622,
        passengerCount: 2,
        status: 'waiting',
        createdAt: now.subtract(const Duration(minutes: 3)),
        expiresAt: now.add(const Duration(minutes: 12)),
        commuterName: 'Grace Navarro',
        stopName: 'Silay Public Plaza / Market',
      ),
      WaitingSignal(
        id: 'wait-seed-5',
        commuterId: 'commuter-seed-5',
        stopId: 'stop-sil-1',
        routeId: 'route-silay',
        lat: 10.736976,
        lng: 122.966754,
        passengerCount: 4,
        status: 'waiting',
        createdAt: now.subtract(const Duration(minutes: 2)),
        expiresAt: now.add(const Duration(minutes: 13)),
        commuterName: 'Paolo Lim',
        stopName: 'Talisay Public Plaza',
      ),
      WaitingSignal(
        id: 'wait-seed-5b',
        commuterId: 'commuter-seed-5b',
        stopId: 'stop-sil-1b',
        routeId: 'route-silay',
        lat: 10.740070,
        lng: 122.967863,
        passengerCount: 2,
        status: 'waiting',
        createdAt: now.subtract(const Duration(minutes: 1)),
        expiresAt: now.add(const Duration(minutes: 14)),
        commuterName: 'Mia Delgado',
        stopName: 'Jorex (Capitan Sabi St.)',
      ),
      WaitingSignal(
        id: 'wait-seed-5c',
        commuterId: 'commuter-seed-5c',
        stopId: 'stop-sil-1c',
        routeId: 'route-silay',
        lat: 10.742710,
        lng: 122.968880,
        passengerCount: 5,
        status: 'waiting',
        createdAt: now.subtract(const Duration(minutes: 1)),
        expiresAt: now.add(const Duration(minutes: 14)),
        commuterName: 'CHMSU Students',
        stopName: 'Carlos Hilado Memorial State University (CHMSU)',
      ),
      WaitingSignal(
        id: 'wait-seed-6',
        commuterId: 'commuter-seed-6',
        stopId: 'stop-tal-1',
        routeId: 'route-talisay',
        lat: 10.72445,
        lng: 122.96240,
        passengerCount: 2,
        status: 'waiting',
        createdAt: now.subtract(const Duration(minutes: 2)),
        expiresAt: now.add(const Duration(minutes: 13)),
        commuterName: 'Rhea Torres',
        stopName: 'Talisay North Point Crossing',
      ),
      WaitingSignal(
        id: 'wait-seed-7',
        commuterId: 'commuter-seed-7',
        stopId: 'stop-tal-2',
        routeId: 'route-talisay',
        lat: 10.73682,
        lng: 122.96741,
        passengerCount: 3,
        status: 'waiting',
        createdAt: now.subtract(const Duration(minutes: 1)),
        expiresAt: now.add(const Duration(minutes: 14)),
        commuterName: 'Jessa Cruz',
        stopName: 'Talisay Public Plaza / Market',
      ),
      WaitingSignal(
        id: 'wait-seed-8',
        commuterId: 'commuter-seed-8',
        stopId: 'stop-mand-2',
        routeId: 'route-mand',
        lat: 10.6801,
        lng: 122.9542,
        passengerCount: 4,
        status: 'waiting',
        createdAt: now.subtract(const Duration(minutes: 2)),
        expiresAt: now.add(const Duration(minutes: 13)),
        commuterName: 'Nina Santos',
        stopName: 'USLS / La Salle Stop',
      ),
      WaitingSignal(
        id: 'wait-seed-9',
        commuterId: 'commuter-seed-9',
        stopId: 'stop-home-2',
        routeId: 'route-home',
        lat: 10.6739,
        lng: 122.9602,
        passengerCount: 3,
        status: 'waiting',
        createdAt: now.subtract(const Duration(minutes: 3)),
        expiresAt: now.add(const Duration(minutes: 12)),
        commuterName: 'Kevin Flores',
        stopName: 'New Government Center (NGC)',
      ),
      WaitingSignal(
        id: 'wait-seed-10',
        commuterId: 'commuter-seed-10',
        stopId: 'stop-sumag-1',
        routeId: 'route-sumag',
        lat: 10.6488,
        lng: 122.9428,
        passengerCount: 2,
        status: 'waiting',
        createdAt: now.subtract(const Duration(minutes: 1)),
        expiresAt: now.add(const Duration(minutes: 14)),
        commuterName: 'Tessa Gomez',
        stopName: 'Singcang Airport Crossing',
      ),
    ];
  }

  void toggleDemoPlayback() {
    _isDemoPlaying = !_isDemoPlaying;
    if (_isDemoPlaying) {
      _startDemoSimulation();
    } else {
      _demoTickTimer?.cancel();
      _demoTickTimer = null;
    }
    notifyListeners();
  }

  void _startDemoSimulation() {
    _demoTickTimer?.cancel();
    if (!_isDemoPlaying) return;
    _demoTickTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) {
      if (_currentProfile == null || SupabaseConfig.isConfigured || !_isDemoPlaying) {
        return;
      }

      for (int i = 0; i < _driverLocations.length; i++) {
        final d = _driverLocations[i];
        if (!d.isOnDuty) continue;
        // Skip auto-moving the currently logged-in driver or the stationary Silay Hospital jeepney
        if (d.driverId == _currentProfile?.id || d.driverId == 'demo-driver-6c') {
          continue;
        }

        final route = routeById(d.routeId);
        if (route == null || route.waypoints.length < 2) continue;

        final cur = _demoWaypointIndex[d.driverId] ?? 0;
        var dir = _demoDirection[d.driverId] ?? 1;
        final step = route.waypoints.length > 80 ? 3 : 1;
        var nextIdx = cur + (dir * step);
        if (nextIdx >= route.waypoints.length) {
          dir = -1;
          nextIdx = route.waypoints.length - 1 - step;
        } else if (nextIdx < 0) {
          dir = 1;
          nextIdx = step;
        }
        nextIdx = nextIdx.clamp(0, route.waypoints.length - 1);
        _demoDirection[d.driverId] = dir;
        _demoWaypointIndex[d.driverId] = nextIdx;

        final target = route.waypoints[nextIdx];
        final nextHeading = haversineMeters(d.point, target) >= 1.0
            ? bearingDegrees(d.point, target)
            : d.heading;
        _driverLocations[i] = d.copyWith(
          lat: target.latitude,
          lng: target.longitude,
          heading: nextHeading,
          updatedAt: DateTime.now(),
        );
      }
      _expireStaleWaitingSignals();
      notifyListeners();
    });
  }

  void _expireStaleWaitingSignals() {
    var changed = false;
    _waitingSignals = _waitingSignals.map((w) {
      if (w.status == 'waiting' && w.isExpired) {
        changed = true;
        return w.copyWith(status: 'expired');
      }
      return w;
    }).toList();
    if (changed) {
      notifyListeners();
    }
  }
}
