import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ui/core/themes/theme.dart';
import 'ui/core/widgets/widgets.dart';
import 'ui/splash/splash_screen.dart';
import 'ui/trip/trip_store.dart';
import 'ui/trip/trip_tracker.dart';

void main() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Plus Jakarta Sans',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  // Wajib sebelum connection.start(): plugin & observer butuh binding; tanpa
  // ini main() melempar galat dan app tertahan di splash (2026-12-20).
  WidgetsFlutterBinding.ensureInitialized();
  connection.start();
  positionQueue = sqlitePositionQueue;
  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Moover',
      theme: mooverTheme(),
      builder: (context, child) => MooverOfflineBanner(child: child!),
      home: const SplashScreen(),
    );
  }
}
