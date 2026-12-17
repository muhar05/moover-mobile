part of 'trip_detail_screen.dart';

/// S08 Active Trip (KAK §5.1.5), layar penuh (UD1), simulasi (2026-10-13).
/// Panel tetap ringkas/detail 90%, tanpa geser (pemilik project 2026-11-24).
/// S09 tambah tujuan "add stops" (2026-10-14, Q-B4).
/// ponytail: tanpa GPS (Q-T4/Q-T5/Q-T6), fokus = segmen rute. End Trip
/// tidak menunggu tujuan antara (Perlu konfirmasi).
class ActiveTripScreen extends StatefulWidget {
  const ActiveTripScreen({super.key, required this.active});

  final ActiveTrip active;

  @override
  State<ActiveTripScreen> createState() => _ActiveTripScreenState();
}

class _ActiveTripScreenState extends State<ActiveTripScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _map = MapController();

  /// Detail naik/turun dari dasar layar seperti sheet, tanpa pudar
  /// (pemilik project 2026-11-24).
  late final _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );
  RoadRoute? _road;

  /// Panel detail terbuka; false = ringkas.
  bool _detail = false;

  /// Perkiraan tinggi panel ringkas, untuk memas rute di atasnya.
  static const _compactSize = 0.3;

  ActiveTrip get active => widget.active;

  // GPS cepat (marker mulus) hanya saat S08 tampil dan app di depan;
  // ditutup/latar belakang/layar mati = tiap 5 mnt (hemat baterai,
  // pemilik project 2026-12-17).
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    tripTracker.watch(true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      tripTracker.watch(state == AppLifecycleState.resumed);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    tripTracker.watch(false);
    _slide.dispose();
    _map.dispose();
    super.dispose();
  }

  void _setDetail(bool open) {
    setState(() => _detail = open);
    if (MediaQuery.disableAnimationsOf(context)) {
      _slide.value = open ? 1 : 0;
    } else if (open) {
      _slide.forward();
    } else {
      _slide.reverse();
    }
  }

  /// Fokus peta: detail ditutup, kamera ke segmen rute saat ini.
  void _focusMap(List<LatLng> segment, EdgeInsets padding) {
    _setDetail(false);
    _map.fitCamera(
      CameraFit.coordinates(
        coordinates: segment,
        padding: padding,
        maxZoom: 17,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([tripStops, tripReports]),
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final trip = active.trip;
    final muted = textTheme.bodySmall?.copyWith(color: MooverColors.textMuted);
    final stops = stopsOf(trip);
    final last = stops.length - 1;
    final current = switch (stops.indexWhere((s) => s.arrivedAt == null)) {
      -1 => last,
      final i => i,
    };
    final points = routeOf(trip);
    // Segmen saat ini: titik terakhir yang dilewati → tujuan saat ini.
    final segment = <LatLng>[
      ?(current == 0 ? null : stops[current - 1].point) ?? points?.first,
      ?stops[current].point,
    ];
    final top = MediaQuery.paddingOf(context).top;
    // Tujuan saat ini + Tiba (posisi ringkas, keputusan 2026-11-24).
    final currentStop = Card(
      child: Padding(
        padding: const EdgeInsets.all(MooverSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MooverSpace.md,
          children: [
            MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  // V2.1 "CURRENT DESTINATION": tag live 6,9:1.
                  Text(
                    stops.length > 1
                        ? 'Tujuan saat ini · ${current + 1} dari '
                              '${stops.length}'
                        : 'Tujuan saat ini',
                    style: textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: StatusTone.live.foreground,
                    ),
                  ),
                  Text(
                    stops[current].name,
                    style: textTheme.titleSmall?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (stops[current].address case final address?)
                    Text(address, style: muted),
                  if (_road case final road?)
                    Text(
                      switch (routeSummary(road)) {
                        (final time, final distance) =>
                          'Total rute ± $time · $distance',
                      },
                      style: muted?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: tabularFigures,
                      ),
                    ),
                ],
              ),
            ),
            if (current < last)
              OutlinedButton.icon(
                onPressed: () => arriveAt(trip, current),
                style: OutlinedButton.styleFrom(
                  foregroundColor: MooverColors.primary,
                ),
                icon: const Icon(LucideIcons.mapPinCheck),
                label: const Text('Tiba di tujuan ini'),
              ),
          ],
        ),
      ),
    );
    // Back/gesture back: tutup detail dulu, baru keluar ke Beranda.
    return PopScope(
      canPop: !_detail,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _setDetail(false);
      },
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, box) {
            // Detail sampai di bawah tombol atas + jarak (≈90% layar,
            // pemilik project 2026-11-24): tidak menabrak Back/fokus.
            final detailHeight =
                box.maxHeight - (top + MooverSpace.sm + 48 + MooverSpace.md);
            EdgeInsets above(double panel) => EdgeInsets.fromLTRB(
              MooverSpace.xxl,
              top + 48 + MooverSpace.xl,
              MooverSpace.xxl,
              panel + MooverSpace.lg,
            );
            final compactGuess = box.maxHeight * _compactSize;
            void focusMap() => _focusMap(
              segment.length > 1 ? segment : points!,
              above(compactGuess),
            );
            return Stack(
              children: [
                Positioned.fill(
                  child: points != null
                      ? RouteMap(
                          points,
                          key: ValueKey(Object.hashAll(points)),
                          height: box.maxHeight,
                          fullScreen: true,
                          padding: above(compactGuess),
                          controller: _map,
                          onTap: focusMap,
                          onRoute: (r) => setState(() => _road = r),
                          overlay: ValueListenableBuilder(
                            valueListenable: tripTracker.position,
                            builder: (context, p, _) => DriverMarkerLayer(p),
                          ),
                        )
                      // Tanpa titik peta: teks muted di blueTint 5,58:1.
                      : GestureDetector(
                          onTap: () => _setDetail(false),
                          child: ColoredBox(
                            color: MooverColors.blueTint,
                            child: Padding(
                              padding: EdgeInsets.only(
                                top: top + 48 + MooverSpace.xl,
                              ),
                              child: Align(
                                alignment: Alignment.topCenter,
                                child: Text(
                                  'Peta rute belum tersedia.',
                                  textAlign: TextAlign.center,
                                  style: muted,
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
                Positioned(
                  top: top + MooverSpace.sm,
                  left: MooverSpace.lg,
                  child: IconButton.filled(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: _detail ? 'Tutup detail' : 'Kembali ke Beranda',
                    style: IconButton.styleFrom(
                      backgroundColor: MooverColors.surface,
                      foregroundColor: MooverColors.text,
                      side: const BorderSide(color: MooverColors.hairline),
                    ),
                    icon: const Icon(LucideIcons.arrowLeft),
                  ),
                ),
                if (points != null)
                  Positioned(
                    top: top + MooverSpace.sm,
                    right: MooverSpace.lg,
                    child: IconButton.filled(
                      onPressed: focusMap,
                      tooltip: 'Fokus ke rute saat ini',
                      style: IconButton.styleFrom(
                        backgroundColor: MooverColors.surface,
                        foregroundColor: MooverColors.primary,
                        side: const BorderSide(color: MooverColors.hairline),
                      ),
                      icon: const Icon(LucideIcons.locateFixed),
                    ),
                  ),
                AnimatedBuilder(
                  animation: _slide,
                  builder: (context, _) => Stack(
                    children: [
                      // Ringkas tetap di bawah detail sampai detail penuh.
                      if (_slide.value < 1)
                        Align(
                          alignment: Alignment.bottomCenter,
                          // Teks besar: ringkas dibatasi setinggi detail,
                          // isinya di-scroll.
                          child: ConstrainedBox(
                            key: const ValueKey('compact'),
                            constraints: BoxConstraints(
                              maxHeight: detailHeight,
                            ),
                            child: _sheet(_compactPanel(context, currentStop)),
                          ),
                        ),
                      if (_slide.value > 0)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionalTranslation(
                            translation: Offset(
                              0,
                              1 - Curves.easeOutCubic.transform(_slide.value),
                            ),
                            child: SizedBox(
                              key: const ValueKey('detail'),
                              height: detailHeight,
                              child: _sheet(
                                _detailPanel(context, trip, stops, currentStop),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _sheet(Widget content) => DecoratedBox(
    decoration: const BoxDecoration(
      color: MooverColors.background,
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(MooverRadius.lg),
      ),
      boxShadow: [BoxShadow(color: Color(0x1F0B1730), blurRadius: 24)],
    ),
    child: SafeArea(top: false, child: content),
  );

  /// Tujuan + Akhiri trip, di isi detail (pemilik project 2026-11-24).
  Widget _actions(List<TripStop> stops) => Padding(
    padding: const EdgeInsets.symmetric(vertical: MooverSpace.xs),
    child: Row(
      spacing: 10, // V2.1
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _addStop(context, stops),
            style: OutlinedButton.styleFrom(
              foregroundColor: MooverColors.primary,
            ),
            icon: const Icon(LucideIcons.mapPinPlus),
            label: const Text('Tujuan'),
          ),
        ),
        Expanded(
          flex: 2, // V2.1: 1fr 1.4fr
          child: FilledButton.icon(
            onPressed: () => _end(context),
            icon: const Icon(LucideIcons.flag),
            label: const Text('Akhiri trip'),
          ),
        ),
      ],
    ),
  );

  /// Ringkas: status + Lihat detail, tujuan saat ini (+ Tiba, estimasi).
  Widget _compactPanel(BuildContext context, Widget currentStop) =>
      SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          MooverSpace.screen,
          MooverSpace.sm,
          MooverSpace.screen,
          MooverSpace.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MooverSpace.sm,
          children: [
            spread(
              StatusBadge(label: onTrip.$1, tone: onTrip.$2),
              TextButton.icon(
                onPressed: () => _setDetail(true),
                icon: const Icon(LucideIcons.chevronUp),
                label: const Text('Lihat detail'),
              ),
            ),
            const _LocationBanner(),
            currentStop,
          ],
        ),
      );

  /// Detail: judul + tutup tetap di atas, isi di-scroll.
  Widget _detailPanel(
    BuildContext context,
    Trip trip,
    List<TripStop> stops,
    Widget currentStop,
  ) => ListView(
    // Judul ikut di-scroll: teks 200% di 320dp tetap muat.
    padding: const EdgeInsets.fromLTRB(
      MooverSpace.screen,
      MooverSpace.sm,
      MooverSpace.screen,
      MooverSpace.lg,
    ),
    children: [
      Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                'Detail perjalanan',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          IconButton(
            onPressed: () => _setDetail(false),
            tooltip: 'Tutup detail',
            icon: const Icon(LucideIcons.chevronDown),
          ),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MooverSpace.md,
        children: [
          _panelHeader(context),
          currentStop,
          _actions(stops),
          _TripInfo(active, road: _road),
          if (stops.length > 1) _Stops(stops),
          if (_Passengers.has(trip)) _Passengers(trip),
          _ReportCard(trip),
        ],
      ),
    ],
  );

  Widget _panelHeader(BuildContext context) => spread(
    StatusBadge(label: onTrip.$1, tone: onTrip.$2),
    Text(
      'Mulai ${formatHm(active.startedAt)} WIB',
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: MooverColors.textMuted,
        fontWeight: FontWeight.w600,
        fontFeatures: tabularFigures,
      ),
    ),
  );

  /// S09: pilih titik (mulai dari tujuan terakhir), tambahkan di akhir.
  Future<void> _addStop(BuildContext context, List<TripStop> stops) async {
    final picked = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          title: 'Tambah tujuan',
          initial: stops.last.point ?? tripPoints[active.trip.number]?.$1,
        ),
      ),
    );
    if (picked == null || !context.mounted) return;
    // Alamat opsional (2026-10-14). Batal = tujuan tidak ditambahkan.
    var address = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tambah tujuan'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: MooverSpace.md,
            children: [
              Text(picked.name),
              // Gaya isian Login (MooverField, 2026-11-24).
              MooverField(
                label: 'Alamat lengkap (opsional)',
                child: TextField(
                  autofocus: true,
                  maxLength:
                      200, // disetujui pemilik project 2026-10-14 (sementara).
                  maxLines: null,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (v) => address = v,
                  decoration: const InputDecoration(
                    hintText: 'Nama jalan, nomor, gedung',
                    prefixIcon: Icon(LucideIcons.house),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Tambahkan'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setTripStops(active.trip, [
      ...stopsOf(active.trip),
      (
        name: picked.name,
        address: address.trim().isEmpty ? null : address.trim(),
        point: picked.point,
        arrivedAt: null,
      ),
    ]);
  }

  /// D8: sheet konfirmasi End Trip (V2.1), lalu S10 (KAK §6.1).
  Future<void> _end(BuildContext context) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: MooverColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _EndSheet(active),
    );
    if (ok != true || !context.mounted) return;
    arriveAt(active.trip, stopsOf(active.trip).length - 1);
    setTripStatus(active.trip, waitingFeedback, (
      start: '${formatHm(active.startedAt)} WIB',
      arrival: '${formatHm(DateTime.now())} WIB',
      rating: null,
      comment: null,
      reason: null,
    ));
    activeTrip.value = null;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => QrFeedbackScreen(trip: active.trip),
      ),
    );
  }
}

/// Daftar tujuan berurutan (KAK §5.1.5) dengan alamat dan jam tiba.
class _Stops extends StatelessWidget {
  const _Stops(this.stops);

  final List<TripStop> stops;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(color: MooverColors.textMuted);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(MooverSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MooverSpace.md,
          children: [
            Semantics(
              header: true,
              child: Text('Daftar tujuan', style: textTheme.titleSmall),
            ),
            for (final (i, s) in stops.indexed)
              MergeSemantics(
                child: Row(
                  spacing: MooverSpace.md,
                  children: [
                    // Ikon dekoratif: status dibaca dari teks.
                    Icon(
                      s.arrivedAt == null
                          ? LucideIcons.mapPin
                          : LucideIcons.circleCheck,
                      size: 20,
                      color: s.arrivedAt == null
                          ? MooverColors.textMuted
                          : StatusTone.ok.foreground,
                    ),
                    // Jam tiba di bawah nama: muat di teks 200%.
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${i + 1}. ${s.name}',
                            style: textTheme.bodyMedium,
                          ),
                          if (s.address case final address?)
                            Text(address, style: muted),
                          if (s.arrivedAt case final at?)
                            Text(
                              'Tiba ${formatHm(at)}',
                              style: muted?.copyWith(
                                fontFeatures: tabularFigures,
                              ),
                            ),
                        ],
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

class _EndSheet extends StatefulWidget {
  const _EndSheet(this.active);

  final ActiveTrip active;

  @override
  State<_EndSheet> createState() => _EndSheetState();
}

class _EndSheetState extends State<_EndSheet> {
  // V2.1: centang penumpang turun; wajib/tidaknya Perlu konfirmasi.
  bool _dropped = false;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final trip = widget.active.trip;
    Widget row(String label, String value) => _infoRow(context, label, value);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        MooverSpace.screen,
        0,
        MooverSpace.screen,
        MooverSpace.xl + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MooverSpace.md,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Akhiri trip ini?',
              style: textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            'Pastikan semua penumpang sudah diantar.',
            style: textTheme.bodyMedium?.copyWith(
              color: MooverColors.textMuted,
            ),
          ),
          row('Trip', trip.number),
          row(
            'Mulai → sekarang',
            '${formatHm(widget.active.startedAt)} → '
                '${formatHm(DateTime.now())}',
          ),
          if (trip.passengers case final passengers?)
            row('Penumpang', passengers),
          CheckboxListTile(
            value: _dropped,
            onChanged: (v) => setState(() => _dropped = v!),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text('Semua penumpang sudah turun'),
          ),
          Row(
            spacing: 10, // V2.1
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context, false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: MooverColors.text,
                  ),
                  child: const Text('Belum'),
                ),
              ),
              Expanded(
                child: FilledButton(
                  onPressed: _dropped
                      ? () => Navigator.pop(context, true)
                      : null,
                  child: const Text('Akhiri'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// S10 QR Feedback (KAK §5.1.7), tanpa "berhasil" (D10).
/// ponytail: isi QR = nomor trip (2026-11-02); link feedback, kecerahan,
/// buka ulang Perlu konfirmasi (Q-B5, Q-T3).
class QrFeedbackScreen extends StatelessWidget {
  const QrFeedbackScreen({super.key, required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium?.copyWith(color: MooverColors.textMuted);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(MooverSpace.screen),
          children: [
            Semantics(
              header: true,
              child: Text(
                'Feedback penumpang',
                textAlign: TextAlign.center,
                style: textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: MooverSpace.sm),
            Text(
              'Minta penumpang memindai QR ini untuk mengisi feedback trip.',
              textAlign: TextAlign.center,
              style: muted,
            ),
            const SizedBox(height: MooverSpace.xl),
            Center(
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  color: MooverColors.surface,
                  borderRadius: BorderRadius.circular(MooverRadius.card),
                  border: Border.all(color: MooverColors.hairline),
                ),
                padding: const EdgeInsets.all(MooverSpace.md),
                // Modul text di surface 18,9:1 (QR butuh kontras tinggi).
                child: QrImageView(
                  data: trip.number,
                  padding: EdgeInsets.zero,
                  backgroundColor: MooverColors.surface,
                  semanticsLabel: 'QR feedback trip ${trip.number}',
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: MooverColors.text,
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: MooverColors.text,
                  ),
                ),
              ),
            ),
            const SizedBox(height: MooverSpace.lg),
            Text(
              trip.number,
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(
                fontFeatures: tabularFigures,
              ),
            ),
            const SizedBox(height: MooverSpace.sm),
            Center(
              child: StatusBadge(
                label: waitingFeedback.$1,
                tone: waitingFeedback.$2,
              ),
            ),
            const SizedBox(height: MooverSpace.lg),
            Text(
              'Trip diakhiri di simulasi (belum dikirim ke server). QR '
              'berisi nomor trip saja.',
              textAlign: TextAlign.center,
              style: muted,
            ),
          ],
        ),
      ),
      bottomNavigationBar: _ActionBar(
        children: [
          Expanded(
            child: FilledButton(
              // S10 → S03: kembali ke Main Menu (route pertama).
              onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
              child: const Text('Selesai'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Info perjalanan panel S08 (2026-11-24); kendaraan mock (Q-B8).
class _TripInfo extends StatelessWidget {
  const _TripInfo(this.active, {required this.road});

  final ActiveTrip active;
  final RoadRoute? road;

  @override
  Widget build(BuildContext context) {
    final elapsed = DateTime.now().difference(active.startedAt);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(MooverSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MooverSpace.sm,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Info perjalanan',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (road case final road?)
              _infoRow(context, 'Total rute', switch (routeSummary(road)) {
                (final time, final distance) => '± $time · $distance',
              })
            else
              _infoRow(context, 'Total rute', 'Belum tersedia'),
            _infoRow(context, 'Nomor trip', active.trip.number),
            _infoRow(
              context,
              'Durasi',
              elapsed.isNegative ? '–' : formatDuration(elapsed),
            ),
            _infoRow(context, 'Kendaraan', switch (appData.myVehicle) {
              final v? => '${v.model} · ${v.plate}',
              null => '–',
            }),
          ],
        ),
      ),
    );
  }
}

/// Kartu Lapor kendala; status "belum dikirim" (D10, tanpa server).
class _ReportCard extends StatelessWidget {
  const _ReportCard(this.trip);

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(color: MooverColors.textMuted);
    final reports = tripReports.value[trip.number] ?? const <TripReport>[];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(MooverSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MooverSpace.md,
          children: [
            Semantics(
              header: true,
              child: Text('Kendala perjalanan', style: textTheme.titleSmall),
            ),
            Text(
              'Laporkan ke admin bila ada masalah selama perjalanan.',
              style: muted,
            ),
            for (final r in reports)
              MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      '${r.category} · ${formatHm(r.at)}',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: tabularFigures,
                      ),
                    ),
                    Text(r.note, style: textTheme.bodySmall),
                    if (r.reassign)
                      Text(
                        'Minta driver pengganti',
                        style: textTheme.bodySmall?.copyWith(
                          color: StatusTone.err.foreground,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    Text(
                      'Tercatat di simulasi (belum dikirim ke server).',
                      style: muted,
                    ),
                  ],
                ),
              ),
            OutlinedButton.icon(
              onPressed: () => _report(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: StatusTone.err.foreground,
                side: BorderSide(color: StatusTone.err.foreground),
              ),
              icon: const Icon(LucideIcons.triangleAlert),
              label: const Text('Lapor kendala ke admin'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _report(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final report = await showModalBottomSheet<TripReport>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: MooverColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => const _ReportSheet(),
    );
    if (report == null) return;
    addTripReport(trip, report);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            report.reassign
                ? 'Laporan dan permintaan driver pengganti tercatat di '
                      'simulasi (belum dikirim ke server). Lanjutkan sampai '
                      'admin memutuskan.'
                : 'Laporan tercatat di simulasi (belum dikirim ke server).',
          ),
        ),
      );
  }
}

/// Sheet Lapor kendala; Kirim nonaktif sampai kategori + keluhan diisi.
class _ReportSheet extends StatefulWidget {
  const _ReportSheet();

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  String? _category;
  String _note = '';
  bool _reassign = false;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final ready = _category != null && _note.trim().isNotEmpty;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        MooverSpace.screen,
        0,
        MooverSpace.screen,
        MooverSpace.xl +
            MediaQuery.paddingOf(context).bottom +
            MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MooverSpace.md,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Lapor kendala',
              style: textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            'Laporan diteruskan ke admin. Jika darurat, hubungi juga '
            'support atau layanan darurat.',
            style: textTheme.bodyMedium?.copyWith(
              color: MooverColors.textMuted,
            ),
          ),
          RadioGroup<String>(
            groupValue: _category,
            onChanged: (c) => setState(() => _category = c),
            child: Column(
              children: [
                for (final c in appData.reportCategoryList)
                  RadioListTile<String>(
                    value: c,
                    title: Text(c),
                    contentPadding: EdgeInsets.zero,
                  ),
              ],
            ),
          ),
          MooverField(
            label: 'Keluhan',
            child: TextField(
              maxLength: 500, // usulan, Perlu konfirmasi
              maxLines: null,
              minLines: 3,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (v) => setState(() => _note = v),
              decoration: const InputDecoration(
                hintText: 'Ceritakan masalahnya',
                prefixIcon: Icon(LucideIcons.messageSquareText),
              ),
            ),
          ),
          CheckboxListTile(
            value: _reassign,
            onChanged: (v) => setState(() => _reassign = v!),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text('Urgent: minta driver pengganti'),
            subtitle: const Text(
              'Admin yang memutuskan. Trip tetap berjalan sampai ada '
              'keputusan.',
            ),
          ),
          Row(
            spacing: 10, // V2.1
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: MooverColors.text,
                  ),
                  child: const Text('Batal'),
                ),
              ),
              Expanded(
                child: FilledButton(
                  onPressed: ready
                      ? () => Navigator.pop(context, (
                          category: _category!,
                          note: _note.trim(),
                          reassign: _reassign,
                          at: DateTime.now(),
                        ))
                      : null,
                  child: const Text('Kirim laporan'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Lokasi tidak dibagikan: trip tetap berjalan (pemilik project 2026-12-04,
/// Q-T4). Teks warn di latar warn ≥4,5:1 (D6). Saat dibagikan: tidak tampil
/// (notifikasi tetap Android sudah menandainya).
class _LocationBanner extends StatelessWidget {
  const _LocationBanner();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: tripTracker.state,
    builder: (context, state, _) {
      final (message, fix) = switch (state) {
        TrackingState.denied => ('Lokasi tidak dibagikan ke admin.', 'Izinkan'),
        TrackingState.serviceOff => (
          'GPS mati, lokasi tidak dibagikan.',
          'Nyalakan',
        ),
        _ => (null, null),
      };
      if (message == null) return const SizedBox.shrink();
      const tone = StatusTone.warn;
      // Satu baris ringkas: panel tidak menutup peta (2026-12-04).
      return Container(
        padding: const EdgeInsetsDirectional.only(start: MooverSpace.md),
        decoration: BoxDecoration(
          color: tone.background,
          borderRadius: BorderRadius.circular(MooverRadius.md),
        ),
        child: Row(
          spacing: MooverSpace.sm,
          children: [
            ExcludeSemantics(
              child: Icon(
                LucideIcons.mapPinOff,
                size: 20,
                color: tone.foreground,
              ),
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: tone.foreground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: () async {
                state == TrackingState.denied
                    ? await openLocationAppSettings()
                    : await openLocationServiceSettings();
                await tripTracker.retry();
              },
              style: TextButton.styleFrom(foregroundColor: tone.foreground),
              child: Text(fix!),
            ),
          ],
        ),
      );
    },
  );
}

/// Posisi driver di peta S08 (pemilik project 2026-12-04): mobil tampak
/// atas ([DriverCar]) yang meluncur ke titik GPS
/// baru dan berputar mengikuti arah, bukan melompat. Reduced motion: lompat.
/// Dekoratif (peta di-ExcludeSemantics).
class DriverMarkerLayer extends StatefulWidget {
  const DriverMarkerLayer(this.position, {super.key});

  final TripPosition? position;

  /// Sedikit lebih lama dari [TripTracker.readEvery] (3 dtk): gerak tidak
  /// berhenti sebelum titik berikutnya tiba.
  static const glide = Duration(milliseconds: 3200);

  @override
  State<DriverMarkerLayer> createState() => _DriverMarkerLayerState();
}

class _DriverMarkerLayerState extends State<DriverMarkerLayer>
    with SingleTickerProviderStateMixin {
  late final _move = AnimationController(
    vsync: this,
    duration: DriverMarkerLayer.glide,
  );
  LatLng? _from, _to;
  double _fromHeading = 0, _toHeading = 0;

  @override
  void initState() {
    super.initState();
    _jumpTo(widget.position);
  }

  @override
  void didUpdateWidget(DriverMarkerLayer old) {
    super.didUpdateWidget(old);
    final p = widget.position;
    if (p == old.position) return;
    if (p == null || _to == null || MediaQuery.disableAnimationsOf(context)) {
      _jumpTo(p);
      return;
    }
    // Mulai dari posisi yang sedang tampil, bukan titik lama: tanpa sentak.
    _from = _current;
    _fromHeading = _currentHeading;
    _to = LatLng(p.lat, p.lng);
    _toHeading = _nearestTurn(_fromHeading, p.heading ?? _fromHeading);
    _move.forward(from: 0);
  }

  void _jumpTo(TripPosition? p) {
    _move.value = 1;
    _to = p == null ? null : LatLng(p.lat, p.lng);
    _from = _to;
    _toHeading = _fromHeading = p?.heading ?? _toHeading;
  }

  double get _t => Curves.easeInOut.transform(_move.value);

  LatLng get _current => LatLng(
    _from!.latitude + (_to!.latitude - _from!.latitude) * _t,
    _from!.longitude + (_to!.longitude - _from!.longitude) * _t,
  );

  double get _currentHeading => _fromHeading + (_toHeading - _fromHeading) * _t;

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_to == null) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _move,
      builder: (context, _) => MarkerLayer(
        markers: [
          Marker(
            point: _current,
            width: 44,
            height: 44,
            child: Transform.rotate(
              angle: _currentHeading * pi / 180,
              child: const Center(child: DriverCar()),
            ),
          ),
        ],
      ),
    );
  }
}

/// Belokan terpendek: 350° → 10° berputar 20°, bukan 340°.
@visibleForTesting
double nearestTurn(double from, double to) => _nearestTurn(from, to);

double _nearestTurn(double from, double to) {
  final delta = ((to - from) % 360 + 540) % 360 - 180;
  return from + delta;
}

/// Mobil tampak atas, moncong ke atas: diputar = belok natural (pemilik
/// project 2026-12-04, digambar tanpa aset). Bodi primary + tepi putih
/// (non-teks ≥3:1 di tile terang/gelap), kaca sky, lampu cyan, bayangan.
@visibleForTesting
class DriverCar extends StatelessWidget {
  const DriverCar({super.key});

  @override
  Widget build(BuildContext context) =>
      const CustomPaint(size: Size(26, 44), painter: CarPainter());
}

@visibleForTesting
class CarPainter extends CustomPainter {
  const CarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    RRect r(double l, double t, double rw, double rh, double radius) =>
        RRect.fromRectAndRadius(
          Rect.fromLTWH(l * w, t * h, rw * w, rh * h),
          Radius.circular(radius * w),
        );
    final body = r(0.08, 0.04, 0.84, 0.92, 0.38);
    canvas
      // Bayangan jatuh agar terbaca di atas peta.
      ..drawRRect(
        body.shift(const Offset(0, 2)),
        Paint()
          ..color = MooverColors.text.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      )
      // Roda (sedikit menonjol di sisi).
      ..drawRRect(r(0, 0.18, 1, 0.14, 0.12), Paint()..color = MooverColors.text)
      ..drawRRect(r(0, 0.68, 1, 0.14, 0.12), Paint()..color = MooverColors.text)
      // Bodi + tepi putih.
      ..drawRRect(body, Paint()..color = MooverColors.primary)
      ..drawRRect(
        body,
        Paint()
          ..color = MooverColors.surface
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      )
      // Kaca depan, atap, kaca belakang.
      ..drawRRect(
        r(0.2, 0.2, 0.6, 0.16, 0.12),
        Paint()..color = MooverColors.sky,
      )
      ..drawRRect(
        r(0.24, 0.4, 0.52, 0.22, 0.1),
        Paint()..color = MooverColors.navy,
      )
      ..drawRRect(
        r(0.22, 0.66, 0.56, 0.1, 0.1),
        Paint()..color = MooverColors.sky,
      );
    // Lampu depan (arah maju).
    final light = Paint()..color = MooverColors.cyan;
    canvas
      ..drawCircle(Offset(0.27 * w, 0.08 * h), 0.08 * w, light)
      ..drawCircle(Offset(0.73 * w, 0.08 * h), 0.08 * w, light);
  }

  @override
  bool shouldRepaint(CarPainter oldDelegate) => false;
}
