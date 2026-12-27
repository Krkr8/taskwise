import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../state/providers.dart';

/// Focus for the quick add field, so a keyboard shortcut can reach it.
final quickAddFocusProvider = Provider<FocusNode>((ref) {
  final node = FocusNode(debugLabel: 'quick add');
  ref.onDispose(node.dispose);
  return node;
});

/// Focus for the task search field.
final searchFocusProvider = Provider<FocusNode>((ref) {
  final node = FocusNode(debugLabel: 'search');
  ref.onDispose(node.dispose);
  return node;
});

/// The keyboard shortcuts of a design's shell: Ctrl+N adds a task, Ctrl+F
/// searches, Ctrl+1, 2, 3 (and 4 with Lists shown) open the tabs in their
/// order, and Esc closes the task panel. Cmd works like Ctrl.
class AppShortcuts extends ConsumerWidget {
  const AppShortcuts({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void select(ShellTab tab) =>
        ref.read(shellTabProvider.notifier).select(tab);

    void focusField(FocusNode node) {
      select(ShellTab.tasks);
      // The Tasks page may only now be visible; focus after this frame.
      WidgetsBinding.instance.addPostFrameCallback((_) => node.requestFocus());
    }

    final bindings = <ShortcutActivator, VoidCallback>{};
    void both(LogicalKeyboardKey key, VoidCallback action) {
      bindings[SingleActivator(key, control: true)] = action;
      bindings[SingleActivator(key, meta: true)] = action;
    }

    both(
      LogicalKeyboardKey.keyN,
      () => focusField(ref.read(quickAddFocusProvider)),
    );
    both(
      LogicalKeyboardKey.keyF,
      () => focusField(ref.read(searchFocusProvider)),
    );
    const digits = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
    ];
    for (final (i, tab) in ref.watch(visibleShellTabsProvider).indexed) {
      both(digits[i], () => select(tab));
    }
    bindings[const SingleActivator(LogicalKeyboardKey.escape)] = () {
      if (ref.read(selectedTaskIdProvider) != null) {
        ref.read(selectedTaskIdProvider.notifier).select(null);
      }
    };
    return CallbackShortcuts(
      bindings: bindings,
      // A scope, not a plain Focus: leaving a text field with a click gives
      // the focus to the nearest scope, which has to be inside the shortcuts.
      child: FocusScope(autofocus: true, child: child),
    );
  }
}
