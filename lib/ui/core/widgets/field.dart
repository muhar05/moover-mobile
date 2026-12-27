import 'package:flutter/material.dart';

import '../themes/theme.dart';

class MooverField extends StatelessWidget {
  const MooverField({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      ExcludeSemantics(
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: MooverColors.text,
          ),
        ),
      ),
      Semantics(label: label, child: child),
    ],
  );
}
