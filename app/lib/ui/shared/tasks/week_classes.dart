import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../state/providers.dart';
import '../lists/lessons/lesson_labels.dart';
import '../lists/lessons/mark_buttons.dart';
import '../lists/lists_skin.dart';
import '../lists/lists_tab.dart';
import '../theme/tokens.dart';
import 'labels.dart';

/// The "Classes this week" section of the Tasks tab (2.0.0): each of this
/// week's classes with Attended, Absent and Cancelled buttons, drawn with
/// the design's Lists [skin]. A marked class stays, marked; the section
/// starts over when the week does. A tap on the class opens its subject.
class WeekClasses extends ConsumerWidget {
  const WeekClasses({super.key, required this.skin});

  final ListsSkin skin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final classes = ref.watch(weekClassesProvider);
    final format = ref.watch(appSettingsProvider).timeFormat;
    final today = ref.watch(todayProvider);
    final marks = ref.watch(allClassMarksProvider).value ?? const <ClassMark>[];
    final markOf = {
      for (final m in marks) (m.subjectId, m.date, m.slotId): m.state,
    };
    final repo = ref.read(lessonRepositoryProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (:subject, semester: _, :at) in classes)
          KeyedSubtree(
            key: ValueKey('week-class-${subject.id}-${at.date}-${at.slot.id}'),
            child: _ClassRow(
              skin: skin,
              title: subject.name,
              subtitle: [
                if (at.date == today)
                  '${l10n.relativeDate(at.date, today)}, '
                      '${l10n.timeRange(at.slot, format)}'
                else
                  l10n.classTimeText(at.slot, format),
                if (at.slot.room case final room? when room.isNotEmpty) room,
              ].join(' · '),
              state: markOf[(subject.id, at.date, at.slot.id)],
              onMark: (state) =>
                  repo.markClass(subject.id, at.date, at.slot.id, state),
              onOpen: () => openListItemRequest(
                context,
                classTaskId(subject.id, at.slot.id),
                skin,
              ),
            ),
          ),
      ],
    );
  }
}

class _ClassRow extends StatelessWidget {
  const _ClassRow({
    required this.skin,
    required this.title,
    required this.subtitle,
    required this.state,
    required this.onMark,
    required this.onOpen,
  });

  final ListsSkin skin;
  final String title;
  final String subtitle;
  final MarkState? state;
  final ValueChanged<MarkState?> onMark;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final attended = state == MarkState.attended;
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.sm),
      child: skin.panel(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: onOpen,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.only(bottom: Spacing.sm),
                child: Row(
                  children: [
                    Icon(
                      attended ? Icons.check_circle : lessonsIcon,
                      color: attended ? theme.colorScheme.primary : null,
                    ),
                    const SizedBox(width: Spacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium,
                          ),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
            LabelledMarkButtons(state: state, onChanged: onMark),
          ],
        ),
      ),
    );
  }
}
