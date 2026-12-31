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
            children: [
              Expanded(
                child: MergeSemantics(
                  child: Semantics(
                    header: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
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
            ],
          ),
          ListenableBuilder(
            listenable: Listenable.merge([
              clockIn,
              clockOut,
              extraTrips,
              tripStatus,
              appData,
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
                operatingHours: 'Jam operasional ${appData.operatingHours}',
                progress: switch (appData.tripTarget) {
                  final target? when target > 0 => done / target,
                  _ => 0,
                },
                progressLabel: switch (appData.tripTarget) {
                  final target? => '$done/$target trip',
                  null => '$done trip',
                },
              );
            },
          ),
        ],
      ),
      children: [
        _TodaySummary(now: _now),
        ListenableBuilder(
          listenable: Listenable.merge([
            tripStatus,
            extraTrips,
            serverTrips,
            todayLoad,
          ]),
          builder: (context, _) => _Section(
            title: 'Jadwal hari ini',
            trailing: tripsOnServer && todayLoad.value != true
                ? null
                : '${todayTrips().length} trip',
            children: [
              for (final (i, t) in todayTrips().indexed)
                _TripItem(t, next: i == 0, onTap: () => openTrip(context, t)),
              if (todayTrips().isEmpty)
                _NoTrips(
                  todayLoad.value,
                  empty: 'Belum ada jadwal hari ini',
                  failed: 'Jadwal hari ini belum bisa dimuat.',
                ),
            ],
          ),
        ),
      ],
    );
  }
}

Future<void> _punch(BuildContext context, {required bool out}) async {
  final messenger = ScaffoldMessenger.of(context);
  final punch = await Navigator.of(context).push<Punch>(
    MaterialPageRoute(builder: (_) => AttendanceScreen(clockOut: out)),
  );
  if (punch == null || !context.mounted) return;
  final kind = out ? 'Clock-out' : 'Clock-in';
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
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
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

String greeting(int hour) => hour < 11
    ? 'Selamat pagi'
    : hour < 15
    ? 'Selamat siang'
    : hour < 19
    ? 'Selamat sore'
    : 'Selamat malam';

String _two(int n) => n.toString().padLeft(2, '0');

String formatClock(DateTime t) =>
    '${_two(t.hour)}.${_two(t.minute)}.${_two(t.second)}';

String formatDate(DateTime t) {
  const days = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  return '${days[t.weekday - 1]}, ${t.day} ${months[t.month - 1]} ${t.year}';
}

bool _finished(Trip t) =>
    const {'Selesai', 'Menunggu Feedback'}.contains(statusOf(t).$1);

List<Trip> _doneToday() => todayTrips().where(_finished).toList();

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
    serverTrips,
    clockIn,
    clockOut,
  ]);
  String _key = '';
  Future<num?> _meters = Future.value(0);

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

typedef _Stat = ({IconData icon, String title, String? value, String note});

class _StatGrid extends StatelessWidget {
  const _StatGrid(this.stats);

  final List<_Stat> stats;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final tiles = [
        for (final (i, s) in stats.indexed) _StatTile(s, highlight: i == 0),
      ];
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
                  if (i + 1 == tiles.length) const Spacer(),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class _StatTile extends StatelessWidget {
  const _StatTile(this.stat, {this.highlight = false});

  final _Stat stat;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    const fg = MooverColors.text;
    const muted = MooverColors.textMuted;
    return MergeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: 128),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: MooverColors.surface,
          border: highlight
              ? Border.all(color: MooverColors.primary, width: 1.5)
              : Border.all(color: MooverColors.hairline),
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
                _ArtIcon(stat.icon),
              ],
            ),
            Text(stat.note, style: textTheme.bodySmall?.copyWith(color: muted)),
          ],
        ),
      ),
    );
  }
}

class _ArtIcon extends StatelessWidget {
  const _ArtIcon(this.icon);

  final IconData icon;

  static const size = 44.0;

  @override
  Widget build(BuildContext context) {
    const white = MooverColors.surface;
    final radius = BorderRadius.circular(size * 0.28);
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
                colors: const [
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
                const BoxShadow(color: MooverColors.navy, offset: Offset(0, 5)),
              ],
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: RadialGradient(
                  center: const Alignment(-0.4, -1),
                  radius: 0.9,
                  colors: [
                    white.withValues(alpha: 0.45),
                    white.withValues(alpha: 0),
                  ],
                ),
              ),
              child: SizedBox.square(
                dimension: size,
                child: Icon(
                  icon,
                  size: size * 0.52,
                  color: white,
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
