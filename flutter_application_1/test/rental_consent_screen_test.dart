import 'package:flutter/material.dart';
import 'package:flutter_application_1/screens/rental_consent_screen.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens the consent screen the way the scan flow does and records what it
/// pops with.
Future<List<bool?>> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final results = <bool?>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              results.add(
                await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => const RentalConsentScreen(
                      bikeName: 'Bike 07',
                      bikeCode: 'BIKE-07',
                      plannedMinutes: 120,
                      ratePerHour: 50,
                    ),
                  ),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return results;
}

void main() {
  test('time is written out in words', () {
    expect(rentalTimeInWords(30), '30 minutes');
    expect(rentalTimeInWords(60), '1 hour');
    expect(rentalTimeInWords(90), '1 hour 30 minutes');
    expect(rentalTimeInWords(120), '2 hours');
  });

  testWidgets('the request can only be sent after the rider ticks the box', (
    tester,
  ) async {
    final results = await _open(tester);

    expect(find.text('Before you ride'), findsOneWidget);
    expect(find.text('2 hours'), findsOneWidget);
    expect(find.text('₱100'), findsOneWidget);
    expect(find.text('You pay for damage'), findsOneWidget);
    expect(find.text('Accidents are your responsibility'), findsOneWidget);
    expect(find.text('Keep GPS on'), findsOneWidget);
    expect(
      find.text(
        'You pay for the full 2 hours even if you return the bike early, so choose carefully.',
      ),
      findsOneWidget,
    );

    final agree = find.widgetWithText(FilledButton, 'Agree and send request');
    expect(tester.widget<FilledButton>(agree).onPressed, isNull);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(tester.widget<FilledButton>(agree).onPressed, isNotNull);

    await tester.tap(agree);
    await tester.pumpAndSettle();
    expect(results, [true]);
  });

  testWidgets('"Change time" goes back without agreeing', (tester) async {
    final results = await _open(tester);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Change time'));
    await tester.pumpAndSettle();

    expect(results, [null]);
  });
}
