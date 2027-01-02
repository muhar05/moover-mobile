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
import '../onboarding/onboarding_screen.dart';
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

class MainMenuScreen extends StatefulWidget {
  const MainMenuScreen({super.key});

  @override
  State<MainMenuScreen> createState() => _MainMenuScreenState();
}

/// Muat ulang data server (buka app, kembali ke app, tarik layar).
Future<void> refreshServerData() async {
  if (session.driver == null) return;
  await Future.wait([
    appData.load(),
    loadAttendance(),
    loadServerTrips(),
    reimburseStore.load(),
  ]);
}

/// Bersihkan data akun lalu ke Login. Tanpa animasi: layar lama tanpa sesi
/// berisi data contoh dan tidak boleh sempat terlihat.
void leaveToLogin(NavigatorState nav, {String? message}) {
  clearRouteCache();
  pickedUp.value = const {};
  clearServerTrips();
  clockIn.value = clockOut.value = null;
  serverTimeLogs.value = null;
  serverComplete.clear();
  appData.clear();
  reimburseStore.clear();
  unawaited(deleteAllReceiptPhotos());
  nav.pushAndRemoveUntil(
    PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      pageBuilder: (_, _, _) => LoginScreen(message: message),
    ),
    (_) => false,
  );
}

class _MainMenuScreenState extends State<MainMenuScreen>
    with WidgetsBindingObserver {
  DateTime _loadedAt = DateTime.now();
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

  void _select(int i) => setState(() => _index = i);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (reimburseStore.items == null) reimburseStore.load();
    tripStore.load();
    if (session.driver != null) {
      appData.load();
      loadAttendance();
      loadServerTrips();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showOnboardingOnce(context);
      });
    }
    activeTrip.addListener(_track);
    _track();
    _session.addListener(_onSession);
    _connection.addListener(_onConnection);
  }

  final _session = session;
  final _connection = connection;

  void _onConnection() {
    if (!_connection.online) return;
    _loadedAt = DateTime.now();
    refreshServerData();
  }

  void _onSession() {
    if (!mounted || !_session.ended) return;
    _session.removeListener(_onSession);
    leaveToLogin(Navigator.of(context), message: Session.endedError.message);
  }

  /// Jadwal baru dari admin muncul tanpa menutup app. Maks. sekali per
  /// menit agar pindah app sebentar tidak memanggil server terus.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (DateTime.now().difference(_loadedAt) < const Duration(minutes: 1)) {
      return;
    }
    _loadedAt = DateTime.now();
    refreshServerData();
  }

  void _track() => switch (activeTrip.value) {
    final active? => tripTracker.start(active.trip.number),
    null => tripTracker.stop(),
  };

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.removeListener(_onSession);
    _connection.removeListener(_onConnection);
    activeTrip.removeListener(_track);
    tripTracker.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _index,
        children: [
          for (final (i, tab) in <Widget>[
            const _HomeTab(),
            const _TripTab(),
            const _ReimburseTab(),
            ListenableBuilder(listenable: appData, builder: _account),
          ].indexed)
            TickerMode(enabled: i == _index, child: tab),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListenableBuilder(
            listenable: activeTrip,
            builder: (context, _) => switch (activeTrip.value) {
              final active? => _ActiveTripBanner(active.trip),
              null => const SizedBox.shrink(),
            },
          ),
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

void _notYet(BuildContext context, String what) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text('$what belum tersedia.')));

TextStyle? _titleStyle(BuildContext context) =>
    Theme.of(context).textTheme.headlineMedium
        ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.56);

double _topInset(BuildContext context) =>
    MediaQuery.paddingOf(context).top + MooverSpace.screen;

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
  Widget build(BuildContext context) =>
      RefreshIndicator(onRefresh: refreshServerData, child: _list(context));

  Widget _list(BuildContext context) => ListView(
    // Tarik-untuk-refresh juga saat isi lebih pendek dari layar.
    physics: const AlwaysScrollableScrollPhysics(),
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
              spacing: 6,
              children: [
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
        padding: const EdgeInsets.fromLTRB(
          MooverSpace.screen,
          22,
          MooverSpace.screen,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 28,
          children: children,
        ),
      ),
    ],
  );
}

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
              spacing: 18,
              children: [...children, ?overlap],
            ),
          ),
        ],
      ),
    );
  }
}

class _NoTrips extends StatelessWidget {
  const _NoTrips(this.load, {required this.empty, required this.failed});

  final bool? load;
  final String empty;
  final String failed;

  @override
  Widget build(BuildContext context) => switch (load) {
    _ when !tripsOnServer => EmptyView(message: empty),
    true => EmptyView(message: empty),
    false => ErrorView(message: failed, onRetry: refreshServerData),
    null => Semantics(
      label: 'Memuat trip',
      child: const SkeletonBox(height: 88),
    ),
  };
}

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
