import 'package:flutter/material.dart';

import '../themes/theme.dart';

typedef MooverNavItem = ({String label, IconData icon, IconData selectedIcon});

typedef MooverNavAction = ({
  String label,
  IconData icon,
  VoidCallback? onPressed,
});

/// Navigasi bawah gaya Instagram (pemilik project 2026-12-27): rata selebar
/// layar, garis tipis di atas, hanya ikon (label = tooltip + TalkBack),
/// tab aktif = ikon tebal primary. [action] (clock-in/out) sejajar di tengah,
/// tidak menonjol.
class MooverBottomNavigation extends StatelessWidget {
  const MooverBottomNavigation({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.action,
  });

  final List<MooverNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final MooverNavAction? action;

  static const height = 56.0;

  @override
  Widget build(BuildContext context) {
    final cells = <Widget>[
      for (final (i, item) in items.indexed)
        _Cell(
          label: item.label,
          icon: i == selectedIndex ? item.selectedIcon : item.icon,
          color: i == selectedIndex ? MooverColors.primary : MooverColors.text,
          selected: i == selectedIndex,
          onTap: () => onSelected(i),
        ),
    ];
    if (action case final a?) {
      cells.insert(
        cells.length ~/ 2,
        _Cell(
          label: a.label,
          icon: a.icon,
          color: a.onPressed == null
              ? MooverColors.textMuted
              : MooverColors.primary,
          onTap: a.onPressed,
        ),
      );
    }
    return Material(
      color: MooverColors.surface,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: MooverColors.hairline)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: height,
            child: Row(children: [for (final c in cells) Expanded(child: c)]),
          ),
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.selected,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  /// null = aksi (bukan tab).
  final bool? selected;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      label: label,
      selected: selected,
      inMutuallyExclusiveGroup: selected != null,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true, // label sudah dari Semantics di atas
        child: InkResponse(
          onTap: onTap,
          radius: 28,
          child: Center(child: Icon(icon, size: 26, color: color)),
        ),
      ),
    ),
  );
}
