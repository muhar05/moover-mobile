import 'package:flutter/material.dart';

import '../themes/theme.dart';

Widget spread(Widget start, Widget end) => Wrap(
  alignment: WrapAlignment.spaceBetween,
  crossAxisAlignment: WrapCrossAlignment.center,
  spacing: MooverSpace.sm,
  runSpacing: 6,
  children: [start, end],
);
