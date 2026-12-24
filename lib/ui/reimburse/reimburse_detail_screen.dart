import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/themes/theme.dart';
import '../core/widgets/spread.dart';
import '../core/widgets/widgets.dart';
import '../login/session.dart' show session;
import '../support/support_screen.dart' show openExternal;
import '../main_menu/main_menu_screen.dart' show formatDate;
import '../time_log/time_log_screen.dart' show formatHm;
import 'reimburse_form_screen.dart';
import 'reimburse_store.dart';

/// Format D4 tanpa hari: "8 Okt 2026".
String shortDate(DateTime d) => formatDate(d).split(', ').last;

/// Buka S15. Server: setelah diterima ("terkirim"); demo: tanpa "berhasil"
/// (D10), disimpan di perangkat.
Future<void> openReimburseForm(
  BuildContext context, {
  Reimbursement? resubmit,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final number = await Navigator.of(context).push<String>(
    MaterialPageRoute(builder: (_) => ReimburseFormScreen(resubmit: resubmit)),
  );
  if (number == null || !context.mounted) return;
  if (session.driver != null) {
    await showSuccess(
      context,
      title: number.isEmpty ? 'Pengajuan ulang terkirim' : 'Pengajuan terkirim',
      message: number.isEmpty
          ? 'Menunggu persetujuan ulang.'
          : '$number menunggu persetujuan.',
    );
    return;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          number.isEmpty
              ? 'Pengajuan ulang disimpan di perangkat (belum dikirim ke '
                    'server).'
              : '$number disimpan di perangkat (belum dikirim ke server).',
        ),
      ),
    );
}

/// S16 Detail & Timeline Reimburse (KAK §5.1.16, §6.4). Usulan aktif.
/// Login: rincian dari GET /app/reimbursements/{id} saat dibuka; tanpa sesi:
/// SQLite perangkat. Notifikasi status: Q-T2. ponytail: bukti transfer
/// hanya "Terlampir", file belum bisa dibuka.
class ReimburseDetailScreen extends StatefulWidget {
  const ReimburseDetailScreen({super.key, required this.id});

  final String id;

  @override
  State<ReimburseDetailScreen> createState() => _ReimburseDetailScreenState();
}

