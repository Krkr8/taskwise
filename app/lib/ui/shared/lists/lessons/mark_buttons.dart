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
