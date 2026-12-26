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
    listenable: Listenable.merge([tripStops, tripReports, pickedUp]),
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
    final pickup = isPickedUp(trip) ? null : points?.first;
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
                onPressed: () => tripsOnServer
                    ? _send(
                        context,
                        () => tripAction(trip, 'stops/$current/arrive'),
                      )
                    : arriveAt(trip, current),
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
                            // Jalur driver → penumpang (jemput), lalu →
                            // tujuan saat ini (pemilik project 2026-12-24).
                            builder: (context, p, _) => DriverMarkerLayer(
                              p,
                              pickup: pickup,
                              destination: stops[current].point,
                            ),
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
                            child: _sheet(
                              _compactPanel(
                                context,
                                pickup == null
                                    ? currentStop
                                    : _PickupCard(trip, pickup),
                              ),
                            ),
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
                                _detailPanel(
                                  context,
                                  trip,
                                  stops,
                                  currentStop,
                                  pickup,
                                ),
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
    LatLng? pickup,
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
          if (pickup != null) _PickupCard(trip, pickup),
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
    if (ok != true || !context.mounted) return;
    if (tripsOnServer) {
      await _send(
        context,
        () => tripAction(active.trip, 'stops', {
          'name': picked.name,
          'address': address.trim().isEmpty ? null : address.trim(),
          'coords': {
            'lat': picked.point.latitude,
            'lng': picked.point.longitude,
          },
        }),
      );
      return;
    }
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
    if (tripsOnServer) {
      // Server: tujuan tersisa ikut tiba, status Menunggu Feedback.
      final ok = await _send(context, () => tripAction(active.trip, 'end'));
      if (!ok || !context.mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => QrFeedbackScreen(trip: active.trip),
        ),
      );
      return;
    }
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

/// S10 QR Feedback (KAK §5.1.7). Server: End Trip sudah diterima, maskot
/// "Berhasil" (D10, 2026-12-24); tanpa sesi: simulasi, tanpa maskot.
/// Isi QR = `feedback_qr` server (saat ini nomor trip). [reopened]: dibuka
/// ulang dari Ringkasan trip selama Menunggu Feedback (pemilik project
/// 2026-12-26, Q-B5): tanpa maskot, Tutup = kembali. ponytail: kecerahan
/// layar tidak dinaikkan (Q-T3).
class QrFeedbackScreen extends StatelessWidget {
  const QrFeedbackScreen({
    super.key,
    required this.trip,
    this.reopened = false,
  });

  final Trip trip;
  final bool reopened;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium?.copyWith(color: MooverColors.textMuted);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(MooverSpace.screen),
          children: [
            if (tripsOnServer && !reopened) ...[
              const Center(
                child: MooverMascot(mood: MascotMood.success, size: 96),
              ),
              Text(
                'Trip selesai',
                textAlign: TextAlign.center,
                style: textTheme.titleSmall?.copyWith(
                  color: StatusTone.ok.foreground, // 4,95:1 di latar
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: MooverSpace.sm),
            ],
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
                  key: ValueKey('qr:${feedbackQrOf(trip)}'), // isi QR (tes)
                  data: feedbackQrOf(trip),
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
              tripsOnServer || reopened
                  ? 'QR bisa ditampilkan lagi dari Ringkasan trip selama '
                        'belum ada feedback.'
                  : 'Trip diakhiri di simulasi (belum dikirim ke server). QR '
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
              // S10 → S03: kembali ke Main Menu (route pertama); dibuka ulang
              // = kembali ke Ringkasan trip.
              onPressed: () => reopened
                  ? Navigator.of(context).pop()
                  : Navigator.of(context).popUntil((r) => r.isFirst),
              child: Text(reopened ? 'Tutup' : 'Selesai'),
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
                      tripsOnServer
                          ? 'Terkirim ke admin.'
                          : 'Tercatat di simulasi (belum dikirim ke server).',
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
    if (report == null || !context.mounted) return;
    if (tripsOnServer) {
      // Admin dapat notifikasi; pengganti hanya permintaan (server).
      final ok = await _send(context, () => reportToServer(trip, report));
      if (!ok) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              report.reassign
                  ? 'Laporan dan permintaan driver pengganti terkirim ke '
                        'admin. Lanjutkan sampai admin memutuskan.'
                  : 'Laporan terkirim ke admin.',
            ),
          ),
        );
      return;
    }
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

