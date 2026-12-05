import 'package:flutter/material.dart';
import 'package:flutter_application_1/models/rental.dart';
import 'package:flutter_application_1/widgets/booked_time_split.dart';
import 'package:flutter_test/flutter_test.dart';

Rental _ride({required int planned, int extended = 0}) {
  final start = DateTime(2026, 12, 5, 15);
  return Rental(
    id: 'r1',
    bikeId: 'b1',
    userId: 'u1',
    startedAt: start,
    approvedAt: start,
    status: 'active',
    plannedMinutes: planned,
    extendedMinutes: extended,
    ratePerHour: 50,
  );
}

Future<void> _pump(WidgetTester tester, Rental ride) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(width: 300, child: BookedTimeSplit(rental: ride)),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('an extended ride shows base and extended time as a split bar', (
    tester,
  ) async {
    await _pump(tester, _ride(planned: 90, extended: 30));

    expect(find.text('Booked time'), findsOneWidget);
    expect(find.text('1h 30m'), findsOneWidget);
    expect(find.text('Base 1h'), findsOneWidget);
    expect(find.text('Extended 30m'), findsOneWidget);

    final base = tester.getSize(find.byKey(const ValueKey('booked-base-bar')));
    final extended = tester.getSize(
      find.byKey(const ValueKey('booked-extended-bar')),
    );
    // Both parts are drawn, and one hour is twice as wide as 30 minutes.
    expect(base.height, 12);
    expect(extended.height, 12);
    expect(base.width, closeTo(extended.width * 2, 0.01));
  });

  testWidgets('a ride that was never extended shows only the booked time', (
    tester,
  ) async {
    await _pump(tester, _ride(planned: 60));

    expect(find.text('1h'), findsOneWidget);
    expect(find.byKey(const ValueKey('booked-base-bar')), findsNothing);
    expect(find.textContaining('Extended'), findsNothing);
  });
}
