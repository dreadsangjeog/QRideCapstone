import 'package:flutter/material.dart';
import 'package:flutter_application_1/screens/user_active_rental_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('extend asks for confirmation and shows the selected cost', (
    tester,
  ) async {
    int? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                picked = await showModalBottomSheet<int>(
                  context: context,
                  isScrollControlled: true,
                  builder: (ctx) => const ExtendTimeSheet(
                    currentPlannedMinutes: 60,
                    ratePerHour: 20,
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

    expect(find.text('Total for 15 min'), findsOneWidget);
    expect(find.text('₱5'), findsOneWidget);

    await tester.tap(find.text('30 min'));
    await tester.pumpAndSettle();
    expect(find.text('Total for 30 min'), findsOneWidget);
    expect(find.text('₱10'), findsOneWidget);

    await tester.tap(find.text('Extend by 30 min'));
    await tester.pumpAndSettle();
    expect(find.text('Extend by 30 min?'), findsOneWidget);
    expect(find.text('Base time'), findsOneWidget);
    expect(find.text('Extended so far'), findsNothing);
    expect(find.text('+30m'), findsOneWidget);
    expect(find.text('New booked time'), findsOneWidget);
    expect(find.text('+₱10'), findsOneWidget);
    expect(find.text('₱30'), findsOneWidget);
    expect(
      find.textContaining('even if you return the bike early'),
      findsNothing,
    );

    await tester.tap(find.text('Go back'));
    await tester.pumpAndSettle();
    expect(picked, isNull);
    expect(find.text('Extend by 30 min'), findsOneWidget);

    await tester.tap(find.text('Extend by 30 min'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(picked, 30);
  });

  testWidgets('an hour or more reminds the rider the full time is charged', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<int>(
                context: context,
                isScrollControlled: true,
                builder: (ctx) => const ExtendTimeSheet(
                  currentPlannedMinutes: 90,
                  extendedMinutes: 30,
                  ratePerHour: 50,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 hour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Extend by 1 hour'));
    await tester.pumpAndSettle();

    expect(find.text('Extend by 1 hour?'), findsOneWidget);
    expect(find.text('Extended so far'), findsOneWidget);
    expect(find.text('30m'), findsOneWidget);
    expect(find.text('+1h'), findsOneWidget);
    // The sheet behind the dialog shows the new booked time too.
    expect(find.text('2h 30m'), findsNWidgets(2));
    expect(find.text('₱125'), findsOneWidget);
    expect(
      find.text('You pay for the full 2h 30m, even if you return the bike early.'),
      findsOneWidget,
    );
  });
}
