import 'package:flutter/material.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../tasks/labels.dart';
import 'lesson_labels.dart';

/// Attended, absent or cancelled for one class; tapping the chosen one
/// again clears it.
class MarkButtons extends StatelessWidget {
  const MarkButtons({super.key, required this.state, required this.onChanged});

  final MarkState? state;
  final ValueChanged<MarkState?> onChanged;

  static IconData iconOf(MarkState state) => switch (state) {
    MarkState.attended => Icons.check_rounded,
    MarkState.absent => Icons.close_rounded,
    MarkState.cancelled => Icons.event_busy_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    Color colorOf(MarkState s) => switch (s) {
      MarkState.attended => scheme.primary,
      MarkState.absent => scheme.error,
      MarkState.cancelled => scheme.outline,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final s in MarkState.values)
          IconButton(
            tooltip: l10n.markName(s),
            isSelected: state == s,
            visualDensity: VisualDensity.compact,
            icon: Icon(iconOf(s)),
            selectedIcon: Icon(iconOf(s), color: scheme.surface),
            style: state == s
                ? IconButton.styleFrom(backgroundColor: colorOf(s))
                : null,
            onPressed: () => onChanged(state == s ? null : s),
          ),
      ],
    );
  }
}

/// Attended, absent or cancelled for one class, as buttons with their names
/// (the Tasks tab and the calendar, 2.0.0), so nobody has to be told what
/// an icon means. Tapping the chosen one again clears it.
class LabelledMarkButtons extends StatelessWidget {
  const LabelledMarkButtons({
    super.key,
    required this.state,
    required this.onChanged,
  });

  final MarkState? state;
  final ValueChanged<MarkState?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Icons only when every label still fits at full size next to its icon.
    return LayoutBuilder(
      builder: (context, constraints) {
        final icons = constraints.maxWidth >= 360;
        return SizedBox(
          width: double.infinity,
          child: SegmentedButton<MarkState>(
            emptySelectionAllowed: true,
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 4),
              ),
            ),
            segments: [
              for (final s in MarkState.values)
                ButtonSegment(
                  value: s,
                  icon: icons ? Icon(MarkButtons.iconOf(s), size: 18) : null,
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      l10n.markName(s),
                      key: ValueKey('mark-${s.name}'),
                    ),
                  ),
                ),
            ],
            selected: {?state},
            onSelectionChanged: (picked) =>
                onChanged(picked.isEmpty ? null : picked.first),
          ),
        );
      },
    );
  }
}
