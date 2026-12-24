import 'dart:async';
import 'dart:math' show cos, pi, sin;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path, pi;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/themes/theme.dart';
import '../core/widgets/spread.dart';
import '../core/widgets/widgets.dart';
import '../login/app_data.dart';
import '../login/session.dart';
import '../main_menu/main_menu_screen.dart' show formatDate;
import '../main_menu/mock_data.dart';
import '../support/support_screen.dart' show openExternal;
import '../time_log/time_log_screen.dart' show formatDuration, formatHm;
import 'trip_store.dart';
import 'trip_tracker.dart';

part 'active_trip_screen.dart';
part 'location_picker_screen.dart';
part 'trip_history_screen.dart';

/// Buka trip: berjalan → S08, Terjadwal → S07, selain itu S13.
void openTrip(BuildContext context, Trip trip) {
  final active = activeTrip.value;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => active != null && active.trip.number == trip.number
          ? ActiveTripScreen(active: active)
          : statusOf(trip).$1 == 'Terjadwal'
          ? TripDetailScreen(trip: trip)
          : TripSummaryScreen(trip: trip),
    ),
  );
}

/// Kirim aksi trip ke server; ditolak/offline = pesan server di SnackBar,
/// layar tidak berubah (D10). true = diterima.
Future<bool> _send(
  BuildContext context,
  Future<Object?> Function() call,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await call();
    return true;
  } on ApiException catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(e.message)));
    return false;
  }
}

/// Alasan batal V2.1; daftar + wajib Perlu konfirmasi (Q-B3, K9).
/// ponytail: "Alasan lain" tanpa isian; tambah TextField saat Q-B3.
const cancelReasons = [
  'Penumpang membatalkan',
  'Jadwal berubah',
  'Kendaraan bermasalah',
  'Alasan lain',
];

