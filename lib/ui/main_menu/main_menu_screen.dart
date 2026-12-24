import 'dart:async';
import 'dart:math' show pi;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../attendance/attendance_api.dart';
import '../attendance/attendance_screen.dart';
import '../core/themes/theme.dart';
import '../core/widgets/spread.dart';
import '../core/widgets/widgets.dart';
import '../faq/faq_screen.dart';
import '../login/login_screen.dart';
import '../login/app_data.dart';
import '../login/session.dart';
import '../profile/profile_screen.dart';
import '../reimburse/reimburse_detail_screen.dart';
import '../reimburse/reimburse_store.dart';
import '../support/support_screen.dart';
import '../time_log/time_log_screen.dart';
import '../trip/new_trip_screen.dart';
import '../trip/trip_detail_screen.dart';
import '../trip/trip_store.dart';
import '../trip/trip_tracker.dart';
import '../vehicle/vehicle_screen.dart';
import 'mock_data.dart';

part 'account_tab.dart';
part 'home_tab.dart';
part 'reimburse_tab.dart';
part 'trip_tab.dart';

/// Main Menu 4 tab (§5.2, UD1 Usulan aktif). Data MOCK/DEMO. Gaya V2.1
/// (pemilik project 2026-10-10).
class MainMenuScreen extends StatefulWidget {
  const MainMenuScreen({super.key});

  @override
  State<MainMenuScreen> createState() => _MainMenuScreenState();
}

class _MainMenuScreenState extends State<MainMenuScreen> {
  // Lucide (2026-10-11) tanpa varian berisi: terpilih = garis tebal + pill.
  static const _tabs = <MooverNavItem>[
    (
      label: 'Beranda',
      icon: LucideIcons.house,
      selectedIcon: LucideIcons.house500,
    ),
    (label: 'Trip', icon: LucideIcons.car, selectedIcon: LucideIcons.car500),
    (
      label: 'Reimburse',
      icon: LucideIcons.receiptText,
      selectedIcon: LucideIcons.receiptText500,
    ),
    (label: 'Akun', icon: LucideIcons.user, selectedIcon: LucideIcons.user500),
  ];

  int _index = 0;

  // Pindah tab langsung, tanpa animasi (pemilik project 2026-12-03;
  // fade-through 2026-11-29 dihapus). Data dari API: skeleton (D10).
  void _select(int i) => setState(() => _index = i);

  @override
  void initState() {
    super.initState();
    if (reimburseStore.items == null) reimburseStore.load();
    tripStore.load(); // sekali; memulihkan trip tambahan dan status
    // Profil, kendaraan, referensi, bantuan dari API (2026-12-17). Tanpa
    // sesi (tes/demo): nilai demo.
    // Absensi + trip dari server (2026-12-24).
    if (session.driver != null) {
      appData.load();
      loadAttendance();
      loadServerTrips();
    }
    // Lokasi mengikuti trip berjalan: Start, End, dan pulih dari SQLite.
    activeTrip.addListener(_track);
    _track();
  }

  void _track() => switch (activeTrip.value) {
    final active? => tripTracker.start(active.trip.number),
    null => tripTracker.stop(),
  };

