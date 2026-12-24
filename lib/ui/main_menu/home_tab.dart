part of 'main_menu_screen.dart';

class _HomeTab extends StatefulWidget {
  const _HomeTab();

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  DateTime _now = DateTime.now();
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    // Diperbarui tiap menit (jam per detik dihapus 2026-11-24).
    _timer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => setState(() => _now = DateTime.now()),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final greet = greeting(_now.hour);
    return _TabPage(
      header: _NavyHeader(
        markTop: 10,
        children: [
          Row(
            spacing: MooverSpace.md,
            children: [
              Expanded(
                // Sapaan + nama dibaca sebagai satu judul.
                child: MergeSemantics(
                  child: Semantics(
                    header: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Sapaan sky di navy 9,54:1.
                        Text(
                          '$greet,',
                          style: textTheme.bodyMedium?.copyWith(
                            color: MooverColors.sky,
                          ),
                        ),
                        Text(
                          driverName(),
                          style: textTheme.titleLarge?.copyWith(
                            color: MooverColors.surface,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Avatar diganti lonceng (pemilik project 2026-11-29). Daftar
              // notifikasi Perlu konfirmasi (Q-T2, S22): belum tersedia,
              // tanpa badge jumlah. Putih di navy 14,9:1.
              IconButton(
                tooltip: 'Notifikasi',
                onPressed: () => _notYet(context, 'Notifikasi'),
                style: IconButton.styleFrom(
                  fixedSize: const Size.square(48),
                  backgroundColor: const Color(0x1FFFFFFF), // seperti Login
                  foregroundColor: MooverColors.surface,
                ),
                icon: const Icon(LucideIcons.bell),
              ),
            ],
          ),
          ListenableBuilder(
            listenable: Listenable.merge([
              clockIn,
              clockOut,
              extraTrips,
              tripStatus,
              appData, // jam operasional + target dari API
            ]),
            builder: (context, _) {
              final inAt = clockIn.value?.at;
              final done = _doneToday().length;
              if ((inAt, clockOut.value?.at) case (final i?, final o?)) {
                return _ClockedOutCard((
                  clockIn: clockIn.value!,
                  clockOut: clockOut.value!,
                ), key: ValueKey((i, o)));
              }
              return MooverAgendaCard(
                date: formatDate(_now),
                clockInStatus: inAt == null
                    ? 'Belum clock-in hari ini.'
                    : 'Clock-in ${formatHm(inAt)} WIB',
                clockedIn: inAt != null,
                // Dari /app/reference (2026-12-17); demo 07.30–16.30, 30.
                operatingHours: 'Jam operasional ${appData.operatingHours}',
                progress: done / appData.tripTarget,
                progressLabel: '$done/${appData.tripTarget} trip',
                // Tombol Clock-in/out pindah ke tengah navigasi (pemilik
                // project 2026-11-29).
              );
            },
          ),
        ],
      ),
      children: [
        // Ringkasan di atas jadwal (pemilik project 2026-11-29).
        _TodaySummary(now: _now),
        // Kartu jadwal membuka S07/S08 (2026-10-13); status ikut simulasi.
        ListenableBuilder(
          listenable: Listenable.merge([tripStatus, extraTrips]),
          builder: (context, _) => _Section(
            title: 'Jadwal hari ini',
            trailing: '${todayTrips().length} trip',
            children: [
              for (final (i, t) in todayTrips().indexed)
                _TripItem(t, next: i == 0, onTap: () => openTrip(context, t)),
            ],
          ),
        ),
        // "Reimburse terakhir" dihapus dari Beranda (pemilik project
        // 2026-11-29). Konflik: KAK §5.1.3 meminta ringkasan status
        // reimburse terakhir di Home; status tetap ada di tab Reimburse.
      ],
    );
  }
}

/// Buka S04 (clock-in/[out]). Server: "berhasil" + maskot setelah 201
/// (D10); tanpa sesi: simulasi, bukan "berhasil".
Future<void> _punch(BuildContext context, {required bool out}) async {
  final messenger = ScaffoldMessenger.of(context);
  final punch = await Navigator.of(context).push<Punch>(
    MaterialPageRoute(builder: (_) => AttendanceScreen(clockOut: out)),
  );
  if (punch == null || !context.mounted) return;
  final kind = out ? 'Clock-out' : 'Clock-in';
  // Login: sudah diterima server (201) dan status sudah diisi; D10.
  if (session.driver != null) {
    await showSuccess(
      context,
      title: '$kind berhasil',
      message: '$kind ${formatHm(punch.at)} WIB tercatat.',
    );
    return;
  }
  (out ? clockOut : clockIn).value = punch;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          '$kind ${formatHm(punch.at)} WIB tercatat di simulasi (belum '
          'dikirim ke server).',
        ),
      ),
    );
}

/// Ringkasan setelah clock-out (V2.1) + status kehadiran (§4.7).
class _ClockedOutCard extends StatelessWidget {
  const _ClockedOutCard(this.log, {super.key});

