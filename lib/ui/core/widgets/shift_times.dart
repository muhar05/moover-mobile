import 'package:flutter/material.dart';

import '../themes/theme.dart';

class MooverShiftTimes extends StatelessWidget {
  const MooverShiftTimes({
    super.key,
    required this.clockIn,
    required this.clockOut,
    required this.total,
    this.totalSemanticsLabel,
    this.totalColor = MooverColors.text,
    this.fill = false,
  });

  final String clockIn;
  final String clockOut;
  final String total;

  final String? totalSemanticsLabel;
  final Color totalColor;
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    Widget cell(String label, String value, Color color, [String? spoken]) =>
        Expanded(
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  label,
                  style: textTheme.bodySmall?.copyWith(
                    color: MooverColors.textMuted,
                  ),
                ),
                Text(
                  value,
                  semanticsLabel: spoken,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: color,
                    fontFeatures: tabularFigures,
                  ),
                ),
              ],
            ),
          ),
        );
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: MooverSpace.sm,
      children: [
        cell('Masuk', clockIn, MooverColors.text),
        cell('Keluar', clockOut, MooverColors.text),
        cell('Total', total, totalColor, totalSemanticsLabel),
      ],
    );
    if (!fill) return row;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: MooverColors.background,
        borderRadius: BorderRadius.circular(MooverRadius.md),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: MooverSpace.md,
        ),
        child: row,
      ),
    );
  }
}
