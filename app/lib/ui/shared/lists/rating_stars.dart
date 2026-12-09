import 'package:flutter/material.dart';

/// Five stars with half stars: [value] is 1 to 10 (null: not rated).
///
/// Tapping a star's near half gives a half star, its far half a full one
/// ("near" follows the reading direction, so it works right to left too).
/// Tapping the value it already has clears it. A screen reader hears "3.5
/// of 5 stars" and can step it up and down. Read-only without [onChanged].
class RatingStars extends StatelessWidget {
  const RatingStars({
    super.key,
    required this.value,
    this.onChanged,
    this.size = 32,
    this.semanticLabel,
    this.valueLabel,
    this.color,
  });

  final int? value;
  final ValueChanged<int?>? onChanged;
  final double size;
  final String? semanticLabel;

  /// "3.5 of 5 stars" for a screen reader, given "3.5".
  final String Function(String stars)? valueLabel;
  final Color? color;

  static String starsText(int value) =>
      value.isEven ? '${value ~/ 2}' : '${value ~/ 2}.5';

  void _set(int? next) {
    final change = onChanged;
    if (change == null) return;
    change(next == value ? null : next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filled = color ?? const Color(0xFFF5A623);
    final empty = theme.colorScheme.outline;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final current = value ?? 0;

    Widget star(int index) {
      final full = current >= 2 * index + 2;
      final half = !full && current == 2 * index + 1;
      final icon = Icon(
        full
            ? Icons.star_rounded
            : half
            ? Icons.star_half_rounded
            : Icons.star_outline_rounded,
        size: size,
        color: full || half ? filled : empty,
        // The half star's filled side follows the reading direction.
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      );
      if (onChanged == null) return icon;
      return GestureDetector(
        key: ValueKey('star-$index'),
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          // The star plus its padding (size / 8 on each side).
          final middle = size * 1.25 / 2;
          final near = rtl
              ? details.localPosition.dx > middle
              : details.localPosition.dx < middle;
          _set(near ? 2 * index + 1 : 2 * index + 2);
        },
        child: Padding(padding: EdgeInsets.all(size / 8), child: icon),
      );
    }

    // A screen reader hears "3.5 of 5 stars", and what More and Less
    // would make it.
    String text(int v) => valueLabel?.call(starsText(v)) ?? '';
    final canIncrease = onChanged != null && current < 10;
    final canDecrease = onChanged != null && current > 0;
    return Semantics(
      container: true,
      label: semanticLabel,
      value: text(current),
      increasedValue: canIncrease ? text(current + 1) : null,
      decreasedValue: canDecrease ? text(current - 1) : null,
      onIncrease: canIncrease ? () => onChanged!(current + 1) : null,
      onDecrease: canDecrease
          ? () => onChanged!(current <= 1 ? null : current - 1)
          : null,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [for (var i = 0; i < 5; i++) star(i)],
        ),
      ),
    );
  }
}