  final TimeLog log;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final (status, tone) = attendanceStatus(log);
    final worked = log.clockOut.at.difference(log.clockIn.at);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: MooverColors.surface,
        borderRadius: BorderRadius.circular(MooverRadius.lg),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18), // V2.1
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14, // V2.1
          children: [
            Row(
              spacing: MooverSpace.md,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: StatusTone.ok.background,
                    borderRadius: BorderRadius.circular(MooverRadius.input),
                  ),
                  child: Icon(
                    LucideIcons.circleCheck,
                    color: StatusTone.ok.foreground,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Anda sudah clock-out',
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        'Sampai besok, hati-hati di jalan.',
                        style: textTheme.bodyMedium?.copyWith(
                          color: MooverColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: StatusBadge(label: status, tone: tone),
            ),
            MooverShiftTimes(
              clockIn: formatHm(log.clockIn.at),
              clockOut: formatHm(log.clockOut.at),
              total: formatDuration(worked),
              totalColor: tone.foreground,
              fill: true,
            ),
            OutlinedButton(
              onPressed: () => _openTimeLog(context),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: MooverColors.primary,
                side: const BorderSide(color: MooverColors.sky, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(MooverRadius.input),
                ),
              ),
              child: const Text('Lihat time log'),
            ),
          ],
        ),
      ),
    );
  }
}

void _openTimeLog(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const TimeLogScreen()));

/// Sapaan menurut jam (V2.1: <11 pagi, <15 siang, <19 sore, sisanya malam).
String greeting(int hour) => hour < 11
    ? 'Selamat pagi'
    : hour < 15
    ? 'Selamat siang'
    : hour < 19
    ? 'Selamat sore'
    : 'Selamat malam';

String _two(int n) => n.toString().padLeft(2, '0');

/// Jam berjalan, format D4 dengan detik: "09.05.07".
String formatClock(DateTime t) =>
    '${_two(t.hour)}.${_two(t.minute)}.${_two(t.second)}';

/// Format D4 dengan hari: "Jumat, 9 Okt 2026".
String formatDate(DateTime t) {
  const days = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', //
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];
  return '${days[t.weekday - 1]}, ${t.day} ${months[t.month - 1]} ${t.year}';
}

/// Sudah End Trip: Menunggu Feedback / Selesai (dibatalkan tidak).
bool _finished(Trip t) =>
    const {'Selesai', 'Menunggu Feedback'}.contains(statusOf(t).$1);

/// Trip hari ini yang sudah End Trip.
List<Trip> _doneToday() => todayTrips().where(_finished).toList();

/// Ringkasan kerja hari ini (pemilik project 2026-11-29): trip selesai,
/// estimasi km, penumpang, jam kerja. Selesai = End Trip (Menunggu Feedback
/// / Selesai). Km dari rute jalan, bukan jarak tempuh GPS.
/// ponytail: dihitung di perangkat dari data simulasi; ganti ringkasan dari
/// server saat API Terverifikasi.
class _TodaySummary extends StatefulWidget {
  const _TodaySummary({required this.now});

