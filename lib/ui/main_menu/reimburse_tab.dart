part of 'main_menu_screen.dart';

/// S14 Daftar Reimburse (KAK §5.1.16), gaya tab Trip V2.1. Usulan aktif.
/// Data SQLite perangkat (pemilik project 2026-10-14).
class _ReimburseTab extends StatefulWidget {
  const _ReimburseTab();

  @override
  State<_ReimburseTab> createState() => _ReimburseTabState();
}

class _ReimburseTabState extends State<_ReimburseTab> {
  // null = semua.
  ReimburseStatus? _status;

  void filter(ReimburseStatus? status) => setState(() => _status = status);

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: reimburseStore, builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final textTheme = Theme.of(context).textTheme;
    final all = reimburseStore.items;
    final items = [
      for (final r in all ?? <Reimbursement>[])
        if (_status == null || r.status == _status) r,
    ];
    int count(ReimburseStatus? s) => [
      for (final r in all ?? <Reimbursement>[])
        if (s == null || r.status == s) r,
    ].length;
    Widget chip(String label, ReimburseStatus? status) {
      final selected = _status == status;
      // Terpilih: putih di primary 8,62:1; tidak: tepi muted 5,76:1 (D9).
      return ChoiceChip(
        label: Text('$label ${count(status)}'),
        selected: selected,
        onSelected: (_) => setState(() => _status = status),
        selectedColor: MooverColors.primary,
        backgroundColor: MooverColors.surface,
        checkmarkColor: MooverColors.surface,
        showCheckmark: false,
        side: BorderSide(
          color: selected ? MooverColors.primary : MooverColors.textMuted,
        ),
        shape: const StadiumBorder(),
        labelStyle: textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: selected ? MooverColors.surface : MooverColors.text,
          fontFeatures: tabularFigures,
        ),
      );
    }

    final rejected = [
      for (final r in all ?? <Reimbursement>[])
        if (r.status == ReimburseStatus.rejected) r,
    ];
    // Bulan pengajuan, terbaru dulu (data sudah urut tanggal turun).
    final months = {for (final r in items) _monthOf(r.draft.date)};

    return _TabPage(
      title: 'Reimburse',
      subtitle: 'Pengajuan biaya tol, parkir, BBM, dan lainnya.',
      children: [
        const _SubmitCard(),
        if (reimburseStore.failed)
          ErrorView(
            message: 'Data reimburse tidak dapat dimuat.',
            onRetry: reimburseStore.load,
          )
        else if (all == null)
          Semantics(
            label: 'Memuat pengajuan',
            child: Column(
              spacing: MooverSpace.md,
              children: [
                for (var i = 0; i < 3; i++) const SkeletonBox(height: 88),
              ],
            ),
          )
        else if (all.isEmpty)
          EmptyView(
            message: 'Belum ada pengajuan',
            action: OutlinedButton(
              onPressed: () => openReimburseForm(context),
              child: const Text('Ajukan'),
            ),
          )
        else ...[
          _ReimburseSummary(all),
          if (rejected.isNotEmpty) _RejectedBanner(rejected),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: MooverSpace.md,
            children: [
              MooverSectionHeader(
                'Pengajuan',
                trailing: '${items.length} item',
              ),
              // Satu baris digeser (pemilik project 2026-12-01).
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(
                  spacing: MooverSpace.sm,
                  children: [
                    chip('Semua', null),
                    for (final s in ReimburseStatus.values) chip(s.label, s),
                  ],
                ),
              ),
              for (final m in months)
                _Section(
                  title: m,
                  trailing: formatRupiah(
                    items
                        .where((r) => _monthOf(r.draft.date) == m)
                        .fold(0, (n, r) => n + r.draft.amount),
                  ),
                  children: [
                    for (final r in items)
                      if (_monthOf(r.draft.date) == m) _ReimburseItem(r),
                  ],
                ),
              if (items.isEmpty)
                const EmptyView(
                  message: 'Belum ada pengajuan dengan status ini.',
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// "Okt 2026": kelompok bulan daftar reimburse (pemilik project 2026-12-01).
String _monthOf(DateTime d) => shortDate(d).split(' ').skip(1).join(' ');

/// Ringkasan nominal (pemilik project 2026-12-01), gaya petak Beranda.
/// Diproses = Diajukan + Disetujui (belum ditransfer, KAK §6.7).
class _ReimburseSummary extends StatelessWidget {
  const _ReimburseSummary(this.all);

  final List<Reimbursement> all;

  @override
  Widget build(BuildContext context) {
    int sum(Set<ReimburseStatus> s) => all
        .where((r) => s.contains(r.status))
        .fold(0, (n, r) => n + r.draft.amount);
    int count(Set<ReimburseStatus> s) =>
        all.where((r) => s.contains(r.status)).length;
    const processing = {ReimburseStatus.submitted, ReimburseStatus.approved};
    const paid = {ReimburseStatus.paid};
    return _StatGrid([
      (
        icon: LucideIcons.hourglass500,
        title: 'Diproses',
        value: formatRupiah(sum(processing)),
        note: '${count(processing)} pengajuan menunggu',
      ),
      (
        icon: LucideIcons.wallet500,
        title: 'Dibayar',
        value: formatRupiah(sum(paid)),
        note: '${count(paid)} pengajuan ditransfer',
      ),
    ]);
  }
}

/// Pengajuan Ditolak perlu diperbaiki (pemilik project 2026-12-01): ke S16
/// (satu) atau filter Ditolak (lebih). Teks err di latar err 5,9:1 (D6).
class _RejectedBanner extends StatelessWidget {
  const _RejectedBanner(this.rejected);

  final List<Reimbursement> rejected;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final tone = StatusTone.err;
    final one = rejected.length == 1;
    return Material(
      color: tone.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MooverRadius.md),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          if (one) {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ReimburseDetailScreen(id: rejected.single.id),
              ),
            );
          } else {
            context.findAncestorStateOfType<_ReimburseTabState>()?.filter(
              ReimburseStatus.rejected,
            );
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: MooverSpace.lg,
            vertical: MooverSpace.md,
          ),
          child: Row(
            spacing: MooverSpace.md,
            children: [
              Icon(LucideIcons.circleAlert, color: tone.foreground),
              Expanded(
                child: Text(
                  one
                      ? '1 pengajuan ditolak, perlu diperbaiki'
                      : '${rejected.length} pengajuan ditolak, perlu '
                            'diperbaiki',
                  style: textTheme.bodyMedium?.copyWith(
                    color: tone.foreground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Icon(LucideIcons.chevronRight, color: tone.foreground),
            ],
          ),
        ),
      ),
    );
  }
}

/// Aksi Ajukan, ringkas satu baris (pemilik project 2026-12-01; sebelumnya
/// kartu navy ±150 dp). Putih 14,5:1, sky 9,54:1, label navy di cyan 8,63:1.
class _SubmitCard extends StatelessWidget {
  const _SubmitCard();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final button = FilledButton.icon(
      onPressed: () => openReimburseForm(context),
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        backgroundColor: MooverColors.cyan,
        foregroundColor: MooverColors.navy,
        textStyle: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
      ),
      icon: const Icon(LucideIcons.plus),
      label: const Text('Ajukan reimburse'),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Ada biaya perjalanan?',
          style: textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: MooverColors.surface,
          ),
        ),
        Text(
          'Ajukan dengan foto nota.', // KAK §5.1.15
          style: textTheme.bodySmall?.copyWith(color: MooverColors.sky),
        ),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: MooverColors.navy,
        borderRadius: BorderRadius.circular(MooverRadius.card),
      ),
      child: Padding(
        padding: const EdgeInsets.all(MooverSpace.lg),
        // Sempit (teks besar / 320 dp): tombol di bawah teks. ponytail: ambang
        // 300 dp empiris, lebar konten ±353 dp di HP 393 dp.
        child: LayoutBuilder(
          builder: (context, c) =>
              c.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 300
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: MooverSpace.md,
                  children: [text, button],
                )
              : Row(
                  spacing: MooverSpace.md,
                  children: [
                    Expanded(child: text),
                    button,
                  ],
                ),
        ),
      ),
    );
  }
}
