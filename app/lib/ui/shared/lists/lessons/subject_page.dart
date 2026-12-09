import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../../../state/providers.dart';
import '../../tasks/labels.dart';
import '../../theme/tokens.dart';
import '../lists_skin.dart';
import 'lesson_item_editors.dart';
import 'lesson_labels.dart';
import 'lesson_widgets.dart';
import 'mark_buttons.dart';
import 'subject_editor.dart';

/// One subject: attendance, class times, lectures and grades.
class SubjectPage extends ConsumerStatefulWidget {
  const SubjectPage({super.key, required this.subjectId});

  final String subjectId;

  @override
  ConsumerState<SubjectPage> createState() => _SubjectPageState();
}

class _SubjectPageState extends ConsumerState<SubjectPage> {
  /// How many past classes show before "Show all classes".
  static const _recentClasses = 5;

  bool _showAll = false;

  Future<void> _edit(Subject subject) async {
    final draft = await showSubjectEditor(
      context,
      defaults: ref.read(appSettingsProvider).lessonDefaults,
      subject: subject,
    );
    if (draft == null) return;
    await ref
        .read(lessonRepositoryProvider)
        .saveSubject(
          subject.copyWith(
            name: draft.name,
            credits: draft.credits,
            absenceLimit: draft.absenceLimit,
            remindMinutes: () => draft.remindMinutes,
            notes: draft.notes,
          ),
        );
  }