  final DateTime now;

  @override
  State<_TodaySummary> createState() => _TodaySummaryState();
}

class _TodaySummaryState extends State<_TodaySummary> {
  final _listenable = Listenable.merge([
    tripStatus,
    extraTrips,
    clockIn,
    clockOut,
  ]);
  String _key = '';
  Future<num?> _meters = Future.value(0);

  /// Rute diambil ulang hanya bila daftar trip selesai berubah.
  Future<num?> _metersFor(List<Trip> done) {
    final key = done.map((t) => t.number).join(',');
    if (key != _key) {
      _key = key;
      _meters = roadMeters(done);
    }
    return _meters;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _listenable,
    builder: (context, _) {
      final trips = todayTrips();
      final done = _doneToday();
      final passengers = done.fold(
        0,
        (n, t) => n + (tripPassengers[t.number]?.length ?? 0),
      );
      final inAt = clockIn.value?.at;
      final worked = inAt == null ? null : widget.now.difference(inAt);
      return _Section(
        title: 'Ringkasan hari ini',
        children: [
          FutureBuilder(
            future: _metersFor(done),
            builder: (context, snap) {
              final (distance, distanceNote) = switch (snap) {
                _ when done.isEmpty => ('0 km', 'Estimasi rute jalan'),
                AsyncSnapshot(connectionState: ConnectionState.waiting) => (
                  null,
                  'Menghitung rute…',
                ),
                AsyncSnapshot(data: final m?) => (
                  formatDistance(m),
                  'Estimasi rute jalan',
                ),
                _ => ('–', 'Belum tersedia (offline)'),
              };
              return _StatGrid([
                (
                  icon: LucideIcons.carFront500,
                  title: 'Trip selesai',
                  value: '${done.length}',
                  note: 'dari ${trips.length} trip hari ini',
                ),
                (
                  icon: LucideIcons.route500,
                  title: 'Jarak',
                  value: distance,
                  note: distanceNote,
                ),
                (
                  icon: LucideIcons.users500,
                  title: 'Penumpang',
                  value: '$passengers',
                  note: 'diantar hari ini',
                ),
                // Setelah clock-out total ada di kartu header: tidak dobel
                // (pemilik project 2026-11-29).
                if (clockOut.value == null)
                  (
                    icon: LucideIcons.clock500,
                    title: 'Jam kerja',
                    value: worked == null ? '–' : formatDuration(worked),
                    note: inAt == null
                        ? 'Belum clock-in'
                        : 'Sejak clock-in ${formatHm(inAt)}',
                  ),
              ]);
            },
          ),
        ],
      );
    },
  );
}

/// [value] null = memuat dari API: skeleton (D10).
typedef _Stat = ({IconData icon, String title, String? value, String note});

/// Petak 2×2 seperti kartu statistik dashboard web (pemilik project
/// 2026-11-29); petak pertama disorot. Satu kolom bila sempit (320 dp,
/// teks 200%).
class _StatGrid extends StatelessWidget {
  const _StatGrid(this.stats);

  final List<_Stat> stats;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final tiles = [
        for (final (i, s) in stats.indexed) _StatTile(s, highlight: i == 0),
      ];
      // ponytail: ambang 300 dp empiris, seperti tile tab Trip.
      final scale = MediaQuery.textScalerOf(context).scale(1);
      if (constraints.maxWidth / scale < 300) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: tiles,
        );
      }
      return Column(
        spacing: 10,
        children: [
          for (var i = 0; i < tiles.length; i += 2)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  for (final t in tiles.skip(i).take(2)) Expanded(child: t),
                  // Petak ganjil tetap selebar setengah.
                  if (i + 1 == tiles.length) const Spacer(),
                ],
              ),
            ),
        ],
      );
    },
  );
}