/// S07 Detail Daily Task (KAK §5.1.4). Start/Cancel disimulasikan (pemilik
/// project 2026-10-13); Start tanpa clock-in Perlu konfirmasi (Q-B2).
/// ponytail: lalu lintas V2.1 belum ada (Q-T6).
class TripDetailScreen extends StatelessWidget {
  const TripDetailScreen({super.key, required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([tripStatus, activeTrip]),
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final (status, tone) = statusOf(trip);
    final muted = textTheme.bodySmall?.copyWith(color: MooverColors.textMuted);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Detail trip',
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
            StatusBadge(label: status, tone: tone),
            Text(
              trip.number,
              style: muted?.copyWith(fontFeatures: tabularFigures),
            ),
          ),
          const SizedBox(height: MooverSpace.md),
          if (routeOf(trip) case final points?) ...[
            RouteMap(
              points,
              key: ValueKey(Object.hashAll(points)),
              height: 180,
            ),
            const SizedBox(height: MooverSpace.md),
          ],
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18), // V2.1
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14, // V2.1
                children: [
                  spread(
                    MergeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: MooverSpace.xs,
                        children: [
                          Text('Waktu jemput', style: muted),
                          Text(
                            trip.time,
                            style: textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontFeatures: tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      trip.date,
                      style: muted?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const Divider(height: 1),
                  MooverRouteTimeline(
                    origin: tripOrigin(trip),
                    destination: tripDestination(trip),
                  ),
                  if (trip.address case final address?)
                    Text(address, style: muted?.copyWith(height: 1.45)),
                ],
              ),
            ),
          ),
          if (_Passengers.has(trip)) ...[
            const SizedBox(height: MooverSpace.md),
            _Passengers(trip),
          ],
        ],
      ),
      bottomNavigationBar: _actions(context, status),
    );
  }

  Widget? _actions(BuildContext context, String status) {
    final active = activeTrip.value;
    if (active?.trip.number == trip.number) {
      return _ActionBar(
        children: [
          Expanded(
            child: FilledButton(
              onPressed: () => openTrip(context, trip),
              child: const Text('Lanjutkan trip'),
            ),
          ),
        ],
      );
    }
    if (status != 'Terjadwal') return null;
    final busy = active != null;
    return _ActionBar(
      note: busy
          ? 'Akhiri trip yang sedang berjalan sebelum memulai trip ini.'
          : null,
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => _cancel(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: StatusTone.err.foreground, // 6,54:1
              side: BorderSide(color: StatusTone.err.foreground, width: 1.5),
            ),
            child: const Text('Batalkan'),
          ),
        ),
        Expanded(
          flex: 3, // V2.1: 1fr 1.6fr
          child: FilledButton.icon(
            // Satu trip berjalan dalam satu waktu: Perlu konfirmasi (Q-B2).
            onPressed: busy ? null : () => _start(context),
            icon: const Icon(LucideIcons.play),
            label: const Text('Mulai trip'),
          ),
        ),
      ],
    );
  }

  /// D8: konfirmasi sebelum Start Trip.
  Future<void> _start(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mulai trip?'),
        content: Text(
          'Trip ke ${tripDestination(trip)} pukul ${trip.time} akan '
          'berstatus Dalam Perjalanan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Mulai'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final ActiveTrip active;
    if (tripsOnServer) {
      // Server: wajib clock-in, satu trip berjalan (409/403 → pesan).
      if (!await _send(context, () => tripAction(trip, 'start'))) return;
      if (!context.mounted || activeTrip.value == null) return;
      active = activeTrip.value!;
    } else {
      active = (trip: trip, startedAt: DateTime.now());
      activeTrip.value = active;
      setTripStatus(trip, onTrip);
    }
    // Back dari S08 kembali ke Beranda, bukan ke S07 (UD1).
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => ActiveTripScreen(active: active)),
    );
  }

  /// D8: sheet alasan = konfirmasi Cancel Trip (V2.1).
  Future<void> _cancel(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: MooverColors.surface,
      shape: const RoundedRectangleBorder(
        // V2.1: 28, sama dengan sheet Keluar.
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => const _CancelSheet(),
    );
    if (reason == null || !context.mounted) return;
    if (tripsOnServer) {
      final ok = await _send(
        context,
        () => tripAction(trip, 'cancel', {'reason': reason}),
      );
      if (!ok || !context.mounted) return;
      Navigator.of(context).pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Trip dibatalkan.')));
      return;
    }
    setTripStatus(trip, canceled, (
      start: null,
      arrival: null,
      rating: null,
      comment: null,
      reason: reason,
    ));
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Trip dibatalkan di simulasi (belum dikirim ke server).',
          ),
        ),
      );
  }
}

class _CancelSheet extends StatefulWidget {
  const _CancelSheet();

  @override
  State<_CancelSheet> createState() => _CancelSheetState();
}

