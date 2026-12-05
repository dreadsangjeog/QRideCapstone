import 'package:intl/intl.dart';

import '../models/rental.dart';
import '../utils/rental_billing.dart';
import 'notification_repository.dart';
import 'notification_service.dart';

/// Inbox type for "you extended your time".
const kRentalExtendedType = 'rental_extended';

/// "30 min", "1 hour", "2 hours", or "1h 30m" for other amounts.
String extraTimeLabel(int minutes) {
  if (minutes < 60) return '$minutes min';
  if (minutes % 60 != 0) return formatRideDurationMinutes(minutes.toDouble());
  final hours = minutes ~/ 60;
  return hours == 1 ? '1 hour' : '$hours hours';
}

String extensionNoticeTitle(int extraMinutes) =>
    'Time extended by ${extraTimeLabel(extraMinutes)}';

/// States the new booked time as base plus extended, and the new end time.
///
/// A database that does not record extensions yet reports none, and saying
/// "no extension" right after one would be wrong, so the split is left out.
String extensionNoticeBody(Rental rental) {
  final booked = formatRideDurationMinutes(rental.plannedMinutes.toDouble());
  final split = rental.wasExtended ? ' (${bookedSplitLabel(rental)})' : '';
  final end = rental.scheduledEndTime;
  final ends = end == null
      ? ''
      : ' New end ${DateFormat('h:mm a').format(end.toLocal())}.';
  return 'Booked time is now $booked$split.$ends';
}

/// Tells the rider their time was extended: an alert now, and a row in the
/// inbox. [rental] is the ride after the extension was saved.
///
/// A failure here never undoes the extension, so errors are swallowed.
Future<void> notifyRentalExtended(Rental rental, int extraMinutes) async {
  final title = extensionNoticeTitle(extraMinutes);
  final body = extensionNoticeBody(rental);
  try {
    await NotificationService.notifyRentalExtended(title: title, body: body);
  } catch (_) {}
  try {
    await NotificationRepository().insertMine(
      type: kRentalExtendedType,
      title: title,
      body: body,
      data: {
        'rental_id': rental.id,
        'extra_minutes': extraMinutes,
        'planned_minutes': rental.plannedMinutes,
        'extended_minutes': rental.extendedMinutes,
      },
    );
  } catch (_) {}
}
