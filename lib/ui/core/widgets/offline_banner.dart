import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../themes/theme.dart';

class Connection extends ChangeNotifier with WidgetsBindingObserver {
  Connection({
    Stream<List<ConnectivityResult>> Function()? changes,
    Future<List<ConnectivityResult>> Function()? check,
  }) : _changes = changes ?? (() => Connectivity().onConnectivityChanged),
       _check = check ?? Connectivity().checkConnectivity;

  final Stream<List<ConnectivityResult>> Function() _changes;
  final Future<List<ConnectivityResult>> Function() _check;
  StreamSubscription<List<ConnectivityResult>>? _sub;
  bool _online = true;

  bool get online => _online;

  void start() {
    if (_sub != null) return;
    _sub = _changes().listen(_set);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    try {
      _set(await _check());
    } on Object {
      // plugin tidak tersedia: anggap online, request yang menentukan
    }
  }

  void _set(List<ConnectivityResult> r) {
    final online = r.any((c) => c != ConnectivityResult.none);
    if (online == _online) return;
    _online = online;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

Connection connection = Connection();

class MooverOfflineBanner extends StatefulWidget {
  const MooverOfflineBanner({super.key, required this.child});

  final Widget child;

  static const background = Color(0xFF3B4556);
  static const offlineText = 'Tidak ada koneksi internet';
  static const onlineText = 'Koneksi internet tersambung kembali';

  static void Function(BuildContext context, String message) announce =
      (context, message) => SemanticsService.sendAnnouncement(
        View.of(context),
        message,
        Directionality.of(context),
      );

  @override
  State<MooverOfflineBanner> createState() => _MooverOfflineBannerState();
}

class _MooverOfflineBannerState extends State<MooverOfflineBanner> {
  late bool _online = connection.online;

  @override
  void initState() {
    super.initState();
    connection.addListener(_changed);
  }

  void _changed() {
    if (connection.online == _online) return;
    setState(() => _online = connection.online);
    MooverOfflineBanner.announce(
      context,
      _online
          ? MooverOfflineBanner.onlineText
          : MooverOfflineBanner.offlineText,
    );
  }

  @override
  void dispose() {
    connection.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_online) return widget.child;
    final top = MediaQuery.paddingOf(context).top;
    return Column(
      children: [
        Material(
          color: MooverOfflineBanner.background,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              MooverSpace.lg,
              top + MooverSpace.xs,
              MooverSpace.lg,
              MooverSpace.sm,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: MooverSpace.sm,
              children: [
                const Icon(
                  LucideIcons.wifiOff,
                  size: 16,
                  color: MooverColors.surface,
                ),
                Flexible(
                  child: Text(
                    MooverOfflineBanner.offlineText,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: MooverColors.surface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}