/// Judul, angka besar + ikon 3D, keterangan; dibaca satu item. [highlight]:
/// gradien blue700 → navy (web bg-highlight), putih 7,59:1, sky 5,01:1.
class _StatTile extends StatelessWidget {
  const _StatTile(this.stat, {this.highlight = false});

  final _Stat stat;
  final bool highlight;

  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [MooverColors.blue700, MooverColors.navy],
  );

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final fg = highlight ? MooverColors.surface : MooverColors.text;
    final muted = highlight ? MooverColors.sky : MooverColors.textMuted;
    return MergeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: 128), // web min-h 128
        padding: const EdgeInsets.all(14), // seperti kartu trip
        decoration: BoxDecoration(
          color: highlight ? null : MooverColors.surface,
          gradient: highlight ? gradient : null,
          border: highlight ? null : Border.all(color: MooverColors.hairline),
          borderRadius: BorderRadius.circular(MooverRadius.card),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          spacing: MooverSpace.sm,
          children: [
            Text(
              stat.title,
              style: textTheme.bodyMedium?.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: MooverSpace.sm,
              children: [
                Expanded(
                  child: switch (stat.value) {
                    null => Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Semantics(
                        label: 'Memuat',
                        child: const SkeletonBox(width: 88, height: 28),
                      ),
                    ),
                    final value => FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        value,
                        maxLines: 1,
                        style: textTheme.headlineMedium?.copyWith(
                          color: fg,
                          fontWeight: FontWeight.w700,
                          height: 1,
                          letterSpacing: -0.5,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                    ),
                  },
                ),
                _ArtIcon(stat.icon, inverse: highlight),
              ],
            ),
            Text(stat.note, style: textTheme.bodySmall?.copyWith(color: muted)),
          ],
        ),
      ),
    );
  }
}

/// Ikon "3D" seperti ArtIcon dashboard web (art-tile/art-tile-inv): gradien,
/// kilap atas, sisi tebal, bayangan jatuh, miring −8°. Dekoratif.
/// ponytail: tanpa inset shadow (tidak ada di Flutter); kilap = radial.
class _ArtIcon extends StatelessWidget {
  const _ArtIcon(this.icon, {this.inverse = false});

  final IconData icon;

  /// Tile terang untuk petak gelap (art-tile-inv).
  final bool inverse;

  static const size = 44.0;

  @override
  Widget build(BuildContext context) {
    const white = MooverColors.surface;
    final radius = BorderRadius.circular(size * 0.28); // web rounded-[28%]
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 5, right: MooverSpace.xs),
        child: Transform.rotate(
          angle: -8 * pi / 180,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: const [0, 0.45, 1],
                colors: inverse
                    ? [
                        white,
                        Color.lerp(white, MooverColors.blue500, 0.1)!,
                        Color.lerp(white, MooverColors.blue500, 0.28)!,
                      ]
                    : const [
                        MooverColors.blue500,
                        MooverColors.blue700,
                        MooverColors.navy,
                      ],
              ),
              boxShadow: [
                BoxShadow(
                  color: MooverColors.text.withValues(alpha: 0.35),
                  offset: const Offset(0, 14),
                  blurRadius: 18,
                  spreadRadius: -6,
                ),
                // Sisi tebal: bayangan padat 5 dp ke bawah.
                BoxShadow(
                  color: inverse ? MooverColors.sky : MooverColors.navy,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: RadialGradient(
                  center: const Alignment(-0.4, -1),
                  radius: 0.9,
                  colors: [
                    white.withValues(alpha: inverse ? 0.9 : 0.45),
                    white.withValues(alpha: 0),
                  ],
                ),
              ),
              child: SizedBox.square(
                dimension: size,
                child: Icon(
                  icon,
                  size: size * 0.52,
                  color: inverse ? MooverColors.navy : white,
                  shadows: [
                    Shadow(
                      color: MooverColors.text.withValues(alpha: 0.25),
                      offset: const Offset(0, 2),
                      blurRadius: 2,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
