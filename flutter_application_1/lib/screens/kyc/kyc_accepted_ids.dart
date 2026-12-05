import 'package:flutter/material.dart';

import '../../widgets/user_portal_chrome.dart';

/// Student IDs QRide accepts for rider verification.
const kAcceptedStudentIds = ['School ID for the current school year'];

/// Government IDs QRide accepts for rider verification.
const kAcceptedGovernmentIds = [
  'National ID',
  "Driver's license",
  'Passport',
  'UMID',
  'SSS ID',
  'PRC ID',
  'Postal ID',
  "Voter's ID",
];

/// The list of IDs a rider can photograph, shown before the ID camera opens.
class AcceptedIdsCard extends StatelessWidget {
  const AcceptedIdsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final groupStyle = theme.textTheme.labelMedium?.copyWith(
      color: cs.onSurfaceVariant,
      fontWeight: FontWeight.w700,
    );

    return PolishedSectionCard(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: cs.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.badge_outlined,
                    size: 20,
                    color: cs.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Accepted IDs',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Student', style: groupStyle),
            const SizedBox(height: 6),
            for (final id in kAcceptedStudentIds) _AcceptedId(id),
            const SizedBox(height: 12),
            Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.6)),
            const SizedBox(height: 12),
            Text('Government', style: groupStyle),
            const SizedBox(height: 6),
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 10.0;
                final half = (constraints.maxWidth - gap) / 2;
                return Wrap(
                  spacing: gap,
                  runSpacing: 8,
                  children: [
                    for (final id in kAcceptedGovernmentIds)
                      SizedBox(width: half, child: _AcceptedId(id)),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AcceptedId extends StatelessWidget {
  const _AcceptedId(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            Icons.check_rounded,
            size: 16,
            color: dark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            name,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
