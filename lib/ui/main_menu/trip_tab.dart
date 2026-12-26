part of 'main_menu_screen.dart';

/// Tab Trip V2.1 (pemilik project 2026-10-10). Available = clock-in,
/// belum clock-out (2026-10-10), bukan toggle manual.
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
          spacing: 6, // V2.1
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
                // D7: teks + warna; Available mengikuti clock-in.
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
        // Dihapus agar Riwayat naik ke layar pertama: "Trip tambahan untuk"
        // (2026-11-29), "Kendaraan Anda" (ada di Akun → Kendaraan, S19) dan
        // "Tips berkendara" (teks statis) (pemilik project 2026-12-01).
        // Riwayat per tanggal; cari/filter di S12, item → S13 (2026-10-13).
        // Hanya [_historyPreview] terbaru; sisanya lewat "Lihat semua" (S12).
        ListenableBuilder(
          listenable: Listenable.merge([tripStatus, extraTrips]),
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
                  const EmptyView(message: 'Belum ada riwayat trip'),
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

/// Jumlah trip di pratinjau Riwayat tab Trip (pemilik project 2026-12-01).
const _historyPreview = 5;

/// Buka S11. Server: "berhasil" + maskot (D10); tanpa sesi: simulasi.
/// Aksi lanjut Perlu konfirmasi (Q-B1).
Future<void> _addTrip(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final trip = await Navigator.of(context)
      .push<Trip>(MaterialPageRoute(builder: (_) => const NewTripScreen()));
  if (trip == null || !context.mounted) return;
  if (session.driver != null) {
    await showSuccess(
      context,
      title: 'Trip tambahan dibuat',
      message: '${trip.number} tampil di Jadwal hari ini.',
    );
    return;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          '${trip.number} disimpan di perangkat (belum dikirim ke server). '
          'Tampil di Jadwal hari ini.',
        ),
        action: SnackBarAction(
          label: 'Buka',
          onPressed: () => openTrip(context, trip),
        ),
      ),
    );
}