class _ReimburseDetailScreenState extends State<ReimburseDetailScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final error = await reimburseStore.loadDetail(widget.id);
    if (mounted) setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: reimburseStore,
    builder: (context, _) => switch (reimburseStore.byId(widget.id)) {
      final r? when reimburseStore.isDetailed(r.id) => _build(context, r),
      final r? => Scaffold(
        appBar: AppBar(title: Text(r.number)),
        body: _error == null
            ? const Center(child: MooverMascot(mood: MascotMood.loading))
            : ErrorView(message: _error!, onRetry: _load),
      ),
      null => const Scaffold(
        body: EmptyView(
          mood: MascotMood.confused,
          message: 'Pengajuan tidak ditemukan.',
        ),
      ),
    },
  );

  Widget _build(BuildContext context, Reimbursement r) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium?.copyWith(color: MooverColors.textMuted);
    final d = r.draft;
    Widget row(String label, String value) => MergeSemantics(
      child: spread(
        Text(label, style: muted),
        Text(
          value,
          style: textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: tabularFigures,
          ),
        ),
      ),
    );
    final note = r.status == ReimburseStatus.rejected ? rejectionNote(r) : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Detail reimburse',
          style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          MooverSpace.screen,
          MooverSpace.sm,
          MooverSpace.screen,
          MooverSpace.xl,
        ),
        children: [
          spread(
            StatusBadge(label: r.status.label, tone: r.status.tone),
            Text(
              r.number,
              style: textTheme.bodySmall?.copyWith(
                color: MooverColors.textMuted,
                fontFeatures: tabularFigures,
              ),
            ),
          ),
          const SizedBox(height: MooverSpace.md),
          if (note != null) ...[
            RejectionNote(note),
            const SizedBox(height: MooverSpace.md),
          ],
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18), // sama dengan kartu S07
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: MooverSpace.md,
                children: [
                  MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: MooverSpace.xs,
                      children: [
                        Text(d.categoryLabel, style: muted),
                        Text(
                          formatRupiah(d.amount),
                          style: textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: tabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  row('Tanggal', shortDate(d.date)),
                  row('Trip terkait', d.tripNumber ?? '–'),
                  MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: MooverSpace.xs,
                      children: [
                        Text('Keterangan', style: muted),
                        Text(d.description, style: textTheme.bodyMedium),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: MooverSpace.xl),
          const MooverSectionHeader('Foto nota'),
          const SizedBox(height: MooverSpace.md),
          if (d.receiptPhotos.isEmpty) const ReceiptPhoto(null),
          for (final (i, p) in d.receiptPhotos.indexed) ...[
            if (i > 0) const SizedBox(height: MooverSpace.sm),
            ReceiptPhoto(p),
          ],
          if (r.transfer case final t?) ...[
            const SizedBox(height: MooverSpace.xl),
            const MooverSectionHeader('Bukti transfer'),
            const SizedBox(height: MooverSpace.md),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(MooverSpace.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: MooverSpace.sm,
                  children: [
                    row('Tanggal transfer', shortDate(t.date)),
                    row('Nominal transfer', formatRupiah(t.amount)),
                    if (t.proof == null)
                      row('Bukti', 'Contoh (tanpa file)')
                    else ...[
                      // Gambar tampil langsung; PDF/lainnya dibuka app HP.
                      if ((t.proofMime ?? '').startsWith('image/'))
                        ReceiptPhoto(t.proof, label: 'Bukti transfer'),
                      OutlinedButton.icon(
                        onPressed: () => _openProof(context, t.proof!),
                        icon: const Icon(LucideIcons.externalLink),
                        label: Text(
                          (t.proofMime ?? '').startsWith('image/')
                              ? 'Buka ukuran penuh'
                              : 'Buka bukti transfer',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: MooverSpace.xl),
          const MooverSectionHeader('Timeline'),
          const SizedBox(height: MooverSpace.md),
          for (final (i, e) in r.timeline.reversed.indexed)
            _Step(e, last: i == r.timeline.length - 1),
        ],
      ),
      bottomNavigationBar: r.status == ReimburseStatus.rejected
          ? DecoratedBox(
              decoration: const BoxDecoration(
                color: MooverColors.surface,
                border: Border(top: BorderSide(color: MooverColors.hairline)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    MooverSpace.lg,
                    MooverSpace.md,
                    MooverSpace.lg,
                    MooverSpace.screen,
                  ),
                  child: FilledButton.icon(
                    onPressed: () => openReimburseForm(context, resubmit: r),
                    icon: const Icon(LucideIcons.pencil),
                    label: const Text('Perbaiki & ajukan ulang'),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

/// Buka bukti transfer di app HP (browser / penampil PDF). Link berlaku
/// 15 menit: kedaluwarsa = muat ulang detail.
Future<void> _openProof(BuildContext context, String url) async {
  if (await openExternal(Uri.parse(url)) || !context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(content: Text('Bukti transfer tidak dapat dibuka.')),
    );
}

/// Catatan penolakan (KAK §5.5.2): err di errBg.
class RejectionNote extends StatelessWidget {
  const RejectionNote(this.note, {super.key});

  final String note;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final fg = StatusTone.err.foreground;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(MooverSpace.lg),
        decoration: BoxDecoration(
          color: StatusTone.err.background,
          borderRadius: BorderRadius.circular(MooverRadius.md),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: MooverSpace.md,
          children: [
            Icon(LucideIcons.circleAlert, color: fg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: MooverSpace.xs,
                children: [
                  Text(
                    'Catatan penolakan',
                    style: textTheme.titleSmall?.copyWith(color: fg),
                  ),
                  Text(
                    note,
                    style: textTheme.bodyMedium?.copyWith(
                      color: MooverColors.text,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.entry, {required this.last});

  final TimelineEntry entry;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(color: MooverColors.textMuted);
    final tone = entry.status.tone;
    return MergeSemantics(
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MooverSpace.md,
          children: [
            Column(
              children: [
                const SizedBox(height: MooverSpace.xs),
                Container(
                  width: 14,
                  height: 14,
                  decoration: ShapeDecoration(
                    color: tone.foreground, // titik ≥3:1 di latar (D9)
                    shape: const CircleBorder(),
                  ),
                ),
                if (!last)
                  const Expanded(
                    child: VerticalDivider(
                      width: 14,
                      thickness: 2,
                      color: MooverColors.hairline,
                    ),
                  ),
              ],
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: MooverSpace.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      entry.status.label,
                      style: textTheme.titleSmall?.copyWith(
                        color: tone.foreground,
                      ),
                    ),
                    Text(
                      '${shortDate(entry.at)}, ${formatHm(entry.at)} WIB · '
                      '${entry.actor}',
                      style: muted?.copyWith(fontFeatures: tabularFigures),
                    ),
                    if (entry.note case final note?)
                      Text(note, style: textTheme.bodyMedium),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
