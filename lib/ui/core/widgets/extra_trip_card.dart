import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../themes/theme.dart';
import 'road_illustration.dart';

/// Kartu "Butuh trip tambahan?" (V2.1, 2026-10-10). [available] = sudah
/// clock-in (Q-B1/K2 belum di DESIGN.md): kartu navy + ilustrasi + tombol.
/// Belum: satu baris petunjuk ringkas, tanpa ilustrasi (pemilik project
/// 2026-12-01; kartu penuh dengan tombol nonaktif makan sepertiga layar).
/// Putih di navy 14,5:1, sky 9,54:1; label navy di cyan 8,63:1.
class MooverExtraTripCard extends StatelessWidget {
  const MooverExtraTripCard({
    super.key,
    required this.available,
    required this.onAdd,
  });

  final bool available;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    if (!available) {
      // Bukan tombol: belum Available. Ink di blueTint (≥4,5, diuji).
      return MergeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: MooverSpace.lg,
            vertical: MooverSpace.md,
          ),
          decoration: BoxDecoration(
            color: MooverColors.blueTint,
            borderRadius: BorderRadius.circular(MooverRadius.md),
          ),
          child: Row(
            spacing: MooverSpace.md,
            children: [
              const ExcludeSemantics(
                child: Icon(LucideIcons.carFront, color: MooverColors.primary),
              ),
              Expanded(
                child: Text(
                  'Clock-in untuk menambah trip di luar jadwal.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: MooverColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: MooverColors.navy,
        // V2.1: 26, komposisi optik kartu hero.
        borderRadius: BorderRadius.circular(26),
      ),
      child: Padding(
        padding: const EdgeInsets.all(MooverSpace.screen),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14, // V2.1
          children: [
            const SizedBox(height: 120, child: MooverRoadIllustration()),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(
                  'Butuh trip tambahan?',
                  style: textTheme.titleLarge?.copyWith(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                    color: MooverColors.surface,
                  ),
                ),
                Text(
                  'Buat trip di luar jadwal hari ini.',
                  style: textTheme.bodyMedium?.copyWith(
                    height: 1.5,
                    color: MooverColors.sky,
                  ),
                ),
              ],
            ),
            FilledButton.icon(
              onPressed: onAdd,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: MooverColors.cyan,
                foregroundColor: MooverColors.navy,
                textStyle: textTheme.titleSmall?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              icon: const Icon(LucideIcons.plus),
              label: const Text('Tambah trip baru'),
            ),
          ],
        ),
      ),
    );
  }
}
