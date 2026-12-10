import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';

void main() {
  testWidgets('a phone shows only the subtasks until the person picks', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view
      ..physicalSize = const Size(1170, 2532)
      ..devicePixelRatio = 3;
    expect(defaultTaskTapAction(), TaskTapAction.subtasksOnly);

    // Turned sideways it is still a phone.
    tester.view.physicalSize = const Size(2532, 1170);
    expect(defaultTaskTapAction(), TaskTapAction.subtasksOnly);
  });

  testWidgets('a computer opens the details and the subtasks', (tester) async {
    addTearDown(tester.view.reset);
    tester.view
      ..physicalSize = const Size(1920, 1080)
      ..devicePixelRatio = 1;
    expect(defaultTaskTapAction(), TaskTapAction.detailsAndSubtasks);
  });
}
