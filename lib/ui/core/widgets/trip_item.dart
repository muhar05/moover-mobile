import 'package:flutter/material.dart';

import '../themes/theme.dart';
import 'route_timeline.dart';
import 'status_badge.dart';

/// Kartu trip V2.1 (pemilik project 2026-10-10); penumpang muted 6,13:1.
/// Dengan [origin] = [MooverRouteTimeline], tanpa = tempat + [address].
/// ponytail: pemisah solid (bukan putus-putus V2), "NEXT" jadi badge kanan.
class MooverTripItem extends StatelessWidget {
  const MooverTripItem({
    super.key,
    required this.time,
    this.origin,
    required this.destination,
    this.address,
    required this.status,
    required this.tone,
    this.passengers,
    this.next = false,
    this.onTap,
  });

  final String time;
  final String? origin;
  final String destination;
  final String? address;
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
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  // 54 + 8 (V2.1), ikut skala teks agar "09.30" tak terpotong.
                  Container(
                    width: MediaQuery.textScalerOf(context).scale(62),
                    padding: const EdgeInsets.only(right: MooverSpace.sm),
                    decoration: const BoxDecoration(
                      border: Border(
                        right: BorderSide(color: MooverColors.hairline),
                      ),
                    ),
                    child: Text(
                      time,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: tabularFigures, // D2
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 10, // komposisi optik badge–rute–penumpang
                      children: [
                        Wrap(
                          spacing: MooverSpace.sm,
                          runSpacing: 6,
                          children: [
                            if (next)
                              const StatusBadge(
                                label: 'Berikutnya',
                                tone: StatusTone.info,
                              ),
                            StatusBadge(label: status, tone: tone),
                          ],
                        ),
                        if (origin case final origin?)
                          MooverRouteTimeline(
                            origin: origin,
                            destination: destination,
                          )
                        else
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: MooverSpace.xs,
                            children: [
                              Text(
                                destination,
                                semanticsLabel: 'Ke $destination',
                                style: textTheme.titleSmall?.copyWith(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (address != null)
                                Text(
                                  address!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodySmall?.copyWith(
                                    fontSize: 12.5, // V2.1
                                    height: 1.45,
                                    color: MooverColors.textMuted,
                                  ),
                                ),
                            ],
                          ),
                        if (passengers != null)
                          Text(
                            passengers!,
                            style: textTheme.bodySmall?.copyWith(
                              color: MooverColors.textMuted,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
