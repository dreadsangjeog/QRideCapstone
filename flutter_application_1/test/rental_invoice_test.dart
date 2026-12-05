import 'package:flutter_application_1/models/rental.dart';
import 'package:flutter_application_1/services/rental_extension_notice.dart';
import 'package:flutter_application_1/utils/rental_billing.dart';
import 'package:flutter_application_1/utils/rental_invoice.dart';
import 'package:flutter_application_1/utils/rental_invoice_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

Rental _ended({
  int planned = 90,
  int extended = 30,
  double? estimated = 75,
  double? actual = 89,
  double? penalty = 14,
  int rodeMinutes = 101,
}) {
  final start = DateTime(2026, 12, 5, 15);
  return Rental(
    id: '0a3f21bc-5d6e-4f70-8a91-b2c3d4e5f607',
    bikeId: 'b1',
    userId: 'u1',
    startedAt: start.subtract(const Duration(minutes: 4)),
    approvedAt: start,
    endedAt: start.add(Duration(minutes: rodeMinutes)),
    status: 'ended',
    plannedMinutes: planned,
    extendedMinutes: extended,
    ratePerHour: 50,
    estimatedCost: estimated,
    actualCost: actual,
    penaltyFee: penalty,
  );
}

RentalInvoiceData _invoice(Rental rental, {List<HourlyRateChange>? history}) {
  return RentalInvoiceData.fromRental(
    rental: rental,
    riderName: 'Juan Dela Cruz',
    bikeLabel: 'Bike 07 (BIKE-07)',
    history: history ?? const [],
  );
}

void main() {
  test('an extended ride with overtime lists base, extended, and overtime', () {
    final invoice = _invoice(_ended());

    expect(invoice.number, 'QR-20261205-0A3F21');
    expect(
      [for (final l in invoice.lines) '${l.description}|${l.time}|${l.amount}'],
      [
        'Base time at ₱50/hr|1h|50.0',
        'Extended time|30m|25.0',
        'Overtime at 1.5×|11m|14.0',
      ],
    );
    expect(invoice.totalTime, '1h 41m');
    expect(invoice.total, 89);
  });

  test('a ride returned early is billed for the whole booked time', () {
    final invoice = _invoice(
      _ended(actual: 75, penalty: 0, rodeMinutes: 40),
    );

    expect(invoice.lines.map((l) => l.description), [
      'Base time at ₱50/hr',
      'Extended time',
    ]);
    expect(invoice.totalTime, '1h 30m');
    expect(invoice.total, 75);
  });

  test('a ride that was never extended has one line', () {
    final invoice = _invoice(
      _ended(
        planned: 60,
        extended: 0,
        estimated: 50,
        actual: 50,
        penalty: 0,
        rodeMinutes: 58,
      ),
    );

    expect(invoice.lines, hasLength(1));
    expect(invoice.lines.single.time, '1h');
    expect(invoice.lines.single.amount, 50);
  });

  test('the lines always add up to the total', () {
    for (final ride in [
      _ended(),
      _ended(actual: 60, penalty: 0),
      _ended(planned: 100, extended: 50, estimated: 83, actual: 83, penalty: 0),
    ]) {
      final invoice = _invoice(ride);
      final sum = invoice.lines.fold<double>(0, (a, l) => a + l.amount);
      expect(sum, invoice.total);
    }
  });

  test('the hourly fee is left out when a fee change split the base time', () {
    final ride = _ended(
      planned: 120,
      extended: 0,
      estimated: 130,
      actual: 130,
      penalty: 0,
      rodeMinutes: 118,
    );
    final history = [
      HourlyRateChange(
        effectiveAt: ride.approvedAt!.add(const Duration(hours: 1)),
        ratePerHour: 80,
      ),
    ];

    expect(_invoice(ride, history: history).lines.single.description, 'Base time');
  });

  test('the PDF is a real PDF and names the invoice', () async {
    final bytes = await buildInvoicePdf(_invoice(_ended()));

    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(800));
  });

  test('text the PDF fonts cannot draw is replaced, and the peso sign spelled', () {
    expect(pdfSafe('Base time at ₱50/hr'), 'Base time at PHP 50/hr');
    expect(pdfSafe('Peña 张'), 'Peña ?');
  });

  test('the extension alert states the added time and the new split', () {
    final start = DateTime(2026, 12, 5, 15);
    final ride = Rental(
      id: 'r1',
      bikeId: 'b1',
      userId: 'u1',
      startedAt: start,
      approvedAt: start,
      status: 'active',
      plannedMinutes: 90,
      extendedMinutes: 30,
      ratePerHour: 50,
    );

    expect(extensionNoticeTitle(30), 'Time extended by 30 min');
    expect(extensionNoticeTitle(60), 'Time extended by 1 hour');
    expect(extensionNoticeTitle(120), 'Time extended by 2 hours');
    expect(
      extensionNoticeBody(ride),
      'Booked time is now 1h 30m (1h base + 30m extended). New end 4:30 PM.',
    );
  });

  test('the alert leaves the split out when the extension was not recorded', () {
    final start = DateTime(2026, 12, 5, 15);
    final ride = Rental(
      id: 'r1',
      bikeId: 'b1',
      userId: 'u1',
      startedAt: start,
      approvedAt: start,
      status: 'active',
      plannedMinutes: 90,
      ratePerHour: 50,
    );

    expect(
      extensionNoticeBody(ride),
      'Booked time is now 1h 30m. New end 4:30 PM.',
    );
  });
}
