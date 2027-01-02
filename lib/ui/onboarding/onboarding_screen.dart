import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/themes/theme.dart';
import '../core/widgets/widgets.dart';
import '../login/session.dart';
import '../main_menu/mock_data.dart' show driverName;
import '../trip/trip_tracker.dart' show openLocationAppSettings;

SessionStore onboardingStore = secureStore('moover_onboarding');

/// Tampil sekali setelah login pertama; ditutup dengan cara apa pun = sudah
/// dilihat. Bisa dibuka lagi dari Akun.
Future<void> showOnboardingOnce(BuildContext context) async {
  try {
    if (await onboardingStore.read() != null || !context.mounted) return;
    await openOnboarding(context);
    await onboardingStore.write('1');
  } on Object catch (e) {
    debugPrint('Status panduan tidak tersimpan: ${e.runtimeType}');
  }
}

Future<void> openOnboarding(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => const OnboardingScreen(),
  ),
);

typedef _Page = ({
  MascotMood mood,
  String title,
  List<(IconData, String)> steps,
});

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _index = 0;

  late final _pages = <_Page>[
    (
      mood: MascotMood.happy,
      title: 'Halo, ${driverName()}!',
      steps: const [
        (LucideIcons.house, 'Beranda: ringkasan dan jadwal hari ini'),
        (LucideIcons.car, 'Trip: riwayat dan trip tambahan'),
        (LucideIcons.receiptText, 'Reimburse: ajukan biaya perjalanan'),
        (LucideIcons.user, 'Akun: kendaraan, Time Log, dan bantuan'),
      ],
    ),
    (
      mood: MascotMood.success,
      title: 'Clock-in dulu',
      steps: const [
        (LucideIcons.scanFace, 'Ketuk ikon wajah di tengah navigasi bawah'),
        (LucideIcons.camera, 'Ambil selfie, lalu kirim'),
        (LucideIcons.car, 'Trip baru bisa dimulai setelah clock-in'),
        (LucideIcons.logOut, 'Clock-out di tombol yang sama saat pulang'),
      ],
    ),
    (
      mood: MascotMood.loading,
      title: 'Menjalankan trip',
      steps: const [
        (LucideIcons.play, 'Mulai trip saat berangkat menjemput'),
        (LucideIcons.userCheck, 'Penumpang dijemput saat sudah naik'),
        (LucideIcons.flag, 'Akhiri trip saat sampai di tujuan terakhir'),
        (LucideIcons.qrCode, 'Tunjukkan QR feedback ke penumpang'),
      ],
    ),
    (
      mood: MascotMood.alert,
      title: 'Aktifkan izin ini',
      steps: const [
        (LucideIcons.mapPin, 'Lokasi: saat aplikasi digunakan, presisi'),
        (LucideIcons.bell, 'Notifikasi: aktif'),
        (
          LucideIcons.batteryCharging,
          'Baterai: tanpa batasan, agar lokasi tetap terkirim saat layar mati',
        ),
      ],
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_index == _pages.length - 1) {
      Navigator.of(context).pop();
    } else if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(_index + 1);
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = _index == _pages.length - 1;
    return Scaffold(
      backgroundColor: MooverColors.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Visibility(
                visible: !last,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Lewati'),
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (i) => setState(() => _index = i),
                children: [
                  for (final (i, p) in _pages.indexed)
                    _PageBody(p, settings: i == _pages.length - 1),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(MooverSpace.screen),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: MooverSpace.lg,
                children: [
                  Semantics(
                    label: 'Halaman ${_index + 1} dari ${_pages.length}',
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: MooverSpace.sm,
                      children: [
                        for (var i = 0; i < _pages.length; i++)
                          Container(
                            width: i == _index ? 24 : 8,
                            height: 8,
                            decoration: ShapeDecoration(
                              shape: const StadiumBorder(),
                              color: i == _index
                                  ? MooverColors.primary
                                  : MooverColors.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: _next,
                    child: Text(last ? 'Mulai pakai Moover' : 'Lanjut'),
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

class _PageBody extends StatelessWidget {
  const _PageBody(this.page, {required this.settings});

  final _Page page;
  final bool settings;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: MooverSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MooverSpace.lg,
        children: [
          Center(child: MooverMascot(mood: page.mood, size: 180)),
          Semantics(
            header: true,
            child: Text(
              page.title,
              textAlign: TextAlign.center,
              style: textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          for (final (icon, text) in page.steps)
            Row(
              spacing: MooverSpace.md,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: MooverColors.blueTint,
                    borderRadius: BorderRadius.circular(MooverRadius.sm),
                  ),
                  child: Icon(icon, size: 20, color: MooverColors.primary),
                ),
                Expanded(child: Text(text, style: textTheme.bodyMedium)),
              ],
            ),
          if (settings)
            OutlinedButton.icon(
              onPressed: openLocationAppSettings,
              icon: const Icon(LucideIcons.settings),
              label: const Text('Buka pengaturan aplikasi'),
            ),
        ],
      ),
    );
  }
}
