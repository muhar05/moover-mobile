import 'package:flutter/material.dart';

import '../themes/theme.dart';

/// Baris kiri-kanan, turun ke baris baru bila tak muat (teks 200%).
Widget spread(Widget start, Widget end) => Wrap(
  alignment: WrapAlignment.spaceBetween,
  crossAxisAlignment: WrapCrossAlignment.center,
  spacing: MooverSpace.sm,
  runSpacing: 6,
  children: [start, end],
);
