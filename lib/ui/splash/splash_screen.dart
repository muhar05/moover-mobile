import 'package:flutter/material.dart';

import '../core/themes/theme.dart';
import '../core/widgets/widgets.dart';
import '../landing/landing_screen.dart';
import '../login/session.dart';
import '../main_menu/main_menu_screen.dart';

const splashGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [MooverColors.text, MooverColors.navy, MooverColors.blue500],
  stops: [0, 0.6, 1],
);

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  late final _logo = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.5, curve: Curves.easeOutCubic),
  );
  bool _left = false;
  late final _restored = session.restore();

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((s) {
      if (s == AnimationStatus.completed) _goToLanding();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _goToLanding();
      } else {
        _controller.forward();
      }
    });
  }

  Future<void> _goToLanding() async {
    if (_left || !mounted) return;
    _left = true;
    await _restored;
    if (!mounted) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final loggedIn = session.driver != null;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) =>
            loggedIn ? const MainMenuScreen() : const LandingScreen(),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 300),
      ),
    );
  }

  @override
  void dispose() {
    _logo.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget logo = const DecoratedBox(
      decoration: BoxDecoration(
        color: MooverColors.surface,
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: MooverLogo(height: 64),
      ),
    );
    if (!MediaQuery.disableAnimationsOf(context)) {
      logo = FadeTransition(
        opacity: _logo,
        child: ScaleTransition(
          scale: Tween(begin: 0.92, end: 1.0).animate(_logo),
          child: logo,
        ),
      );
    }
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: splashGradient),
        child: Center(child: logo),
      ),
    );
  }
}
