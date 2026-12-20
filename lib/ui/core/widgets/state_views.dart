import 'package:flutter/material.dart';

import '../themes/theme.dart';
import 'mascot.dart';

/// Disetujui (D10): pesan jelas + "Coba lagi". Maskot "Terkendala"
/// (pemilik project 2026-12-20).
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => _StateMessage(
    mood: MascotMood.alert,
    message: message,
    action: OutlinedButton(onPressed: onRetry, child: const Text('Coba lagi')),
  );
}

/// Disetujui (D10): satu kalimat. Ikon diganti maskot (pemilik project
/// 2026-12-20): data kosong = Tidur, pencarian kosong = Kosong, tidak
/// ditemukan = Bingung.
class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.message,
    this.mood = MascotMood.sleeping,
    this.action,
  });

  final String message;
  final MascotMood mood;
  final Widget? action;

  @override
  Widget build(BuildContext context) =>
      _StateMessage(mood: mood, message: message, action: action);
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({required this.mood, required this.message, this.action});

  final MascotMood mood;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(MooverSpace.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MooverMascot(mood: mood, size: 96),
          const SizedBox(height: MooverSpace.md),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge,
          ),
          if (action != null) ...[
            const SizedBox(height: MooverSpace.lg),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Disetujui (D10): skeleton statis (animasi Belum ditentukan), tanpa semantik.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, required this.height});

  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: width,
      height: height,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
    ),
  );
}
