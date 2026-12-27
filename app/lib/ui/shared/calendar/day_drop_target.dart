import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../tasks/task_actions.dart';

/// A task chip in the calendar that can be dragged to another day (see
/// [DayDropTarget]): with the mouse at once, with a finger after holding it
/// for a moment, so that swiping still scrolls.
class DraggableTask extends StatelessWidget {
  const DraggableTask({
    super.key,
    required this.item,
    required this.onTap,
    required this.child,
  });

  final CalendarItem item;

  /// What clicking [child] does: a click that slips by a few pixels counts
  /// as one too, not as a drag. So does holding a finger on it.
  final VoidCallback onTap;

  final Widget child;

  /// Repeats that don't exist yet can't move, and done tasks shouldn't.
  bool get enabled => !item.projected && !item.task.done;

  static const _slip = 5.0;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return LayoutBuilder(
      builder: (context, constraints) {
        Offset origin() => (context.findRenderObject()! as RenderBox)
            .localToGlobal(Offset.zero);
        var start = Offset.zero;
        Widget draggable(Widget child, {required bool touch}) => _Draggable(
          touch: touch,
          data: item,
          onDragStarted: () {
            start = origin();
            if (touch) HapticFeedback.selectionClick();
          },
          onDragEnd: (drag) {
            if (!drag.wasAccepted && (drag.offset - start).distance < _slip) {
              onTap();
            }
          },
          feedback: InheritedTheme.captureAll(
            context,
            SizedBox(
              width: constraints.maxWidth,
              child: Opacity(opacity: 0.9, child: this.child),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.35, child: this.child),
          child: child,
        );
        return draggable(draggable(child, touch: false), touch: true);
      },
    );
  }
}

class _Draggable extends Draggable<CalendarItem> {
  const _Draggable({
    required this.touch,
    required super.child,
    required super.feedback,
    required super.childWhenDragging,
    required super.data,
    required super.onDragStarted,
    required super.onDragEnd,
  }) : super(maxSimultaneousDrags: 1);

  /// Dragged by a finger (or a pen) after holding it; otherwise by a mouse.
  final bool touch;

  @override
  MultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) =>
      (touch
            ? DelayedMultiDragGestureRecognizer(
                supportedDevices: const {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.stylus,
                  PointerDeviceKind.invertedStylus,
                },
              )
            : ImmediateMultiDragGestureRecognizer(
                supportedDevices: const {PointerDeviceKind.mouse},
                allowedButtonsFilter: (buttons) => buttons == kPrimaryButton,
              ))
        ..onStart = onStart;
}

/// A day in the calendar: tasks dropped on it move there.
class DayDropTarget extends ConsumerWidget {
  const DayDropTarget({super.key, required this.day, required this.child});

  final LocalDate day;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = Theme.of(context).colorScheme.primary;
    return DragTarget<CalendarItem>(
      onWillAcceptWithDetails: (drag) => drag.data.date != day,
      onAcceptWithDetails: (drag) =>
          moveTaskToDay(context, ref, drag.data.task.id, day),
      builder: (context, over, _) => DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: over.isEmpty
            ? const BoxDecoration()
            : BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                border: Border.all(color: accent, width: 2),
              ),
        child: child,
      ),
    );
  }
}
