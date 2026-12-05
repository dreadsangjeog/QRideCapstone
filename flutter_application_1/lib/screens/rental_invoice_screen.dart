import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../services/rental_repository.dart';
import '../utils/network_errors.dart';
import '../utils/peso.dart';
import '../utils/rental_invoice.dart';
import '../utils/rental_invoice_pdf.dart';
import '../utils/save_bytes_file.dart';
import '../widgets/qride_brand.dart';
import '../widgets/user_portal_chrome.dart';

/// The invoice for one finished ride: base time, extended time, overtime,
/// and the total, with a PDF the rider can save or share.
class RentalInvoiceScreen extends StatefulWidget {
  const RentalInvoiceScreen({super.key, required this.rentalId, this.onDone});

  final String rentalId;

  /// What "Done" does when the invoice stands in for a page, as on the ride
  /// tab. When null the invoice was opened on top of a page and "Done"
  /// closes it.
  final VoidCallback? onDone;

  @override
  State<RentalInvoiceScreen> createState() => _RentalInvoiceScreenState();
}

class _RentalInvoiceScreenState extends State<RentalInvoiceScreen> {
  late Future<RentalInvoiceData?> _future = _load();
  bool _working = false;

  Future<RentalInvoiceData?> _load() async {
    final repo = RentalRepository();
    final source = await repo.fetchRentalForInvoice(widget.rentalId);
    if (source == null || !source.rental.isEnded) return null;
    final history = await repo.fetchRateHistory();
    return RentalInvoiceData.fromRental(
      rental: source.rental,
      riderName: source.riderName,
      bikeLabel: source.bikeLabel,
      history: history,
    );
  }

  void _retry() => setState(() => _future = _load());

