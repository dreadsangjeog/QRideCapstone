import '../models/rental.dart';
import 'peso.dart';
import 'rental_billing.dart';

/// One charge on an invoice: what it is, how much time, how much money.
class InvoiceLine {
  const InvoiceLine({
    required this.description,
    required this.time,
    required this.amount,
  });

  final String description;
  final String time;
  final double amount;
}

/// Everything a finished ride's invoice prints, on screen and as a PDF.
class RentalInvoiceData {
  const RentalInvoiceData({
    required this.number,
    required this.riderName,
    required this.bikeLabel,
    required this.issuedAt,
    required this.rideStart,
    required this.rideEnd,
    required this.lines,
    required this.totalTime,
    required this.total,
  });

  final String number;
  final String riderName;
  final String bikeLabel;

  /// When the bike came back. The invoice is dated that day.
  final DateTime issuedAt;
  final DateTime? rideStart;
  final DateTime? rideEnd;

  /// Base time first, then extended time and overtime when the ride had them.
  final List<InvoiceLine> lines;

  /// Time charged: the whole booked time plus any overtime.
  final String totalTime;
  final double total;

  /// Builds the invoice for a finished [rental]. The amounts are the ones
  /// staff recorded, so the lines always add up to what the rider was told.
  factory RentalInvoiceData.fromRental({
    required Rental rental,
    required String riderName,
    required String bikeLabel,
    List<HourlyRateChange> history = const [],
  }) {
    final split = collectedSplit(rental, history);
    final end = rental.endedAt;
    final overtime = end == null ? 0.0 : overtimeMinutesAt(rental, end);
    final overtimeMinutes = split.penalty > 0 ? overtime.ceil() : 0;

    String time(int minutes) => formatRideDurationMinutes(minutes.toDouble());

    return RentalInvoiceData(
      number: invoiceNumber(rental),
      riderName: riderName,
      bikeLabel: bikeLabel,
      issuedAt: end ?? rental.startedAt,
      rideStart: rental.approvedAt,
      rideEnd: end,
      lines: [
        InvoiceLine(
          description: _baseDescription(rental, split.base),
          time: time(rental.baseMinutes),
          amount: split.base,
        ),
        if (rental.wasExtended)
          InvoiceLine(
            description: 'Extended time',
            time: time(rental.extendedMinutes),
            amount: split.extended,
          ),
        if (split.penalty > 0)
          InvoiceLine(
            description: 'Overtime at 1.5×',
            time: time(overtimeMinutes),
            amount: split.penalty,
          ),
      ],
      totalTime: time(rental.plannedMinutes + overtimeMinutes),
      total: split.total,
    );
  }

  /// Names the hourly fee only when the base charge is exactly that fee for
  /// the base time. After a fee change mid-ride, one fee would be wrong.
  static String _baseDescription(Rental rental, double baseCharge) {
    final rate = rental.ratePerHour;
    final atOneFee = roundPeso((rental.baseMinutes / 60.0) * rate);
    if ((atOneFee - baseCharge).abs() > 0.5) return 'Base time';
    final whole = (rate * 100).round() % 100 == 0;
    final fee = whole ? rate.toStringAsFixed(0) : rate.toStringAsFixed(2);
    return 'Base time at ₱$fee/hr';
  }
}
