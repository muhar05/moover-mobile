import 'package:flutter/material.dart';

import '../themes/theme.dart';

/// Isian berlabel gaya Login V2.1 (semua form, pemilik project 2026-11-24);
/// tepi 6,13:1. [child] pakai `hintText` + `prefixIcon`, tanpa `labelText`.
/// ponytail: Login belum memakai ini (dikunci sampai ditinjau, AGENTS §14).
class MooverField extends StatelessWidget {
  const MooverField({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      // Label dibaca bersama isian, bukan dua kali.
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
      // Bukan MergeSemantics: isian multibaris memicu assertion semantik.
      Semantics(label: label, child: child),
    ],
  );
}