  void _done() {
    final onDone = widget.onDone;
    if (onDone != null) {
      onDone();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  String _fileName(RentalInvoiceData data) => 'qride-invoice-${data.number}.pdf';

  /// Runs one PDF action, with the buttons held while it works.
  Future<void> _withPdf(
    RentalInvoiceData data,
    Future<void> Function(Uint8List bytes) action,
  ) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await action(await buildInvoicePdf(data));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not make the PDF: ${friendlyNetworkError(e)}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  /// In a browser the PDF downloads. On a phone the system print screen
  /// opens, where "Save as PDF" writes the file to the phone.
  Future<void> _savePdf(RentalInvoiceData data) {
    return _withPdf(data, (bytes) async {
      if (kIsWeb) {
        await saveBytesFile(
          filename: _fileName(data),
          bytes: bytes,
          mime: 'application/pdf',
        );
        return;
      }
      await Printing.layoutPdf(
        name: _fileName(data),
        format: PdfPageFormat.a5,
        onLayout: (_) async => bytes,
      );
    });
  }

  Future<void> _sharePdf(RentalInvoiceData data) {
    return _withPdf(
      data,
      (bytes) => saveBytesFile(
        filename: _fileName(data),
        bytes: bytes,
        mime: 'application/pdf',
        subject: 'QRide invoice ${data.number}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return UserPortalScaffold(
      title: 'Invoice',
      showBell: false,
      body: FutureBuilder<RentalInvoiceData?>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data;
          if (snapshot.hasError || data == null) {
            return _InvoiceUnavailable(
              message: snapshot.hasError
                  ? 'Could not load this invoice. ${friendlyNetworkError(snapshot.error!)}'
                  : 'This ride has no invoice yet. An invoice is ready once staff end the ride.',
              onRetry: snapshot.hasError ? _retry : null,
              onDone: _done,
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              InvoicePaper(data: data),
              const SizedBox(height: 14),
              Row(
                children: [
                  if (!kIsWeb) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: _working ? null : () => _sharePdf(data),
                        icon: const Icon(Icons.ios_share_rounded, size: 20),
                        label: const Text('Share'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: _working ? null : () => _savePdf(data),
                      icon: const Icon(Icons.download_rounded, size: 20),
                      label: const Text('Save as PDF'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: _done,
                child: const Text('Done'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _InvoiceUnavailable extends StatelessWidget {
  const _InvoiceUnavailable({
    required this.message,
    required this.onDone,
    this.onRetry,
  });

  final String message;
  final VoidCallback onDone;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        PolishedSectionCard(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Icon(Icons.receipt_long_outlined, size: 40, color: cs.primary),
                const SizedBox(height: 12),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (onRetry != null) ...[
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
          const SizedBox(height: 10),
        ],
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: onDone,
          child: const Text('Done'),
        ),
      ],
    );
  }
}

/// The invoice drawn as a sheet of paper. It stays white with dark ink in
/// dark mode, because it shows what the saved PDF looks like.
class InvoicePaper extends StatelessWidget {
  const InvoicePaper({super.key, required this.data});

  final RentalInvoiceData data;

  static const _ink = Color(0xFF111827);
  static const _muted = Color(0xFF4B5C70);
  static const _rule = Color(0xFFE8F1FA);

  @override
  Widget build(BuildContext context) {
    final clock = DateFormat('h:mm a');
    final start = data.rideStart;
    final end = data.rideEnd;
    final ride = start == null || end == null
        ? '—'
        : '${clock.format(start.toLocal())} to ${clock.format(end.toLocal())}';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        boxShadow: [
          BoxShadow(
            color: _ink.withValues(alpha: 0.14),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: _ink, fontSize: 13, height: 1.3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const QrideBikeMark(size: 34),
                const SizedBox(width: 10),
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'QRide',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'Invoice',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      data.number,
                      style: const TextStyle(fontSize: 12, color: _muted),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _Field('Billed to', data.riderName)),
                const SizedBox(width: 12),
                Expanded(
                  child: _Field(
                    'Date',
                    DateFormat('MMMM d, y').format(data.issuedAt.toLocal()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _Field('Bike', data.bikeLabel)),
                const SizedBox(width: 12),
                Expanded(child: _Field('Ride', ride)),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(height: 1, thickness: 1, color: Color(0xFFD7E3EF)),
            const SizedBox(height: 14),
            const _Line(
              description: 'Description',
              time: 'Time',
              amount: 'Amount',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _muted,
              ),
              padding: EdgeInsets.only(bottom: 8),
            ),
            for (final line in data.lines)
              DecoratedBox(
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: _rule)),
                ),
                child: _Line(
                  description: line.description,
                  time: line.time,
                  amount: formatPeso(line.amount),
                ),
              ),
            DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: _ink, width: 2)),
              ),
              child: _Line(
                description: 'Total to pay',
                time: data.totalTime,
                amount: formatPeso(data.total),
                style: const TextStyle(fontWeight: FontWeight.w800),
                descriptionSize: 15,
                amountSize: 18,
                padding: const EdgeInsets.only(top: 12),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'The full booked time is charged even when the bike is returned early. '
              'Pay staff when you return the bike.',
              style: TextStyle(fontSize: 11, height: 1.5, color: _muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: InvoicePaper._muted),
        ),
        const SizedBox(height: 1),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    );
  }
}

/// One row of the invoice table: description, time, amount.
class _Line extends StatelessWidget {
  const _Line({
    required this.description,
    required this.time,
    required this.amount,
    this.style,
    this.descriptionSize,
    this.amountSize,
    this.padding = const EdgeInsets.symmetric(vertical: 9),
  });

  final String description;
  final String time;
  final String amount;
  final TextStyle? style;
  final double? descriptionSize;
  final double? amountSize;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: DefaultTextStyle.merge(
        style: style,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                description,
                style: TextStyle(fontSize: descriptionSize),
              ),
            ),
            SizedBox(
              width: 64,
              child: Text(time, textAlign: TextAlign.right),
            ),
            SizedBox(
              width: 64,
              child: Text(
                amount,
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: amountSize),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
