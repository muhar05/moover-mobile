import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../themes/theme.dart';
import 'route_timeline.dart';
import 'status_badge.dart';

/// Kartu trip ringkas (pemilik project 2026-11-29, ±180 → ±100 dp): jam |
/// tujuan satu baris + status + penumpang | panah. Alamat hanya di detail
/// (S07). [next]: jam primary + badge "Berikutnya". Dengan [origin] =
/// [MooverRouteTimeline] (Riwayat). Penumpang muted 6,13:1. Sempit (320 dp,
/// teks 200%): jam di atas, tujuan boleh 2 baris.
class MooverTripItem extends StatelessWidget {
  const MooverTripItem({
    super.key,
    required this.time,
    this.origin,
    required this.destination,
    required this.status,
    required this.tone,
    this.passengers,
    this.next = false,
    this.onTap,
  });

  final String time;
  final String? origin;
  final String destination;
  final String status;
  final StatusTone tone;
  final String? passengers;
  final bool next;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Card(
        clipBehavior: Clip.antiAlias, // riak InkWell ikut sudut kartu
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(1);
                // ponytail: ambang 260 dp empiris (kolom jam 62 + tujuan).
                return _layout(
                  context,
                  textTheme,
                  narrow: constraints.maxWidth / scale < 260,
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _layout(
    BuildContext context,
    TextTheme textTheme, {
    required bool narrow,
  }) {
    final timeText = Text(
      time,
      style: textTheme.titleMedium?.copyWith(
        fontWeight: next ? FontWeight.w800 : FontWeight.w600,
        color: next ? MooverColors.primary : null,
        fontFeatures: tabularFigures, // D2
      ),
    );
    final arrow = onTap == null
        ? null
        : const ExcludeSemantics(
            child: Icon(
              LucideIcons.chevronRight,
              size: 20,
              color: MooverColors.textMuted,
            ),
          );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 6, // komposisi optik tujuan–status
      children: [
        if (origin case final origin?)
          MooverRouteTimeline(origin: origin, destination: destination)
        else
          Text(
            destination,
            semanticsLabel: 'Ke $destination',
            maxLines: narrow ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleSmall?.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        Wrap(
          spacing: MooverSpace.sm,
          runSpacing: MooverSpace.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (next)
              const StatusBadge(label: 'Berikutnya', tone: StatusTone.info),
            StatusBadge(label: status, tone: tone),
            if (passengers case final passengers?)
              Text(
                passengers,
                style: textTheme.bodySmall?.copyWith(
                  color: MooverColors.textMuted,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      ],
    );
    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MooverSpace.sm,
        children: [
          Row(
            children: [
              Expanded(child: timeText),
              ?arrow,
            ],
          ),
          content,
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MooverSpace.md,
        children: [
          // 54 + 8 (V2.1), ikut skala teks agar "09.30" tak terpotong.
          Container(
            width: MediaQuery.textScalerOf(context).scale(62),
            padding: const EdgeInsets.only(right: MooverSpace.sm),
            decoration: const BoxDecoration(
              border: Border(right: BorderSide(color: MooverColors.hairline)),
            ),
            child: timeText,
          ),
          Expanded(child: content),
          ?arrow,
        ],
      ),
    );
  }
}
