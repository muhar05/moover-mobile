import 'package:flutter/material.dart';

import '../themes/theme.dart';
import 'spread.dart';

/// Kartu Agenda di header navy Beranda (V2.1). Tanpa jam besar (pemilik
/// project 2026-11-24) dan rute (2026-10-10). Di [fill]: putih 11,6:1, sky
/// 7,6:1, amber 8,1:1, bar 6,9:1. Tanpa aksi: Clock-in/out pindah ke tengah
/// navigasi (pemilik project 2026-11-29).
/// [clockedIn]: pill cyan (8,63:1 di navy, 6,9:1 di kartu). Bar = [progress]
/// target trip harian, angkanya di [progressLabel] (pemilik project
/// 2026-11-29; sebelumnya posisi jam operasional).
class MooverAgendaCard extends StatelessWidget {
  const MooverAgendaCard({
    super.key,
    required this.date,
    required this.clockInStatus,
    required this.operatingHours,
    required this.progress,
    required this.progressLabel,
    this.clockedIn = false,
  });

  final String date;
  final String clockInStatus;
  final String operatingHours;

  /// 0–1; bar dekoratif, maknanya dibaca dari [progressLabel].
  final double progress;
  final String progressLabel;
  final bool clockedIn;

  static const fill = Color(0x14FFFFFF);

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    const onCard = MooverColors.surface;
    const muted = MooverColors.sky;
    final pill = clockedIn ? MooverColors.cyan : MooverColors.amber;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(color: const Color(0x1FFFFFFF)),
        borderRadius: BorderRadius.circular(MooverRadius.card),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            spread(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Agenda hari ini',
                    style: textTheme.titleSmall?.copyWith(color: onCard),
                  ),
                  Text(
                    date,
                    style: textTheme.bodyMedium?.copyWith(color: muted),
                  ),
                ],
              ),
              DecoratedBox(
                decoration: ShapeDecoration(
                  shape: StadiumBorder(side: BorderSide(color: pill)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10, // V2.1: pill ringkas 4×10
                    vertical: MooverSpace.xs,
                  ),
                  child: Text(
                    clockInStatus,
                    style: textTheme.labelMedium?.copyWith(
                      color: pill,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14), // V2.1: gap 14
            // ponytail: V2.1 gradient blue500 → cyan; cyan polos cukup.
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  height: 6,
                  child: ColoredBox(
                    color: onCard.withValues(alpha: 0.14),
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: progress.clamp(0, 1),
                      child: const ColoredBox(color: MooverColors.cyan),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            spread(
              Text(
                operatingHours,
                style: textTheme.bodySmall?.copyWith(
                  color: muted,
                  fontFeatures: tabularFigures,
                ),
              ),
              Text(
                progressLabel,
                style: textTheme.titleSmall?.copyWith(
                  color: onCard,
                  fontFeatures: tabularFigures,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
