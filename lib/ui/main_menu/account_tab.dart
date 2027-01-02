part of 'main_menu_screen.dart';

const appVersion = '0.1.0';

typedef _Menu = (IconData icon, String title, String subtitle);

void _openProfile(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => ProfileScreen(
      name: driverName(),
      employeeId: driverPn(),
      email: driverEmail(),
      phone: appData.phone,
    ),
  ),
);

class _AccountTab extends StatelessWidget {
  const _AccountTab();

  static const _work = <_Menu>[
    (LucideIcons.car, 'Kendaraan', 'Model, nomor polisi, kapasitas'),
    (LucideIcons.history, 'Time Log', 'Riwayat clock-in dan clock-out'),
  ];
  static const _support = <_Menu>[
    (LucideIcons.bookOpen, 'Panduan aplikasi', 'Cara pakai dan izin HP'),
    (LucideIcons.circleHelp, 'Bantuan & FAQ', 'Jawaban pertanyaan umum'),
    (LucideIcons.headset, 'Hubungi support', 'WhatsApp, email, atau telepon'),
  ];

  Future<void> _logout(BuildContext context) async {
    final textTheme = Theme.of(context).textTheme;
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(MooverRadius.md),
    );
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MooverColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          MooverSpace.screen,
          MooverSpace.xl,
          MooverSpace.screen,
          MooverSpace.xl + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: MooverSpace.md,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: StatusTone.err.background,
                borderRadius: BorderRadius.circular(MooverRadius.card),
              ),
              child: Icon(
                LucideIcons.logOut,
                size: 30,
                color: StatusTone.err.foreground,
              ),
            ),
            Semantics(
              header: true,
              child: Text(
                'Keluar dari Moover?',
                textAlign: TextAlign.center,
                style: textTheme.titleLarge?.copyWith(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 290),
              child: Text(
                'Pastikan Anda sudah clock-out. Anda memerlukan Employee ID '
                'untuk masuk kembali.',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  fontSize: 14.5,
                  height: 1.5,
                  color: MooverColors.textMuted,
                ),
              ),
            ),
            const SizedBox(height: MooverSpace.xs),
            Row(
              spacing: 10,
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(54),
                      shape: buttonShape,
                      foregroundColor: MooverColors.text,
                    ),
                    child: const Text('Batal'),
                  ),
                ),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(54),
                      shape: buttonShape,
                      backgroundColor: StatusTone.err.foreground,
                      foregroundColor: MooverColors.surface,
                      textStyle: textTheme.titleSmall?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    child: const Text('Keluar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final nav = Navigator.of(context);
    unawaited(session.logout());
    leaveToLogin(nav);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(MooverRadius.lg);
    return _TabPage(
      header: _NavyHeader(
        markTop: 20,
        overlap: Card(
          elevation: 8,
          shadowColor: MooverColors.navy.withValues(alpha: 0.3),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: radius),
          child: MergeSemantics(
            child: Semantics(
              button: true,
              child: InkWell(
                onTap: () => _openProfile(context),
                child: Padding(
                  padding: const EdgeInsets.all(MooverSpace.lg),
                  child: Row(
                    spacing: 14,
                    children: [
                      MooverAvatar(
                        name: driverName(),
                        size: 64,
                        ring: 3,
                        border: MooverColors.surface,
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 3,
                          children: [
                            Text(
                              driverName(),
                              style: textTheme.titleMedium?.copyWith(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'PN ${driverPn()}',
                              style: textTheme.bodyMedium?.copyWith(
                                fontSize: 13,
                                color: MooverColors.textMuted,
                                fontFeatures: tabularFigures,
                              ),
                            ),
                            Container(
                              margin: const EdgeInsets.only(
                                top: MooverSpace.xs,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: ShapeDecoration(
                                color: StatusTone.live.background,
                                shape: const StadiumBorder(),
                              ),
                              child: Text(
                                switch (appData.myVehicle) {
                                  final v? => v.plate,
                                  null when appData.vehicleReady =>
                                    'Tanpa kendaraan',
                                  null => 'Kendaraan belum dimuat',
                                },
                                semanticsLabel: switch (appData.myVehicle) {
                                  final v? => 'Nomor polisi ${v.plate}',
                                  null => null,
                                },
                                style: textTheme.labelMedium?.copyWith(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0,
                                  color: StatusTone.live.foreground,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        LucideIcons.chevronRight,
                        color: MooverColors.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Akun',
                    style: _titleStyle(context)
                        ?.copyWith(color: MooverColors.surface),
                  ),
                ),
              ),
              Image.asset(
                'assets/brand/moover-logo-reverse.png',
                height: 18,
                opacity: const AlwaysStoppedAnimation(0.8),
                semanticLabel: 'Moover',
              ),
            ],
          ),
        ],
      ),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 18,
          children: [
            const _RatingCard(),
            const _MenuGroup('Kerja', StatusTone.info, _work),
            const _MenuGroup('Bantuan', StatusTone.live, _support),
            FilledButton.icon(
              onPressed: () => _logout(context),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: StatusTone.err.background,
                foregroundColor: StatusTone.err.foreground,
                textStyle: textTheme.titleSmall?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              icon: const Icon(LucideIcons.logOut),
              label: const Text('Keluar'),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: MooverSpace.sm,
              children: [
                const SizedBox(height: 14, child: MooverMark(opacity: 1)),
                Flexible(
                  child: Text(
                    'Moover v$appVersion',
                    style: textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color: MooverColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _FromServer extends StatelessWidget {
  const _FromServer({
    required this.title,
    required this.ready,
    required this.builder,
  });

  final String title;
  final bool Function() ready;
  final Widget Function() builder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: appData,
    builder: (context, _) => ready()
        ? builder()
        : Scaffold(
            appBar: AppBar(
              title: Text(
                title,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            body: Center(
              child: appData.loading
                  ? const MooverMascot(mood: MascotMood.loading)
                  : ErrorView(
                      message: '$title belum bisa dimuat.',
                      onRetry: appData.load,
                    ),
            ),
          ),
  );
}

class _MenuGroup extends StatelessWidget {
  const _MenuGroup(this.title, this.tone, this.items);

  final String title;
  final StatusTone tone;
  final List<_Menu> items;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: MooverSpace.sm,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Semantics(
            header: true,
            child: Text(
              title.toUpperCase(),
              semanticsLabel: title,
              style: textTheme.labelMedium?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.72,
                color: MooverColors.textMuted,
              ),
            ),
          ),
        ),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, (icon, label, sub)) in items.indexed) ...[
                if (i > 0) const Divider(height: 1),
                MergeSemantics(
                  child: Semantics(
                    button: true,
                    child: InkWell(
                      onTap: switch (label) {
                        'Time Log' => () => _openTimeLog(context),
                        'Panduan aplikasi' => () => openOnboarding(context),
                        'Kendaraan' => () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => _FromServer(
                              title: 'Kendaraan',
                              ready: () => appData.vehicleReady,
                              builder: () =>
                                  VehicleScreen(vehicle: appData.myVehicle),
                            ),
                          ),
                        ),
                        'Bantuan & FAQ' => () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => _FromServer(
                              title: 'Bantuan & FAQ',
                              ready: () => appData.supportReady,
                              builder: () => FaqScreen(faqs: appData.faqList),
                            ),
                          ),
                        ),
                        'Hubungi support' => () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => _FromServer(
                              title: 'Hubungi support',
                              ready: () => appData.supportReady,
                              builder: () =>
                                  SupportScreen(contacts: appData.contactList),
                            ),
                          ),
                        ),
                        _ => () => _notYet(context, label),
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: MooverSpace.lg,
                          vertical: 14,
                        ),
                        child: Row(
                          spacing: 14,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: tone.background,
                                borderRadius: BorderRadius.circular(
                                  MooverRadius.sm,
                                ),
                              ),
                              child: Icon(
                                icon,
                                size: 20,
                                color: tone.foreground,
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 1,
                                children: [
                                  Text(
                                    label,
                                    style: textTheme.titleSmall?.copyWith(
                                      fontSize: 15,
                                    ),
                                  ),
                                  Text(
                                    sub,
                                    style: textTheme.bodySmall?.copyWith(
                                      fontSize: 12.5,
                                      color: MooverColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              LucideIcons.chevronRight,
                              size: 18,
                              color: MooverColors.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RatingCard extends StatelessWidget {
  const _RatingCard();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: tripStatus,
    builder: (context, _) {
      final ratings = [
        for (final t in pastTrips()) ?tripResults[t.number]?.rating,
      ];
      final avg = ratings.isEmpty
          ? null
          : ratings.reduce((a, b) => a + b) / ratings.length;
      return _StatGrid([
        (
          icon: LucideIcons.star500,
          title: 'Rating layanan',
          value: avg == null
              ? '–'
              : avg.toStringAsFixed(1).replaceAll('.', ','),
          note: ratings.isEmpty
              ? 'Belum ada feedback'
              : 'dari ${ratings.length} feedback penumpang',
        ),
        (
          icon: LucideIcons.circleCheck500,
          title: 'Trip selesai',
          value: '${pastTrips().where(_finished).length}',
          note: 'total di riwayat',
        ),
      ]);
    },
  );
}
