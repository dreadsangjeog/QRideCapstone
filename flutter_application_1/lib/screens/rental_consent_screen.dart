import 'package:flutter/material.dart';

import '../utils/peso.dart';
import '../widgets/user_portal_chrome.dart';

/// "2 hours", "30 minutes", "1 hour 30 minutes".
String rentalTimeInWords(int minutes) {
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  final h = hours == 1 ? '1 hour' : '$hours hours';
  final m = rest == 1 ? '1 minute' : '$rest minutes';
  if (hours == 0) return m;
  if (rest == 0) return h;
  return '$h $m';
}

/// The rental rules a rider agrees to before a request is sent.
///
/// Pops `true` when the rider ticks the box and agrees. Going back, or
/// "Change time", pops without a value so the caller can reopen the time
/// choice.
class RentalConsentScreen extends StatefulWidget {
  const RentalConsentScreen({
    super.key,
    required this.bikeName,
    required this.bikeCode,
    required this.plannedMinutes,
    required this.ratePerHour,
  });

  final String bikeName;
  final String bikeCode;
  final int plannedMinutes;
  final double ratePerHour;

  @override
  State<RentalConsentScreen> createState() => _RentalConsentScreenState();
}

class _RentalConsentScreenState extends State<RentalConsentScreen> {
  bool _agreed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final time = rentalTimeInWords(widget.plannedMinutes);
    final cost = roundPeso((widget.plannedMinutes / 60.0) * widget.ratePerHour);

    return UserPortalScaffold(
      title: 'Rental agreement',
      showBell: false,
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              children: [
                PolishedSectionCard(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: cs.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.directions_bike_rounded,
                            color: cs.onPrimaryContainer,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.bikeName,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'Code ${widget.bikeCode}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              time,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              formatPeso(cost),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                PolishedSectionCard(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Before you ride',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Please read these four rules.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const _Rule(
                          icon: Icons.build_outlined,
                          title: 'You pay for damage',
                          body:
                              'QRide and the bike owner are not responsible for damage you cause during the rental.',
                        ),
                        const _Rule(
                          icon: Icons.warning_amber_rounded,
                          title: 'Accidents are your responsibility',
                          body:
                              'If you have an accident, you answer for yourself and pay to repair the bike.',
                        ),
                        const _Rule(
                          icon: Icons.location_on_outlined,
                          title: 'Keep GPS on',
                          body:
                              'Ride responsibly and keep location turned on for the whole ride.',
                        ),
                        _Rule(
                          icon: Icons.schedule_rounded,
                          title: 'You pay for the full time',
                          body:
                              'You pay for the full $time even if you return the bike early, so choose carefully.',
                          last: true,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          _AgreeBar(
            agreed: _agreed,
            onChanged: (value) => setState(() => _agreed = value),
          ),
        ],
      ),
    );
  }
}

/// The tick box and the two actions. It stays at the bottom of the screen so
/// the rider never has to scroll to find how to agree.
class _AgreeBar extends StatelessWidget {
  const _AgreeBar({required this.agreed, required this.onChanged});

  final bool agreed;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF101827) : Colors.white,
        border: Border(
          top: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
            blurRadius: 20,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onChanged(!agreed),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Checkbox(
                          value: agreed,
                          onChanged: (v) => onChanged(v ?? false),
                        ),
                        const SizedBox(width: 4),
                        const Expanded(
                          child: Text(
                            'I have read and agree to these rental rules.',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      onPressed: agreed
                          ? () => Navigator.of(context).pop(true)
                          : null,
                      child: const Text('Agree and send request'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Change time'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({
    required this.icon,
    required this.title,
    required this.body,
    this.last = false,
  });

  final IconData icon;
  final String title;
  final String body;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: cs.onPrimaryContainer),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
