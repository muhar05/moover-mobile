part of 'main_menu_screen.dart';

class _TripTab extends StatelessWidget {
  const _TripTab();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([clockIn, clockOut]),
    builder: (context, _) => _build(
      context,
      clockedIn: clockIn.value != null && clockOut.value == null,
    ),
  );

  Widget _build(BuildContext context, {required bool clockedIn}) {
    final textTheme = Theme.of(context).textTheme;
    return _TabPage(
      header: Padding(
        padding: EdgeInsets.fromLTRB(
          MooverSpace.screen,
          _topInset(context),
          MooverSpace.screen,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: MooverSpace.md,
              runSpacing: MooverSpace.sm,
              children: [
                Semantics(
                  header: true,
                  child: Text('Trip', style: _titleStyle(context)),
                ),
                clockedIn
                    ? const StatusBadge(label: 'Available', tone: StatusTone.ok)
                    : const StatusBadge(
                        label: 'Tidak bertugas',
                        tone: StatusTone.neutral,
                      ),
              ],
            ),
            Text(
              clockedIn
                  ? 'Anda siap menerima trip tambahan.'
                  : 'Status Available aktif setelah clock-in.',
              style: textTheme.bodyMedium?.copyWith(
                color: MooverColors.textMuted,
              ),
            ),
          ],
        ),
      ),
      children: [
        MooverExtraTripCard(
          available: clockedIn,
          onAdd: () => _addTrip(context),
        ),
        ListenableBuilder(
          listenable: Listenable.merge([
            tripStatus,
            extraTrips,
            serverTrips,
            historyLoad,
          ]),
          builder: (context, _) {
            final all = pastTrips();
            final trips = all.take(_historyPreview).toList();
            void openHistory() => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const TripHistoryScreen(),
              ),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: MooverSpace.lg,
              children: [
                spread(
                  Semantics(
                    header: true,
                    child: Text(
                      'Riwayat',
                      style: textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: openHistory,
                    icon: const Icon(LucideIcons.search),
                    label: const Text('Cari & filter'),
                  ),
                ),
                if (trips.isEmpty)
                  _NoTrips(
                    historyLoad.value,
                    empty: 'Belum ada riwayat trip',
                    failed: 'Riwayat trip belum bisa dimuat.',
                  ),
                for (final date in {for (final t in trips) t.date})
                  _Section(
                    title: date,
                    trailing:
                        '${trips.where((t) => t.date == date).length} trip',
                    children: [
                      for (final t in trips.where((t) => t.date == date))
                        _TripItem(
                          t,
                          history: true,
                          onTap: () => openTrip(context, t),
                        ),
                    ],
                  ),
                if (all.length > trips.length)
                  OutlinedButton(
                    onPressed: openHistory,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: Text('Lihat semua riwayat (${all.length})'),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

const _historyPreview = 5;

Future<void> _addTrip(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final trip = await Navigator.of(context)
      .push<Trip>(MaterialPageRoute(builder: (_) => const NewTripScreen()));
  if (trip == null || !context.mounted) return;
  if (session.driver != null) {
    await showSuccess(
      context,
      title: 'Trip tambahan dibuat',
      message: 'Tampil di Jadwal hari ini.',
    );
    return;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          'Trip disimpan di perangkat (belum dikirim ke server). '
          'Tampil di Jadwal hari ini.',
        ),
        action: SnackBarAction(
          label: 'Buka',
          onPressed: () => openTrip(context, trip),
        ),
      ),
    );
}