  @override
  void dispose() {
    activeTrip.removeListener(_track);
    tripTracker.stop(); // logout
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Tanpa SafeArea: header navy sampai status bar. extendBody: isi tab
      // terlihat di balik navigasi mengambang, bukan latar polos (pemilik
      // project 2026-11-29); _TabPage menambah jarak bawah setinggi nav.
      extendBody: true,
      body: IndexedStack(
        index: _index,
        children: [
          for (final (i, tab) in <Widget>[
            const _HomeTab(),
            const _TripTab(),
            const _ReimburseTab(),
            // Akun ikut data API (kendaraan, kontak, FAQ).
            ListenableBuilder(listenable: appData, builder: _account),
          ].indexed)
            // Tab tersembunyi tidak beranimasi (maskot, skeleton): hemat
            // baterai.
            TickerMode(enabled: i == _index, child: tab),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // UD1 (Usulan aktif): banner trip berjalan, semua tab.
          ListenableBuilder(
            listenable: activeTrip,
            builder: (context, _) => switch (activeTrip.value) {
              final active? => _ActiveTripBanner(active.trip),
              null => const SizedBox.shrink(),
            },
          ),
          // Clock-in/out di tengah navigasi (pemilik project 2026-11-29),
          // alur sama dengan tombol di Kartu Agenda. Nonaktif setelah
          // clock-out (sekali sehari, mengikuti Beranda).
          ListenableBuilder(
            listenable: Listenable.merge([clockIn, clockOut]),
            builder: (context, _) {
              final out = clockIn.value != null;
              final done = clockOut.value != null;
              return MooverBottomNavigation(
                items: _tabs,
                selectedIndex: _index,
                onSelected: _select,
                action: (
                  label: out ? 'Clock-out' : 'Clock-in',
                  icon: out ? LucideIcons.logOut : LucideIcons.scanFace,
                  onPressed: done ? null : () => _punch(context, out: out),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// Bukan const: instance baru tiap data API berubah agar Akun dibangun ulang.
// ignore: prefer_const_constructors
Widget _account(BuildContext context, Widget? _) => _AccountTab();

/// Banner trip berjalan (UD1) ke S08. Putih 14,9:1, sky 9,54:1.
class _ActiveTripBanner extends StatelessWidget {
  const _ActiveTripBanner(this.trip);

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: MooverColors.navy,
      child: InkWell(
        onTap: () => openTrip(context, trip),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: MooverSpace.screen,
            vertical: MooverSpace.md,
          ),
          child: Row(
            spacing: MooverSpace.md,
            children: [
              const Icon(LucideIcons.carFront, color: MooverColors.cyan),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Trip berjalan · Lanjutkan',
                      style: textTheme.titleSmall?.copyWith(
                        color: MooverColors.surface,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Ke ${tripDestination(trip)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: MooverColors.sky,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(LucideIcons.chevronRight, color: MooverColors.surface),
            ],
          ),
        ),
      ),
    );
  }
}

/// Menu yang belum ada (Q-B8 Perlu konfirmasi): bukan navigasi palsu.
void _notYet(BuildContext context, String what) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text('$what belum tersedia.')));

TextStyle? _titleStyle(BuildContext context) =>
    Theme.of(context).textTheme.headlineMedium
        ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.56);

/// Jarak atas konten di bawah status bar (V2.1: 52 ≈ status bar + 20).
double _topInset(BuildContext context) =>
    MediaQuery.paddingOf(context).top + MooverSpace.screen;

/// Kerangka tab: judul + [subtitle]/[header], lalu konten. Banner "Data
/// contoh" (D10) dihapus (pemilik project 2026-10-10).
class _TabPage extends StatelessWidget {
  const _TabPage({
    this.title,
    this.subtitle,
    this.header,
    required this.children,
  });

  final String? title;
  final String? subtitle;
  final Widget? header;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    // paddingOf.bottom = tinggi navigasi (extendBody): isi terakhir bisa
    // digulir ke atas navigasi.
    padding: EdgeInsets.only(
      bottom: MooverSpace.xl + MediaQuery.paddingOf(context).bottom,
    ),
    children: [
      header ??
          Padding(
            padding: EdgeInsets.fromLTRB(
              MooverSpace.screen,
              _topInset(context),
              MooverSpace.screen,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6, // V2.1 (tab Trip)
              children: [
                // container: subjudul tidak ikut dibaca sebagai judul.
                Semantics(
                  container: true,
                  header: true,
                  child: Text(title!, style: _titleStyle(context)),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: MooverColors.textMuted),
                  ),
              ],
            ),
          ),
      Padding(
        // 22: jarak header–konten V2.1.
        padding: const EdgeInsets.fromLTRB(
          MooverSpace.screen,
          22,
          MooverSpace.screen,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          // 28: jarak antarbagian, sengaja di antara xl dan xxl.
          spacing: 28,
          children: children,
        ),
      ),
    ],
  );
}

/// Header navy V2.1; [overlap] menumpang di tepi bawahnya.
class _NavyHeader extends StatelessWidget {
  const _NavyHeader({
    required this.children,
    required this.markTop,
    this.overlap,
  });

  final List<Widget> children;
  final double markTop;
  final Widget? overlap;

  static const overlapExtent = 52.0;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Stack(
        children: [
          Positioned.fill(
            bottom: overlap == null ? 0 : overlapExtent,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: MooverColors.navy,
                borderRadius: overlap == null
                    ? const BorderRadius.vertical(bottom: Radius.circular(32))
                    : null,
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: -70,
                    top: markTop,
                    width: 260,
                    child: const MooverMark(opacity: 0.10),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              MooverSpace.screen,
              _topInset(context),
              MooverSpace.screen,
              overlap == null ? MooverSpace.screen : 0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 18, // V2.1: jarak isi header
              children: [...children, ?overlap],
            ),
          ),
        ],
      ),
    );
  }
}

/// Judul bagian + kartu-kartu (trip, reimburse) ditumpuk dengan jarak.
class _Section extends StatelessWidget {
  const _Section({required this.title, this.trailing, required this.children});

  final String title;
  final String? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: MooverSpace.md,
    children: [
      MooverSectionHeader(title, trailing: trailing),
      ...children,
    ],
  );
}

class _TripItem extends StatelessWidget {
  const _TripItem(
    this.trip, {
    this.next = false,
    this.history = false,
    this.onTap,
  });

  final Trip trip;
  final bool next;
  final bool history;
  final VoidCallback? onTap;

  @override
  // Hari ini = tujuan saja (alamat di S07, 2026-11-29); [history] = rute.
  Widget build(BuildContext context) {
    final (status, tone) = statusOf(trip);
    return MooverTripItem(
      time: trip.time,
      origin: history ? tripOrigin(trip) : null,
      destination: tripDestination(trip),
      status: status,
      tone: tone,
      passengers: trip.passengers,
      next: next,
      onTap: onTap,
    );
  }
}

/// Kartu reimburse → S16.
class _ReimburseItem extends StatelessWidget {
  const _ReimburseItem(this.item);

  final Reimbursement item;

  @override
  Widget build(BuildContext context) => MooverReimburseItem(
    number: item.number,
    category: item.draft.categoryLabel,
    icon: categoryIcon(item.draft.categoryLabel),
    amount: formatRupiah(item.draft.amount),
    date: shortDate(item.draft.date),
    status: item.status.label,
    tone: item.status.tone,
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReimburseDetailScreen(id: item.id),
      ),
    ),
  );
}
