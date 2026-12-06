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

class DriverHomePage extends StatefulWidget {
  const DriverHomePage({super.key});

  @override
  State<DriverHomePage> createState() => _DriverHomePageState();
}

class _DriverHomePageState extends State<DriverHomePage> {
  final MapController _mapController = MapController();

  bool _isOnDuty = false;
  String _seatStatus = 'available';
  int _availableSeats = 12;
  int _waitingMinutes = 0;
  String? _assignedRouteId;
  LatLng _driverPosition = const LatLng(10.6915, 122.9571);
  double _driverHeading = 0;
  double _currentZoom = 13.8;
  bool _showMyLocationBubble = false;
  DesignatedStop? _selectedStop;
  bool _fullMapMode = false;
  StreamSubscription<Position>? _gpsSub;
  int _simIndex = 0;

  @override
  void initState() {
    super.initState();
    final repo = JeepNearRepository.instance;
    final uid = repo.currentProfile?.id;
    if (uid != null) {
      _assignedRouteId =
          repo.unitForDriver(uid)?.routeId ?? repo.routes.firstOrNull?.id;
    } else {
      _assignedRouteId = repo.routes.firstOrNull?.id;
    }
  }

  @override
  void dispose() {
    _gpsSub?.cancel();
    super.dispose();
  }

  Future<void> _toggleDuty() async {
    final nextDuty = !_isOnDuty;
    setState(() => _isOnDuty = nextDuty);

    if (nextDuty) {
      await _startGpsSharing();
    } else {
      await _gpsSub?.cancel();
      _gpsSub = null;
    }

    await JeepNearRepository.instance.updateDriverLocation(
      lat: _driverPosition.latitude,
      lng: _driverPosition.longitude,
      isOnDuty: nextDuty,
      seatStatus: _seatStatus,
      routeId: _assignedRouteId,
      availableSeats: _availableSeats,
      waitingMinutes: _waitingMinutes,
    );
  }

