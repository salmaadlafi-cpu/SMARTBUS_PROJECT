import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbus_mobile/main.dart';
import 'package:smartbus_mobile/services/local_context_service.dart';
import 'package:smartbus_mobile/services/passenger_notification_service.dart';
import 'package:smartbus_mobile/models/smartbus_models.dart';
import 'package:smartbus_mobile/widgets/smartbus_components.dart';

void main() {
  testWidgets('SmartBus app boots', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const SmartBusApp());
    expect(find.byType(SkeletonBox), findsWidgets);
  });

  testWidgets('StopCard exposes favorite and ETA actions', (tester) async {
    var favoriteTapped = false;
    var etaTapped = false;
    const stop = BusStop(
      id: 1,
      name: 'Place Al Massira',
      lat: 32.33725,
      lng: -6.34984,
      line: 'L1',
      distance: 180,
      accessible: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StopCard(
            stop: stop,
            favorite: false,
            onFavorite: () => favoriteTapped = true,
            onEta: () => etaTapped = true,
          ),
        ),
      ),
    );

    expect(find.text('Place Al Massira'), findsOneWidget);
    await tester.tap(find.byTooltip('Ajouter aux favoris'));
    await tester.tap(find.byTooltip('Voir arrivee'));
    expect(favoriteTapped, isTrue);
    expect(etaTapped, isTrue);
  });

  test('Ramadan schedule is detected for Beni Mellal context', () {
    const service = LocalContextService();
    expect(service.isRamadanSchedule(DateTime(2026, 2, 20)), isTrue);
    expect(service.isRamadanSchedule(DateTime(2026, 5, 4)), isFalse);
  });

  test('arrival notification respects configured lead time', () {
    const service = PassengerNotificationService();
    expect(service.shouldNotifyArrival(etaMinutes: 5, leadMinutes: 7), isTrue);
    expect(
        service.shouldNotifyArrival(etaMinutes: 12, leadMinutes: 7), isFalse);
  });
}
