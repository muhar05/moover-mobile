import 'package:flutter/material.dart';

import '../core/themes/theme.dart';
import '../core/widgets/widgets.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.name,
    required this.employeeId,
    required this.email,
    this.phone,
  });

  final String name;
  final String employeeId;
  final String email;

  final String? phone;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(color: MooverColors.textMuted);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Informasi profil',
          style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          MooverSpace.screen,
          MooverSpace.sm,
          MooverSpace.screen,
          MooverSpace.xl + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Center(
            child: MooverAvatar(
              name: name,
              size: 88,
              ring: 3,
              border: MooverColors.background,
            ),
          ),
          const SizedBox(height: MooverSpace.lg),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, (label, value)) in [
                  ('Nama', name),
                  ('Personal Number (PN)', employeeId),
                  ('Email', email.isEmpty ? 'Belum diisi' : email),
                  if (phone case final p? when p.isNotEmpty) ('Nomor HP', p),
                ].indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  MergeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: MooverSpace.lg,
                        vertical: 14,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(label, style: muted),
                          Text(
                            value,
                            style: textTheme.titleMedium?.copyWith(
                              fontFeatures: tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: MooverSpace.md),
          Text('Mengubah data profil belum tersedia.', style: muted),
        ],
      ),
    );
  }
}
