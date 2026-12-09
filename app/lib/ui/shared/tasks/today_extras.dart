import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../state/providers.dart';
import '../lists/lessons/lesson_labels.dart';
import '../lists/lessons/mark_buttons.dart';
import '../lists/lists_skin.dart';
import '../lists/lists_tab.dart';
import 'labels.dart';

/// The Today strip: today's classes (marked with one tap), new episodes
/// and exams, drawn with the design's Lists [skin]. They never become
/// tasks; a tap opens the subject or the series.
class TodayExtras extends ConsumerWidget {
  const TodayExtras({super.key, required this.skin});

  final ListsSkin skin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final extras = ref.watch(todayExtrasProvider);
    final format = ref.watch(appSettingsProvider).timeFormat;
    final marks = ref.watch(allClassMarksProvider).value ?? const <ClassMark>[];
    final repo = ref.read(lessonRepositoryProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final extra in extras)
          KeyedSubtree(
            key: ValueKey('today-extra-${extra.id}'),
            child: skin.itemRow(context, (
              title: extra.title,
              done: false,
              favourite: false,
              subtitle: [
                switch (extra.kind) {
                  TodayExtraKind.lesson => l10n.todayClass,
                  TodayExtraKind.episode => l10n.todayEpisode,
                  TodayExtraKind.exam => l10n.todayExam,
                },
                if (extra.minutes case final m?) l10n.clockTime(m, format),
                ?extra.detail,
              ].join(' · '),
              leading: Icon(switch (extra.kind) {
                TodayExtraKind.lesson => lessonsIcon,
                TodayExtraKind.episode => Icons.live_tv_outlined,
                TodayExtraKind.exam => Icons.assignment_outlined,
              }),
              trailing: switch (extra.lesson) {
                null => null,
                (:final subject, :final at) => MarkButtons(
                  state: marks
                      .where(
                        (m) =>
                            m.subjectId == subject.id &&
                            m.date == at.date &&
                            m.slotId == at.slot.id,
                      )
                      .firstOrNull
                      ?.state,
                  onChanged: (state) =>
                      repo.markClass(subject.id, at.date, at.slot.id, state),
                ),
              },
              rating: null,
              onTap: () => openListItemRequest(context, extra.id, skin),
            )),
          ),
      ],
    );
  }
}
