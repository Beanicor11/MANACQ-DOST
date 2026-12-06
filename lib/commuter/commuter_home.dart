import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:jeepnear/models/jeepnear_models.dart';
import 'package:jeepnear/services/jeepnear_repository.dart';
import 'package:jeepnear/theme/app_colors.dart';
import 'package:jeepnear/widgets/location_callout_bubble.dart';
import 'package:jeepnear/widgets/pulsing_ring.dart';
import 'package:latlong2/latlong.dart';

class CommuterHomePage extends StatefulWidget {
  const CommuterHomePage({super.key});

  @override
  State<CommuterHomePage> createState() => _CommuterHomePageState();
}

class _CommuterHomePageState extends State<CommuterHomePage> {
  final MapController _mapController = MapController();
  LatLng _myLocation = const LatLng(10.6765, 122.9509); // Capitol Lagoon, Bacolod
  double _currentZoom = 13.8;
  String? _selectedRouteId;
  String _mapStyle = 'osm'; // 'satellite' | 'streets' | 'osm'
  String? _selectedDriverId;
  DesignatedStop? _selectedStop;
  int _passengerCount = 1;
  bool _locating = false;
  bool _fullMapMode = false;
  StreamSubscription<Position>? _gpsSub;
  Timer? _autoBoardTimer;
  Timer? _countdownTimer;
  DateTime? _nearJeepSince;
  String? _nearJeepDriverId;