  Future<void> _startGpsSharing() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.always ||
          perm == LocationPermission.whileInUse) {
        _gpsSub?.cancel();
        _gpsSub = Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 15,
          ),
        ).listen((pos) {
          if (!mounted) return;
          final nextPos = LatLng(pos.latitude, pos.longitude);
          final nextHeading = (pos.heading >= 0 && pos.speed > 0.5)
              ? pos.heading
              : (haversineMeters(_driverPosition, nextPos) >= 1.5
                    ? bearingDegrees(_driverPosition, nextPos)
                    : _driverHeading);
          setState(() {
            _driverPosition = nextPos;
            _driverHeading = nextHeading;
          });
          JeepNearRepository.instance.updateDriverLocation(
            lat: pos.latitude,
            lng: pos.longitude,
            isOnDuty: _isOnDuty,
            seatStatus: _seatStatus,
            routeId: _assignedRouteId,
            speedKph: (pos.speed * 3.6).clamp(0, 80),
            heading: nextHeading,
            waitingMinutes: _waitingMinutes,
          );
        });
      }
    } catch (_) {
      // Fallback to manual/simulated route movement if device GPS is unavailable.
    }
  }

  Future<void> _advanceAlongRoute() async {
    final repo = JeepNearRepository.instance;
    final route = repo.routeById(_assignedRouteId);
    if (route == null || route.waypoints.isEmpty) return;

    _simIndex = (_simIndex + 1) % route.waypoints.length;
    final nextPoint = route.waypoints[_simIndex];
    final nextHeading = haversineMeters(_driverPosition, nextPoint) >= 1.0
        ? bearingDegrees(_driverPosition, nextPoint)
        : _driverHeading;
    setState(() {
      _driverPosition = nextPoint;
      _driverHeading = nextHeading;
    });
    _mapController.move(nextPoint, 14.5);

    await repo.updateDriverLocation(
      lat: nextPoint.latitude,
      lng: nextPoint.longitude,
      isOnDuty: _isOnDuty,
      seatStatus: _seatStatus,
      routeId: _assignedRouteId,
      heading: nextHeading,
      waitingMinutes: _waitingMinutes,
    );
  }

  Future<void> _updateSeatStatus(String status) async {
    final nextSeats = status == 'full'
        ? 0
        : (_availableSeats == 0 ? 12 : _availableSeats);
    setState(() {
      _seatStatus = status;
      _availableSeats = nextSeats;
    });
    await JeepNearRepository.instance.updateDriverLocation(
      lat: _driverPosition.latitude,
      lng: _driverPosition.longitude,
      isOnDuty: _isOnDuty,
      seatStatus: status,
      routeId: _assignedRouteId,
      availableSeats: nextSeats,
      waitingMinutes: _waitingMinutes,
    );
  }

  Future<void> _updateAvailableSeats(int seats) async {
    final clamped = seats.clamp(0, 24);
    final nextStatus = clamped == 0 ? 'full' : 'available';
    setState(() {
      _availableSeats = clamped;
      _seatStatus = nextStatus;
    });
    await JeepNearRepository.instance.updateDriverLocation(
      lat: _driverPosition.latitude,
      lng: _driverPosition.longitude,
      isOnDuty: _isOnDuty,
      seatStatus: nextStatus,
      routeId: _assignedRouteId,
      availableSeats: clamped,
      waitingMinutes: _waitingMinutes,
    );
  }

  Future<void> _updateWaitingMinutes(int minutes) async {
    final clamped = minutes.clamp(0, 120);
    setState(() => _waitingMinutes = clamped);
    await JeepNearRepository.instance.updateDriverLocation(
      lat: _driverPosition.latitude,
      lng: _driverPosition.longitude,
      isOnDuty: _isOnDuty,
      seatStatus: _seatStatus,
      routeId: _assignedRouteId,
      availableSeats: _availableSeats,
      waitingMinutes: clamped,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final repo = JeepNearRepository.instance;

    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final route = repo.routeById(_assignedRouteId);
        final routeStops = repo.stops
            .where((s) => s.routeId == _assignedRouteId)
            .toList();
        final waitingCommuters = repo.activeWaitingSignals
            .where((w) => _assignedRouteId == null || w.routeId == _assignedRouteId)
            .toList()
          ..sort(
            (a, b) => haversineMeters(_driverPosition, a.point)
                .compareTo(haversineMeters(_driverPosition, b.point)),
          );

        return Scaffold(
          backgroundColor: c.scaffold,
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'JeepNear Driver',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                Text(
                  '${repo.currentProfile?.fullName ?? 'Driver'} • ${route?.name ?? 'Select Route'}',
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Simulate next route waypoint',
                onPressed: _isOnDuty ? _advanceAlongRoute : null,
                icon: const Icon(Icons.navigation_rounded),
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
              // Driver Duty & Seat Availability Controls
              if (!_fullMapMode)
                Container(
                color: c.surface,
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _assignedRouteId,
                            decoration: const InputDecoration(
                              labelText: 'Assigned Route',
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                            items: [
                              for (final r in repo.routes)
                                DropdownMenuItem(
                                  value: r.id,
                                  child: Text(
                                    r.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (val) {
                              setState(() => _assignedRouteId = val);
                              repo.updateDriverLocation(
                                lat: _driverPosition.latitude,
                                lng: _driverPosition.longitude,
                                isOnDuty: _isOnDuty,
                                seatStatus: _seatStatus,
                                routeId: val,
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                _isOnDuty ? AppColors.danger : AppColors.success,
                          ),
                          onPressed: _toggleDuty,
                          icon: Icon(
                            _isOnDuty
                                ? Icons.stop_circle_outlined
                                : Icons.play_arrow_rounded,
                          ),
                          label: Text(_isOnDuty ? 'End Duty' : 'Go On Duty'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Text(
                          'Seats:',
                          style: TextStyle(
                            color: c.text,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(width: 8),
                        for (final entry in const [
                          ('available', 'Available', AppColors.success),
                          ('full', 'Full', AppColors.danger),
                        ]) ...[
                          ChoiceChip(
                            label: Text(entry.$2),
                            selected: _seatStatus == entry.$1,
                            selectedColor: entry.$3.withValues(alpha: 0.2),
                            onSelected: (_) => _updateSeatStatus(entry.$1),
                          ),
                          const SizedBox(width: 6),
                        ],
                        const Spacer(),
                        IconButton.outlined(
                          visualDensity: VisualDensity.compact,
                          onPressed: _availableSeats > 0
                              ? () => _updateAvailableSeats(_availableSeats - 1)
                              : null,
                          icon: const Icon(Icons.remove, size: 16),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            '$_availableSeats',
                            style: TextStyle(
                              color: _availableSeats == 0
                                  ? AppColors.danger
                                  : AppColors.success,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        IconButton.outlined(
                          visualDensity: VisualDensity.compact,
                          onPressed: _availableSeats < 24
                              ? () => _updateAvailableSeats(_availableSeats + 1)
                              : null,
                          icon: const Icon(Icons.add, size: 16),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          'Wait Time:',
                          style: TextStyle(
                            color: c.text,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.outlined(
                          visualDensity: VisualDensity.compact,
                          onPressed: _waitingMinutes > 0
                              ? () => _updateWaitingMinutes(_waitingMinutes - 5)
                              : null,
                          icon: const Icon(Icons.remove, size: 16),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            _waitingMinutes == 0
                                ? 'Moving'
                                : '$_waitingMinutes min',
                            style: TextStyle(
                              color: _waitingMinutes > 0
                                  ? AppColors.accent
                                  : c.textMuted,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        IconButton.outlined(
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              _updateWaitingMinutes(_waitingMinutes + 5),
                          icon: const Icon(Icons.add, size: 16),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final mins in const [0, 5, 10, 15]) ...[
                                  ChoiceChip(
                                    label: Text(
                                      mins == 0 ? '0m' : '${mins}m',
                                    ),
                                    selected: _waitingMinutes == mins,
                                    onSelected: (_) =>
                                        _updateWaitingMinutes(mins),
                                  ),
                                  const SizedBox(width: 4),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Map showing Driver's Route, Stops, and Waiting Commuters
              Expanded(
                flex: 5,
                child: Stack(
                  children: [
                    FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _driverPosition,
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
                      _showMyLocationBubble = false;
                    }),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.jeepnear.bacolod',
                    ),
                    if (route != null)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: route.waypoints,
                            strokeWidth: 10.0,
                            borderStrokeWidth: 2.5,
                            borderColor: Colors.white.withValues(alpha: 0.95),
                            strokeCap: StrokeCap.round,
                            strokeJoin: StrokeJoin.round,
                            color: const Color(0xFF00ACC1),
                          ),
                          if (route.returnWaypoints.isNotEmpty)
                            Polyline(
                              points: route.returnWaypoints,
                              strokeWidth: 10.0,
                              borderStrokeWidth: 2.5,
                              borderColor: Colors.white.withValues(alpha: 0.95),
                              strokeCap: StrokeCap.round,
                              strokeJoin: StrokeJoin.round,
                              color: const Color(0xFF00ACC1),
                            ),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        for (final stop in routeStops)
                          ...() {
                            final hasWaiting = waitingCommuters.any(
                              (w) =>
                                  w.stopId == stop.id ||
                                  haversineMeters(w.point, stop.point) <= 200,
                            );
                            return [
                              Marker(
                                point: stop.point,
                                width: 34,
                                height: 34,
                                child: GestureDetector(
                                  onTap: () => setState(() {
                                    _selectedStop = _selectedStop?.id == stop.id
                                        ? null
                                        : stop;
                                  }),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: _selectedStop?.id == stop.id
                                          ? AppColors.accent
                                          : Colors.white,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: hasWaiting
                                            ? AppColors.accent
                                            : AppColors.primary,
                                        width: hasWaiting ? 2.8 : 2.0,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.hail_rounded,
                                      size: 18,
                                      color: _selectedStop?.id == stop.id
                                          ? Colors.white
                                          : (hasWaiting
                                              ? AppColors.accent
                                              : AppColors.primary),
                                    ),
                                  ),
                                ),
                              ),
                            ];
                          }(),
                        // Waiting commuters outside designated stops (clean icon only)
                        for (final w in waitingCommuters)
                          if (!routeStops.any(
                            (s) =>
                                w.stopId == s.id ||
                                haversineMeters(w.point, s.point) <= 200,
                          ))
                            Marker(
                              point: w.point,
                              width: 30,
                              height: 30,
                              child: const Icon(
                                Icons.person_pin_circle_rounded,
                                color: AppColors.accent,
                                size: 28,
                              ),
                            ),
                        // Other moving jeepneys on the road + Driver's own live marker
                        ...() {
                          final jeepH = (38.0 + (_currentZoom - 13.5) * 1.5)
                              .clamp(34.0, 48.0);
                          final jeepW = jeepH * 0.55;
                          final ringSize = jeepH + 8.0;
                          final myDriverId = repo.currentProfile?.id;
                          final otherDrivers = repo.activeDrivers.where(
                            (d) =>
                                d.driverId != myDriverId &&
                                (_assignedRouteId == null ||
                                    d.routeId == _assignedRouteId),
                          );
                          return [
                            for (final d in otherDrivers)
                              Marker(
                                point: d.point,
                                width: ringSize + 24,
                                height: ringSize + 24,
                                alignment: Alignment.center,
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
                                    if (d.bodyNumber != null)
                                      Positioned(
                                        top: 0,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.primaryDark,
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
                                            d.bodyNumber!,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            Marker(
                              point: _driverPosition,
                              width: ringSize + 8,
                              height: ringSize + 8,
                              alignment: Alignment.center,
                              child: GestureDetector(
                                onTap: () => setState(
                                  () => _showMyLocationBubble =
                                      !_showMyLocationBubble,
                                ),
                                child: _isOnDuty
                                    ? PulsingRing(
                                        color: AppColors.success,
                                        size: ringSize,
                                        duration: const Duration(
                                          milliseconds: 700,
                                        ),
                                        child: Transform.rotate(
                                          angle: _driverHeading * math.pi / 180.0,
                                          child: Image.asset(
                                            'assets/images/jeepney_3d_icon.png',
                                            width: jeepW,
                                            height: jeepH,
                                            fit: BoxFit.contain,
                                          ),
                                        ),
                                      )
                                    : Container(
                                        width: ringSize,
                                        height: ringSize,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: AppColors.success,
                                            width: 2.5,
                                          ),
                                          color: AppColors.success.withValues(
                                            alpha: 0.14,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Opacity(
                                          opacity: 0.7,
                                          child: Transform.rotate(
                                            angle:
                                                _driverHeading * math.pi / 180.0,
                                            child: Image.asset(
                                              'assets/images/jeepney_3d_icon.png',
                                              width: jeepW,
                                              height: jeepH,
                                              fit: BoxFit.contain,
                                            ),
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ];
                        }(),
                      ],
                    ),
                    if (_showMyLocationBubble)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _driverPosition,
                            width: 270,
                            height: 145,
                            alignment: Alignment.topCenter,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 20),
                              child: LocationCalloutBubble(
                                locationText: describeNegrosLocation(
                                  _driverPosition,
                                  stops: repo.stops,
                                ),
                                subtitle: _isOnDuty ? 'GPS Live' : 'Off Duty',
                              ),
                            ),
                          ),
                        ],
                      ),
                    if (_selectedStop != null)
                      MarkerLayer(
                        markers: [
                          () {
                            final stop = _selectedStop!;
                            final totalAtStop = waitingCommuters
                                .where(
                                  (w) =>
                                      w.stopId == stop.id ||
                                      haversineMeters(w.point, stop.point) <=
                                          200,
                                )
                                .fold<int>(
                                  0,
                                  (sum, w) => sum + w.passengerCount,
                                );
                            return Marker(
                              point: stop.point,
                              width: 270,
                              height: 145,
                              alignment: Alignment.topCenter,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 20),
                                child: LocationCalloutBubble(
                                  locationText: stop.name,
                                  subtitle:
                                      'Total waiting: $totalAtStop ${totalAtStop == 1 ? 'commuter' : 'commuters'}',
                                ),
                              ),
                            );
                          }(),
                        ],
                      ),
                  ],
                ),
                    Positioned(
                      top: 14,
                      right: 14,
                      child: FloatingActionButton.small(
                        heroTag: 'driver_reset_view_btn',
                        tooltip: 'Back to original map view',
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.primary,
                        onPressed: () {
                          _mapController.move(_driverPosition, 13.8);
                          _mapController.rotate(0);
                        },
                        child: const Icon(Icons.center_focus_strong_rounded),
                      ),
                    ),
                    Positioned(
                      bottom: 14,
                      right: 14,
                      child: FloatingActionButton.extended(
                        heroTag: 'driver_full_map_btn',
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

              // Waiting Commuters List
              if (!_fullMapMode)
                Expanded(
                flex: 4,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: c.surface,
                    border: Border(top: BorderSide(color: c.border)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                        child: Row(
                          children: [
                            Text(
                              'Waiting Commuters Along Route (${waitingCommuters.length})',
                              style: TextStyle(
                                color: c.text,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: (_isOnDuty
                                        ? AppColors.success
                                        : AppColors.warning)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _isOnDuty ? 'GPS LIVE' : 'OFF DUTY',
                                style: TextStyle(
                                  color: _isOnDuty
                                      ? AppColors.success
                                      : AppColors.warning,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: waitingCommuters.isEmpty
                            ? Center(
                                child: Text(
                                  'No commuters currently waiting on this route.',
                                  style: TextStyle(color: c.textMuted),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                                itemCount: waitingCommuters.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  final w = waitingCommuters[index];
                                  final areaName = w.stopName ??
                                      describeNegrosLocation(
                                        w.point,
                                        stops: repo.stops,
                                      );
                                  final dist = haversineMeters(
                                    _driverPosition,
                                    w.point,
                                  );

                                  return InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: () =>
                                        _mapController.move(w.point, 15.2),
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: AppColors.card(
                                        context: context,
                                        radius: 14,
                                      ),
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            backgroundColor: AppColors.accent
                                                .withValues(alpha: 0.15),
                                            child: Text(
                                              '${w.passengerCount}',
                                              style: const TextStyle(
                                                color: AppColors.accent,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  areaName,
                                                  style: TextStyle(
                                                    color: c.text,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 13.5,
                                                  ),
                                                ),
                                                Text(
                                                  '${w.commuterName ?? 'Commuter'} • ${formatDistance(dist)} ahead • ${w.remainingMinutes}m left',
                                                  style: TextStyle(
                                                    color: c.textMuted,
                                                    fontSize: 12,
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
                                              color: AppColors.accent
                                                  .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              '${w.remainingMinutes}m left',
                                              style: const TextStyle(
                                                color: AppColors.accent,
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
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
