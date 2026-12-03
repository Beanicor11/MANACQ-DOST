import 'package:flutter_test/flutter_test.dart';
import 'package:jeepnear/main.dart';
import 'package:jeepnear/models/jeepnear_models.dart';
import 'package:jeepnear/services/jeepnear_repository.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('haversineMeters and estimateEtaMinutes compute Bacolod distances', () {
    const capitol = LatLng(10.6765, 122.9509);
    const libertad = LatLng(10.6601, 122.9472);

    final dist = haversineMeters(capitol, libertad);
    expect(dist, greaterThan(1500));
    expect(dist, lessThan(2500));

    final eta = estimateEtaMinutes(dist, speedKph: 20);
    expect(eta, greaterThanOrEqualTo(4));
  });

  test('Commuter waiting signal and Driver pickup flow works in Demo Mode', () async {
    final repo = JeepNearRepository.instance;
    repo.signInDemoRole('commuter');
    expect(repo.currentProfile?.role, 'commuter');
    expect(repo.routes, isNotEmpty);
    expect(repo.stops, isNotEmpty);

    final initialSignals = repo.activeWaitingSignals.length;
    await repo.sendWaitingSignal(stop: repo.stops.first, passengerCount: 2);
    expect(repo.activeWaitingSignals.length, initialSignals + 1);

    final newSignal = repo.activeWaitingSignals.first;
    await repo.markCommuterBoarded(newSignal.id);
    expect(
      repo.activeWaitingSignals.any((s) => s.id == newSignal.id),
      isFalse,
    );

    await repo.signOut();
    expect(repo.isAuthenticated, isFalse);
  });

  test('WaitingSignal expiry excludes stale waiting commuters', () {
    final now = DateTime.now();
    final active = WaitingSignal(
      id: 'w-active',
      commuterId: 'c1',
      stopId: 's1',
      routeId: 'r1',
      lat: 10.6765,
      lng: 122.9509,
      createdAt: now,
      expiresAt: now.add(const Duration(minutes: 15)),
    );
    expect(active.isExpired, isFalse);
    expect(active.remainingMinutes, greaterThanOrEqualTo(14));

    final stale = WaitingSignal(
      id: 'w-stale',
      commuterId: 'c2',
      stopId: 's1',
      routeId: 'r1',
      lat: 10.6765,
      lng: 122.9509,
      createdAt: now.subtract(const Duration(minutes: 20)),
      expiresAt: now.subtract(const Duration(minutes: 5)),
    );
    expect(stale.isExpired, isTrue);
    expect(stale.remainingMinutes, 0);
  });

  testWidgets('JeepNearApp renders SplashScreen and navigates to LoginScreen', (
    WidgetTester tester,
  ) async {
    await JeepNearRepository.instance.signOut();
    await tester.pumpWidget(const JeepNearApp());
    expect(find.text('PHILIPPINE SMART TRANSIT'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2200));
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();

    expect(find.text('Sign In to JeepNear'), findsOneWidget);
    expect(find.text('Create Commuter Account'), findsOneWidget);
    expect(find.text('Request Driver Account'), findsOneWidget);
    expect(find.text('or'), findsOneWidget);
    expect(find.text('Commuter'), findsOneWidget);
    expect(find.text('Driver'), findsOneWidget);
    expect(find.text('Admin Notice'), findsOneWidget);
  });

  test('Driver account request is stored as pending for admin approval', () async {
    final repo = JeepNearRepository.instance;
    await repo.ensureRoutesLoaded();
    final err = await repo.submitDriverApplication(
      fullName: 'Juan Dela Cruz',
      email: 'juan.driver@jeepnear.ph',
      phone: '09171234567',
      licenseNumber: 'F02-18-004512',
      franchiseNumber: 'VI-2024-00981',
      plateNumber: 'FWE-412',
      bodyNumber: 'JN-101',
      routeId: repo.routes.first.id,
    );
    expect(err, isNull);
    expect(repo.driverApplications, isNotEmpty);
    expect(repo.driverApplications.first.status, 'pending');
  });
}