  @override
  void initState() {
    super.initState();
    _detectMyLocation();
    _autoBoardTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _checkAutoBoarding(),
    );
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final hasActiveCountdown = JeepNearRepository.instance.activeDrivers.any(
        (d) => d.waitingMinutes > 0,
      );
      if (hasActiveCountdown) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _gpsSub?.cancel();
    _autoBoardTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkAutoBoarding() async {
    final repo = JeepNearRepository.instance;
    final uid = repo.currentProfile?.id;
    if (uid == null) return;

    WaitingSignal? mySignal;
    for (final s in repo.activeWaitingSignals) {
      if (s.commuterId == uid) {
        mySignal = s;
        break;
      }
    }
    if (mySignal == null) {
      _nearJeepSince = null;
      _nearJeepDriverId = null;
      return;
    }

    DriverLocation? matchedDriver;
    for (final d in repo.activeDrivers) {
      if (d.speedKph >= 10 && haversineMeters(_myLocation, d.point) <= 45) {
        matchedDriver = d;
        break;
      }
    }

    if (matchedDriver == null) {
      _nearJeepSince = null;
      _nearJeepDriverId = null;
      return;
    }

    if (_nearJeepDriverId != matchedDriver.driverId) {
      _nearJeepDriverId = matchedDriver.driverId;
      _nearJeepSince = DateTime.now();
      return;
    }

    if (_nearJeepSince != null &&
        DateTime.now().difference(_nearJeepSince!).inSeconds >= 15) {
      _nearJeepSince = null;
      _nearJeepDriverId = null;
      await repo.markCommuterBoarded(mySignal.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Auto-detected you are on board ${matchedDriver.bodyNumber ?? 'the jeepney'}. Waiting pin cleared.',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  Future<void> _detectMyLocation() async {
    setState(() => _locating = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse) {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 6),
          ),
        );
        if (!mounted) return;
        setState(() {
          _myLocation = LatLng(pos.latitude, pos.longitude);
        });
        _mapController.move(_myLocation, 14.5);

        _gpsSub?.cancel();
        _gpsSub = Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
          ),
        ).listen((livePos) {
          if (!mounted) return;
          setState(() {
            _myLocation = LatLng(livePos.latitude, livePos.longitude);
          });
          _checkAutoBoarding();
        });
      }
    } catch (_) {
      // Keep Bacolod City center fallback when GPS is unavailable (e.g. emulator/web).
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Color _seatColor(String status, int availableSeats) {
    if (status == 'full' || availableSeats <= 0) {
      return AppColors.danger;
    }
    return AppColors.success;
  }

  String _seatLabel(String status, int availableSeats) {
    if (status == 'full' || availableSeats <= 0) {
      return 'Full';
    }
    return '$availableSeats ${availableSeats == 1 ? 'seat' : 'seats'}';
  }

  Future<void> _signalWaiting(DesignatedStop stop) async {
    await JeepNearRepository.instance.sendWaitingSignal(
      stop: stop,
      passengerCount: _passengerCount,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Waiting signal sent at ${stop.name} ($_passengerCount pax). Drivers on this route can see you.',
        ),
        backgroundColor: AppColors.primary,
      ),
    );
  }

  Future<void> _signalWaitingInCurrentArea() async {
    final repo = JeepNearRepository.instance;
    final candidates = repo.stops.where((s) {
      if (_selectedRouteId == null) return true;
      return s.routeId == _selectedRouteId;
    }).toList();
    if (candidates.isEmpty) return;

    candidates.sort(
      (a, b) => haversineMeters(_myLocation, a.point)
          .compareTo(haversineMeters(_myLocation, b.point)),
    );
    final nearestStop = candidates.first;
    final areaLabel = describeNegrosLocation(_myLocation, stops: repo.stops);

    await repo.sendWaitingSignal(
      stop: nearestStop,
      passengerCount: _passengerCount,
      currentPoint: _myLocation,
      areaLabel: areaLabel,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Waiting signal sent in $areaLabel. Drivers can now see you.',
        ),
        backgroundColor: AppColors.accent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final repo = JeepNearRepository.instance;

    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final routes = repo.routes;
        final visibleDrivers = repo.activeDrivers.where((d) {
          if (_selectedRouteId == null) return true;
          return d.routeId == _selectedRouteId;
        }).toList()
          ..sort((a, b) {
            final distA = haversineMeters(_myLocation, a.point);
            final distB = haversineMeters(_myLocation, b.point);
            return distA.compareTo(distB);
          });

        final visibleStops = repo.stops.where((s) {
          if (_selectedRouteId == null) return true;
          return s.routeId == _selectedRouteId;
        }).toList();

        WaitingSignal? myActiveSignal;
        for (final sig in repo.activeWaitingSignals) {
          if (sig.commuterId == repo.currentProfile?.id) {
            myActiveSignal = sig;
            break;
          }
        }

        return Scaffold(
          backgroundColor: c.scaffold,
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'JeepNear Commuter',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                Text(
                  repo.currentProfile?.fullName ?? 'Bacolod City',
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: repo.isDemoPlaying
                    ? 'Pause moving jeepneys'
                    : 'Play moving jeepneys',
                onPressed: repo.toggleDemoPlayback,
                icon: Icon(
                  repo.isDemoPlaying
                      ? Icons.pause_circle_outline_rounded
                      : Icons.play_circle_outline_rounded,
                ),
              ),
              IconButton(
                tooltip: 'Center on my location',
                onPressed: _locating ? null : _detectMyLocation,
                icon: const Icon(Icons.my_location_rounded),
              ),
              IconButton(
                tooltip: 'Sign out',
                onPressed: () => repo.signOut(),
                icon: const Icon(Icons.logout_rounded),
              ),
            ],
          ),
          body: Column(
            children: [
              // Route & Destination selector (left) + Map View selector (right)
              if (!_fullMapMode)
                Container(
                color: c.surface,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: DropdownButtonFormField<String?>(
                        initialValue: _selectedRouteId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Select Route to Check',
                          prefixIcon: Icon(Icons.route_rounded),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('All Routes'),
                          ),
                          for (final r in routes)
                            DropdownMenuItem<String?>(
                              value: r.id,
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: r.color,
                                    radius: 6,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${r.name} (${r.origin} → ${r.destination})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        onChanged: (val) {
                          setState(() {
                            _selectedRouteId = val;
                            _selectedStop = null;
                          });
                          if (val != null) {
                            final selected = repo.routeById(val);
                            if (selected != null &&
                                selected.waypoints.isNotEmpty) {
                              final mid = selected
                                  .waypoints[selected.waypoints.length ~/ 2];
                              _mapController.move(mid, 13.0);
                            }
                          } else {
                            _mapController.move(_myLocation, 13.8);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        initialValue: _mapStyle,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Map View',
                          prefixIcon: Icon(Icons.layers_rounded),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'satellite',
                            child: Row(
                              children: [
                                Icon(Icons.satellite_alt_rounded, size: 17),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Satellite & Places',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'streets',
                            child: Row(
                              children: [
                                Icon(Icons.map_outlined, size: 17),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Streets',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'osm',
                            child: Row(
                              children: [
                                Icon(Icons.public_rounded, size: 17),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'OSM',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _mapStyle = val);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),

              // Active Waiting Signal banner
              if (myActiveSignal != null)
                Container(
                  width: double.infinity,
                  color: AppColors.primary.withValues(alpha: 0.12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.waving_hand_rounded,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Waiting at ${myActiveSignal.stopName ?? repo.stopById(myActiveSignal.stopId)?.name ?? 'Area'} (${myActiveSignal.passengerCount} pax) • Expires in ${myActiveSignal.remainingMinutes}m',
                          style: TextStyle(
                            color: c.text,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            repo.cancelMyWaitingSignal(myActiveSignal!.id),
                        child: const Text('Cancel'),
                      ),
                    ],
                  ),
                ),

              // Digital Map
              Expanded(
                flex: 5,
                child: Stack(
                  children: [
                    FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _myLocation,
                    initialZoom: 13.8,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                    ),
                    onPositionChanged: (camera, _) {
                      if ((camera.zoom - _currentZoom).abs() > 0.15) {
                        setState(() => _currentZoom = camera.zoom);
                      }
                    },
                    onTap: (_, _) => setState(() {
                      _selectedStop = null;
                      _selectedDriverId = null;
                    }),
                  ),
                  children: [
                    if (_mapStyle == 'satellite') ...[
                      TileLayer(
                        urlTemplate:
                            'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
                        userAgentPackageName: 'com.jeepnear.bacolod',
                      ),
                      TileLayer(
                        urlTemplate:
                            'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
                        userAgentPackageName: 'com.jeepnear.bacolod',
                      ),
                    ] else if (_mapStyle == 'streets')
                      TileLayer(
                        urlTemplate:
                            'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
                        userAgentPackageName: 'com.jeepnear.bacolod',
                      )
                    else
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.jeepnear.bacolod',
                      ),
                    // Route polylines (thick, solid teal/cyan road lines ahead of and behind vehicles)
                    PolylineLayer(
                      polylines: [
                        for (final r in routes)
                          if (_selectedRouteId == null ||
                              _selectedRouteId == r.id) ...[
                            Polyline(
                              points: r.waypoints,
                              strokeWidth: 10.0,
                              borderStrokeWidth: 2.5,
                              borderColor: Colors.white.withValues(alpha: 0.95),
                              strokeCap: StrokeCap.round,
                              strokeJoin: StrokeJoin.round,
                              color: const Color(0xFF00ACC1),
                            ),
                            if (r.returnWaypoints.isNotEmpty)
                              Polyline(
                                points: r.returnWaypoints,
                                strokeWidth: 10.0,
                                borderStrokeWidth: 2.5,
                                borderColor: Colors.white.withValues(
                                  alpha: 0.95,
                                ),
                                strokeCap: StrokeCap.round,
                                strokeJoin: StrokeJoin.round,
                                color: const Color(0xFF00ACC1),
                              ),
                          ],
                      ],
                    ),
                    // Designated stop markers
                    MarkerLayer(
                      markers: [
                        for (final stop in visibleStops)
                          Marker(
                            point: stop.point,
                            width: 36,
                            height: 36,
                            child: GestureDetector(
                              onTap: () => setState(() => _selectedStop = stop),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: _selectedStop?.id == stop.id
                                      ? AppColors.accent
                                      : Colors.white,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.primary,
                                    width: 2.5,
                                  ),
                                ),
                                child: Icon(
                                  Icons.hail_rounded,
                                  size: 18,
                                  color: _selectedStop?.id == stop.id
                                      ? Colors.white
                                      : AppColors.primary,
                                ),
                              ),
                            ),
                          ),
                        // Commuter location marker (green dot + ring)
                        Marker(
                          point: _myLocation,
                          width: 44,
                          height: 44,
                          child: PulsingRing(
                            color: AppColors.success,
                            size: 44,
                            child: Container(
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                color: AppColors.success,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2.5,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        // Live jeepney markers (centered on road, stays readable on zoom)
                        for (final d in visibleDrivers)
                          ...() {
                            final jeepH = (38.0 + (_currentZoom - 13.5) * 1.5)
                                .clamp(34.0, 48.0);
                            final jeepW = jeepH * 0.55;
                            final ringSize = jeepH + 8.0;
                            return [
                              Marker(
                                point: d.point,
                                width: ringSize + 24,
                                height: ringSize + 24,
                                alignment: Alignment.center,
                                child: GestureDetector(
                                  onTap: () => setState(() {
                                    _selectedDriverId =
                                        _selectedDriverId == d.driverId
                                            ? null
                                            : d.driverId;
                                  }),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    clipBehavior: Clip.none,
                                    children: [
                                      PulsingRing(
                                        color: AppColors.danger,
                                        size: ringSize,
                                        duration: const Duration(
                                          milliseconds: 700,
                                        ),
                                        child: Transform.rotate(
                                          angle: d.heading * math.pi / 180.0,
                                          child: Image.asset(
                                            'assets/images/jeepney_3d_icon.png',
                                            width: jeepW,
                                            height: jeepH,
                                            fit: BoxFit.contain,
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        top: 0,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _seatColor(
                                              d.seatStatus,
                                              d.availableSeats,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                            boxShadow: const [
                                              BoxShadow(
                                                color: Colors.black26,
                                                blurRadius: 2,
                                              ),
                                            ],
                                          ),
                                          child: Text(
                                            d.bodyNumber ?? 'JEEP',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 9,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ];
                          }(),
                      ],
                    ),
                    // Speech-bubble location callout when a jeepney is tapped
                    if (_selectedDriverId != null)
                      MarkerLayer(
                        markers: [
                          for (final d in visibleDrivers)
                            if (d.driverId == _selectedDriverId)
                              Marker(
                                point: d.point,
                                width: 270,
                                height: 145,
                                alignment: Alignment.topCenter,
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 20),
                                  child: LocationCalloutBubble(
                                    locationText: describeNegrosLocation(
                                      d.point,
                                      stops: repo.stops,
                                    ),
                                    subtitle: d.isWaitingCountdownActive
                                        ? '${d.bodyNumber ?? 'Jeepney'} • ${_seatLabel(d.seatStatus, d.availableSeats)} • ${d.isAboutToGo ? 'About to go! ${d.waitingCountdownLabel}' : 'Waiting ${d.waitingCountdownLabel} left'}'
                                        : '${d.bodyNumber ?? 'Jeepney'} • ${_seatLabel(d.seatStatus, d.availableSeats)}',
                                  ),
                                ),
                              ),
                        ],
                      ),
                  ],
                ),
                    Positioned(
                      bottom: 14,
                      left: 14,
                      child: FloatingActionButton.extended(
                        heroTag: 'commuter_waiting_area_btn',
                        backgroundColor: myActiveSignal != null
                            ? AppColors.danger
                            : AppColors.accent,
                        foregroundColor: Colors.white,
                        onPressed: () {
                          if (myActiveSignal != null) {
                            repo.cancelMyWaitingSignal(myActiveSignal.id);
                          } else {
                            _signalWaitingInCurrentArea();
                          }
                        },
                        icon: Icon(
                          myActiveSignal != null
                              ? Icons.close_rounded
                              : Icons.waving_hand_rounded,
                        ),
                        label: Text(
                          myActiveSignal != null
                              ? 'Cancel Waiting'
                              : "I'm Waiting Here",
                        ),
                      ),
                    ),
                    Positioned(
                      top: 14,
                      right: 14,
                      child: FloatingActionButton.small(
                        heroTag: 'commuter_reset_view_btn',
                        tooltip: 'Back to original map view',
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.primary,
                        onPressed: () {
                          _mapController.move(_myLocation, 13.8);
                          _mapController.rotate(0);
                        },
                        child: const Icon(Icons.center_focus_strong_rounded),
                      ),
                    ),
                    Positioned(
                      bottom: 14,
                      right: 14,
                      child: FloatingActionButton.extended(
                        heroTag: 'commuter_full_map_btn',
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        onPressed: () =>
                            setState(() => _fullMapMode = !_fullMapMode),
                        icon: Icon(
                          _fullMapMode
                              ? Icons.fullscreen_exit_rounded
                              : Icons.fullscreen_rounded,
                        ),
                        label: Text(
                          _fullMapMode ? 'Show Panel' : 'Full Map',
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Selected Stop Action Card OR Nearby Jeepneys List
              if (!_fullMapMode)
                Expanded(
                flex: 4,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: c.surface,
                    border: Border(top: BorderSide(color: c.border)),
                  ),
                  child: _selectedStop != null
                      ? _buildSelectedStopSheet(context, _selectedStop!, repo)
                      : _buildNearbyJeepneysList(
                          context,
                          visibleDrivers,
                          visibleStops,
                          repo,
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSelectedStopSheet(
    BuildContext context,
    DesignatedStop stop,
    JeepNearRepository repo,
  ) {
    final c = AppColors.of(context);
    final route = repo.routeById(stop.routeId);
    final dist = haversineMeters(_myLocation, stop.point);

    final arrivingDrivers = repo.activeDrivers
        .where((d) => d.routeId == stop.routeId)
        .toList()
      ..sort(
        (a, b) => haversineMeters(a.point, stop.point)
            .compareTo(haversineMeters(b.point, stop.point)),
      );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.hail_rounded, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  stop.name,
                  style: TextStyle(
                    color: c.text,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => setState(() => _selectedStop = null),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Text(
            '${route?.name ?? 'Route'} • ${formatDistance(dist)} from you',
            style: TextStyle(color: c.textMuted, fontSize: 13),
          ),
          () {
            final totalWaitingAtStop = repo.activeWaitingSignals
                .where(
                  (w) =>
                      w.stopId == stop.id ||
                      haversineMeters(w.point, stop.point) <= 200,
                )
                .fold<int>(0, (sum, w) => sum + w.passengerCount);
            return Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Total waiting at this stop: $totalWaitingAtStop ${totalWaitingAtStop == 1 ? 'commuter' : 'commuters'}',
                style: const TextStyle(
                  color: AppColors.accent,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }(),
          const SizedBox(height: 10),
          Text(
            'Arriving Jeepneys at This Stop',
            style: TextStyle(
              color: c.text,
              fontWeight: FontWeight.bold,
              fontSize: 13.5,
            ),
          ),
          const SizedBox(height: 6),
          if (arrivingDrivers.isEmpty)
            Text(
              'No active jeepneys on this route right now.',
              style: TextStyle(color: c.textMuted, fontSize: 12.5),
            )
          else
            for (final d in arrivingDrivers) ...[
              () {
                final stopDist = haversineMeters(d.point, stop.point);
                final stopEta = estimateEtaMinutes(
                  stopDist,
                  speedKph: d.speedKph,
                );
                final isAtStop = stopDist < 150;
                final statusText = isAtStop
                    ? (d.isWaitingCountdownActive
                        ? (d.isAboutToGo
                            ? 'At stop • About to go! ${d.waitingCountdownLabel} left'
                            : 'At stop • Waiting ${d.waitingCountdownLabel} left')
                        : 'At stop now')
                    : (d.isWaitingCountdownActive
                        ? 'Arrives in ~$stopEta min • Waiting ${d.waitingCountdownLabel} left'
                        : 'Arrives in ~$stopEta min (${formatDistance(stopDist)})');

                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: AppColors.card(context: context, radius: 10),
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/images/jeepney_icon.png',
                        width: 28,
                        height: 18,
                        fit: BoxFit.contain,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              d.bodyNumber ?? 'Jeepney',
                              style: TextStyle(
                                color: c.text,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              statusText,
                              style: TextStyle(
                                color: isAtStop || d.waitingMinutes > 0
                                    ? AppColors.accent
                                    : c.textMuted,
                                fontSize: 12,
                                fontWeight: isAtStop || d.waitingMinutes > 0
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _seatColor(d.seatStatus, d.availableSeats)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _seatLabel(d.seatStatus, d.availableSeats),
                          style: TextStyle(
                            color: _seatColor(d.seatStatus, d.availableSeats),
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }(),
            ],
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                'Passengers:',
                style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 12),
              for (final count in [1, 2, 3, 4]) ...[
                ChoiceChip(
                  label: Text('$count'),
                  selected: _passengerCount == count,
                  onSelected: (_) => setState(() => _passengerCount = count),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => _signalWaiting(stop),
              icon: const Icon(Icons.waving_hand_rounded),
              label: const Text("I'm Waiting at This Stop"),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNearbyJeepneysList(
    BuildContext context,
    List<DriverLocation> drivers,
    List<DesignatedStop> stops,
    JeepNearRepository repo,
  ) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Row(
            children: [
              Text(
                'Nearby Jeepneys (${drivers.length})',
                style: TextStyle(
                  color: c.text,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const Spacer(),
              if (stops.isNotEmpty)
                TextButton.icon(
                  onPressed: () {
                    final sortedStops = [...stops]..sort(
                        (a, b) => haversineMeters(_myLocation, a.point)
                            .compareTo(haversineMeters(_myLocation, b.point)),
                      );
                    setState(() => _selectedStop = sortedStops.first);
                    _mapController.move(sortedStops.first.point, 15.2);
                  },
                  icon: const Icon(Icons.hail_rounded, size: 18),
                  label: const Text('Nearest Stop'),
                ),
            ],
          ),
        ),
        Expanded(
          child: drivers.isEmpty
              ? Center(
                  child: Text(
                    'No active jeepneys on this route right now.',
                    style: TextStyle(color: c.textMuted),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: drivers.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final d = drivers[index];
                    final route = repo.routeById(d.routeId);
                    final dist = haversineMeters(_myLocation, d.point);
                    final eta = estimateEtaMinutes(dist, speedKph: d.speedKph);

                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _mapController.move(d.point, 15.2),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: AppColors.card(context: context, radius: 14),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: (route?.color ?? AppColors.primary)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(5),
                                child: Image.asset(
                                  'assets/images/jeepney_icon.png',
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${d.bodyNumber ?? 'Jeepney'} • ${route?.name ?? 'Bacolod Route'}',
                                    style: TextStyle(
                                      color: c.text,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'To ${route?.destination ?? 'Terminal'} • ${formatDistance(dist)} (~$eta min)',
                                    style: TextStyle(
                                      color: c.textMuted,
                                      fontSize: 12,
                                    ),
                                  ),
                                  if (d.isWaitingCountdownActive)
                                    Text(
                                      d.isAboutToGo
                                          ? 'About to go! ${d.waitingCountdownLabel} left'
                                          : 'Waiting • ${d.waitingCountdownLabel} left',
                                      style: TextStyle(
                                        color: d.isAboutToGo
                                            ? AppColors.danger
                                            : AppColors.accent,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: _seatColor(d.seatStatus, d.availableSeats)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _seatLabel(d.seatStatus, d.availableSeats),
                                style: TextStyle(
                                  color: _seatColor(
                                    d.seatStatus,
                                    d.availableSeats,
                                  ),
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
