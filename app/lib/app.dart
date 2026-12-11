import 'platform/web_back.dart';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'assistant/assistant_sync.dart';
import 'data/app_settings.dart';
import 'desktop/desktop_shell.dart';
import 'l10n/app_localizations.dart';
import 'location/location_reminder_sync.dart';
import 'notifications/reminder_scheduler.dart';
import 'state/missed_repeats.dart';
import 'state/providers.dart';
import 'sync/sync_controller.dart';
import 'ui/designs/design.dart';
import 'ui/shared/assistant/assistant_action_listener.dart';
import 'ui/shared/common/storage_warning_bar.dart';
import 'ui/shared/settings/unlock_page.dart';
import 'ui/shared/settings/account_link_page.dart';
import 'ui/shared/update/update_listener.dart';
import 'ui/shared/web/add_to_home_screen_page.dart';
import 'ui/shared/web/browser_safe_area.dart';
import 'ui/shared/web/new_version_bar.dart';
import 'ui/shared/web/open_task_listener.dart';
import 'ui/shared/theme/design_fonts.dart';
import 'update/update_controller.dart';
import 'notifications/push_plan_uploader.dart';
import 'notifications/web_push_renewer.dart';
import 'photos/photo_providers.dart';

/// Root widget: theme, language/RTL and time format come from settings.
class TaskwiseApp extends ConsumerWidget {
  const TaskwiseApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final design = ref.watch(shownDesignProvider);
    final spec = designSpec(design);
    // Starts the reminder scheduler, missed repeats, location reminders,
    // Siri's inbox, the update checks, sync, photos and the web push renewal (kept
    // alive by these watches).
    ref
      ..watch(reminderSchedulerProvider)
      ..watch(pushPlanUploaderProvider)
      ..watch(webPushRenewerProvider)
      ..watch(missedRepeatsProvider)
      ..watch(assistantSyncProvider)
      ..watch(updateControllerProvider)
      ..watch(locationReminderSyncProvider)
      ..watch(photoServiceProvider)
      ..watch(syncControllerProvider);
    ref.listen(
      appSettingsProvider,
      (_, next) => DesktopShell.instance?.apply(next),
    );
    return MaterialApp(
      // A new design starts a fresh app (its own shell and pages). Flutter
      // can't animate between two designs' themes.
      key: ValueKey(design),
      // The browser's Back and the iPhone's edge swipe close the top page.
      navigatorObservers: [WebBackObserver.forDesign(design)],
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      scrollBehavior: const AppScrollBehavior(),
      theme: spec.light(),
      darkTheme: spec.dark(),
      themeMode: switch (settings.theme) {
        ThemePreference.system => ThemeMode.system,
        ThemePreference.light => ThemeMode.light,
        ThemePreference.dark => ThemeMode.dark,
      },
      locale: switch (settings.language) {
        AppLanguage.en => const Locale('en'),
        AppLanguage.ar => const Locale('ar'),
        null => null,
      },
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      // Until a language is chosen: Arabic systems get Arabic, others English.
      localeListResolutionCallback: (locales, supported) =>
          (locales ?? const []).any((l) => l.languageCode == 'ar')
          ? const Locale('ar')
          : const Locale('en'),
      // The time-format setting also drives the time picker's clock style.
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          alwaysUse24HourFormat: settings.timeFormat == TimeFormat.h24,
        ),
        child: BrowserSafeArea(
          // Tapping outside a text field closes the keyboard. Flutter only
          // does this for mouse clicks on iOS/Android, so the keyboard would
          // otherwise cover the bottom bar until a field is submitted.
          child: Actions(
            actions: {
              EditableTextTapOutsideIntent:
                  CallbackAction<EditableTextTapOutsideIntent>(
                    onInvoke: (intent) => intent.focusNode.unfocus(),
                  ),
            },
            child: child!,
          ),
        ),
      ),
      // The web-only parts (storage warning, new version, the iPhone Home
      // Screen guide, invite links, and the safe areas above) do nothing outside the
      // browser.
      home: UpdateListener(
        child: NewVersionBar(
          child: AssistantActionListener(
            child: StorageWarningBar(
              child: UnlockBar(
                child: AddToHomeScreenGate(
                  child: AccountLinkListener(
                    child: WebOpenTaskListener(child: spec.shell()),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Desktop scrolling: besides the wheel and the touchpad, lists can be
/// dragged with the mouse, and their scrollbars stay visible so they can be
/// grabbed (Flutter's desktop default allows neither).
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
  };

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final desktop = switch (getPlatform(context)) {
      TargetPlatform.windows ||
      TargetPlatform.linux ||
      TargetPlatform.macOS => true,
      _ => false,
    };
    if (!desktop || details.direction != AxisDirection.down) {
      return super.buildScrollbar(context, child, details);
    }
    return Scrollbar(
      controller: details.controller,
      thumbVisibility: true,
      interactive: true,
      child: child,
    );
  }
}
