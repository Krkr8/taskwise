import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../state/providers.dart';
import '../common/dialogs.dart';
import '../theme/tokens.dart';
import 'labels.dart';
import 'task_actions.dart';

/// Creates a task. One with a time gets the default reminder, if the user
/// has set one.
Future<Task> addTask(
  WidgetRef ref, {
  required String title,
  LocalDate? dueDate,
  int? dueTimeMinutes,
}) async {
  // The widget may be gone once the task is written.
  final reminders = ref.read(reminderRepositoryProvider);
  final before = ref.read(appSettingsProvider).defaultReminder.minutesBefore;
  final task = await ref
      .read(taskRepositoryProvider)
      .createTask(
        title: title,
        dueDate: dueDate,
        dueTimeMinutes: dueTimeMinutes,
      );
  if (task.dueTimeMinutes != null) {
    await reminders.addDefaultReminder(task.id, before);
  }
  return task;
}

/// Asks for a title and creates a task on [date] (at [timeMinutes], or
/// all-day when null). Returns the new task's id, or null if cancelled.
Future<String?> addTaskOnDate(
  BuildContext context,
  WidgetRef ref,
  LocalDate date, {
  int? timeMinutes,
}) async {
  final l10n = context.l10n;
  final when = l10n.whenLabel(
    date,
    timeMinutes,
    ref.read(todayProvider),
    ref.read(appSettingsProvider).timeFormat,
  );
  final title = await showTextInputDialog(
    context,
    title: l10n.addTaskOn(when),
    label: l10n.newTaskHint,
    confirmLabel: l10n.add,
  );
  if (title == null) return null;
  final task = await addTask(
    ref,
    title: title,
    dueDate: date,
    dueTimeMinutes: timeMinutes,
  );
  return task.id;
}

/// What every design's quick-add field does with the typed line: it reads a
/// date out of it ([readQuickAdd]), shows that under the field, and adds the
/// task on Enter. The designs only draw the field.
mixin QuickAddEntry<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  final controller = TextEditingController();

  /// The user said the words aren't a date. Until the field is empty again.
  bool _asTyped = false;

  FocusNode get focusNode;

  /// The design's own field, for [controller] and [focusNode].
  Widget buildField(BuildContext context);

  /// Opens a new task's details, when the "Open details of a new task"
  /// setting is on.
  ValueChanged<String>? get onCreated;

  @override
  void initState() {
    super.initState();
    controller.addListener(() {
      if (controller.text.isEmpty) _asTyped = false;
    });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  QuickAdd _read() => _asTyped
      ? QuickAdd(title: controller.text.trim())
      : readQuickAdd(
          controller.text,
          now: ref.read(clockProvider)(),
          weekStart: ref.read(appSettingsProvider).weekStart,
        );

  Future<void> submit() async {
    final typed = _read();
    if (typed.title.isEmpty) return;
    final onCreated = this.onCreated;
    final open = onCreated != null && opensNewTaskDetails(ref);
    controller.clear();
    // Keep the focus for rapid entry, unless the details take over.
    if (open) {
      focusNode.unfocus();
    } else {
      focusNode.requestFocus();
    }
    final task = await addTask(
      ref,
      title: typed.title,
      dueDate: typed.dueDate,
      dueTimeMinutes: typed.dueTimeMinutes,
    );
    if (open && mounted) onCreated(task.id);
  }

  @override
  Widget build(BuildContext context) {
    // Android's "New task" shortcut.
    ref.listen(quickAddRequestProvider, (_, _) => focusNode.requestFocus());
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        buildField(context),
        AnimatedSize(
          duration: Motion.of(context, Motion.fast),
          alignment: AlignmentDirectional.topStart,
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => switch (_read()) {
              QuickAdd(:final dueDate?, :final dueTimeMinutes) => _DateChip(
                date: dueDate,
                minutes: dueTimeMinutes,
                onRemoved: () {
                  setState(() => _asTyped = true);
                  focusNode.requestFocus();
                },
              ),
              _ => const SizedBox(width: double.infinity),
            },
          ),
        ),
      ],
    );
  }
}

/// The date quick add read, with a × to keep the words in the title.
class _DateChip extends ConsumerWidget {
  const _DateChip({
    required this.date,
    required this.minutes,
    required this.onRemoved,
  });

  final LocalDate date;
  final int? minutes;
  final VoidCallback onRemoved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final when = l10n.whenLabel(
      date,
      minutes,
      ref.watch(todayProvider),
      ref.watch(appSettingsProvider).timeFormat,
    );
    return Padding(
      padding: const EdgeInsets.only(top: Spacing.sm),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Semantics(
          liveRegion: true,
          child: InputChip(
            avatar: const Icon(Icons.event, size: 18),
            label: Text(l10n.notifDue(when)),
            deleteButtonTooltipMessage: l10n.quickAddNoDate,
            onDeleted: onRemoved,
          ),
        ),
      ),
    );
  }
}
