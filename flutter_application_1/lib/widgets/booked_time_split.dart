import 'package:flutter/material.dart';

import '../models/rental.dart';
import '../utils/rental_billing.dart';

/// Booked time, and when the ride was extended, how much of it is the time
/// first requested and how much was added.
class BookedTimeSplit extends StatelessWidget {
  const BookedTimeSplit({super.key, required this.rental});

  final Rental rental;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dark = cs.brightness == Brightness.dark;
    // The two parts differ in lightness, not only hue, so they read apart
    // for riders who do not see color well.
    final baseColor = dark ? cs.primary : cs.secondary;
    final extendedColor =
        dark ? const Color(0xFFBBDCFF) : const Color(0xFF8CC4FF);
    final booked = formatRideDurationMinutes(rental.plannedMinutes.toDouble());
    final base = formatRideDurationMinutes(rental.baseMinutes.toDouble());
    final extended =
        formatRideDurationMinutes(rental.extendedMinutes.toDouble());

    Widget legend(Color color, String label) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              'Booked time',
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              booked,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        if (rental.wasExtended) ...[
          const SizedBox(height: 8),
          Semantics(
            label: '$base base time plus $extended extended',
            child: SizedBox(
              height: 12,
              child: Row(
                // Without stretch the empty colored boxes collapse to no
                // height and the bar disappears.
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: rental.baseMinutes < 1 ? 1 : rental.baseMinutes,
                    child: DecoratedBox(
                      key: const ValueKey('booked-base-bar'),
                      decoration: BoxDecoration(
                        color: baseColor,
                        borderRadius: const BorderRadius.horizontal(
                          left: Radius.circular(6),
                          right: Radius.circular(2),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    flex: rental.extendedMinutes,
                    child: DecoratedBox(
                      key: const ValueKey('booked-extended-bar'),
                      decoration: BoxDecoration(
                        color: extendedColor,
                        borderRadius: const BorderRadius.horizontal(
                          left: Radius.circular(2),
                          right: Radius.circular(6),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              legend(baseColor, 'Base $base'),
              legend(extendedColor, 'Extended $extended'),
            ],
          ),
        ],
      ],
    );
  }
}