class _CancelSheetState extends State<_CancelSheet> {
  String? _reason;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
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
              'Batalkan trip ini?',
              style: textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            'Pilih alasan pembatalan.',
            style: textTheme.bodyMedium?.copyWith(
              color: MooverColors.textMuted,
            ),
          ),
          RadioGroup<String>(
            groupValue: _reason,
            onChanged: (r) => setState(() => _reason = r),
            child: Column(
              children: [
                for (final r in appData.cancelReasonList)
                  RadioListTile<String>(
                    value: r,
                    title: Text(r),
                    contentPadding: EdgeInsets.zero,
                  ),
              ],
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
                  child: const Text('Kembali'),
                ),
              ),
              Expanded(
                // Putih di err 6,54:1. Nonaktif sampai alasan dipilih.
                child: FilledButton(
                  onPressed: _reason == null
                      ? null
                      : () => Navigator.pop(context, _reason),
                  style: FilledButton.styleFrom(
                    backgroundColor: StatusTone.err.foreground,
                    foregroundColor: MooverColors.surface,
                  ),
                  child: const Text('Batalkan trip'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Penumpang (KAK §5.1.4–5.1.5): jumlah lalu nama + divisi.
class _Passengers extends StatelessWidget {
  const _Passengers(this.trip);

  final Trip trip;

  static bool has(Trip t) =>
      tripPassengers.containsKey(t.number) || t.passengers != null;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final list = tripPassengers[trip.number];
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: MooverSpace.lg,
          vertical: 14, // V2.1
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MooverSpace.md,
          children: [
            Row(
              spacing: MooverSpace.md,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: MooverColors.blueTint,
                    borderRadius: BorderRadius.circular(14), // V2.1
                  ),
                  child: const Icon(
                    LucideIcons.users,
                    color: MooverColors.primary,
                  ),
                ),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      list == null
                          ? trip.passengers!
                          : '${list.length} penumpang',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            for (final p in list ?? const <Passenger>[])
              // Sejajar dengan teks jumlah (ikon 44 + jarak 12).
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 56),
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        p.division,
                        style: textTheme.bodySmall?.copyWith(
                          color: MooverColors.textMuted,
                        ),
                      ),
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

/// Titik rute: jemput lalu tujuan (S09); null = tanpa titik peta.
List<LatLng>? routeOf(Trip t) => switch (tripPoints[t.number]) {
  (final origin, _) => [origin, for (final s in stopsOf(t)) ?s.point],
  null => null,
};

/// Peta rute (OSM, KAK §9.2), dekoratif bagi pembaca layar. Rute jalan dari
/// [fetchRoute] (2026-10-14), offline = garis lurus. [fullScreen] S08
/// (pemilik project 2026-11-24). ponytail: tanpa GPS (Q-T4/Q-T5); tile OSM
/// publik hanya demo, produksi Belum ditentukan.
class RouteMap extends StatefulWidget {
  const RouteMap(
    this.points, {
    super.key,
    required this.height,
    this.fullScreen = false,
    this.padding = const EdgeInsets.all(MooverSpace.xxl),
    this.controller,
    this.onTap,
    this.onRoute,
    this.overlay,
  }) : assert(points.length > 1);

  /// Jemput, lalu tujuan. Berubah = key baru (rute dimuat di initState).
  final List<LatLng> points;
  final double height;
  final bool fullScreen;
  final EdgeInsets padding;

  /// Kamera dari luar (S08: fokus ke rute saat ini).
  final MapController? controller;

  /// Ketuk peta (S08: fokus peta).
  final VoidCallback? onTap;

  /// Rute jalan tiba (S08: total rute di panel).
  final ValueChanged<RoadRoute>? onRoute;

  /// Layer tambahan di atas rute (S08: posisi driver).
  final Widget? overlay;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

/// Rute jalan: geometri, jarak (meter), dan durasi (detik).
typedef RoadRoute = ({List<LatLng> line, num meters, num seconds});

/// Rute jalan melewati semua titik; null = tidak ada. Tes menggantinya.
/// API Moover POST /app/geo/route (proxy OSRM di server, 2–25 titik,
/// 2026-12-17); 404/503 = null → app menggambar garis lurus. Lewat
/// [cachedRoute]: titik yang sama tidak diminta ulang.
@visibleForTesting
Future<RoadRoute?> Function(List<LatLng>) fetchRoute = (points) =>
    cachedRoute(points, _routeFromServer);

/// Cache rute di memori per urutan titik (2026-12-17): buka ulang peta trip
/// yang sama atau hitung jarak Beranda tidak meminta rute lagi. Permintaan
/// yang sedang berjalan dipakai bersama. Gagal/null tidak disimpan (dicoba
/// lagi berikutnya). ponytail: memori saja, hilang saat app ditutup; maks.
/// [_routeCacheMax] rute (yang paling lama dibuang).
@visibleForTesting
Future<RoadRoute?> cachedRoute(
  List<LatLng> points,
  Future<RoadRoute?> Function(List<LatLng>) load,
) {
  final key = points.map((p) => '${p.latitude},${p.longitude}').join(';');
  final hit = _routeCache.remove(key);
  if (hit != null) return _routeCache[key] = hit; // jadi terbaru
  final pending = load(points);
  _routeCache[key] = pending;
  if (_routeCache.length > _routeCacheMax) {
    _routeCache.remove(_routeCache.keys.first);
  }
  pending.then(
    (r) {
      if (r == null) _routeCache.remove(key);
    },
    onError: (Object _) {
      _routeCache.remove(key);
    },
  );
  return pending;
}

const _routeCacheMax = 50;
final _routeCache = <String, Future<RoadRoute?>>{};

/// Kosongkan cache rute (tes; logout agar akun lain tidak berbagi).
void clearRouteCache() => _routeCache.clear();

Future<RoadRoute?> _routeFromServer(List<LatLng> points) async {
  if (points.length < 2) return null;
  try {
    return routeFromApi(
      await session.authed(
        'POST',
        '/app/geo/route',
        json: {
          'points': [
            for (final p in points.take(25))
              {'lat': p.latitude, 'lng': p.longitude},
          ],
        },
      ),
    );
  } on ApiException catch (e) {
    if (e.status == 404 || e.status == 503) return null;
    rethrow;
  }
}

/// `MRoute` dari server; bentuk lain = null.
@visibleForTesting
RoadRoute? routeFromApi(Object? json) => switch (json) {
  {
    'line': final List<Object?> line,
    'distance_m': final num meters,
    'duration_s': final num seconds,
  } =>
    (
      line: [
        for (final c in line)
          if (c case {'lat': final num lat, 'lng': final num lng})
            LatLng(lat.toDouble(), lng.toDouble()),
      ],
      meters: meters,
      seconds: seconds,
    ),
  _ => null,
};

/// Estimasi D4: "25 mnt", "1 j 5 mnt"; jarak "850 m", "12,4 km".
@visibleForTesting
(String, String) routeSummary(RoadRoute r) {
  final minutes = (r.seconds / 60).ceil().clamp(1, 1 << 30);
  final time = minutes < 60
      ? '$minutes mnt'
      : '${minutes ~/ 60} j${minutes % 60 == 0 ? '' : ' ${minutes % 60} mnt'}';
  return (time, formatDistance(r.meters));
}

/// Jarak D4: "850 m", "12,4 km".
String formatDistance(num meters) => meters < 1000
    ? '${meters.round()} m'
    : '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';

/// Total rute jalan [trips] (meter), estimasi (pemilik project 2026-11-29);
/// null = ada rute yang gagal/offline, agar total tidak terlalu kecil.
/// ponytail: trip tanpa titik peta dilewati; jarak tempuh nyata butuh GPS
/// (Q-T4/Q-T5) atau backend.
Future<num?> roadMeters(Iterable<Trip> trips) async {
  num total = 0;
  try {
    for (final t in trips) {
      final points = routeOf(t);
      if (points == null || points.length < 2) continue;
      final road = await fetchRoute(points).timeout(const Duration(seconds: 8));
      if (road == null) return null;
      total += road.meters;
    }
  } on Object {
    return null; // offline / timeout
  }
  return total;
}

class _RouteMapState extends State<RouteMap> {
  bool _failed = false;
  RoadRoute? _road;

  @override
  void initState() {
    super.initState();
    fetchRoute(widget.points).timeout(const Duration(seconds: 8)).then(
      (road) {
        if (mounted && road != null && road.line.length > 1) {
          setState(() => _road = road);
          widget.onRoute?.call(road);
        }
      },
      onError: (_) {}, // offline / timeout: garis lurus
    );
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    final line = _road?.line ?? points;
    final full = widget.fullScreen;
    final padding = widget.padding;
    final summary = switch (_road) {
      final road? when full => routeSummary(road),
      _ => null,
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(full ? 0 : MooverRadius.card),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          children: [
            ExcludeSemantics(
              child: FlutterMap(
                // Dibuat ulang saat rute jalan tiba agar kamera memuat rute.
                key: ValueKey(_road != null),
                mapController: widget.controller,
                options: MapOptions(
                  onTap: widget.onTap == null
                      ? null
                      : (_, _) => widget.onTap!(),
                  initialCameraFit: CameraFit.coordinates(
                    coordinates: [...line, ...points],
                    padding: padding,
                    // Jemput = tujuan: luas nol, zoom tak hingga.
                    maxZoom: 18,
                  ),
                  backgroundColor: MooverColors.blueTint,
                  interactionOptions: InteractionOptions(
                    flags: full
                        ? InteractiveFlag.all & ~InteractiveFlag.rotate
                        : InteractiveFlag.none,
                  ),
                ),
                children: [
                  _osmTiles(() {
                    if (!_failed && mounted) setState(() => _failed = true);
                  }),
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: line,
                        color: MooverColors.primary,
                        strokeWidth: 4,
                      ),
                    ],
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: points.first,
                        width: 18,
                        height: 18,
                        child: const DecoratedBox(
                          decoration: ShapeDecoration(
                            color: MooverColors.surface,
                            shape: CircleBorder(
                              side: BorderSide(
                                color: MooverColors.primary,
                                width: 4,
                              ),
                            ),
                          ),
                        ),
                      ),
                      for (final (i, p) in points.indexed.skip(1))
                        Marker(
                          point: p,
                          width: 36,
                          height: 36,
                          alignment: Alignment.topCenter, // ujung pin di titik
                          child: Icon(
                            LucideIcons.mapPin,
                            size: i == points.length - 1 ? 36 : 28,
                            color: i == points.length - 1
                                ? MooverColors.navy
                                : MooverColors.primary,
                          ),
                        ),
                      // Label waktu di pin tujuan akhir; putih 14,9:1.
                      if (summary case (final time, _))
                        Marker(
                          point: points.last,
                          width: 96,
                          height: 36 + 32,
                          alignment: Alignment.topCenter,
                          child: Column(
                            children: [
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: MooverColors.navy,
                                  borderRadius: BorderRadius.circular(
                                    MooverRadius.sm,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: MooverSpace.sm,
                                    vertical: MooverSpace.xs,
                                  ),
                                  child: Text(
                                    '± $time',
                                    textScaler: TextScaler.noScaling,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: MooverColors.surface,
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: tabularFigures,
                                        ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  ?widget.overlay,
                  Padding(
                    padding: EdgeInsets.only(bottom: full ? padding.bottom : 0),
                    child: _osmAttribution(context),
                  ),
                ],
              ),
            ),
            if (_failed) _mapError(context, top: full ? padding.top : null),
          ],
        ),
      ),
    );
  }
}

/// Baris label–nilai (sheet End Trip, panel S08).
Widget _infoRow(BuildContext context, String label, String value) {
  final textTheme = Theme.of(context).textTheme;
  return MergeSemantics(
    child: spread(
      Text(
        label,
        style: textTheme.bodyMedium?.copyWith(color: MooverColors.textMuted),
      ),
      Text(
        value,
        style: textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
          fontFeatures: tabularFigures,
        ),
      ),
    ),
  );
}

/// Tile OSM publik (lihat batasan di [RouteMap]).
TileLayer _osmTiles(VoidCallback onError) => TileLayer(
  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  userAgentPackageName: 'com.siagaabdiutama.moover',
  errorTileCallback: (_, _, _) => onError(),
);

/// Atribusi wajib (ODbL OSM), lapisan teratas peta. Pemilik project
/// 2026-12-04: tampil saat peta dibuka, lalu mengecil jadi ⓘ setelah 5 detik
/// atau saat peta disentuh; ⓘ membukanya lagi. Sesuai pedoman atribusi OSMF
/// ("automatically after five seconds" / "on map interaction"; lisensi tetap
/// bisa ditemukan lewat ⓘ). Teks = tautan openstreetmap.org/copyright.
Widget _osmAttribution(BuildContext context) => const OsmAttribution();

class OsmAttribution extends StatefulWidget {
  const OsmAttribution({super.key});

  static const showFor = Duration(seconds: 5);
  static final copyright = Uri.https('www.openstreetmap.org', '/copyright');

  @override
  State<OsmAttribution> createState() => _OsmAttributionState();
}

class _OsmAttributionState extends State<OsmAttribution> {
  bool _open = true;
  Timer? _timer;
  StreamSubscription<MapEvent>? _events;

  @override
  void initState() {
    super.initState();
    _timer = Timer(OsmAttribution.showFor, _collapse);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Geser/zoom/ketuk peta menutup label lebih awal.
    _events?.cancel();
    _events = MapController.maybeOf(context)?.mapEventStream.listen((e) {
      if (e.source != MapEventSource.mapController &&
          e.source != MapEventSource.nonRotatedSizeChange &&
          e.source != MapEventSource.fitCamera) {
        _collapse();
      }
    });
  }

  void _collapse() {
    _timer?.cancel();
    if (mounted && _open) setState(() => _open = false);
  }

  void _expand() {
    setState(() => _open = true);
    _timer?.cancel();
    _timer = Timer(OsmAttribution.showFor, _collapse);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _events?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Align(
      alignment: Alignment.bottomRight,
      child: Padding(
        padding: const EdgeInsets.all(MooverSpace.xs),
        child: _open
            ? Material(
                color: MooverColors.surface.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(MooverRadius.sm),
                child: InkWell(
                  onTap: () => openExternal(OsmAttribution.copyright),
                  borderRadius: BorderRadius.circular(MooverRadius.sm),
                  child: ConstrainedBox(
                    // Target sentuh 48 dp (D9), tampilan tetap ringkas.
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: MooverSpace.sm,
                      ),
                      child: Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Text(
                          '© OpenStreetMap',
                          semanticsLabel:
                              '© OpenStreetMap, buka info hak cipta',
                          style: textTheme.labelSmall?.copyWith(
                            color: MooverColors.primary,
                            decoration: TextDecoration.underline,
                            decorationColor: MooverColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              )
            : IconButton(
                tooltip: 'Info peta © OpenStreetMap',
                onPressed: _expand,
                style: IconButton.styleFrom(
                  // 48 dp (D9); di dalam peta tidak ikut padding tema.
                  fixedSize: const Size.square(48),
                  backgroundColor: MooverColors.surface.withValues(alpha: 0.9),
                  foregroundColor: MooverColors.textMuted,
                ),
                icon: const Icon(LucideIcons.info, size: 18),
              ),
      ),
    );
  }
}

/// Catatan di atas peta saat tile gagal dimuat (di dalam Stack).
Widget _mapError(BuildContext context, {double? top}) => Positioned(
  top: top ?? MooverSpace.sm,
  left: MooverSpace.sm,
  right: MooverSpace.sm,
  child: Center(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: MooverColors.surface,
        borderRadius: BorderRadius.circular(MooverRadius.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: MooverSpace.md,
          vertical: MooverSpace.sm,
        ),
        child: Text(
          'Peta tidak dapat dimuat. Periksa koneksi internet.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ),
  ),
);

/// Action bar bawah (UD2): tombol berdampingan V2.1, [note] di atasnya.
class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.children, this.note});

  final List<Widget> children;
  final String? note;

  @override
  Widget build(BuildContext context) => DecoratedBox(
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MooverSpace.sm,
          children: [
            if (note case final note?)
              Text(
                note,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: MooverColors.textMuted),
              ),
            Row(spacing: 10, children: children), // V2.1
          ],
        ),
      ),
    ),
  );
}