/// Fase menuju penjemputan (pemilik project 2026-12-24): estimasi tiba di
/// titik jemput dari GPS + rute jalan, peringatan bila melewati jam jemput,
/// dan tombol "Penumpang dijemput" (lokal, mengikuti pola backend; tidak
/// hadir = lapor kendala).
class _PickupCard extends StatefulWidget {
  const _PickupCard(this.trip, this.pickup);

  final Trip trip;
  final LatLng pickup;

  @override
  State<_PickupCard> createState() => _PickupCardState();
}

class _PickupCardState extends State<_PickupCard> {
  /// Estimasi rute terakhir dan posisi saat diminta.
  RoadRoute? _road;
  LatLng? _askedFrom;

  @override
  void initState() {
    super.initState();
    tripTracker.position.addListener(_update);
    _update();
  }

  @override
  void dispose() {
    tripTracker.position.removeListener(_update);
    super.dispose();
  }

  /// Minta estimasi ulang setelah bergeser jauh (hemat request).
  void _update() {
    final p = tripTracker.position.value;
    if (p == null) return;
    final from = LatLng(p.lat, p.lng);
    if (_askedFrom case final asked?
        when _distance(asked, from) < DriverMarkerLayer.rerouteAfterM) {
      return;
    }
    _askedFrom = from;
    fetchRoute([from, widget.pickup]).timeout(const Duration(seconds: 8)).then(
      (r) {
        if (mounted && r != null) setState(() => _road = r);
      },
      onError: (_) {}, // offline: tanpa estimasi
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(color: MooverColors.textMuted);
    final road = _road;
    final late = road == null
        ? null
        : pickupLateness(widget.trip.time, DateTime.now(), road.seconds);
    return Card(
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
                  Text(
                    'Menuju penjemputan',
                    style: textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: StatusTone.live.foreground,
                    ),
                  ),
                  Text(
                    tripOrigin(widget.trip),
                    style: textTheme.titleSmall?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    switch (road) {
                      null when tripTracker.position.value == null =>
                        'Jam jemput ${widget.trip.time} · menunggu lokasi',
                      null => 'Jam jemput ${widget.trip.time}',
                      final r => switch (routeSummary(r)) {
                        (final time, final distance) =>
                          'Jam jemput ${widget.trip.time} · '
                              '± $time · $distance',
                      },
                    },
                    style: muted?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                ],
              ),
            ),
            // Terlambat: teks + warna (D7), warn di latar warn ≥4,5:1.
            if (late != null && late > 0)
              Semantics(
                liveRegion: true,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: StatusTone.warn.background,
                    borderRadius: BorderRadius.circular(MooverRadius.sm),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(MooverSpace.md),
                    child: Row(
                      spacing: MooverSpace.sm,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          LucideIcons.clockAlert,
                          size: 18,
                          color: StatusTone.warn.foreground,
                        ),
                        Expanded(
                          child: Text(
                            'Perkiraan terlambat ± $late mnt. Kabari '
                            'penumpang atau laporkan kendala.',
                            style: textTheme.bodySmall?.copyWith(
                              color: StatusTone.warn.foreground,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            FilledButton.icon(
              onPressed: () => markPickedUp(widget.trip),
              icon: const Icon(LucideIcons.userCheck),
              label: const Text('Penumpang dijemput'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Menit terlambat tiba di titik jemput: (sekarang + perjalanan) − jam jemput
/// "09.30 WIB" hari ini; ≤0 = tepat waktu; null = jam tidak terbaca.
@visibleForTesting
int? pickupLateness(String time, DateTime now, num travelSeconds) {
  final m = RegExp(r'^(\d{1,2})\.(\d{2})').firstMatch(time);
  if (m == null) return null;
  final due = DateTime(
    now.year,
    now.month,
    now.day,
    int.parse(m[1]!),
    int.parse(m[2]!),
  );
  final eta = now.add(Duration(seconds: travelSeconds.round()));
  return (eta.difference(due).inSeconds / 60).ceil();
}

/// Posisi driver di peta S08 (pemilik project 2026-12-04): mobil tampak
/// atas ([DriverCar]) yang meluncur ke titik GPS
/// baru dan berputar mengikuti arah, bukan melompat. Reduced motion: lompat.
/// Dekoratif (peta di-ExcludeSemantics).
class DriverMarkerLayer extends StatefulWidget {
  const DriverMarkerLayer(
    this.position, {
    super.key,
    this.pickup,
    this.destination,
  });

  final TripPosition? position;

  /// Titik jemput; null = penumpang sudah dijemput ([isPickedUp]).
  final LatLng? pickup;

  /// Tujuan saat ini; jalur ke sini setelah penumpang dijemput.
  final LatLng? destination;

  /// Rute jalan diminta ulang setelah driver bergeser sejauh ini; di
  /// antaranya garis dipangkas dari posisi driver (hemat request).
  static const rerouteAfterM = 200.0;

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

  /// Rute jalan terakhir: dari [_routeFrom] ke [_routeTo].
  List<LatLng>? _road;
  LatLng? _routeFrom, _routeTo;

  @override
  void initState() {
    super.initState();
    _jumpTo(widget.position);
    _reroute();
  }

  /// Tujuan jalur: titik jemput sampai "Penumpang dijemput", lalu tujuan.
  LatLng? get _target => widget.pickup ?? widget.destination;

  void _reroute() {
    final from = _to, to = _target;
    if (from == null || to == null) return;
    if (to == _routeTo &&
        _routeFrom != null &&
        _distance(from, _routeFrom!) < DriverMarkerLayer.rerouteAfterM) {
      return;
    }
    if (to != _routeTo) _road = null; // rute lama ke target lain
    _routeFrom = from;
    _routeTo = to;
    fetchRoute([from, to]).timeout(const Duration(seconds: 8)).then(
      (r) {
        if (mounted && _routeTo == to && r != null && r.line.length > 1) {
          setState(() => _road = r.line);
        }
      },
      onError: (_) {}, // offline / timeout: garis lurus
    );
  }

  /// Garis dari posisi tampil: rute jalan dipangkas mulai titik terdekat;
  /// belum ada rute = garis lurus.
  List<LatLng> _line(LatLng car, LatLng target) {
    final road = _road;
    if (road == null || _routeTo != target) return [car, target];
    var nearest = 0;
    for (var i = 1; i < road.length; i++) {
      if (_distance(car, road[i]) < _distance(car, road[nearest])) {
        nearest = i;
      }
    }
    return [car, ...road.skip(nearest + 1)];
  }

  @override
  void didUpdateWidget(DriverMarkerLayer old) {
    super.didUpdateWidget(old);
    final p = widget.position;
    if (p == old.position &&
        widget.pickup == old.pickup &&
        widget.destination == old.destination) {
      return;
    }
    if (p == null || _to == null || MediaQuery.disableAnimationsOf(context)) {
      _jumpTo(p);
      _reroute();
      return;
    }
    // Mulai dari posisi yang sedang tampil, bukan titik lama: tanpa sentak.
    _from = _current;
    _fromHeading = _currentHeading;
    _to = LatLng(p.lat, p.lng);
    _toHeading = _nearestTurn(_fromHeading, p.heading ?? _fromHeading);
    _move.forward(from: 0);
    _reroute();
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
      builder: (context, _) {
        final length = carLength(MapCamera.of(context).zoom);
        final car = _current, target = _target;
        return Stack(
          children: [
            if (target != null)
              // Putus-putus navy + tepi putih: beda dari rute trip (garis
              // primary penuh), terbaca di tile terang.
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: _line(car, target),
                    color: MooverColors.navy,
                    strokeWidth: 4,
                    borderColor: MooverColors.surface,
                    borderStrokeWidth: 1.5,
                    pattern: StrokePattern.dashed(segments: const [10, 7]),
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                Marker(
                  point: car,
                  width: length,
                  height: length,
                  child: Transform.rotate(
                    angle: _currentHeading * pi / 180,
                    child: Center(child: DriverCar(length: length)),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Panjang mobil (dp) menurut zoom peta (pemilik project 2026-12-24): dua
/// ukuran tetap. Zoom masuk (≥16) = 56 dp; zoom keluar (≤15) = 40 dp, lebih
/// kecil agar tidak menutupi peta luas. Di antaranya (satu tingkat zoom)
/// berpindah halus, tanpa lompatan.
@visibleForTesting
double carLength(double zoom) => (40 + (zoom - 15) * 16).clamp(40, 56);

double _distance(LatLng a, LatLng b) =>
    const Distance().as(LengthUnit.Meter, a, b);

/// Belokan terpendek: 350° → 10° berputar 20°, bukan 340°.
@visibleForTesting
double nearestTurn(double from, double to) => _nearestTurn(from, to);

double _nearestTurn(double from, double to) {
  final delta = ((to - from) % 360 + 540) % 360 - 180;
  return from + delta;
}

/// Mobil sedan tampak atas, moncong ke atas: diputar = belok natural
/// (pemilik project 2026-12-04; versi detail 2026-12-24, digambar dengan kode
/// tanpa aset). Bodi gradient primary + tepi putih (non-teks ≥3:1 di tile
/// terang/gelap), kaca gelap berkilap, spion, lampu depan putih, lampu
/// belakang merah, bayangan. [length] = panjang mobil di layar (dp).
@visibleForTesting
class DriverCar extends StatelessWidget {
  const DriverCar({super.key, this.length = 44});

  final double length;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(length * CarPainter.w / CarPainter.h, length),
    painter: const CarPainter(),
  );
}

@visibleForTesting
class CarPainter extends CustomPainter {
  const CarPainter();

  /// Kotak desain (lebar × panjang, ± proporsi sedan + spion).
  static const w = 100.0, h = 220.0;

  // Kaca: ink → biru gelap (bukan token: ilustrasi, seperti mascot.dart).
  static const _glassDark = MooverColors.text;
  static const _glassLight = Color(0xFF2B4A7A);

  /// Siluet sedan: kanan ke bawah, lalu kiri (cermin) ke atas.
  static Path _body() => Path()
    ..moveTo(50, 5)
    ..cubicTo(72, 5, 86, 10, 88, 28)
    ..cubicTo(91, 60, 89, 90, 88, 110)
    ..cubicTo(87, 140, 91, 170, 89, 195)
    ..cubicTo(88, 210, 72, 215, 50, 215)
    ..cubicTo(28, 215, 12, 210, 11, 195)
    ..cubicTo(9, 170, 13, 140, 12, 110)
    ..cubicTo(11, 90, 9, 60, 12, 28)
    ..cubicTo(14, 10, 28, 5, 50, 5)
    ..close();

  /// Kotak kiri + cerminannya di kanan.
  static Iterable<Rect> _pair(Rect left) => [
    left,
    Rect.fromLTRB(w - left.right, left.top, w - left.left, left.bottom),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height / h;
    canvas
      ..save()
      ..scale(s);
    final body = _body();
    final px = 1 / s; // 1 dp dalam satuan desain

    // Bayangan jatuh agar terbaca di atas peta.
    canvas.drawPath(
      body.shift(Offset(0, 2.5 * px)),
      Paint()
        ..color = MooverColors.text.withValues(alpha: 0.4)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 * px),
    );
    // Ban (sedikit menonjol dari bodi).
    final tire = Paint()..color = MooverColors.text;
    for (final y in [38.0, 150.0]) {
      for (final r in _pair(Rect.fromLTWH(5, y, 14, 34))) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(5)),
          tire,
        );
      }
    }
    // Bodi: gradient melintang = kesan membulat.
    canvas
      ..drawPath(
        body,
        Paint()
          ..shader = const LinearGradient(
            colors: [
              MooverColors.navy,
              MooverColors.primary,
              MooverColors.blue500,
              MooverColors.primary,
              MooverColors.navy,
            ],
            stops: [0, 0.2, 0.5, 0.8, 1],
          ).createShader(const Rect.fromLTWH(0, 0, w, h)),
      )
      ..save()
      ..clipPath(body);

    // Garis kap mesin dan bagasi.
    final crease = Paint()
      ..color = MooverColors.surface.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas
      ..drawPath(
        Path()
          ..moveTo(32, 18)
          ..quadraticBezierTo(30, 42, 34, 64)
          ..moveTo(68, 18)
          ..quadraticBezierTo(70, 42, 66, 64),
        crease,
      )
      ..drawPath(
        Path()
          ..moveTo(30, 178)
          ..quadraticBezierTo(50, 184, 70, 178),
        crease,
      );

    // Kaca: depan, samping, belakang.
    final glass = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_glassLight, _glassDark],
      ).createShader(const Rect.fromLTWH(0, 60, w, 120));
    final windshield = Path()
      ..moveTo(24, 70)
      ..quadraticBezierTo(50, 60, 76, 70)
      ..lineTo(81, 96)
      ..quadraticBezierTo(50, 90, 19, 96)
      ..close();
    final rear = Path()
      ..moveTo(19, 152)
      ..quadraticBezierTo(50, 158, 81, 152)
      ..lineTo(76, 174)
      ..quadraticBezierTo(50, 182, 24, 174)
      ..close();
    canvas
      ..drawPath(windshield, glass)
      ..drawPath(rear, glass);
    for (final r in _pair(const Rect.fromLTRB(12.5, 76, 18, 168))) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(3)),
        glass,
      );
    }
    // Kilap diagonal di kaca depan.
    canvas
      ..save()
      ..clipPath(windshield)
      ..drawPath(
        Path()
          ..moveTo(30, 96)
          ..lineTo(46, 60)
          ..lineTo(56, 60)
          ..lineTo(40, 96)
          ..close(),
        Paint()..color = MooverColors.surface.withValues(alpha: 0.22),
      )
      ..restore();

    // Atap: sedikit lebih terang + kilap.
    final roof = RRect.fromRectAndRadius(
      const Rect.fromLTRB(20, 96, 80, 152),
      const Radius.circular(10),
    );
    canvas
      ..drawRRect(
        roof,
        Paint()
          ..shader = const LinearGradient(
            colors: [
              MooverColors.primary,
              MooverColors.blue500,
              MooverColors.primary,
            ],
          ).createShader(roof.outerRect),
      )
      ..drawRRect(
        roof.deflate(5),
        Paint()
          ..color = MooverColors.surface.withValues(alpha: 0.12)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );

    // Garis pintu (depan/belakang).
    final seam = Paint()
      ..color = MooverColors.navy.withValues(alpha: 0.7)
      ..strokeWidth = 1.4;
    for (final y in [70.0, 122.0, 170.0]) {
      canvas
        ..drawLine(Offset(10, y), Offset(18, y), seam)
        ..drawLine(Offset(w - 10, y), Offset(w - 18, y), seam);
    }

    // Lampu depan (putih, arah maju) dan belakang (merah).
    for (final r in _pair(const Rect.fromLTWH(17, 8, 18, 8))) {
      canvas
        ..drawOval(r, Paint()..color = MooverColors.surface)
        ..drawOval(r.deflate(2.2), Paint()..color = MooverColors.cyanTint);
    }
    for (final r in _pair(const Rect.fromLTWH(17, 205, 18, 7))) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(3)),
        Paint()..color = StatusTone.err.foreground,
      );
    }
    canvas.restore(); // klip bodi

    // Tepi putih: ±2 dp di layar, berapa pun ukuran mobil.
    canvas.drawPath(
      body,
      Paint()
        ..color = MooverColors.surface
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * px,
    );
    // Spion di luar bodi.
    for (final r in _pair(const Rect.fromLTWH(2, 72, 11, 7))) {
      final mirror = RRect.fromRectAndRadius(r, const Radius.circular(3.5));
      canvas
        ..drawRRect(mirror, Paint()..color = MooverColors.primary)
        ..drawRRect(
          mirror,
          Paint()
            ..color = MooverColors.surface
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2 * px,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(CarPainter oldDelegate) => false;
}