  Future<void> _delete(Subject subject) async {
    final l10n = context.l10n;
    if (!await confirmLessonDelete(
      context,
      title: l10n.lessonsDeleteSubject,
      name: subject.name,
    )) {
      return;
    }
    if (!mounted) return;
    final repo = ref.read(lessonRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final at = await repo.deleteSubject(subject.id);
    navigator.pop();
    showLessonUndo(
      messenger,
      l10n.lessonsSubjectDeleted,
      l10n.undo,
      () => repo.restoreSubject(subject.id, at),
    );
  }

  Future<void> _editClassTime(Subject subject, [ClassTime? slot]) async {
    final edited = await showClassTimeEditor(
      context,
      newId: const Uuid().v4(),
      format: ref.read(appSettingsProvider).timeFormat,
      slot: slot,
    );
    if (edited == null) return;
    final times = [
      for (final t in subject.classTimes) t.id == edited.id ? edited : t,
      if (slot == null) edited,
    ];
    await ref
        .read(lessonRepositoryProvider)
        .saveSubject(subject.copyWith(classTimes: times));
  }

  Future<void> _removeClassTime(Subject subject, ClassTime slot) => ref
      .read(lessonRepositoryProvider)
      .saveSubject(
        subject.copyWith(
          classTimes: [
            for (final t in subject.classTimes)
              if (t.id != slot.id) t,
          ],
        ),
      );

  Future<void> _editLecture(Subject subject, [Lecture? lecture]) async {
    final draft = await showLectureEditor(
      context,
      today: ref.read(todayProvider),
      lecture: lecture,
    );
    if (draft == null) return;
    final repo = ref.read(lessonRepositoryProvider);
    final base = lecture ?? await repo.addLecture(subject.id, draft.title);
    await repo.saveLecture(
      base.copyWith(
        title: draft.title,
        date: () => draft.date,
        status: draft.status,
        links: draft.links,
        notes: draft.notes,
      ),
    );
  }

  Future<void> _deleteLecture(Lecture lecture) async {
    final l10n = context.l10n;
    final repo = ref.read(lessonRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final at = await repo.deleteLecture(lecture.id);
    showLessonUndo(
      messenger,
      l10n.lessonsLectureDeleted,
      l10n.undo,
      () => repo.restoreLecture(lecture.id, at),
    );
  }

  Future<void> _editGradeItem(Subject subject, [GradeItem? item]) async {
    final draft = await showGradeItemEditor(
      context,
      today: ref.read(todayProvider),
      format: ref.read(appSettingsProvider).timeFormat,
      item: item,
    );
    if (draft == null) return;
    final repo = ref.read(lessonRepositoryProvider);
    final base =
        item ??
        await repo.addGradeItem(
          subject.id,
          draft.name,
          kind: draft.kind,
          fullMark: draft.fullMark,
        );
    await repo.saveGradeItem(
      base.copyWith(
        name: draft.name,
        kind: draft.kind,
        score: () => draft.score,
        fullMark: draft.fullMark,
        date: () => draft.date,
        timeMinutes: () => draft.timeMinutes,
        remindMinutes: () => draft.remindMinutes,
      ),
    );
  }

  Future<void> _deleteGradeItem(GradeItem item) async {
    final l10n = context.l10n;
    final repo = ref.read(lessonRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final at = await repo.deleteGradeItem(item.id);
    showLessonUndo(
      messenger,
      l10n.lessonsGradeItemDeleted,
      l10n.undo,
      () => repo.restoreGradeItem(item.id, at),
    );
  }

  static LectureStatus _next(LectureStatus status) =>
      LectureStatus.values[(status.index + 1) % LectureStatus.values.length];

  static void _open(String link) {
    final uri = Uri.tryParse(link.contains('://') ? link : 'https://$link');
    if (uri != null) launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final skin = ListsSkinScope.of(context);
    final theme = Theme.of(context);
    final subject = ref.watch(subjectProvider(widget.subjectId)).value;
    final semester = subject == null
        ? null
        : ref.watch(semesterProvider(subject.semesterId)).value;
    if (subject == null || semester == null) {
      return Scaffold(appBar: AppBar());
    }
    final today = ref.watch(todayProvider);
    final format = ref.watch(appSettingsProvider).timeFormat;
    final marks =
        ref.watch(classMarksProvider(subject.id)).value ?? const <ClassMark>[];
    final lectures =
        ref.watch(lecturesProvider(subject.id)).value ?? const <Lecture>[];
    final items =
        ref.watch(gradeItemsProvider(subject.id)).value ?? const <GradeItem>[];
    final repo = ref.read(lessonRepositoryProvider);

    final markOf = {for (final m in marks) (m.date, m.slotId): m.state};
    final past = classOccurrences(
      subject,
      semester,
      to: today,
    ).reversed.toList();
    final shownPast = _showAll ? past : past.take(_recentClasses).toList();
    final other = absences(subject, semester, marks).other;

    String when(LocalDate? date, int? minutes) => [
      if (date != null) l10n.relativeDate(date, today),
      if (minutes != null) l10n.clockTime(minutes, format),
    ].join(', ');

    return Scaffold(
      appBar: AppBar(
        title: Text(subject.name),
        actions: [
          IconButton(
            tooltip: l10n.lessonsEditSubject,
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _edit(subject),
          ),
          IconButton(
            tooltip: l10n.lessonsDeleteSubject,
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(subject),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => ListView(
          padding: centeredPadding(
            constraints.maxWidth,
            const EdgeInsets.fromLTRB(
              Spacing.lg,
              Spacing.md,
              Spacing.lg,
              Spacing.xl,
            ),
          ),
          children: [
            Text(semester.name, style: theme.textTheme.bodyMedium),
            const SizedBox(height: Spacing.md),
            skin.panel(
              context,
              child: Padding(
                padding: const EdgeInsets.all(Spacing.md),
                child: SubjectSummary(
                  subject: subject,
                  semester: semester,
                  marks: marks,
                  lectures: lectures,
                  gradeItems: items,
                ),
              ),
            ),

            // ------------------------------------------------ attendance
            skin.sectionHeader(context, l10n.lessonsAttendance),
            if (past.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: Spacing.sm),
                child: Text(l10n.lessonsNoClasses),
              ),
            for (final at in shownPast)
              KeyedSubtree(
                key: ValueKey('class-${at.date}-${at.slot.id}'),
                child: skin.itemRow(context, (
                  title: at.date == today
                      ? l10n.relativeDate(at.date, today)
                      : l10n.longDate(at.date),
                  done: false,
                  favourite: false,
                  subtitle: [
                    l10n.classTimeText(at.slot, format),
                    ?at.slot.room,
                  ].join(' · '),
                  leading: null,
                  trailing: MarkButtons(
                    state: markOf[(at.date, at.slot.id)],
                    onChanged: (state) =>
                        repo.markClass(subject.id, at.date, at.slot.id, state),
                  ),
                  rating: null,
                  onTap: () {},
                )),
              ),
            if (past.length > _recentClasses && !_showAll)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => setState(() => _showAll = true),
                  child: Text(l10n.lessonsShowAllClasses),
                ),
              ),
            if (other.isNotEmpty) ...[
              skin.sectionHeader(context, l10n.lessonsOtherMarks),
              Padding(
                padding: const EdgeInsets.only(bottom: Spacing.sm),
                child: Text(
                  l10n.lessonsOtherMarksHelp,
                  style: theme.textTheme.bodySmall,
                ),
              ),
              for (final mark in other)
                skin.itemRow(context, (
                  title: l10n.longDate(mark.date),
                  done: false,
                  favourite: false,
                  subtitle: l10n.markName(mark.state),
                  leading: Icon(MarkButtons.iconOf(mark.state)),
                  trailing: IconButton(
                    tooltip: l10n.lessonsClearMark,
                    icon: const Icon(Icons.close),
                    onPressed: () => repo.markClass(
                      subject.id,
                      mark.date,
                      mark.slotId,
                      null,
                    ),
                  ),
                  rating: null,
                  onTap: () {},
                )),
            ],

            // ------------------------------------------------ class times
            skin.sectionHeader(context, l10n.lessonsClassTimes),
            for (final slot in subject.classTimes)
              skin.itemRow(context, (
                title: l10n.classTimeText(slot, format),
                done: false,
                favourite: false,
                subtitle: slot.room ?? '',
                leading: const Icon(Icons.schedule),
                trailing: IconButton(
                  tooltip: l10n.lessonsRemoveClassTime,
                  icon: const Icon(Icons.close),
                  onPressed: () => _removeClassTime(subject, slot),
                ),
                rating: null,
                onTap: () => _editClassTime(subject, slot),
              )),
            Wrap(
              spacing: Spacing.md,
              runSpacing: Spacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('add-class-time'),
                  onPressed: () => _editClassTime(subject),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.lessonsAddClassTime),
                ),
                if (subject.classTimes.isNotEmpty)
                  _ReminderMenu(
                    value: subject.remindMinutes,
                    onChanged: (m) => repo.saveSubject(
                      subject.copyWith(remindMinutes: () => m),
                    ),
                  ),
              ],
            ),

            // ------------------------------------------------ lectures
            skin.sectionHeader(context, l10n.lessonsLectures),
            for (final lecture in lectures)
              KeyedSubtree(
                key: ValueKey('lecture-${lecture.id}'),
                child: skin.itemRow(context, (
                  title: lecture.title,
                  done: lecture.status == LectureStatus.revised,
                  favourite: false,
                  subtitle: [
                    if (lecture.date case final date?) l10n.longDate(date),
                    if (lecture.links.isNotEmpty)
                      l10n.lessonsLinkCount(lecture.links.length),
                  ].join(' · '),
                  leading: lecture.links.isEmpty
                      ? null
                      : IconButton(
                          tooltip: l10n.lessonsOpenLink,
                          icon: const Icon(Icons.link),
                          onPressed: () => _open(lecture.links.first),
                        ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Tooltip(
                        message: l10n.lessonsNextStatus,
                        child: ActionChip(
                          key: ValueKey('lecture-status-${lecture.id}'),
                          label: Text(l10n.lectureStatusName(lecture.status)),
                          onPressed: () => repo.saveLecture(
                            lecture.copyWith(status: _next(lecture.status)),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.lessonsDeleteLecture,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _deleteLecture(lecture),
                      ),
                    ],
                  ),
                  rating: null,
                  onTap: () => _editLecture(subject, lecture),
                )),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: const ValueKey('add-lecture'),
                onPressed: () => _editLecture(subject),
                icon: const Icon(Icons.add),
                label: Text(l10n.lessonsAddLecture),
              ),
            ),

            // ------------------------------------------------ grades
            skin.sectionHeader(context, l10n.lessonsGrades),
            for (final item in items)
              KeyedSubtree(
                key: ValueKey('grade-item-${item.id}'),
                child: skin.itemRow(context, (
                  title: item.name,
                  done: false,
                  favourite: false,
                  subtitle: [
                    l10n.kindName(item.kind),
                    if (item.date != null) when(item.date, item.timeMinutes),
                    if (item.remindMinutes != null && item.date != null)
                      l10n.remindName(item.remindMinutes),
                  ].join(' · '),
                  leading: Icon(kindIcon(item.kind)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.lessonsScoreOf(
                          item.score == null ? '–' : l10n.number(item.score!),
                          l10n.number(item.fullMark),
                        ),
                        style: theme.textTheme.titleSmall,
                      ),
                      IconButton(
                        tooltip: l10n.lessonsDeleteGradeItem,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _deleteGradeItem(item),
                      ),
                    ],
                  ),
                  rating: null,
                  onTap: () => _editGradeItem(subject, item),
                )),
              ),
            Wrap(
              spacing: Spacing.md,
              runSpacing: Spacing.sm,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('add-grade-item'),
                  onPressed: () => _editGradeItem(subject),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.lessonsAddGradeItem),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('grade-needed'),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) =>
                        NeededDialog(items: items, scale: semester.grading),
                  ),
                  icon: const Icon(Icons.calculate_outlined),
                  label: Text(l10n.lessonsNeeded),
                ),
              ],
            ),
            if (subject.notes.isNotEmpty) ...[
              skin.sectionHeader(context, l10n.lessonsNotes),
              SelectableText(subject.notes),
            ],
          ],
        ),
      ),
    );
  }
}

