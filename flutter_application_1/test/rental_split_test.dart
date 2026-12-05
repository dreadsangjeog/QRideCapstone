import 'package:flutter_application_1/models/rental.dart';
import 'package:flutter_application_1/utils/rental_billing.dart';
import 'package:flutter_test/flutter_test.dart';

Rental _ride({
  required DateTime start,
  required int planned,
  int extended = 0,
  double rate = 50,
  double? estimated,
  double? actual,
  double? penalty,
  String status = 'active',
  DateTime? endedAt,
  String id = '0a3f21bc-5d6e-4f70-8a91-b2c3d4e5f607',
}) {
  return Rental(
    id: id,
    bikeId: 'b1',
    userId: 'u1',
    startedAt: start,
    approvedAt: start,
    endedAt: endedAt,
    status: status,
    plannedMinutes: planned,
    extendedMinutes: extended,
    ratePerHour: rate,
    estimatedCost: estimated,
    actualCost: actual,
    penaltyFee: penalty,
  );
}

void main() {
  final start = DateTime.utc(2026, 12, 5, 7);

  test('a ride that was never extended is all base time', () {
    final ride = _ride(start: start, planned: 60, estimated: 50);
    final split = slotSplit(ride, const []);

    expect(ride.baseMinutes, 60);
    expect(ride.wasExtended, isFalse);
    expect(split.base, 50);
    expect(split.extended, 0);
    expect(bookedSplitLabel(ride), '1h base, no extension');
  });

  test('extended time is priced apart from base time', () {
    final ride = _ride(start: start, planned: 90, extended: 30, estimated: 75);
    final split = slotSplit(ride, const []);

    expect(ride.baseMinutes, 60);
    expect(ride.wasExtended, isTrue);
    expect(split.base, 50);
    expect(split.extended, 25);
    expect(split.total, 75);
    expect(bookedSplitLabel(ride), '1h base + 30m extended');
  });

  test('a fee change during the extension prices it at the new fee', () {
    final history = [
      HourlyRateChange(
        effectiveAt: start.add(const Duration(hours: 1)),
        ratePerHour: 80,
      ),
    ];
    final ride = _ride(start: start, planned: 120, extended: 60, estimated: 130);
    final split = slotSplit(ride, history, now: start);

    expect(split.base, 50);
    expect(split.extended, 80);
  });

  test('rounding never makes the two parts differ from the slot charge', () {
    final ride = _ride(start: start, planned: 100, extended: 50, estimated: 83);
    final split = slotSplit(ride, const []);

    expect(split.base + split.extended, 83);
  });

  test('a completed ride splits what was collected', () {
    final ride = _ride(
      start: start,
      planned: 90,
      extended: 30,
      estimated: 75,
      actual: 89,
      penalty: 14,
      status: 'ended',
      endedAt: start.add(const Duration(minutes: 101)),
    );
    final split = collectedSplit(ride, const []);

    expect(split.base, 50);
    expect(split.extended, 25);
    expect(split.penalty, 14);
    expect(split.total, 89);
  });

  test('a total lowered by staff still adds up', () {
    final ride = _ride(
      start: start,
      planned: 90,
      extended: 30,
      estimated: 75,
      actual: 60,
      penalty: 0,
      status: 'ended',
      endedAt: start.add(const Duration(minutes: 80)),
    );
    final split = collectedSplit(ride, const []);

    expect(split.extended, 25);
    expect(split.base, 35);
    expect(split.total, 60);
  });

  test('a ride from before extensions were recorded is all base', () {
    final ride = _ride(
      start: start,
      planned: 120,
      estimated: 100,
      actual: 130,
      penalty: 30,
      status: 'ended',
      endedAt: start.add(const Duration(minutes: 144)),
    );
    final split = collectedSplit(ride, const []);

    expect(split.base, 100);
    expect(split.extended, 0);
    expect(split.penalty, 30);
  });

  test('the model reads extended minutes and keeps them within the booking', () {
    Map<String, dynamic> row(Object? extended) => {
          'id': 'r1',
          'started_at': '2026-12-05T07:00:00Z',
          'status': 'active',
          'planned_minutes': 90,
          'rate_per_hour': 50,
          'extended_minutes': ?extended,
        };

    expect(Rental.fromJson(row(30)).extendedMinutes, 30);
    expect(Rental.fromJson(row(null)).extendedMinutes, 0);
    expect(Rental.fromJson(row(500)).extendedMinutes, 90);
    expect(Rental.fromJson(row(500)).baseMinutes, 0);
  });

  test('the invoice number comes from the return date and the ride id', () {
    final ride = _ride(
      start: DateTime(2026, 12, 5, 15),
      planned: 90,
      status: 'ended',
      endedAt: DateTime(2026, 12, 5, 16, 41),
    );

    expect(invoiceNumber(ride), 'QR-20261205-0A3F21');
  });

  test('overtime is counted from the end of the whole booked time', () {
    final ride = _ride(
      start: start,
      planned: 90,
      extended: 30,
      status: 'ended',
      endedAt: start.add(const Duration(minutes: 101)),
    );

    expect(hadOvertime(ride, start.add(const Duration(hours: 5))), isTrue);
    expect(
      hadOvertime(
        _ride(
          start: start,
          planned: 90,
          status: 'ended',
          endedAt: start.add(const Duration(minutes: 80)),
        ),
        start.add(const Duration(hours: 5)),
      ),
      isFalse,
    );
  });
}
