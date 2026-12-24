import 'package:flutter/material.dart';

import '../themes/theme.dart';
import 'mascot.dart';

/// Berhasil (D10): HANYA setelah server mengonfirmasi (pemilik project
/// 2026-12-24). Sheet maskot "Berhasil" + pesan, ditutup dengan "Oke".
/// Diumumkan TalkBack lewat judul sheet.
Future<void> showSuccess(
  BuildContext context, {
  required String title,
  String? message,
}) => showModalBottomSheet<void>(
  context: context,
  // Setinggi isi (bukan maks. 9/16 layar): Oke tetap terlihat.
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: MooverColors.surface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)), // V2.1
  ),
  builder: (context) {
    final textTheme = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          MooverSpace.screen,
          0,
          MooverSpace.screen,
          MooverSpace.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MooverSpace.md,
          children: [
            const Center(
              child: MooverMascot(mood: MascotMood.success, size: 110),
            ),
            Semantics(
              header: true,
              liveRegion: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (message != null)
              Text(
                message,
                textAlign: TextAlign.center,
                // muted di putih 6,13:1.
                style: textTheme.bodyMedium?.copyWith(
                  color: MooverColors.textMuted,
                ),
              ),
            const SizedBox(height: MooverSpace.xs),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Oke'),
            ),
          ],
        ),
      ),
    );
  },
);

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