/// The class reminder of a subject, as a dropdown button.
class _ReminderMenu extends StatelessWidget {
  const _ReminderMenu({required this.value, required this.onChanged});

  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final choices = [
      ...classRemindChoices,
      if (!classRemindChoices.contains(value)) value,
    ];
    return PopupMenuButton<int?>(
      key: const ValueKey('class-reminder'),
      tooltip: l10n.lessonsReminder,
      initialValue: value,
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final m in choices)
          CheckedPopupMenuItem(
            value: m,
            checked: m == value,
            child: Text(l10n.remindName(m)),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              value == null
                  ? Icons.notifications_off_outlined
                  : Icons.notifications_active_outlined,
              size: 20,
            ),
            const SizedBox(width: Spacing.sm),
            Text('${l10n.lessonsReminder}: ${l10n.remindName(value)}'),
          ],
        ),
      ),
    );
  }
}

/// "What do I need?": how much of what's left it takes to pass, or to reach
/// a grade the person picks.
class NeededDialog extends StatefulWidget {
  const NeededDialog({super.key, required this.items, required this.scale});

  final List<GradeItem> items;
  final GradingScale scale;

  @override
  State<NeededDialog> createState() => _NeededDialogState();
}

class _NeededDialogState extends State<NeededDialog> {
  late double _target = widget.scale.passMark;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final targets = <(String, double)>[
      (
        l10n.lessonsNeededPass(l10n.number(widget.scale.passMark)),
        widget.scale.passMark,
      ),
      for (final band in widget.scale.bands)
        if (band.min > widget.scale.passMark)
          ('${l10n.bandName(band)} (${l10n.number(band.min)}%)', band.min),
    ];
    final result = needed(widget.items, target: _target);
    final text = switch (result) {
      null => l10n.lessonsNeededNone,
      AlreadyThere() => l10n.lessonsNeededThere,
      OutOfReach() => l10n.lessonsNeededOut,
      NeedPoints(:final points, :final ofRemaining) => l10n.lessonsNeededPoints(
        l10n.number(points),
        l10n.number(ofRemaining),
        l10n.number(points * 100 / ofRemaining),
      ),
    };
    return AlertDialog(
      title: Text(l10n.lessonsNeeded),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.lessonsNeededTarget),
            const SizedBox(height: Spacing.sm),
            Wrap(
              spacing: Spacing.sm,
              runSpacing: Spacing.sm,
              children: [
                for (final (label, value) in targets)
                  ChoiceChip(
                    label: Text(label),
                    selected: _target == value,
                    onSelected: (_) => setState(() => _target = value),
                  ),
              ],
            ),
            const SizedBox(height: Spacing.lg),
            Text(
              text,
              key: const ValueKey('needed-result'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }
}
