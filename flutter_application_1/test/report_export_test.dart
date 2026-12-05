import 'package:excel/excel.dart';
import 'package:flutter_application_1/models/rental.dart';
import 'package:flutter_application_1/models/rental_with_bike.dart';
import 'package:flutter_application_1/services/analytics_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the Excel export lists base and extended time for each ride', () {
    final start = DateTime(2026, 12, 5, 15);
    final ride = Rental(
      id: '0a3f21bc-5d6e-4f70-8a91-b2c3d4e5f607',
      bikeId: 'b1',
      userId: 'u1',
      startedAt: start,
      approvedAt: start,
      endedAt: start.add(const Duration(minutes: 101)),
      status: 'ended',
      plannedMinutes: 90,
      extendedMinutes: 30,
      ratePerHour: 50,
      estimatedCost: 75,
      actualCost: 89,
      penaltyFee: 14,
    );
    final snapshot = ReportSnapshot(
      days: 7,
      rangeStart: DateTime(2026, 11, 29),
      rangeEndExclusive: DateTime(2026, 12, 6),
      completedCount: 1,
      openPending: 0,
      openActive: 0,
      averageDuration: const Duration(minutes: 101),
      totalRideMinutes: 101,
      ridesWithDuration: 1,
      collected: 89,
      penalties: 14,
      baseRevenue: 50,
      extendedRevenue: 25,
      extendedRides: 1,
      daily: [
        ReportDayPoint(
          day: DateTime(2026, 12, 5),
          completed: 1,
          collected: 89,
          rideMinutes: 101,
          extendedCollected: 25,
        ),
      ],
      byWeekday: const [0, 0, 0, 0, 0, 1, 0],
      durationBuckets: const {},
      topBikes: const [],
      rows: [RentalWithBike(rental: ride, username: 'juandc')],
    );

    final book = Excel.decodeBytes(
      AnalyticsRepository().buildReportXlsx(snapshot),
    );

    Map<String, Object?> rowByHeader(String sheet, int rowIndex) {
      final rows = book[sheet].rows;
      return {
        for (var i = 0; i < rows.first.length; i++)
          '${rows.first[i]?.value}': rows[rowIndex][i]?.value is TextCellValue
              ? '${rows[rowIndex][i]?.value}'
              : num.tryParse('${rows[rowIndex][i]?.value}'),
      };
    }

    final rideRow = rowByHeader('Rides', 1);
    expect(rideRow['Booked minutes'], 90);
    expect(rideRow['Base minutes'], 60);
    expect(rideRow['Extended minutes'], 30);
    expect(rideRow['Overtime minutes'], 11);
    expect(rideRow['Base charge (₱)'], 50);
    expect(rideRow['Extended charge (₱)'], 25);
    expect(rideRow['Penalty fee (₱)'], 14);
    expect(rideRow['Collected (₱)'], 89);

    final summary = {
      for (final row in book['Summary'].rows.skip(1))
        '${row[0]?.value}': num.tryParse('${row[1]?.value}'),
    };
    expect(summary['Collected (₱)'], 89);
    expect(summary['From base time (₱)'], 50);
    expect(summary['From extended time (₱)'], 25);
    expect(summary['From overtime penalties (₱)'], 14);
    expect(summary['Rides that were extended'], 1);

    expect(rowByHeader('Daily', 1)['From extended time (₱)'], 25);
  });
}
