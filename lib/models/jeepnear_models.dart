import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

class UserProfile {
  const UserProfile({
    required this.id,
    required this.email,
    required this.fullName,
    this.phone,
    required this.role,
    this.active = true,
    this.lastSeenAt,
  });

  final String id;
  final String email;
  final String fullName;
  final String? phone;
  final String role; // 'commuter' | 'driver' | 'admin'
  final bool active;
  final DateTime? lastSeenAt;

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    return UserProfile(
      id: map['id'].toString(),
      email: (map['email'] ?? '').toString(),
      fullName: (map['full_name'] ?? 'JeepNear User').toString(),
      phone: map['phone']?.toString(),
      role: (map['role'] ?? 'commuter').toString(),
      active: map['active'] != false,
      lastSeenAt: map['last_seen_at'] != null
          ? DateTime.tryParse(map['last_seen_at'].toString())
          : null,
    );
  }
}

class JeepneyRoute {
  const JeepneyRoute({
    required this.id,
    required this.code,
    required this.name,
    required this.origin,
    required this.destination,
    required this.colorHex,
    required this.waypoints,
    this.returnWaypoints = const [],
    this.active = true,
  });

  final String id;
  final String code;
  final String name;
  final String origin;
  final String destination;
  final String colorHex;
  final List<LatLng> waypoints;
  final List<LatLng> returnWaypoints;
  final bool active;

  Color get color {
    final cleaned = colorHex.replaceAll('#', '');
    final value = int.tryParse('FF$cleaned', radix: 16);
    return value != null ? Color(value) : const Color(0xFF0F766E);
  }

