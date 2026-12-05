import '../utils/peso.dart';

class Rental {
  Rental({
    required this.id,
    required this.bikeId,
    this.userId,
    required this.startedAt,
    this.endedAt,
    this.approvedAt,
    required this.status,
    required this.plannedMinutes,
    this.extendedMinutes = 0,
    required this.ratePerHour,
    this.estimatedCost,
    this.actualCost,
    this.penaltyFee,
    this.riderName,
    this.consentAcceptedAt,
  });

  final String id;
  final String? bikeId;
  final String? userId;
  final DateTime startedAt;   // When user submitted the request.
  final DateTime? endedAt;
  final DateTime? approvedAt; // When admin approved — countdown starts here.
  /// 'pending' | 'active' | 'ended' | 'rejected' | 'cancelled'
  final String status;
  /// Whole booked time: the time first requested plus every extension.
  final int plannedMinutes;

  /// Minutes added with "Extend time". Rides from before this was recorded
  /// have 0 here, so all of their booked time counts as base time.
  final int extendedMinutes;
  final double ratePerHour;
  final double? estimatedCost;
  final double? actualCost;
  final double? penaltyFee;

  /// Name copied onto the ride when the rider deletes their account.
  final String? riderName;

  /// When the rider agreed to the rental rules. Null on older requests.
  final DateTime? consentAcceptedAt;

  /// Time the rider first requested, before any extension.
  int get baseMinutes {
    final base = plannedMinutes - extendedMinutes;
    return base < 0 ? 0 : base;
  }

  bool get wasExtended => extendedMinutes > 0 && baseMinutes < plannedMinutes;

  bool get isPending  => status == 'pending';
  bool get isActive   => status == 'active';
  bool get isEnded    => status == 'ended';
  bool get isRejected => status == 'rejected';
  bool get isCancelled => status == 'cancelled';

  /// End time based on approved_at + planned duration.
  DateTime? get scheduledEndTime =>
      approvedAt?.add(Duration(minutes: plannedMinutes));

  /// Fixed charge for the chosen slot. Returning early does not lower it.
  double currentCost(DateTime now) {
    return roundPeso(estimatedCost ?? (plannedMinutes / 60.0) * ratePerHour);
  }

  /// Overtime minutes (0 if still within planned duration).
  int overtimeMinutes(DateTime now) {
    final end = scheduledEndTime;
    if (end == null || now.isBefore(end)) return 0;
    return now.difference(end).inMinutes;
  }

  /// Penalty fee for overtime (1.5× rate for each overtime minute).
  double penaltyAmount(DateTime now) {
    final ot = overtimeMinutes(now);
    if (ot <= 0) return 0;
    return roundPeso((ot / 60.0) * ratePerHour * 1.5);
  }

  factory Rental.fromJson(Map<String, dynamic> json) {
    return Rental(
      id:            json['id'].toString(),
      bikeId:        json['bike_id']?.toString(),
      userId:        json['user_id']?.toString(),
      startedAt:     DateTime.parse(json['started_at'].toString()),
      endedAt:       json['ended_at'] == null
                       ? null
                       : DateTime.parse(json['ended_at'].toString()),
      approvedAt:    json['approved_at'] == null
                       ? null
                       : DateTime.parse(json['approved_at'].toString()),
      status:        (json['status'] ?? 'pending').toString(),
      plannedMinutes: (json['planned_minutes'] as num?)?.toInt() ?? 60,
      extendedMinutes: _extendedFrom(json),
      ratePerHour:   (json['rate_per_hour'] as num?)?.toDouble() ?? 50.0,
      estimatedCost: (json['estimated_cost'] as num?)?.toDouble(),
      actualCost:    (json['actual_cost'] as num?)?.toDouble(),
      penaltyFee:    (json['penalty_fee'] as num?)?.toDouble(),
      riderName:     json['rider_name']?.toString(),
      consentAcceptedAt: json['consent_accepted_at'] == null
          ? null
          : DateTime.tryParse(json['consent_accepted_at'].toString()),
    );
  }

  static int _extendedFrom(Map<String, dynamic> json) {
    final planned = (json['planned_minutes'] as num?)?.toInt() ?? 60;
    final extended = (json['extended_minutes'] as num?)?.toInt() ?? 0;
    if (extended <= 0) return 0;
    return extended > planned ? planned : extended;
  }
}
