import 'package:flutter/material.dart';

import '../themes/theme.dart';

/// Rute asal → tujuan (V2.1, 2026-10-10), dibaca "Dari … ke …". Terang:
/// teks ≥16:1, titik ≥7:1, garis ≥3,65:1. [onDark]: teks ≥7,59:1, sky ≥5,01:1.
class MooverRouteTimeline extends StatelessWidget {
  const MooverRouteTimeline({
    super.key,
    required this.origin,
    required this.destination,
    this.onDark = false,
    this.style,
  });

  final String origin;
  final String destination;
  final bool onDark;

  /// Gaya nama lokasi (bawaan bodyMedium); warna dari [onDark].
  final TextStyle? style;

  static const _dot = 10.0, _rail = 16.0, _gap = MooverSpace.md;

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.bodyMedium!;
    final textStyle = base.copyWith(
      color: onDark ? MooverColors.surface : MooverColors.text,
      fontWeight: FontWeight.w400,
    );
    final dotColor = onDark ? MooverColors.sky : MooverColors.primary;
    final lineColor = onDark ? MooverColors.sky : MooverColors.blue500;
    // Titik di tengah baris pertama teks, berapa pun skala teks OS.
    final lineHeight = MediaQuery.textScalerOf(context)
        .scale((base.fontSize ?? 16) * (base.height ?? 1.4));
    final above = (lineHeight - _dot) / 2;
    Widget line([double? height]) => Container(
      width: 2,
      height: height,
      decoration: BoxDecoration(
        color: lineColor,
        borderRadius: BorderRadius.circular(1),
      ),
    );

    return Semantics(
      label: 'Dari $origin ke $destination',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: _rail,
                  child: Column(
                    children: [
                      SizedBox(height: above),
                      Container(
                        width: _dot,
                        height: _dot,
                        decoration: BoxDecoration(
                          color: dotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      Expanded(child: line()),
                    ],
                  ),
                ),
                const SizedBox(width: _gap),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: MooverSpace.sm),
                    child: Text(origin, style: textStyle),
                  ),
                ),
              ],
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: _rail,
                child: Column(
                  children: [
                    line(above),
                    Container(
                      width: _dot,
                      height: _dot,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: dotColor, width: 2),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: _gap),
              Expanded(
                child: Text(
                  destination,
                  style: textStyle.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
