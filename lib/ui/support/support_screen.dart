import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/themes/theme.dart';
import '../core/widgets/widgets.dart';
import '../main_menu/mock_data.dart';

Future<bool> Function(Uri) openExternal = (uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Exception {
    return false;
  }
};

class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key, required this.contacts});

  final List<SupportContact> contacts;

  Future<void> _open(BuildContext context, SupportContact c) async {
    if (await openExternal(c.uri) || !context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Tidak bisa membuka ${c.label}.')));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    const tone = StatusTone.live;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Hubungi support',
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
          if (contacts.isEmpty)
            const EmptyView(
              message: 'Kontak support belum tersedia. Hubungi admin kantor.',
            )
          else ...[
            Text(
              'Pilih cara menghubungi tim support.',
              style: textTheme.bodyMedium?.copyWith(
                color: MooverColors.textMuted,
              ),
            ),
            const SizedBox(height: MooverSpace.md),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, c) in contacts.indexed) ...[
                    if (i > 0) const Divider(height: 1),
                    MergeSemantics(
                      child: Semantics(
                        button: true,
                        child: InkWell(
                          onTap: () => _open(context, c),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: MooverSpace.lg,
                              vertical: 14,
                            ),
                            child: Row(
                              spacing: 14,
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: tone.background,
                                    borderRadius: BorderRadius.circular(
                                      MooverRadius.sm,
                                    ),
                                  ),
                                  child: Icon(
                                    c.icon,
                                    size: 20,
                                    color: tone.foreground,
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    spacing: 1,
                                    children: [
                                      Text(
                                        c.label,
                                        style: textTheme.titleSmall,
                                      ),
                                      Text(
                                        c.value,
                                        style: textTheme.bodyMedium?.copyWith(
                                          color: MooverColors.textMuted,
                                          fontFeatures: tabularFigures,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  LucideIcons.externalLink,
                                  size: 18,
                                  color: MooverColors.textMuted,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
