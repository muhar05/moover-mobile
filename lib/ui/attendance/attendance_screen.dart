import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/themes/theme.dart';
import '../core/widgets/spread.dart';
import '../core/widgets/widgets.dart';
import '../main_menu/main_menu_screen.dart' show formatClock, formatDate;
import '../main_menu/mock_data.dart' show Punch, clockIn, clockOut;
import '../login/app_data.dart';
import '../login/session.dart';
import '../reimburse/reimburse_store.dart' show deleteLocalPhotos;
import 'attendance_api.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key, this.clockOut = false});

  final bool clockOut;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen>
    with WidgetsBindingObserver {
  DateTime _now = DateTime.now();
  late final Timer _timer;

  DateTime? _shotAt;

  String? _photoPath;
  String? _error;
  bool _busy = false;

  CameraController? _camera;

  final bool _server = session.driver != null;
  Future<GpsPoint?>? _point;
  String? _sendError;

  @override
  void initState() {
    super.initState();
    if (_server) _point = currentPoint();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() => _now = DateTime.now()),
    );
    _startCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer.cancel();
    _camera?.dispose();
    if (!_busy) _discardPhoto();
    super.dispose();
  }

  void _discardPhoto() {
    final path = _photoPath;
    if (_server && path != null) unawaited(deleteLocalPhotos([path]));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      _stopCamera();
    } else if (state == AppLifecycleState.resumed &&
        _shotAt == null &&
        _camera == null) {
      _startCamera();
    }
  }

  void _stopCamera() {
    final camera = _camera;
    if (camera == null) return;
    setState(() => _camera = null);
    camera.dispose();
  }

  Future<void> _startCamera() async {
    setState(() => _error = null);
    CameraController? camera;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw CameraException('no_camera', null);
      camera = CameraController(
        cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
          orElse: () => cameras.first,
        ),
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await camera.initialize();
      if (!mounted) {
        await camera.dispose();
        return;
      }
      setState(() => _camera = camera);
    } on Exception {
      await camera?.dispose();
      if (mounted) {
        setState(
          () => _error = 'Kamera tidak dapat dibuka. Izinkan akses kamera, lalu coba lagi.',
        );
      }
    }
  }

  Future<void> _takePhoto() async {
    final camera = _camera;
    if (camera == null) return _startCamera();
    if (camera.value.isTakingPicture) return;
    try {
      final photo = await camera.takePicture();
      if (!mounted) {
        await deleteLocalPhotos([photo.path]);
        return;
      }
      setState(() {
        _photoPath = photo.path;
        _shotAt = DateTime.now();
      });
      _stopCamera();
    } on Exception {
      if (mounted) {
        setState(() => _error = 'Foto gagal diambil. Coba lagi.');
      }
    }
  }

  void _retake() {
    _discardPhoto();
    setState(() {
      _photoPath = null;
      _shotAt = null;
    });
    _startCamera();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _sendError = null;
    });
    if (!_server) {
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (mounted) {
        Navigator.of(context)
            .pop<Punch>((at: DateTime.now(), photo: _photoPath, point: null));
      }
      return;
    }
    final error = await _send();
    if (!mounted) return _discardPhoto();
    if (error != null) {
      setState(() {
        _busy = false;
        _sendError = error;
      });
      return;
    }
    Navigator.of(context)
        .pop<Punch>(widget.clockOut ? clockOut.value : clockIn.value);
  }

  Future<String?> _send() async {
    final path = _photoPath;
    if (path == null) return 'Foto wajib diambil dengan kamera.';
    if (await File(path).length() > maxPhotoBytes) {
      return 'Ukuran foto lebih dari 1 MB. Ulangi foto.';
    }
    try {
      await punch(out: widget.clockOut, photoPath: path, point: await _point);
      return null;
    } on ApiException catch (e) {
      debugPrint('Absensi ditolak: ${e.status} ${e.code} ${e.requestId}');
      return e.detail;
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final shot = _shotAt;
    final kind = widget.clockOut ? 'clock-out' : 'clock-in';
    final end = appData.shiftEndMinutes;
    final early =
        widget.clockOut && end != null && _now.hour * 60 + _now.minute < end;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: MooverColors.navy,
        body: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      MooverSpace.screen,
                      MediaQuery.paddingOf(context).top + MooverSpace.screen,
                      MooverSpace.screen,
                      0,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Kembali',
                          onPressed: () => Navigator.of(context).maybePop(),
                          style: IconButton.styleFrom(
                            fixedSize: const Size.square(48),
                            backgroundColor: const Color(0x1FFFFFFF),
                            foregroundColor: MooverColors.surface,
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(MooverRadius.input),
                              ),
                            ),
                          ),
                          icon: const Icon(LucideIcons.chevronLeft),
                        ),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              widget.clockOut ? 'Clock-out' : 'Clock-in',
                              textAlign: TextAlign.center,
                              style: textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: MooverColors.surface,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox.square(dimension: 48),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 280),
                      margin: const EdgeInsets.fromLTRB(
                        MooverSpace.screen,
                        MooverSpace.lg,
                        MooverSpace.screen,
                        0,
                      ),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: const Color(0x14FFFFFF),
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: Stack(
                        children: [
                          if (shot == null && _camera != null)
                            Positioned.fill(child: _Preview(_camera!)),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(MooverSpace.lg),
                                  child: Center(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: shot == null
                                          ? _oval
                                          : _Photo(
                                              path: _photoPath,
                                              kind: kind,
                                            ),
                                    ),
                                  ),
                                ),
                              ),
                              _controls(context, shot, scrim: _camera != null),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: MooverSpace.lg),
                  _Sheet(
                    now: _now,
                    point: _server ? _point : null,
                    error: _sendError,
                    warning: early
                        ? 'Sebelum ${appData.closingTime}: '
                              'status kehadiran hari ini Tidak Lengkap.'
                        : null,
                    action: shot == null
                        ? const PrimaryButton(
                            label: 'Ambil foto untuk lanjut',
                            onPressed: null,
                          )
                        : PrimaryButton(
                            label: 'Kirim $kind',
                            onPressed: _submit,
                            busy: _busy,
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

  static const _oval = SizedBox(
    width: 140,
    height: 176,
    child: DecoratedBox(
      decoration: ShapeDecoration(
        shape: OvalBorder(side: BorderSide(color: MooverColors.cyan, width: 3)),
      ),
    ),
  );

  Widget _controls(
    BuildContext context,
    DateTime? shot, {
    required bool scrim,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final color = scrim ? _scrimColor : const Color(0x00000000);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: MooverSpace.xl,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [color.withValues(alpha: 0), color],
            ),
          ),
        ),
        ColoredBox(
          color: color,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              MooverSpace.lg,
              0,
              MooverSpace.lg,
              MooverSpace.lg,
            ),
            child: Column(
              spacing: 14,
              children: [
                if (shot == null)
                  Text(
                    'Posisikan wajah di dalam bingkai',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(
                      color: MooverColors.sky,
                    ),
                  )
                else
                  Text(
                    'Foto diambil · ${formatClock(shot)}',
                    textAlign: TextAlign.center,
                    style: textTheme.titleSmall?.copyWith(
                      color: MooverColors.surface,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                if (_error case final error?)
                  Text(
                    error,
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(
                      color: MooverColors.amber,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (shot == null) ...[
                  IconButton(
                    tooltip: 'Ambil foto',
                    onPressed: _camera == null && _error == null
                        ? null
                        : _takePhoto,
                    style: IconButton.styleFrom(
                      fixedSize: const Size.square(72),
                      padding: const EdgeInsets.all(5),
                      side: const BorderSide(
                        color: MooverColors.surface,
                        width: 4,
                      ),
                    ),
                    icon: const SizedBox.square(
                      dimension: 54,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          shape: CircleBorder(),
                          color: MooverColors.surface,
                        ),
                      ),
                    ),
                  ),
                  if (!kReleaseMode)
                    TextButton(
                      onPressed: () {
                        setState(() => _shotAt = DateTime.now());
                        _stopCamera();
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: MooverColors.sky,
                        minimumSize: const Size(48, 48),
                      ),
                      child: const Text('Simulasi tanpa kamera'),
                    ),
                ] else
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _retake,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: MooverColors.surface,
                      side: const BorderSide(color: MooverColors.sky),
                    ),
                    icon: const Icon(LucideIcons.rotateCcw),
                    label: const Text('Ulangi'),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

const _scrimColor = Color(0xD906275C);

class _Preview extends StatelessWidget {
  const _Preview(this.camera);

  final CameraController camera;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: 100,
        height: 100 * camera.value.aspectRatio,
        child: CameraPreview(camera),
      ),
    ),
  );
}

class _Photo extends StatelessWidget {
  const _Photo({required this.path, required this.kind});

  final String? path;
  final String kind;

  @override
  Widget build(BuildContext context) {
    final path = this.path;
    return Stack(
      children: [
        Container(
          width: 168,
          height: 168,
          clipBehavior: Clip.antiAlias,
          decoration: const ShapeDecoration(
            shape: CircleBorder(
              side: BorderSide(color: MooverColors.cyan, width: 4),
            ),
            color: MooverColors.blueTint,
          ),
          child: path == null
              ? const Icon(
                  LucideIcons.scanFace,
                  size: 72,
                  color: MooverColors.primary,
                  semanticLabel: 'Foto simulasi',
                )
              : Image.file(
                  File(path),
                  cacheWidth:
                      1080, // decode seukuran layar, bukan resolusi kamera
                  fit: BoxFit.cover,
                  semanticLabel: 'Foto $kind Anda',
                  errorBuilder: (_, _, _) => const Icon(
                    LucideIcons.imageOff,
                    size: 56,
                    color: MooverColors.primary,
                    semanticLabel: 'Foto tidak dapat ditampilkan',
                  ),
                ),
        ),
        Positioned(
          right: 6,
          bottom: 6,
          child: Container(
            width: 40,
            height: 40,
            decoration: ShapeDecoration(
              color: StatusTone.ok.foreground,
              shape: const CircleBorder(
                side: BorderSide(color: MooverColors.navy, width: 3),
              ),
            ),
            child: const Icon(
              LucideIcons.check,
              size: 20,
              color: MooverColors.surface,
            ),
          ),
        ),
      ],
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.now,
    this.point,
    this.warning,
    this.error,
    required this.action,
  });

  final DateTime now;

  final Future<GpsPoint?>? point;
  final String? warning;

  final String? error;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(color: MooverColors.textMuted);
    final strong = textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: MooverColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          MooverSpace.screen,
          22,
          MooverSpace.screen,
          MooverSpace.xl + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            spread(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: MooverSpace.xs,
                children: [
                  Text(formatDate(now), style: muted),
                  Text(
                    formatClock(now),
                    style: textTheme.headlineMedium?.copyWith(
                      fontSize: 32,
                      height: 1,
                      fontWeight: FontWeight.w600,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: MooverSpace.xs,
                children: [
                  Text('Jam operasional', style: muted),
                  Text(
                    appData.operatingHours,
                    style: strong?.copyWith(fontFeatures: tabularFigures),
                  ),
                ],
              ),
            ),
            if (point case final point?)
              _GpsLocation(point)
            else
              MergeSemantics(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: MooverColors.background,
                    borderRadius: BorderRadius.circular(MooverRadius.md),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: MooverSpace.md,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: MooverColors.blueTint,
                          borderRadius: BorderRadius.circular(MooverRadius.sm),
                        ),
                        child: const Icon(
                          LucideIcons.mapPin,
                          size: 20,
                          color: MooverColors.primary,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: MooverSpace.xs,
                          children: [
                            spread(
                              Text('Kantor Pusat (contoh)', style: strong),
                              const StatusBadge(
                                label: 'Lokasi simulasi',
                                tone: StatusTone.info,
                              ),
                            ),
                            Text(
                              'Jl. Contoh No. 1, Jakarta (fiktif). Belum '
                              'memakai GPS.',
                              style: muted?.copyWith(height: 1.45),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (error case final error?)
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: textTheme.bodyMedium?.copyWith(
                    color: StatusTone.err.foreground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            if (warning case final warning?)
              Text(
                warning,
                style: textTheme.bodyMedium?.copyWith(
                  color: StatusTone.warn.foreground,
                  fontWeight: FontWeight.w700,
                ),
              ),
            action,
          ],
        ),
      ),
    );
  }
}

class _GpsLocation extends StatelessWidget {
  const _GpsLocation(this.point);

  final Future<GpsPoint?> point;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(color: MooverColors.textMuted);
    return FutureBuilder(
      future: point,
      builder: (context, snap) {
        final gps = snap.data;
        final p = gps?.point;
        final (title, detail) = switch (snap.connectionState) {
          // Lokasi tiruan tetap dikirim (server yang menilai), driver
          // diberi tahu terus terang.
          ConnectionState.done when gps != null && gps.mocked => (
            'Lokasi tiruan terdeteksi',
            'Matikan aplikasi lokasi palsu. Absensi ditandai ke admin.',
          ),
          ConnectionState.done when p != null => (
            'Lokasi GPS',
            '${p.latitude.toStringAsFixed(5)}, '
                '${p.longitude.toStringAsFixed(5)}',
          ),
          ConnectionState.done => (
            'Lokasi tidak tersedia',
            'Izin lokasi ditolak atau GPS mati. Absensi tetap dikirim tanpa '
                'lokasi.',
          ),
          _ => ('Mencari lokasi…', 'Lokasi dikirim bersama foto.'),
        };
        return MergeSemantics(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: MooverColors.background,
              borderRadius: BorderRadius.circular(MooverRadius.md),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: MooverSpace.md,
              children: [
                const Icon(
                  LucideIcons.mapPin,
                  size: 20,
                  color: MooverColors.primary,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: MooverSpace.xs,
                    children: [
                      Text(
                        title,
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        detail,
                        style: muted?.copyWith(
                          height: 1.45,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
