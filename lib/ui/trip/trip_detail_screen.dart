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

const cancelReasons = [
  'Penumpang membatalkan',
  'Jadwal berubah',
  'Kendaraan bermasalah',
  'Alasan lain',
];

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
          // Nomor trip tidak ditampilkan (pemilik project 2026-12-27).
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: StatusBadge(label: status, tone: tone),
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
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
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
              foregroundColor: StatusTone.err.foreground,
              side: BorderSide(color: StatusTone.err.foreground, width: 1.5),
            ),
            child: const Text('Batalkan'),
          ),
        ),
        Expanded(
          flex: 3,
          child: FilledButton.icon(
            onPressed: busy ? null : () => _start(context),
            icon: const Icon(LucideIcons.play),
            label: const Text('Mulai trip'),
          ),
        ),
      ],
    );
  }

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
      if (!await _send(context, () => tripAction(trip, 'start'))) return;
      if (!context.mounted || activeTrip.value == null) return;
      active = activeTrip.value!;
    } else {
      active = (trip: trip, startedAt: DateTime.now());
      activeTrip.value = active;
      setTripStatus(trip, onTrip);
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => ActiveTripScreen(active: active)),
    );
  }

  Future<void> _cancel(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: MooverColors.surface,
      shape: const RoundedRectangleBorder(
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
            spacing: 10,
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
          vertical: 14,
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
                    borderRadius: BorderRadius.circular(14),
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

List<LatLng>? routeOf(Trip t) => switch (tripPoints[t.number]) {
  (final origin, _) => [origin, for (final s in stopsOf(t)) ?s.point],
  null => null,
};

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
    this.onUserMove,
  }) : assert(points.length > 1);

  final List<LatLng> points;
  final double height;
  final bool fullScreen;
  final EdgeInsets padding;

  final MapController? controller;

  final VoidCallback? onTap;

  final ValueChanged<RoadRoute>? onRoute;

  final Widget? overlay;

  /// Driver menggeser/zoom peta sendiri (S08: berhenti mengikuti mobil).
  final VoidCallback? onUserMove;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

typedef RoadRoute = ({List<LatLng> line, num meters, num seconds});

@visibleForTesting
Future<RoadRoute?> Function(List<LatLng>) fetchRoute = (points) =>
    cachedRoute(points, _routeFromServer);

@visibleForTesting
Future<RoadRoute?> cachedRoute(
  List<LatLng> points,
  Future<RoadRoute?> Function(List<LatLng>) load,
) {
  final key = points.map((p) => '${p.latitude},${p.longitude}').join(';');
  final hit = _routeCache.remove(key);
  if (hit != null) return _routeCache[key] = hit;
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

@visibleForTesting
(String, String) routeSummary(RoadRoute r) {
  final minutes = (r.seconds / 60).ceil().clamp(1, 1 << 30);
  final time = minutes < 60
      ? '$minutes mnt'
      : '${minutes ~/ 60} j${minutes % 60 == 0 ? '' : ' ${minutes % 60} mnt'}';
  return (time, formatDistance(r.meters));
}

String formatDistance(num meters) => meters < 1000
    ? '${meters.round()} m'
    : '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';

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
    return null;
  }
  return total;
}

class _RouteMapState extends State<RouteMap> {
  bool _failed = false;
  RoadRoute? _road;

  @override
  void initState() {
    super.initState();
    fetchRoute(widget.points).timeout(const Duration(seconds: 8)).then((road) {
      if (mounted && road != null && road.line.length > 1) {
        setState(() => _road = road);
        widget.onRoute?.call(road);
      }
    }, onError: (_) {});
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
                key: ValueKey(_road != null),
                mapController: widget.controller,
                options: MapOptions(
                  onTap: widget.onTap == null
                      ? null
                      : (_, _) => widget.onTap!(),
                  onPositionChanged: (_, gesture) {
                    if (gesture) widget.onUserMove?.call();
                  },
                  initialCameraFit: CameraFit.coordinates(
                    coordinates: [...line, ...points],
                    padding: padding,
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
                          alignment: Alignment.topCenter,
                          child: Icon(
                            LucideIcons.mapPin,
                            size: i == points.length - 1 ? 36 : 28,
                            color: i == points.length - 1
                                ? MooverColors.navy
                                : MooverColors.primary,
                          ),
                        ),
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

TileLayer _osmTiles(VoidCallback onError) => TileLayer(
  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  userAgentPackageName: 'com.siagaabdiutama.moover',
  errorTileCallback: (_, _, _) => onError(),
);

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
            Row(spacing: 10, children: children),
          ],
        ),
      ),
    ),
  );
}
