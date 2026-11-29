import 'package:flutter/material.dart';

import '../themes/theme.dart';

typedef MooverNavItem = ({String label, IconData icon, IconData selectedIcon});

/// Tombol bulat di tengah navigasi; [onPressed] null = nonaktif.
typedef MooverNavAction = ({
  String label,
  IconData icon,
  VoidCallback? onPressed,
});

/// Navigasi bawah mengambang (pemilik project 2026-11-15). Aktif: sel biru
/// selebar area ketuk, ikon + label putih w800 7,59:1 (pemilik project
/// 2026-11-29); tak aktif w600 6,13:1. Label maks. 130% agar 4 tab muat di
/// 320dp. Reduced motion: tanpa animasi.
///
/// [action]: tombol bulat menonjol di tengah, gaya tombol QRIS app bank
/// (pemilik project 2026-11-29). Ikon putih di primary 7,59:1.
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

  static const actionSize = 60.0;

  /// Tinggi tombol tengah di atas tepi bar.
  static const actionRaise = 24.0;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final radius = BorderRadius.circular(MooverRadius.lg);
    final tabs = [
      for (final (i, item) in items.indexed)
        Expanded(
          child: _NavButton(
            item: item,
            selected: i == selectedIndex,
            duration: duration,
            onTap: () => onSelected(i),
          ),
        ),
    ];
    final action = this.action;
    if (action != null) {
      // Slot tengah: label di bawah tombol bulat (Stack di bawah), ikut
      // bisa diketuk. Semantik cukup dari tombol bulat (tooltip).
      tabs.insert(
        tabs.length ~/ 2,
        Expanded(
          child: ExcludeSemantics(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: action.onPressed,
              // Kolom seperti tab: label sebaris dengan label tab lain.
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 33), // = pill 30 + jarak 3
                    _label(
                      context,
                      action.label,
                      action.onPressed == null
                          ? MooverColors.textMuted
                          : MooverColors.primary,
                      FontWeight.w800,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    final bar = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: MooverColors.text.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: MooverColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: MooverColors.hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: MooverSpace.sm,
            vertical: 6,
          ),
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Row(children: tabs),
          ),
        ),
      ),
    );
    return SafeArea(
      top: false,
      // Padding di dalam SafeArea: jarak bawah di atas gesture bar.
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          MooverSpace.lg,
          MooverSpace.sm,
          MooverSpace.lg,
          MooverSpace.md,
        ),
        child: action == null
            ? bar
            // Stack setinggi tombol yang menonjol agar seluruh lingkaran
            // bisa diketuk.
            : Stack(
                alignment: Alignment.topCenter,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: actionRaise),
                    child: bar,
                  ),
                  IconButton.filled(
                    tooltip: action.label,
                    onPressed: action.onPressed,
                    icon: Icon(action.icon, size: 28),
                    style: IconButton.styleFrom(
                      fixedSize: const Size.square(actionSize),
                      backgroundColor: MooverColors.primary,
                      foregroundColor: MooverColors.surface,
                      disabledBackgroundColor: MooverColors.hairline,
                      disabledForegroundColor: MooverColors.textMuted,
                      // Cincin putih memisahkan tombol dari bar dan konten.
                      side: const BorderSide(
                        color: MooverColors.surface,
                        width: 4,
                      ),
                      elevation: 4,
                      shadowColor: MooverColors.primary,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

Widget _label(
  BuildContext context,
  String text,
  Color color,
  FontWeight weight,
) => FittedBox(
  fit: BoxFit.scaleDown,
  child: Text(
    text,
    maxLines: 1,
    style: Theme.of(context).textTheme.labelSmall
        ?.copyWith(fontWeight: weight, color: color),
  ),
);

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.duration,
    required this.onTap,
  });

  final MooverNavItem item;
  final bool selected;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? MooverColors.surface : MooverColors.textMuted;
    final radius = BorderRadius.circular(MooverRadius.md);
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          // Indikator aktif = bentuk sorotan ketuk, diisi primary.
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 56),
            decoration: BoxDecoration(
              color: MooverColors.primary.withValues(alpha: selected ? 1 : 0),
              borderRadius: radius,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  height: 30,
                  child: Icon(
                    selected ? item.selectedIcon : item.icon,
                    size: 22,
                    color: color,
                  ),
                ),
                const SizedBox(height: 3), // V2.1: jarak ikon–label
                _label(
                  context,
                  item.label,
                  color,
                  selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