  factory JeepneyRoute.fromMap(Map<String, dynamic> map) {
    final rawPoints = map['waypoints'] as List<dynamic>? ?? const [];
    final points = <LatLng>[];
    for (final item in rawPoints) {
      if (item is List && item.length >= 2) {
        final lat = (item[0] as num).toDouble();
        final lng = (item[1] as num).toDouble();
        points.add(LatLng(lat, lng));
      }
    }
    return JeepneyRoute(
      id: map['id'].toString(),
      code: (map['code'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      origin: (map['origin'] ?? '').toString(),
      destination: (map['destination'] ?? '').toString(),
      colorHex: (map['color_hex'] ?? '#0F766E').toString(),
      waypoints: points,
      active: map['active'] != false,
    );
  }
}

class DesignatedStop {
  const DesignatedStop({
    required this.id,
    required this.routeId,
    required this.name,
    required this.lat,
    required this.lng,
    required this.sequenceOrder,
    this.active = true,
  });

  final String id;
  final String routeId;
  final String name;
  final double lat;
  final double lng;
  final int sequenceOrder;
  final bool active;

  LatLng get point => LatLng(lat, lng);

  factory DesignatedStop.fromMap(Map<String, dynamic> map) {
    return DesignatedStop(
      id: map['id'].toString(),
      routeId: map['route_id'].toString(),
      name: (map['name'] ?? '').toString(),
      lat: (map['lat'] as num).toDouble(),
      lng: (map['lng'] as num).toDouble(),
      sequenceOrder: (map['sequence_order'] as num?)?.toInt() ?? 1,
      active: map['active'] != false,
    );
  }
}

class JeepneyUnit {
  const JeepneyUnit({
    required this.id,
    required this.plateNumber,
    required this.bodyNumber,
    this.routeId,
    this.driverId,
    this.capacity = 20,
    this.status = 'active',
  });

  final String id;
  final String plateNumber;
  final String bodyNumber;
  final String? routeId;
  final String? driverId;
  final int capacity;
  final String status;

  factory JeepneyUnit.fromMap(Map<String, dynamic> map) {
    return JeepneyUnit(
      id: map['id'].toString(),
      plateNumber: (map['plate_number'] ?? '').toString(),
      bodyNumber: (map['body_number'] ?? '').toString(),
      routeId: map['route_id']?.toString(),
      driverId: map['driver_id']?.toString(),
      capacity: (map['capacity'] as num?)?.toInt() ?? 20,
      status: (map['status'] ?? 'active').toString(),
    );
  }
}

class DriverLocation {
  const DriverLocation({
    required this.driverId,
    this.unitId,
    this.routeId,
    required this.lat,
    required this.lng,
    this.heading = 0,
    this.speedKph = 0,
    this.isOnDuty = false,
    this.seatStatus = 'available',
    this.availableSeats = 12,
    this.waitingMinutes = 0,
    required this.updatedAt,
    this.bodyNumber,
    this.plateNumber,
    this.driverName,
  });

  final String driverId;
  final String? unitId;
  final String? routeId;
  final double lat;
  final double lng;
  final double heading;
  final double speedKph;
  final bool isOnDuty;
  final String seatStatus; // 'available' | 'full'
  final int availableSeats;
  final int waitingMinutes;
  final DateTime updatedAt;
  final String? bodyNumber;
  final String? plateNumber;
  final String? driverName;

  LatLng get point => LatLng(lat, lng);

  DateTime? get waitingUntil => waitingMinutes > 0
      ? updatedAt.add(Duration(minutes: waitingMinutes))
      : null;

  Duration get remainingWaitingDuration {
    final until = waitingUntil;
    if (until == null) return Duration.zero;
    final diff = until.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  bool get isWaitingCountdownActive => remainingWaitingDuration > Duration.zero;

  bool get isAboutToGo =>
      isWaitingCountdownActive && remainingWaitingDuration.inSeconds <= 60;

  String get waitingCountdownLabel {
    final totalSeconds = remainingWaitingDuration.inSeconds;
    if (totalSeconds <= 0) return '00:00';
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  DriverLocation copyWith({
    double? lat,
    double? lng,
    double? heading,
    double? speedKph,
    bool? isOnDuty,
    String? seatStatus,
    int? availableSeats,
    int? waitingMinutes,
    DateTime? updatedAt,
  }) {
    return DriverLocation(
      driverId: driverId,
      unitId: unitId,
      routeId: routeId,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      heading: heading ?? this.heading,
      speedKph: speedKph ?? this.speedKph,
      isOnDuty: isOnDuty ?? this.isOnDuty,
      seatStatus: seatStatus ?? this.seatStatus,
      availableSeats: availableSeats ?? this.availableSeats,
      waitingMinutes: waitingMinutes ?? this.waitingMinutes,
      updatedAt: updatedAt ?? this.updatedAt,
      bodyNumber: bodyNumber,
      plateNumber: plateNumber,
      driverName: driverName,
    );
  }

  factory DriverLocation.fromMap(Map<String, dynamic> map) {
    return DriverLocation(
      driverId: map['driver_id'].toString(),
      unitId: map['unit_id']?.toString(),
      routeId: map['route_id']?.toString(),
      lat: (map['lat'] as num).toDouble(),
      lng: (map['lng'] as num).toDouble(),
      heading: (map['heading'] as num?)?.toDouble() ?? 0,
      speedKph: (map['speed_kph'] as num?)?.toDouble() ?? 0,
      isOnDuty: map['is_on_duty'] == true,
      seatStatus: (map['seat_status'] ?? 'available').toString(),
      availableSeats: (map['available_seats'] as num?)?.toInt() ?? 12,
      waitingMinutes: (map['waiting_minutes'] as num?)?.toInt() ?? 0,
      updatedAt: DateTime.tryParse((map['updated_at'] ?? '').toString()) ??
          DateTime.now(),
      bodyNumber: map['body_number']?.toString(),
      plateNumber: map['plate_number']?.toString(),
      driverName: map['driver_name']?.toString(),
    );
  }
}

class WaitingSignal {
  const WaitingSignal({
    required this.id,
    required this.commuterId,
    required this.stopId,
    required this.routeId,
    required this.lat,
    required this.lng,
    this.passengerCount = 1,
    this.status = 'waiting',
    required this.createdAt,
    this.expiresAt,
    this.commuterName,
    this.stopName,
  });

  final String id;
  final String commuterId;
  final String stopId;
  final String routeId;
  final double lat;
  final double lng;
  final int passengerCount;
  final String status; // 'waiting' | 'boarded' | 'cancelled' | 'expired'
  final DateTime createdAt;
  final DateTime? expiresAt;
  final String? commuterName;
  final String? stopName;

  LatLng get point => LatLng(lat, lng);
  DateTime get effectiveExpiresAt =>
      expiresAt ?? createdAt.add(const Duration(minutes: 15));
  bool get isExpired => DateTime.now().isAfter(effectiveExpiresAt);
  int get remainingMinutes =>
      math.max(0, effectiveExpiresAt.difference(DateTime.now()).inMinutes);

  WaitingSignal copyWith({String? status}) {
    return WaitingSignal(
      id: id,
      commuterId: commuterId,
      stopId: stopId,
      routeId: routeId,
      lat: lat,
      lng: lng,
      passengerCount: passengerCount,
      status: status ?? this.status,
      createdAt: createdAt,
      expiresAt: expiresAt,
      commuterName: commuterName,
      stopName: stopName,
    );
  }

  factory WaitingSignal.fromMap(Map<String, dynamic> map) {
    final created = DateTime.tryParse((map['created_at'] ?? '').toString()) ??
        DateTime.now();
    return WaitingSignal(
      id: map['id'].toString(),
      commuterId: map['commuter_id'].toString(),
      stopId: map['stop_id'].toString(),
      routeId: map['route_id'].toString(),
      lat: (map['lat'] as num).toDouble(),
      lng: (map['lng'] as num).toDouble(),
      passengerCount: (map['passenger_count'] as num?)?.toInt() ?? 1,
      status: (map['status'] ?? 'waiting').toString(),
      createdAt: created,
      expiresAt: map['expires_at'] != null
          ? DateTime.tryParse(map['expires_at'].toString())
          : created.add(const Duration(minutes: 15)),
      commuterName: map['commuter_name']?.toString(),
      stopName: map['stop_name']?.toString(),
    );
  }
}

class DriverApplication {
  const DriverApplication({
    required this.id,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.licenseNumber,
    required this.franchiseNumber,
    required this.plateNumber,
    required this.bodyNumber,
    this.operatorName,
    this.routeId,
    this.status = 'pending',
    required this.createdAt,
  });

  final String id;
  final String fullName;
  final String email;
  final String phone;
  final String licenseNumber;
  final String franchiseNumber;
  final String plateNumber;
  final String bodyNumber;
  final String? operatorName;
  final String? routeId;
  final String status; // 'pending' | 'approved' | 'rejected'
  final DateTime createdAt;
}

/// Computes great-circle distance in meters between two coordinates.
double haversineMeters(LatLng a, LatLng b) {
  const earthRadius = 6371000.0;
  final dLat = _toRadians(b.latitude - a.latitude);
  final dLng = _toRadians(b.longitude - a.longitude);
  final lat1 = _toRadians(a.latitude);
  final lat2 = _toRadians(b.latitude);

  final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1) *
          math.cos(lat2) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  final c = 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
  return earthRadius * c;
}

double _toRadians(double deg) => deg * math.pi / 180.0;

/// Returns the forward compass bearing in degrees [0, 360) from [from] to [to],
/// where 0° is North, 90° is East, 180° is South, and 270° is West.
double bearingDegrees(LatLng from, LatLng to) {
  final lat1 = _toRadians(from.latitude);
  final lat2 = _toRadians(to.latitude);
  final dLng = _toRadians(to.longitude - from.longitude);
  final y = math.sin(dLng) * math.cos(lat2);
  final x = math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
  final deg = math.atan2(y, x) * 180.0 / math.pi;
  return (deg + 360.0) % 360.0;
}

String formatDistance(double meters) {
  if (meters < 1000) {
    return '${meters.round()} m';
  }
  return '${(meters / 1000).toStringAsFixed(1)} km';
}

int estimateEtaMinutes(double meters, {double speedKph = 22}) {
  final effectiveSpeed = speedKph > 5 ? speedKph : 20.0;
  final hours = (meters / 1000.0) / effectiveSpeed;
  return math.max(1, (hours * 60).round());
}

/// Returns a human-readable Negros Occidental city/area label for a coordinate,
/// enriched with the nearest designated stop when within 600 meters.
String describeNegrosLocation(
  LatLng point, {
  List<DesignatedStop> stops = const [],
}) {
  final lat = point.latitude;
  final String city;
  if (lat >= 10.752) {
    city = 'Silay City, Negros Occidental';
  } else if (lat >= 10.715) {
    city = 'Talisay City, Negros Occidental';
  } else {
    city = 'Bacolod City, Negros Occidental';
  }

  DesignatedStop? nearest;
  double bestMeters = 600;
  for (final s in stops) {
    final d = haversineMeters(point, s.point);
    if (d < bestMeters) {
      bestMeters = d;
      nearest = s;
    }
  }

  if (nearest != null) {
    return '${nearest.name}, $city';
  }
  return city;
}
