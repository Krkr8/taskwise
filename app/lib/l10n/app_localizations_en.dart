// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Taskwise';

  @override
  String get navTasks => 'Tasks';

  @override
  String get navSettings => 'Settings';

  @override
  String get quickAddHint => 'Add a task and press Enter';

  @override
  String get searchHint => 'Search tasks';

  @override
  String get filter => 'Filter';

  @override
  String filterWithCount(int count) {
    return 'Filter ($count active)';
  }

  @override
  String get clearFilters => 'Clear filters';

  @override
  String get sortBy => 'Sort by';

  @override
  String get sortDueDate => 'Due date';

  @override
  String get sortPriority => 'Priority';

  @override
  String get sortTitle => 'Title';

  @override
  String get sortCreated => 'Recently added';

  @override
  String get sortManual => 'My order';

  @override
  String get openLink => 'Open link';

  @override
  String get linkFailed => 'Couldn\'t open the link.';

  @override
  String get groupOverdue => 'Overdue';

  @override
  String get groupToday => 'Today';

  @override
  String get groupTomorrow => 'Tomorrow';

  @override
  String get groupThisWeek => 'This week';

  @override
  String get groupLater => 'Later';

  @override
  String get groupNoDate => 'No date';

  @override
  String get groupCompleted => 'Completed';

  @override
  String groupHeaderSemantics(String group, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$group, $count tasks. Tap to expand or collapse.',
      one: '$group, 1 task. Tap to expand or collapse.',
    );
    return '$_temp0';
  }

  @override
  String get emptyTasks => 'No tasks yet. Add your first one above.';

  @override
  String get emptyFiltered => 'No tasks match your search or filters.';

  @override
  String get loadError => 'Something went wrong while loading.';

  @override
  String get today => 'Today';

  @override
  String get tomorrow => 'Tomorrow';

  @override
  String get yesterday => 'Yesterday';

  @override
  String markDone(String title) {
    return 'Mark \"$title\" as done';
  }

  @override
  String markNotDone(String title) {
    return 'Mark \"$title\" as not done';
  }

  @override
  String subtaskProgress(int done, int total) {
    return '$done/$total';
  }

  @override
  String get taskDeleted => 'Task deleted';

  @override
  String get undo => 'Undo';

  @override
  String taskMoved(String date) {
    return 'Moved. New date: $date';
  }

  @override
  String get selectTaskHint => 'Select a task to see its details.';

  @override
  String get taskNotFound => 'This task no longer exists.';

  @override
  String get close => 'Close';

  @override
  String get titleLabel => 'Title';

  @override
  String get notesLabel => 'Notes';

  @override
  String get dueDate => 'Due date';

  @override
  String get noDueDate => 'No due date';

  @override
  String get dueTime => 'Time';

  @override
  String get allDay => 'All day';

  @override
  String get addTime => 'Add time';

  @override
  String get clearDueDate => 'Clear due date';

  @override
  String get clearDueTime => 'Clear time';

  @override
  String get priority => 'Priority';

  @override
  String get priorityNone => 'None';

  @override
  String get priorityLow => 'Low';

  @override
  String get priorityMedium => 'Medium';

  @override
  String get priorityHigh => 'High';

  @override
  String get category => 'Category';

  @override
  String get noCategory => 'No category';

  @override
  String get tags => 'Tags';

  @override
  String get addTag => 'Add tag';

  @override
  String get tagName => 'Tag name';

  @override
  String removeTag(String name) {
    return 'Remove tag $name';
  }

  @override
  String get subtasks => 'Subtasks';

  @override
  String get addSubtaskHint => 'Add a subtask';

  @override
  String get renameSubtask => 'Rename subtask';

  @override
  String get deleteSubtask => 'Delete subtask';

  @override
  String get reorderSubtask => 'Drag to reorder';

  @override
  String get deleteTask => 'Delete task';

  @override
  String get markTaskDone => 'Mark as done';

  @override
  String get markTaskNotDone => 'Mark as not done';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get theme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get language => 'Language';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageArabic => 'العربية';

  @override
  String get settingsDateTime => 'Date & time';

  @override
  String get weekStartsOn => 'Week starts on';

  @override
  String get sunday => 'Sunday';

  @override
  String get saturday => 'Saturday';

  @override
  String get monday => 'Monday';

  @override
  String get timeFormat => 'Time format';

  @override
  String get timeFormat12 => '12-hour';

  @override
  String get timeFormat24 => '24-hour';

  @override
  String get settingsOrganize => 'Organize';

  @override
  String get categories => 'Categories';

  @override
  String get manageCategoriesSubtitle =>
      'Add, rename, recolor or delete categories';

  @override
  String get addCategory => 'Add category';

  @override
  String get editCategory => 'Edit category';

  @override
  String get categoryName => 'Name';

  @override
  String get color => 'Color';

  @override
  String colorOption(int index) {
    return 'Color $index';
  }

  @override
  String get noCategoriesYet => 'No categories yet.';

  @override
  String deleteCategoryTitle(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get deleteCategoryBody =>
      'Tasks in this category will have no category.';

  @override
  String get cancel => 'Cancel';

  @override
  String get tryAgain => 'Try again';

  @override
  String get save => 'Save';

  @override
  String get add => 'Add';

  @override
  String get delete => 'Delete';

  @override
  String get edit => 'Edit';

  @override
  String get repeat => 'Repeat';

  @override
  String get repeatNone => 'Does not repeat';

  @override
  String get repeatDaily => 'Daily';

  @override
  String get repeatWeekdays => 'Every weekday';

  @override
  String repeatWeeklyOn(String day) {
    return 'Weekly on $day';
  }

  @override
  String repeatMonthlyOnDay(int day) {
    return 'Monthly on day $day';
  }

  @override
  String repeatMonthlyOnNth(String nth, String weekday) {
    return 'Monthly on the $nth $weekday';
  }

  @override
  String repeatYearlyOn(String date) {
    return 'Yearly on $date';
  }

  @override
  String get repeatCustom => 'Custom…';

  @override
  String get repeatCustomTitle => 'Custom repeat';

  @override
  String everyNDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count days',
      one: 'Every day',
    );
    return '$_temp0';
  }

  @override
  String everyNWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count weeks',
      one: 'Every week',
    );
    return '$_temp0';
  }

  @override
  String everyNMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count months',
      one: 'Every month',
    );
    return '$_temp0';
  }

  @override
  String everyNYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count years',
      one: 'Every year',
    );
    return '$_temp0';
  }

  @override
  String repeatOnDays(String base, String days) {
    return '$base on $days';
  }

  @override
  String repeatOnMonthDay(String base, int day) {
    return '$base on day $day';
  }

  @override
  String repeatOnNth(String base, String nth, String weekday) {
    return '$base on the $nth $weekday';
  }

  @override
  String repeatOnDate(String base, String date) {
    return '$base on $date';
  }

  @override
  String repeatUntil(String summary, String date) {
    return '$summary, until $date';
  }

  @override
  String repeatTimes(String summary, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$summary, $count times',
      one: '$summary, once',
    );
    return '$_temp0';
  }

  @override
  String get ordinal1 => 'first';

  @override
  String get ordinal2 => 'second';

  @override
  String get ordinal3 => 'third';

  @override
  String get ordinal4 => 'fourth';

  @override
  String get ordinalLast => 'last';

  @override
  String get repeatEvery => 'Every';

  @override
  String unitDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'days',
      one: 'day',
    );
    return '$_temp0';
  }

  @override
  String unitWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'weeks',
      one: 'week',
    );
    return '$_temp0';
  }

  @override
  String unitMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'months',
      one: 'month',
    );
    return '$_temp0';
  }

  @override
  String unitYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'years',
      one: 'year',
    );
    return '$_temp0';
  }

  @override
  String get repeatOn => 'On';

  @override
  String monthlyByDay(int day) {
    return 'On day $day';
  }

  @override
  String monthlyByNth(String nth, String weekday) {
    return 'On the $nth $weekday';
  }

  @override
  String get repeatEnds => 'Ends';

  @override
  String get endsNever => 'Never';

  @override
  String endsOnDate(String date) {
    return 'On $date';
  }

  @override
  String get endsAfter => 'After';

  @override
  String endsTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'times',
      one: 'time',
    );
    return '$_temp0';
  }

  @override
  String get repeatingTask => 'Repeating task';

  @override
  String doneNextOn(String date) {
    return 'Done. Next: $date';
  }

  @override
  String get doneSeriesEnded => 'Done. That was the last one.';

  @override
  String get skip => 'Skip';

  @override
  String get skippedLabel => 'Skipped';

  @override
  String taskSkipped(String title) {
    return 'Skipped “$title”';
  }

  @override
  String skippedNextOn(String date) {
    return 'Skipped. Next: $date';
  }

  @override
  String get skippedSeriesEnded => 'Skipped. That was the last one.';

  @override
  String get openDetails => 'Open details';

  @override
  String get showSubtasks => 'Show subtasks';

  @override
  String get hideSubtasks => 'Hide subtasks';

  @override
  String get settingsTasks => 'Tasks';

  @override
  String get taskTapAction => 'Tapping a task with subtasks';

  @override
  String get taskTapDetailsAndSubtasks => 'Open details and show subtasks';

  @override
  String get taskTapSubtasksOnly => 'Show subtasks only';

  @override
  String get taskTapDetailsOnly => 'Open details only';

  @override
  String get openNewTaskDetails => 'Open details of a new task';

  @override
  String get openNewTaskDetailsHint =>
      'After you add a task, its details open so you can set the date, reminders and more.';

  @override
  String get navCalendar => 'Calendar';

  @override
  String get calendarWeek => 'Week';

  @override
  String get calendarMonth => 'Month';

  @override
  String get calendarThisMonth => 'This month';

  @override
  String get previousWeek => 'Previous week';

  @override
  String get nextWeek => 'Next week';

  @override
  String get previousMonth => 'Previous month';

  @override
  String get nextMonth => 'Next month';

  @override
  String get addTask => 'Add task';

  @override
  String addTaskOn(String date) {
    return 'Add a task on $date';
  }

  @override
  String get newTaskHint => 'Task title';

  @override
  String moreTasks(int count) {
    return '+$count';
  }

  @override
  String get noTasksThisDay => 'No tasks on this day.';

  @override
  String upcomingOccurrence(String title) {
    return 'Upcoming repeat of \"$title\"';
  }

  @override
  String get reminders => 'Reminders';

  @override
  String get addReminder => 'Add reminder';

  @override
  String get reminderAtDueTime => 'At due time';

  @override
  String reminderBefore(String duration) {
    return '$duration before';
  }

  @override
  String durationMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String durationHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String durationDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get reminderCustom => 'Custom date & time…';

  @override
  String get reminderNeedsDueDate =>
      'Set a due date to add reminders before it.';

  @override
  String get removeReminder => 'Remove reminder';

  @override
  String get hasReminders => 'Has reminders';

  @override
  String get notificationsDenied =>
      'Notifications are off for Taskwise. Turn them on in the phone\'s Settings to get reminders.';

  @override
  String get notifDone => 'Done';

  @override
  String notifSnooze(String duration) {
    return 'Snooze $duration';
  }

  @override
  String snoozeMinutesShort(int count) {
    return '$count min';
  }

  @override
  String get notifReminder => 'Reminder';

  @override
  String get notifOpen => 'Open';

  @override
  String get notifChannel => 'Reminders';

  @override
  String notifDue(String when) {
    return 'Due: $when';
  }

  @override
  String notifEpisodeOut(String when) {
    return 'Comes out: $when';
  }

  @override
  String notifClassAt(String when) {
    return 'Class: $when';
  }

  @override
  String notifExamAt(String when) {
    return 'Exam: $when';
  }

  @override
  String notifSnoozed(String when) {
    return 'Snoozed · Due: $when';
  }

  @override
  String get settingsNotifications => 'Notifications';

  @override
  String get defaultReminder => 'Default reminder (when a task gets a time)';

  @override
  String get defaultReminderNone => 'None';

  @override
  String get defaultReminderAtDue => 'At due time';

  @override
  String get defaultReminderMin15 => '15 min before';

  @override
  String get snoozeOptions => 'Snooze options (up to 3)';

  @override
  String minutesShort(int count) {
    return '$count min';
  }

  @override
  String get allDayReminderTime => 'All-day tasks remind at';

  @override
  String get settingsBackground => 'Background';

  @override
  String get keepRunning => 'Keep running when the window is closed';

  @override
  String get keepRunningHint =>
      'Reminders only appear while Taskwise is running. Closing the window keeps it in the tray.';

  @override
  String get startOnLogin => 'Start when I log in';

  @override
  String get linuxTrayHint =>
      'On GNOME the tray icon needs the AppIndicator extension. Without it, open Taskwise from the app menu to bring the window back.';

  @override
  String get trayShow => 'Show Taskwise';

  @override
  String get trayQuit => 'Quit Taskwise';

  @override
  String get settingsSync => 'Sync';

  @override
  String get syncNotConnectedHint =>
      'Keep your tasks the same on all your devices through your own Taskwise server.';

  @override
  String get syncConnect => 'Connect to your server';

  @override
  String syncSignedInAs(String username) {
    return 'Signed in as $username';
  }

  @override
  String syncStatusSynced(String when) {
    return 'Synced $when';
  }

  @override
  String get syncStatusNever => 'Not synced yet';

  @override
  String get syncStatusSyncing => 'Syncing…';

  @override
  String get syncStatusOffline =>
      'Offline. Changes will sync when the server can be reached.';

  @override
  String get syncStatusSignedOut =>
      'Signed out. Sign in again to keep syncing.';

  @override
  String get syncStatusLocked =>
      'Locked. Enter your encryption key to sync this device.';

  @override
  String get syncStatusEncryptionOff =>
      'Encryption was turned off. Syncing has stopped here.';

  @override
  String get syncStatusPaused =>
      'Your account is paused. Ask the person who runs your server.';

  @override
  String syncStatusError(String message) {
    return 'Sync problem: $message';
  }

  @override
  String get syncNow => 'Sync now';

  @override
  String get syncSignOut => 'Sign out';

  @override
  String syncSignOutConfirm(String server) {
    return 'Sign out of $server? This device stops syncing. Your tasks stay on it.';
  }

  @override
  String syncSignOutConfirmWeb(String server) {
    return 'Sign out of $server? This browser stops syncing.';
  }

  @override
  String get syncSignOutRemoveData => 'Also remove my tasks from this browser';

  @override
  String get syncSignInAgain => 'Sign in again';

  @override
  String get timeJustNow => 'just now';

  @override
  String timeMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count min ago',
      one: '1 min ago',
    );
    return '$_temp0';
  }

  @override
  String timeHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours ago',
      one: '1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String timeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days ago',
      one: 'yesterday',
    );
    return '$_temp0';
  }

  @override
  String get signInTitle => 'Connect to your server';

  @override
  String get signInServer => 'Server address';

  @override
  String get signInServerHint => 'e.g. your-app.vercel.app';

  @override
  String get signInUsername => 'Username';

  @override
  String get signInPassword => 'Password';

  @override
  String get signInDeviceName => 'Name of this device';

  @override
  String get signInButton => 'Sign in';

  @override
  String get signInCreateAccount =>
      'Is it a new server of yours? Create its account';

  @override
  String get signInCreateAccountHelp =>
      'Enter the setup secret you set on the server (SETUP_SECRET). Choose a password of at least 10 characters.';

  @override
  String get signInSetupSecret => 'Setup secret';

  @override
  String get signInCreateButton => 'Create account and sign in';

  @override
  String get signInHaveAccount => 'I already have an account';

  @override
  String get accountLinkHint =>
      'Do you have a link from your other device, an invite or a password link?';

  @override
  String get accountLinkHave => 'I have a link';

  @override
  String get accountLinkPasteTitle => 'Paste your link';

  @override
  String get accountLinkPasteLabel => 'Your link';

  @override
  String get accountLinkPasteError =>
      'That isn\'t a Taskwise link. Copy the whole link and try again.';

  @override
  String get accountLinkOpen => 'Continue';

  @override
  String get linkCopied => 'Link copied';

  @override
  String get linkInvalid =>
      'This link doesn\'t work any more. It was used already, or it\'s too old. Ask for a new one.';

  @override
  String get inviteRequestTitle => 'Ask for an invite';

  @override
  String get inviteRequestIntro =>
      'No account yet? Ask the person who runs the server. If they invite you, you get an email with a link.';

  @override
  String get inviteRequestName => 'Your name';

  @override
  String get inviteRequestEmail => 'Your email address';

  @override
  String get inviteRequestEmailError =>
      'That doesn\'t look like an email address.';

  @override
  String get inviteRequestPrivacy =>
      'Your name and email address go to the person who runs the server, by email. The server doesn\'t keep them.';

  @override
  String get inviteRequestSend => 'Send request';

  @override
  String get inviteRequestSent => 'Your request is on its way';

  @override
  String inviteRequestSentText(String email) {
    return 'The answer comes to $email. When you have a link, open it, or choose “I have a link” here.';
  }

  @override
  String get inviteRequestOff =>
      'This server doesn\'t take requests. Ask the person who runs it for a link.';

  @override
  String get inviteRequestTooMany =>
      'This server got too many requests. Try again later.';

  @override
  String get inviteRequestFailed =>
      'The server couldn\'t send your request. Try again later, or ask the person who runs it for a link.';

  @override
  String get inviteTitle => 'Welcome to Taskwise';

  @override
  String inviteIntro(String server) {
    return 'You\'re invited to $server. Choose a username and a password for your account.';
  }

  @override
  String get inviteCreate => 'Create my account';

  @override
  String get inviteCreated =>
      'Your account is ready. You only need to sign in.';

  @override
  String get inviteUsernameTaken =>
      'That username is taken. Choose another one.';

  @override
  String get inviteServerFull =>
      'This server has no room for more accounts. Tell the person who runs it.';

  @override
  String inviteSignedIn(String username, String server) {
    return 'You\'re already signed in as $username on $server. To use this invite, sign out first.';
  }

  @override
  String get inviteForAppHelp =>
      'Is Taskwise installed on this device? Copy the invite, then choose Connect and “I have a link” in the app.';

  @override
  String get inviteForApp => 'Copy the invite for the app';

  @override
  String get resetTitle => 'New password';

  @override
  String resetIntro(String username, String server) {
    return 'Choose a new password for $username on $server.';
  }

  @override
  String get resetSignOut => 'Sign out all my devices';

  @override
  String get resetButton => 'Set password';

  @override
  String get resetDone =>
      'Your password is changed. Use it the next time you sign in.';

  @override
  String get forgotPassword => 'Forgot your password?';

  @override
  String get forgotPasswordText =>
      'Ask the person who invited you for a password link. It lets you choose a new password.\n\nIs it your own server? You can set a new password with its setup secret.';

  @override
  String get forgotPasswordOwner => 'It\'s my server';

  @override
  String get ownerResetHelp =>
      'Enter the setup secret you set on the server (SETUP_SECRET), and a new password for your account.';

  @override
  String get ownerResetButton => 'Set password and sign in';

  @override
  String get encryptionTitle => 'Encryption';

  @override
  String get encryptionStatusOff => 'Off';

  @override
  String get encryptionStatusOn => 'On. Only your devices can read your tasks.';

  @override
  String get encryptionIntro =>
      'Lock your tasks with a key before they leave your device, so that nobody can read them on the server. Not even the person who runs it.';

  @override
  String get encryptionPointKey =>
      'You choose an encryption key and enter it once on each device.';

  @override
  String get encryptionPointLoss =>
      'If you lose the key, the recovery code and all your devices, your tasks are gone for good. Nobody can bring them back.';

  @override
  String get encryptionPointDevices =>
      'All your devices need Taskwise 1.8.0 or newer. Older ones stop syncing.';

  @override
  String get encryptionPointVisible =>
      'The server still knows how many tasks you have, when you change them and when your browser should remind you.';

  @override
  String get encryptionTurnOn => 'Turn on encryption';

  @override
  String get encryptionKey => 'Encryption key';

  @override
  String get encryptionKeyAgain => 'Encryption key again';

  @override
  String get encryptionKeyHint =>
      'At least 12 characters. Four random words are a good key.';

  @override
  String get encryptionKeyTooShort => 'At least 12 characters';

  @override
  String get encryptionKeyMismatch => 'The two keys aren\'t the same.';

  @override
  String get encryptionKeyIsPassword =>
      'Choose a key that isn\'t your password. The server sees your password when you sign in.';

  @override
  String get encryptionPassword => 'Your Taskwise password';

  @override
  String get encryptionContinue => 'Continue';

  @override
  String get encryptionShowKey => 'Show key';

  @override
  String get encryptionHideKey => 'Hide key';

  @override
  String get recoveryTitle => 'Save your recovery code';

  @override
  String get recoveryText =>
      'If you forget your encryption key, this code opens your tasks. Write it down, or save it somewhere safe. Taskwise won\'t show it again.';

  @override
  String get recoveryCopy => 'Copy the code';

  @override
  String get recoveryCopied => 'Recovery code copied';

  @override
  String get recoveryConfirm => 'The last 4 characters of the code';

  @override
  String get recoveryConfirmWrong =>
      'That isn\'t how the code ends. Save it first, then type its last 4 characters.';

  @override
  String get encryptionTurnedOn => 'Encryption is on';

  @override
  String get encryptionOnText =>
      'Only your devices can read your tasks. When you sign in on a new device, enter your encryption key there.';

  @override
  String get encryptionChangeKey => 'Change the encryption key';

  @override
  String get encryptionChangeKeyHint =>
      'Also if you forgot it. You get a new recovery code too.';

  @override
  String get encryptionChangeKeyText =>
      'The old key and the old recovery code stop working. Your devices stay unlocked.';

  @override
  String get encryptionKeyChanged => 'Encryption key changed';

  @override
  String get encryptionTurnOff => 'Turn off encryption';

  @override
  String get encryptionTurnOffText =>
      'Your tasks become readable on the server again. Your other devices ask before they sync without encryption.';

  @override
  String get encryptionTurnedOff => 'Encryption is off';

  @override
  String get encryptionServerOld =>
      'Your server doesn\'t have encryption yet. Ask the person who runs it to update it.';

  @override
  String get encryptionAlreadyOn =>
      'Encryption was just turned on on another device. Go back and enter that key.';

  @override
  String get unlockTitle => 'Unlock your tasks';

  @override
  String get unlockText =>
      'Your account is encrypted. Enter your encryption key or your recovery code, once on this device.';

  @override
  String get unlockField => 'Encryption key or recovery code';

  @override
  String get unlockButton => 'Unlock';

  @override
  String get unlockWrong =>
      'That isn\'t your encryption key or your recovery code.';

  @override
  String get unlockDone => 'Unlocked';

  @override
  String get unlockForgot => 'Forgot it?';

  @override
  String get unlockForgotText =>
      'Is one of your other devices unlocked? Open Settings → Sync → Encryption there and change the key. Then enter the new one here.\n\nYour recovery code works too.\n\nIf you have neither, start over: the encrypted tasks on the server are deleted, encryption is turned off, and the tasks on this device are uploaded again. Tasks that aren\'t on any of your devices are lost.';

  @override
  String get startOver => 'Start over';

  @override
  String get startOverTitle => 'Delete the encrypted tasks?';

  @override
  String get startOverText =>
      'This deletes your encrypted tasks on the server. It can\'t be undone. The tasks on this device stay.';

  @override
  String get encryptionOffTitle => 'Encryption was turned off';

  @override
  String get encryptionOffText =>
      'Your server says that your account isn\'t encrypted any more.\n\nDid you turn it off or start over on another device? Then turn it off here too. Your tasks are uploaded without encryption.\n\nIf it wasn\'t you, sign out and ask the person who runs your server.';

  @override
  String get encryptionOffAccept => 'Turn it off here too';

  @override
  String get encryptionOffShow => 'What now?';

  @override
  String get changePassword => 'Change password';

  @override
  String get currentPassword => 'Current password';

  @override
  String get newPassword => 'New password';

  @override
  String get wrongCurrentPassword => 'That isn\'t your current password.';

  @override
  String get passwordSignOutOthers => 'Sign out my other devices';

  @override
  String get passwordChanged => 'Password changed';

  @override
  String get passwordShow => 'Show password';

  @override
  String get passwordHide => 'Hide password';

  @override
  String get otherAccountTitle => 'There are tasks from another account here';

  @override
  String get otherAccountText =>
      'Someone else signed in on this device before, and their tasks are still on it.\n\nRemove them from this device, or add them to the account you\'re signing in to?\n\nRemoving keeps what their account already has. Changes that haven\'t synced yet are lost.';

  @override
  String get otherAccountMerge => 'Add them to my account';

  @override
  String get otherAccountRemove => 'Remove from this device';

  @override
  String get fieldRequired => 'Required';

  @override
  String get passwordTooShort => 'At least 10 characters';

  @override
  String get signInErrorUnreachable =>
      'Can\'t reach the server. Check the address and your connection.';

  @override
  String get signInErrorNeedsHttps =>
      'This server must use https:// to work in the browser';

  @override
  String get signInErrorBlockedInBrowser =>
      'Can\'t reach this server from the browser. If it\'s yours, update it to Taskwise 1.3.0 or later.';

  @override
  String get signInErrorBadAddress =>
      'That doesn\'t look like a server address.';

  @override
  String get signInErrorNotTaskwise =>
      'That address answered, but it isn\'t a Taskwise server.';

  @override
  String get signInErrorWrongPassword => 'Wrong username or password.';

  @override
  String signInErrorRateLimited(int minutes) {
    return 'Too many failed tries. Try again in $minutes min.';
  }

  @override
  String get signInErrorWrongSecret => 'Wrong setup secret.';

  @override
  String get signInErrorAccountExists =>
      'The account already exists. Sign in instead.';

  @override
  String get signInErrorSetupDisabled =>
      'Account setup is turned off on the server (SETUP_SECRET isn\'t set).';

  @override
  String signInErrorOther(String message) {
    return 'Something went wrong: $message';
  }

  @override
  String get syncBannerText =>
      'Sync your devices: connect to your Taskwise server.';

  @override
  String get syncBannerConnect => 'Connect';

  @override
  String get syncBannerLater => 'Not now';

  @override
  String get devicesTitle => 'Devices';

  @override
  String get devicesSubtitle => 'Add, rename or remove your devices';

  @override
  String get deviceThis => 'This device';

  @override
  String deviceLastSeen(String when) {
    return 'Last seen $when';
  }

  @override
  String get deviceRename => 'Rename';

  @override
  String get deviceName => 'Device name';

  @override
  String get deviceRemove => 'Remove';

  @override
  String deviceRemoveConfirm(String name) {
    return 'Remove $name? It stops syncing until it signs in again.';
  }

  @override
  String get addDevice => 'Add a device';

  @override
  String get addDeviceIntro =>
      'On the new device, scan this with the camera, or open the link.';

  @override
  String get addDeviceQr => 'QR code with the link for the new device';

  @override
  String get addDeviceForApp =>
      'For the Windows, Linux or Android app: copy the link, then choose Connect and “I have a link” in the app.';

  @override
  String get addDeviceHint =>
      'The link works once, for 10 minutes. Keep this page open: it asks you before the new device gets in.';

  @override
  String get addDeviceServerOld =>
      'Your server is too old for this. Update it, or sign in on the new device with your password.';

  @override
  String get addDeviceAsk => 'Let this device in?';

  @override
  String get addDeviceNumber => 'The new device has to show this number:';

  @override
  String get addDeviceNumberHelp =>
      'Another number, or not your device? Choose No.';

  @override
  String get addDeviceYes => 'Let it in';

  @override
  String get addDeviceNo => 'No';

  @override
  String addDeviceDone(String name) {
    return '$name is signed in.';
  }

  @override
  String get addDeviceDoneKey =>
      'Enter your encryption key there to see your tasks.';

  @override
  String get addDeviceOver =>
      'This link doesn\'t work any more. No device got in.';

  @override
  String get addDeviceAgain => 'Make a new link';

  @override
  String get joinTitle => 'Add this device';

  @override
  String joinIntro(String username, String server) {
    return 'Sign in as $username on $server. Your other device asks you whether to let this one in.';
  }

  @override
  String get joinWaiting => 'Look at your other device';

  @override
  String get joinWaitingText =>
      'It shows the number below. Choose “Let it in” there.';

  @override
  String get joinOver =>
      'This link doesn\'t work any more: it was used or refused, or it is too old. Make a new one on your other device.';

  @override
  String get joinSameDevice =>
      'This device made the link. Open it on the new one.';

  @override
  String joinSignedIn(String username, String server) {
    return 'This device is already signed in as $username on $server. To use the link, sign out first.';
  }

  @override
  String get joinForAppHelp =>
      'Is Taskwise installed on this device? Copy the link, then choose Connect and “I have a link” in the app.';

  @override
  String get joinForApp => 'Copy the link for the app';

  @override
  String get deviceActionFailed =>
      'Couldn\'t reach the server. Try again when you\'re online.';

  @override
  String get notifyOn => 'Notify on';

  @override
  String get notifyAllDevices => 'All devices';

  @override
  String get notifyNotificationsOff => 'notifications off';

  @override
  String get notifyNoDevice =>
      'No device chosen: this task won\'t remind anywhere.';

  @override
  String get notNotifiedHere => 'Doesn\'t remind on this device';

  @override
  String get notifTestButton => 'Send a test notification';

  @override
  String get webNotifUnsupported => 'This browser can\'t show notifications.';

  @override
  String get webNotifNeedsHomeScreen =>
      'Add Taskwise to your Home Screen first, then turn on notifications there.';

  @override
  String get webNotifHowToAdd => 'How to add it';

  @override
  String get webNotifNotConfigured =>
      'This server isn\'t set up for reminders yet.';

  @override
  String get webNotifSetupLink => 'How to set it up';

  @override
  String get webNotifDenied =>
      'Notifications are blocked for this site. Allow them in the browser\'s settings.';

  @override
  String get webNotifSignIn =>
      'Sign in to your server first, then turn on notifications here.';

  @override
  String get webNotifTurnOn => 'Turn on notifications in this browser';

  @override
  String get webNotifOn => 'Notifications are on in this browser.';

  @override
  String webNotifPlannedUntil(String date) {
    return 'Reminders planned until $date';
  }

  @override
  String get webNotifNoUpcoming => 'No upcoming reminders';

  @override
  String get webNotifTurnOff => 'Turn off';

  @override
  String get webNotifFailed =>
      'Couldn\'t turn on notifications. Check your connection and try again.';

  @override
  String get webNotifTurnOffFailed =>
      'Couldn\'t turn off notifications. Try again.';

  @override
  String get webNotifPlanFailed =>
      'Reminders couldn\'t be planned on the server. They\'ll be retried.';

  @override
  String get notifTestBody => 'Notifications work on this device.';

  @override
  String get notifTestDenied =>
      'Notifications are turned off for Taskwise. Turn them on in the system settings.';

  @override
  String get notifTestSent =>
      'Sent. If nothing appeared, check the system\'s notification settings (and Focus / Do Not Disturb).';

  @override
  String get reminderPassed => 'time passed';

  @override
  String get deviceMain => 'Main device';

  @override
  String get devicesMainHint =>
      'The main device manages the others: only it can remove or rename them.';

  @override
  String get deviceMakeMain => 'Make main device';

  @override
  String deviceMakeMainConfirm(String name) {
    return 'Make $name the main device? This device then can\'t remove or rename other devices any more.';
  }

  @override
  String get deviceClaimMain => 'Make this the main device';

  @override
  String get deviceClaimMainHelp =>
      'If the main device is lost, enter your account password to make this one the main device.';

  @override
  String get deviceWrongPassword => 'Wrong password.';

  @override
  String get peopleTitle => 'People';

  @override
  String get peopleSubtitle => 'Invite people to your server';

  @override
  String get peopleHint =>
      'Everyone has their own account and their own tasks. Nobody sees yours, and you don\'t see theirs here.';

  @override
  String get peopleInvite => 'Invite someone';

  @override
  String get peopleInviteLabel => 'Who is it for?';

  @override
  String get peopleInviteLabelHelp =>
      'Only you see this. You can leave it empty.';

  @override
  String get peopleMakeLink => 'Make a link';

  @override
  String get copyLink => 'Copy link';

  @override
  String get peopleInviteReady => 'Your invite is ready';

  @override
  String peopleInviteReadyText(String date) {
    return 'Send this link to one person. It works once, until $date. You can\'t see it again after closing this.';
  }

  @override
  String get peopleInviteOpen => 'Invite';

  @override
  String peopleInviteFor(String name) {
    return 'Invite for $name';
  }

  @override
  String peopleInviteExpires(String date) {
    return 'Not used yet. Works until $date';
  }

  @override
  String get peopleInviteCancel => 'Cancel invite';

  @override
  String get peopleInviteCancelText => 'The link you sent stops working.';

  @override
  String get peopleInviteCancelConfirm => 'Cancel the invite';

  @override
  String get peopleYou => 'You';

  @override
  String peopleDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count devices',
      one: '1 device',
      zero: 'No devices',
    );
    return '$_temp0';
  }

  @override
  String get peopleNeverSeen => 'Never signed in';

  @override
  String get peoplePaused => 'Paused';

  @override
  String peopleDeletedOn(String date) {
    return 'Removed. Their tasks are deleted on $date';
  }

  @override
  String get assistantsTitle => 'Connected assistants';

  @override
  String get assistantsSubtitle => 'What Claude may see and change';

  @override
  String get assistantsHint =>
      'Assistants that can use your tasks. You connect one in its own app, and can end it here at any time.';

  @override
  String get assistantsNone => 'Nothing is connected.';

  @override
  String get assistantLocalAi => 'Local AI';

  @override
  String get assistantMayChange => 'Read and change';

  @override
  String get assistantMayRead => 'Read only';

  @override
  String get assistantTasksOnly => 'Only tasks';

  @override
  String get assistantTasksAndLists => 'Tasks and lists';

  @override
  String get assistantTasksAndSemesters => 'Tasks and semesters';

  @override
  String get assistantEverything => 'Tasks, lists and semesters';

  @override
  String get assistantsAddLists =>
      'To let an assistant use your lists and semesters too, disconnect it, connect it again in its own app, and tick the box for them when you sign in.';

  @override
  String assistantLastUsed(String when) {
    return 'Last used $when';
  }

  @override
  String get assistantNeverUsed => 'Not used yet';

  @override
  String get assistantDisconnect => 'Disconnect';

  @override
  String assistantDisconnectText(String name) {
    return '$name can\'t see or change anything in Taskwise any more. Your tasks, lists and semesters stay as they are.';
  }

  @override
  String get assistantsConnect => 'Connect Claude';

  @override
  String get assistantsConnectHow =>
      'On claude.ai, open Settings → Connectors → Add custom connector, and enter this address. Then sign in with your Taskwise username and password.';

  @override
  String get assistantsCopyAddress => 'Copy address';

  @override
  String get assistantsAddressCopied => 'Address copied';

  @override
  String get assistantsEncrypted =>
      'Your account is encrypted, so the server can\'t read your tasks, and neither can an assistant.';

  @override
  String get peopleYourPassword => 'Your password';

  @override
  String get peopleReset => 'Password reset link';

  @override
  String peopleResetText(String name) {
    return '$name forgot their password? Make a link for choosing a new one.';
  }

  @override
  String get peopleResetReady => 'The link is ready';

  @override
  String peopleResetReadyText(String name) {
    return 'Send this link to $name and nobody else: whoever opens it can choose the password. It works once, for 24 hours.';
  }

  @override
  String get peoplePause => 'Pause';

  @override
  String peoplePauseText(String name) {
    return '$name can\'t sync or sign in, and gets no web reminders, until you resume the account. Nothing is deleted.';
  }

  @override
  String peoplePauseConfirm(String name) {
    return 'Pause $name';
  }

  @override
  String get peopleResume => 'Resume';

  @override
  String peopleRemoveTitle(String name) {
    return 'Remove $name?';
  }

  @override
  String get peopleRemoveText =>
      'Their devices are signed out now. Their tasks are deleted from the server after 30 days; until then you can undo it.';

  @override
  String get notifSnoozedNoDate => 'Snoozed';

  @override
  String get reminderAtLocation => 'At a location…';

  @override
  String get locArrive => 'Arrive';

  @override
  String get locLeave => 'Leave';

  @override
  String locChipArrive(String place) {
    return 'Arrive at $place';
  }

  @override
  String locChipLeave(String place) {
    return 'Leave $place';
  }

  @override
  String get locDroppedPin => 'dropped pin';

  @override
  String meters(int meters) {
    return '$meters m';
  }

  @override
  String get locOnlyPhones =>
      'Only reminds on phones (Android, or an iPhone with a shortcut)';

  @override
  String get locPickerTitle => 'Location reminder';

  @override
  String get locSearchHint => 'Search for an address or place';

  @override
  String get locSearch => 'Search';

  @override
  String get locSearchNoResults =>
      'Nothing found. Try other words, or tap the map.';

  @override
  String get locSearchFailed =>
      'Search didn\'t work. Check your connection, or tap the map.';

  @override
  String get locTapToDrop => 'Tap the map to put the pin where the place is.';

  @override
  String get locRadius => 'Radius';

  @override
  String get locRemindWhen => 'Remind me when I';

  @override
  String get locOnce => 'Only once';

  @override
  String get locRang => 'Has rung';

  @override
  String get locRangHint =>
      'This reminder has rung. Save it to use it once more.';

  @override
  String get locHours => 'Certain hours';

  @override
  String locHoursFrom(String time) {
    return 'From $time';
  }

  @override
  String locHoursUntil(String time) {
    return 'To $time';
  }

  @override
  String locHoursUntilNextDay(String time) {
    return 'To $time the next day';
  }

  @override
  String locHoursRange(String from, String until) {
    return '$from – $until';
  }

  @override
  String get locHoursHint =>
      'Arriving or leaving at other times doesn\'t remind you.';

  @override
  String get locHoursSame => 'Choose two different times.';

  @override
  String get locSaveAsPlace => 'Save as a place';

  @override
  String get locPlaceName => 'Place name';

  @override
  String get locUseMyLocation => 'Use my location';

  @override
  String get locNoFix => 'Couldn\'t get your location.';

  @override
  String get locNeedPin =>
      'Choose a place first: search, tap the map or pick a saved place.';

  @override
  String locNotifArrived(String place) {
    return 'You\'re at $place';
  }

  @override
  String get locNotifArrivedNoName => 'You\'re at the place for this task';

  @override
  String locNotifLeft(String place) {
    return 'You left $place';
  }

  @override
  String get locNotifLeftNoName => 'You left the place for this task';

  @override
  String get shortcutGuideTitle => 'Location reminders on iPhone';

  @override
  String get shortcutGuideSubtitle => 'How to get them on this iPhone';

  @override
  String get shortcutGuideIntro =>
      'A web app can\'t follow your location, but your iPhone can. You set up a shortcut once for each place. It tells Taskwise when you arrive or leave, and Taskwise sends your reminders. It takes about 5 minutes.';

  @override
  String get shortcutOfferText =>
      'To remind you at a place, your iPhone needs a shortcut. You set it up once for each place.\n\nYou can do it later from Settings → Location reminders.';

  @override
  String get shortcutOfferShow => 'Show me how';

  @override
  String get shortcutStepNotify => 'Turn on notifications';

  @override
  String get shortcutNotifyFirst =>
      'The next steps appear once notifications are on.';

  @override
  String get shortcutStepPlace => 'Choose the place';

  @override
  String get shortcutPlace => 'Place';

  @override
  String get shortcutNoPlaces =>
      'You have no saved places yet. Add one in Settings → Saved places, then come back.';

  @override
  String get shortcutOnlySaved =>
      'This works for saved places. For a spot you picked on the map, tap its reminder in the task and save it as a place.';

  @override
  String get shortcutStepLink => 'Copy your link';

  @override
  String get shortcutLinkPrivate =>
      'Keep it to yourself: whoever has this link can set off these reminders on your iPhone.';

  @override
  String get shortcutMakeLink => 'Make my link';

  @override
  String get shortcutHaveLink =>
      'You\'ve made a link for this already. A new one replaces it, and a shortcut with the old one stops working.';

  @override
  String get shortcutMakeNewLink => 'Make a new link';

  @override
  String get shortcutStepMake => 'Make the shortcut';

  @override
  String get shortcutMake1 => 'Open Apple\'s Shortcuts app and tap +.';

  @override
  String get shortcutMake2 => 'Search for “Get Contents of URL” and tap it.';

  @override
  String get shortcutMake3 => 'Tap “URL” in it and paste your link.';

  @override
  String get shortcutMake4 =>
      'Tap the play button to try it. If your iPhone asks, tap Allow.';

  @override
  String get shortcutStepAuto => 'Make it run by itself';

  @override
  String get shortcutAutoOpenArrive =>
      'In the same shortcut, tap Automation and choose Arrive. If you closed it, tap Edit first.';

  @override
  String get shortcutAutoOpenLeave =>
      'In the same shortcut, tap Automation and choose Leave. If you closed it, tap Edit first.';

  @override
  String shortcutAutoPlace(String place) {
    return 'Choose where $place is. A circle of 100 m or more works best.';
  }

  @override
  String get shortcutAutoConfirm =>
      'Tap the arrow next to it and turn off Confirm Before Run.';

  @override
  String get shortcutAutoLocked =>
      'Tap the info button (an i in a circle), then Privacy, and turn on Allow Running When Locked. Then tap Done.';

  @override
  String get shortcutAutoOld =>
      'On iOS 26 or older, do this instead: in Shortcuts, tap Automation, then +. Choose Arrive or Leave and the place, choose Run Immediately, tap Next, and pick the shortcut you made.';

  @override
  String get shortcutStepCheck => 'Check that it works';

  @override
  String get shortcutCheckText =>
      'After you try the shortcut, come back here. It should say that it ran.';

  @override
  String get shortcutCheckAgain => 'Check again';

  @override
  String get shortcutNotRun => 'Not run yet';

  @override
  String shortcutLastRan(String when) {
    return 'Last ran $when';
  }

  @override
  String get shortcutTrouble => 'If it doesn\'t work';

  @override
  String get shortcutTroubleLocation =>
      'It doesn\'t run: on your iPhone, open Settings → Privacy & Security → Location Services → Shortcuts and allow your location.';

  @override
  String get shortcutTroubleInternet =>
      'Your iPhone needs internet at that moment.';

  @override
  String get shortcutTroubleQuiet =>
      'It ran, but nothing came: check that an open task has a reminder for this place, and that Focus is off. Taskwise reminds you once, then stays quiet for 30 minutes.';

  @override
  String get shortcutTroubleLimits =>
      'On an encrypted account your server can\'t read \"Only once\" and \"Certain hours\", so this iPhone is reminded at every visit.';

  @override
  String get shortcutTroubleOwn =>
      'Your iPhone may also show its own notification that the shortcut ran. That\'s normal.';

  @override
  String get shortcutServerOld =>
      'Your server needs Taskwise 1.7.0 or later for this. Ask the person who runs it.';

  @override
  String get placesTitle => 'Saved places';

  @override
  String get placesSubtitle =>
      'Home, work and other places for location reminders';

  @override
  String get placesEmpty => 'No saved places yet.';

  @override
  String get addPlace => 'Add place';

  @override
  String get editPlace => 'Edit place';

  @override
  String get deletePlaceTitle => 'Delete place?';

  @override
  String deletePlaceBody(String name) {
    return 'Delete \"$name\"? Location reminders that use it keep working.';
  }

  @override
  String get defaultLocationRadius => 'Default radius for location reminders';

  @override
  String get settingsLocation => 'Location reminders';

  @override
  String get locPermissionStatus => 'Location access';

  @override
  String get locPermAlways => 'Always';

  @override
  String get locPermWhenInUse => 'While using the app';

  @override
  String get locPermDenied => 'Off';

  @override
  String get locPermNotDetermined => 'Not asked yet';

  @override
  String get locPermRestricted => 'Restricted';

  @override
  String get locPermDialogTitle => 'Location in the background';

  @override
  String get locPermDialogBody =>
      'Taskwise reminds you when you arrive at or leave a place, even when the app is closed. For that, iOS needs to allow location access \"Always\".\n\niOS asks twice: first choose \"Allow While Using App\". Later iOS asks again; then choose \"Change to Always Allow\". If it doesn\'t ask, open Settings → Taskwise → Location and choose \"Always\".\n\nYour location stays on your phone.';

  @override
  String get locPermDialogBodyAndroid =>
      'Taskwise reminds you when you arrive at or leave a place, even when the app is closed. For that, Android needs to allow location access \"all the time\".\n\nFirst choose \"While using the app\" and keep \"Precise\" on. Then Android opens Taskwise\'s location settings: choose \"Allow all the time\" and go back.\n\nYour location stays on your phone.';

  @override
  String get locPermAlwaysAndroid => 'All the time';

  @override
  String get locBannerNotAlwaysAndroid =>
      'Location reminders need location access set to \"Allow all the time\".';

  @override
  String get locBatteryHint =>
      'If reminders come late or not at all, set Taskwise\'s battery use to \"Unrestricted\": Settings → Apps → Taskwise → Battery.';

  @override
  String get locPermContinue => 'Continue';

  @override
  String get locBannerNotAlways =>
      'Location reminders need location access set to \"Always\".';

  @override
  String get locBannerDenied =>
      'Location access is off for Taskwise, so location reminders can\'t remind you.';

  @override
  String get openSettings => 'Open Settings';

  @override
  String get locDebugTitle => 'Location debug';

  @override
  String get locDebugSubtitle => 'What the phone watches and what happened';

  @override
  String locDebugEntries(int count) {
    return 'Location reminders on this phone: $count';
  }

  @override
  String get locDebugRegions => 'Watched areas';

  @override
  String get locDebugEvents => 'Recent events';

  @override
  String get locDebugNoEvents => 'No events yet.';

  @override
  String get locDebugPrecise => 'Precise tracking is running';

  @override
  String locDebugLastFix(int accuracy) {
    return 'Last position: ±$accuracy m';
  }

  @override
  String locDebugAway(int distance) {
    return '$distance m away';
  }

  @override
  String get refresh => 'Refresh';

  @override
  String get lapisEmptyTasks => 'Type one in the box above and press Enter.';

  @override
  String get lapisEmptyTasksTitle => 'No tasks yet';

  @override
  String get shortcutNewTask => 'New task';

  @override
  String get shortcutSearch => 'Search';

  @override
  String todayLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count left today',
      one: '1 left today',
    );
    return '$_temp0';
  }

  @override
  String todayDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count done',
      zero: 'None done yet',
    );
    return '$_temp0';
  }

  @override
  String get todayAllDone => 'All done for today';

  @override
  String todayProgressSemantics(int done, int total) {
    return '$done of $total tasks for today done';
  }

  @override
  String progressSummary(int done, int total) {
    return '$done of $total completed';
  }

  @override
  String get progressAllDone => 'All tasks completed for today!';

  @override
  String get quickAddSubmitTooltip => 'Add task (Enter)';

  @override
  String get quickAddNoDate => 'Not a date: keep the words in the title';

  @override
  String get todayOverview => 'Today\'s Focus';

  @override
  String statOpen(int count) {
    return '$count open';
  }

  @override
  String statOverdue(int count) {
    return '$count overdue';
  }

  @override
  String get brutalEmptyTasksTitle => 'Your list is empty';

  @override
  String get shortcutsTitle => 'Keyboard shortcuts';

  @override
  String get shortcutCloseTask => 'Close the task';

  @override
  String get settingsDesign => 'Design';

  @override
  String get designClassic => 'Classic';

  @override
  String get designLapis => 'Lapis';

  @override
  String get designSlate => 'Slate & Indigo';

  @override
  String get designBrutal => 'Brutal';

  @override
  String get settingsBackup => 'Backup';

  @override
  String get backupExport => 'Export to a file';

  @override
  String get backupExportSubtitle => 'Save all your tasks in a JSON file';

  @override
  String get backupImport => 'Import from a file';

  @override
  String get backupImportSubtitle =>
      'Adds the tasks from a backup. Newer changes on this device are kept.';

  @override
  String backupSaved(String path) {
    return 'Backup saved: $path';
  }

  @override
  String backupSavedIos(String name) {
    return 'Backup saved. Open the Files app → On My iPhone → Taskwise → $name';
  }

  @override
  String fileSaved(String name) {
    return 'Saved $name';
  }

  @override
  String fileDownloaded(String name) {
    return 'Downloaded $name';
  }

  @override
  String backupImported(int changed, int kept, int skipped) {
    return 'Import done: $changed added or updated, $kept already newer here, $skipped skipped';
  }

  @override
  String get backupNotABackup => 'This file isn\'t a Taskwise backup.';

  @override
  String get backupTooNew =>
      'This backup is from a newer Taskwise. Update Taskwise first.';

  @override
  String get importTitle => 'Import from another app';

  @override
  String get importSubtitle => 'Todoist, Google Tasks or a calendar file';

  @override
  String get importIntro =>
      'Bring your tasks from another app. You see what\'s in the file before anything is added, and importing the same file twice doesn\'t add its tasks twice.';

  @override
  String get importHowTodoist =>
      'On todoist.com, open a project, open its menu (⋯) and choose Export as CSV. Do this for each project. You can pick several files at once. A backup from Todoist works too, once you unzip it.\n\nProjects become categories. Labels and sections become tags.';

  @override
  String get importHowGoogle =>
      'Go to takeout.google.com, select only Tasks and create the export. Unzip the file you get and pick Tasks.json.\n\nLists become categories. Google saves only the day a task is due, not the time.';

  @override
  String get importCalendarFile => 'Calendar file (.ics)';

  @override
  String get importHowCalendar =>
      'Google Calendar, Apple Calendar, Outlook and others can save a calendar as an .ics file. If you get a .zip, unzip it first.\n\nTo-dos and coming events become tasks, with their repeats and reminders.';

  @override
  String get importChoose => 'Choose files';

  @override
  String get importChooseOther => 'Choose other files';

  @override
  String importRefused(String name) {
    return '$name isn\'t from Todoist, Google Tasks or a calendar.';
  }

  @override
  String importFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks',
      one: '1 task',
      zero: 'No tasks to add',
    );
    return '$_temp0';
  }

  @override
  String importUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count dates or repeats couldn\'t be read. They\'re in the tasks\' notes.',
      one: '1 date or repeat couldn\'t be read. It\'s in the task\'s notes.',
    );
    return '$_temp0';
  }

  @override
  String importLeftOut(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count past, cancelled or moved events are left out.',
      one: '1 past, cancelled or moved event is left out.',
    );
    return '$_temp0';
  }

  @override
  String importWithDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Also add $count finished tasks',
      one: 'Also add 1 finished task',
    );
    return '$_temp0';
  }

  @override
  String importAdd(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count tasks',
      one: 'Add 1 task',
    );
    return '$_temp0';
  }

  @override
  String importMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'and $count more',
      one: 'and 1 more',
    );
    return '$_temp0';
  }

  @override
  String importSubtasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count subtasks',
      one: '1 subtask',
    );
    return '$_temp0';
  }

  @override
  String importAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Added $count tasks.',
      one: 'Added 1 task.',
      zero: 'Nothing new to add.',
    );
    return '$_temp0';
  }

  @override
  String importKept(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count were already here.',
      one: '1 was already here.',
    );
    return '$_temp0';
  }

  @override
  String get actionFailed =>
      'Something went wrong. Details are in Settings → About → View logs.';

  @override
  String get settingsAbout => 'About';

  @override
  String aboutVersion(String version) {
    return 'Taskwise $version';
  }

  @override
  String get aboutWebApp => 'Web app';

  @override
  String get aboutSharedComputer =>
      'On a shared computer, sign out when you\'re done, with “Also remove my tasks from this browser” ticked.';

  @override
  String get aboutViewLogs => 'View logs';

  @override
  String get aboutViewLogsSubtitle =>
      'For finding problems. Logs never contain your tasks.';

  @override
  String get logsTitle => 'Logs';

  @override
  String get logsEmpty => 'Nothing logged yet.';

  @override
  String get logsCopy => 'Copy all';

  @override
  String get logsCopied => 'Logs copied';

  @override
  String get logsSave => 'Save to file';

  @override
  String get logsClear => 'Clear';

  @override
  String get logsFilterAll => 'All';

  @override
  String get logsFilterProblems => 'Problems only';

  @override
  String sharedTaskAdded(String title) {
    return 'Added “$title”';
  }

  @override
  String updateAvailable(String version) {
    return 'Taskwise $version is available';
  }

  @override
  String get updateLater => 'Later';

  @override
  String get updateSee => 'See what\'s new';

  @override
  String updateTitle(String version) {
    return 'Taskwise $version';
  }

  @override
  String updateCurrent(String version) {
    return 'You have $version.';
  }

  @override
  String get updateNow => 'Update now';

  @override
  String get updateNowRestart => 'Update and restart';

  @override
  String updateDownloading(int percent) {
    return 'Downloading… $percent%';
  }

  @override
  String get updateDownloadingNoSize => 'Downloading…';

  @override
  String get updateInstalling => 'Installing…';

  @override
  String get updateOpenPage => 'Open download page';

  @override
  String get updateIosHint =>
      'iPhone apps can\'t update themselves. Download the new .ipa and install it with iloader (or SideStore), as before. Your tasks are kept.';

  @override
  String get updateManualHint =>
      'This copy of Taskwise can\'t update itself. Download the new version from the release page.';

  @override
  String get updateAndroidHint =>
      'Android asks you to confirm the update. Your tasks are kept.';

  @override
  String get updateDesktopHint =>
      'Taskwise downloads the update, checks that it really comes from Taskwise\'s releases, then restarts. Your tasks are kept.';

  @override
  String get updateCheck => 'Check for updates';

  @override
  String get updateChecking => 'Checking…';

  @override
  String get updateUpToDate => 'Taskwise is up to date';

  @override
  String get updateAuto => 'Check for updates automatically';

  @override
  String get updateAutoSubtitle => 'About once a day, on GitHub';

  @override
  String get updateErrorCheck => 'Couldn\'t check for updates. Are you online?';

  @override
  String get updateErrorDownload => 'The download failed. Try again later.';

  @override
  String get updateErrorVerification =>
      'The download didn\'t pass the safety check, so nothing was installed.';

  @override
  String get updateErrorInstall => 'The update couldn\'t be installed.';

  @override
  String get updateErrorPermission =>
      'Allow Taskwise to install apps (\"Allow from this source\"), then tap Update again.';

  @override
  String get updateTryAgain => 'Try again';

  @override
  String get storageTemporaryWarning =>
      'This browser isn\'t keeping your tasks. Sign in to sync them, or leave private browsing.';

  @override
  String get startErrorTitle => 'Taskwise couldn\'t start in this browser';

  @override
  String get startErrorMessage =>
      'Reload the page. If it keeps happening, try another browser.';

  @override
  String get startErrorReload => 'Reload';

  @override
  String get homeScreenGuideTitle => 'Add Taskwise to your Home Screen';

  @override
  String get homeScreenGuideWhy =>
      'On iPhone, Taskwise works best from your Home Screen: it opens like an app, keeps your tasks and can remind you. A Safari tab keeps a separate copy of your tasks, which Safari may clear.';

  @override
  String get homeScreenGuideStep1 =>
      'Tap the Share button. If you can\'t see it, tap More (the three dots) first.';

  @override
  String get homeScreenGuideStep2 => 'Choose “Add to Home Screen”.';

  @override
  String get homeScreenGuideStep3 =>
      'Open Taskwise from your Home Screen and sign in there.';

  @override
  String get homeScreenInviteCopy =>
      'Copy your invite. You\'ll need it at the end.';

  @override
  String get homeScreenInviteCopyButton => 'Copy my invite';

  @override
  String get homeScreenInvitePaste =>
      'Open Taskwise from your Home Screen. Tap Connect, then “I have a link”, and paste your invite.';

  @override
  String get homeScreenLinkCopy =>
      'Copy your link. You\'ll need it at the end, within 10 minutes.';

  @override
  String get homeScreenLinkPaste =>
      'Open Taskwise from your Home Screen. Tap Connect, then “I have a link”, and paste it.';

  @override
  String get homeScreenGuideContinue => 'Continue in the browser anyway';

  @override
  String get newVersionReady => 'A new version of Taskwise is ready.';

  @override
  String get newVersionReload => 'Reload';

  @override
  String listsNewEpisode(String title) {
    return 'New episode: $title';
  }

  @override
  String lessonsClassTitle(String subject, String room) {
    return '$subject · $room';
  }

  @override
  String lessonsExamTitle(String exam, String subject) {
    return '$exam: $subject';
  }

  @override
  String get navLists => 'Lists';

  @override
  String get listsEmpty =>
      'Nothing here yet. Add an anime, a series, a film or a Watch later list.';

  @override
  String get listsAdd => 'New list';

  @override
  String get listsEdit => 'Edit list';

  @override
  String get listsName => 'Name';

  @override
  String get listTypeSeries => 'Series';

  @override
  String get listTypeAnime => 'Anime';

  @override
  String get listTypeFilms => 'Films';

  @override
  String get listTypeWatchLater => 'Watch later';

  @override
  String listsItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
      zero: 'Empty',
    );
    return '$_temp0';
  }

  @override
  String get listsSearchHint => 'Search all lists';

  @override
  String get listsNoResults => 'Nothing found';

  @override
  String get listsPick => 'Pick for me';

  @override
  String get listsPickNothing =>
      'Nothing to pick. Add things you haven\'t started yet.';

  @override
  String get listsPickAnother => 'Another';

  @override
  String get listsOpen => 'Open';

  @override
  String get listsDelete => 'Delete list';

  @override
  String listsDeleteConfirm(String name) {
    return 'Delete “$name” and everything in it?';
  }

  @override
  String get listsDeleted => 'List deleted';

  @override
  String get listsItemDeleted => 'Removed from the list';

  @override
  String get listsAddItemHint => 'Add to this list';

  @override
  String get listsListEmpty => 'Nothing here yet.';

  @override
  String get listsStatusAll => 'All';

  @override
  String get listsStatusPlanned => 'Plan to watch';

  @override
  String get listsStatusWatching => 'Watching';

  @override
  String get listsStatusCompleted => 'Completed';

  @override
  String get listsStatusOnHold => 'On hold';

  @override
  String get listsStatusDropped => 'Dropped';

  @override
  String get listsStatus => 'Status';

  @override
  String get listsSort => 'Sort';

  @override
  String get listsSortManual => 'My order';

  @override
  String get listsSortTitle => 'Title';

  @override
  String get listsSortRating => 'Rating';

  @override
  String get listsSortRecent => 'Last changed';

  @override
  String listsProgress(int season, int episode) {
    return 'S$season · E$episode';
  }

  @override
  String get listsNextSeason => 'Next season';

  @override
  String get listsRating => 'Rating';

  @override
  String listsRatingStars(String stars) {
    return '$stars of 5 stars';
  }

  @override
  String get listsFavourite => 'Favourite';

  @override
  String get listsWhereToWatch => 'Where to watch';

  @override
  String get listsRecommendedBy => 'Recommended by';

  @override
  String get listsRewatches => 'Times rewatched';

  @override
  String get listsWatchedOn => 'Date watched';

  @override
  String get listsLength => 'Length in minutes';

  @override
  String get listsCollection => 'Collection';

  @override
  String get listsPart => 'Part';

  @override
  String get listsNotes => 'Notes';

  @override
  String get listsSeasons => 'Number of seasons';

  @override
  String listsSeason(int number) {
    return 'Season $number';
  }

  @override
  String listsEpisode(int number) {
    return 'Episode $number';
  }

  @override
  String get listsAddSeason => 'Add a season';

  @override
  String get listsEpisodeCount => 'Number of episodes';

  @override
  String get listsContinuing => 'Continuing series';

  @override
  String get listsContinuingHelp => 'New episodes come out on a schedule';

  @override
  String get listsNextEpisode => 'Next new episode';

  @override
  String get listsRemindMe => 'Remind me';

  @override
  String get listsStartWatching => 'Start watching';

  @override
  String get listsShowTab => 'Show the Lists tab';

  @override
  String get listsShowTabHelp => 'Series, anime, films and other lists';

  @override
  String get listsMoreDetails => 'More details';

  @override
  String get listsDecrease => 'Less';

  @override
  String get listsIncrease => 'More';

  @override
  String get listsClearDate => 'Clear date';

  @override
  String get lessonsTitle => 'Semesters';

  @override
  String get lessonsCardType => 'Classes, attendance and grades';

  @override
  String lessonsSemesterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count semesters',
      one: '1 semester',
      zero: 'No semesters',
    );
    return '$_temp0';
  }

  @override
  String get lessonsEmpty => 'No semesters yet. Add the one you\'re in.';

  @override
  String get lessonsAddSemester => 'New semester';

  @override
  String get lessonsEditSemester => 'Edit semester';

  @override
  String get lessonsDeleteSemester => 'Delete semester';

  @override
  String get lessonsSemesterDeleted => 'Semester deleted';

  @override
  String get lessonsToday => 'Today';

  @override
  String get lessonsUpcomingExams => 'Upcoming exams';

  @override
  String get lessonsSemesters => 'Semesters';

  @override
  String get lessonsAverage => 'Average';

  @override
  String get lessonsAverageAll => 'Average of all semesters';

  @override
  String get lessonsCredits => 'Credits';

  @override
  String lessonsCreditsOf(String done, String total) {
    return '$done / $total';
  }

  @override
  String get lessonsDefaults => 'Semester defaults';

  @override
  String get lessonsName => 'Name';

  @override
  String get lessonsStarts => 'Starts';

  @override
  String get lessonsEnds => 'Ends';

  @override
  String get lessonsTotalCredits => 'Total credits';

  @override
  String get lessonsGrading => 'Grading';

  @override
  String get lessonsSystemCustom => 'Custom';

  @override
  String get lessonsSystemBologna => 'Bologna';

  @override
  String get lessonsSystemSemester => 'Semester (credit average)';

  @override
  String get lessonsPassMark => 'Pass mark (%)';

  @override
  String get lessonsBands => 'Grades';

  @override
  String get lessonsBandLabel => 'Grade';

  @override
  String get lessonsBandFrom => 'From (%)';

  @override
  String get lessonsAddBand => 'Add a grade';

  @override
  String get lessonsRemoveBand => 'Remove this grade';

  @override
  String get lessonsResetBands => 'Reset to the preset';

  @override
  String get lessonsBandExcellent => 'Excellent';

  @override
  String get lessonsBandVeryGood => 'Very good';

  @override
  String get lessonsBandGood => 'Good';

  @override
  String get lessonsBandFair => 'Fair';

  @override
  String get lessonsBandPass => 'Pass';

  @override
  String get lessonsBandFail => 'Fail';

  @override
  String get lessonsAddSubject => 'New subject';

  @override
  String get lessonsEditSubject => 'Edit subject';

  @override
  String get lessonsDeleteSubject => 'Delete subject';

  @override
  String get lessonsSubjectDeleted => 'Subject deleted';

  @override
  String get lessonsNoSubjects => 'No subjects yet.';

  @override
  String get lessonsAbsenceLimit => 'Absence limit (%)';

  @override
  String lessonsAbsent(String absent, String total, String percent) {
    return 'Absent $absent of $total · $percent%';
  }

  @override
  String get lessonsNoClasses => 'No classes yet';

  @override
  String get lessonsAbsenceWarn => 'Close to your absence limit';

  @override
  String get lessonsAbsenceOver => 'Over your absence limit';

  @override
  String lessonsGradeSoFar(String percent) {
    return 'So far $percent%';
  }

  @override
  String lessonsGradeWithBand(String percent, String band) {
    return 'So far $percent% · $band';
  }

  @override
  String get lessonsPassing => 'Passing';

  @override
  String get lessonsFailing => 'Below the pass mark';

  @override
  String get lessonsAttendance => 'Attendance';

  @override
  String get lessonsShowAllClasses => 'Show all classes';

  @override
  String get lessonsOtherMarks => 'Other marks';

  @override
  String get lessonsOtherMarksHelp =>
      'Their class time moved; they don\'t count.';

  @override
  String get lessonsClassTimes => 'Class times';

  @override
  String get lessonsAddClassTime => 'Add a class time';

  @override
  String get lessonsEditClassTime => 'Class time';

  @override
  String get lessonsRemoveClassTime => 'Remove this class time';

  @override
  String get lessonsDay => 'Day';

  @override
  String get lessonsRoom => 'Room';

  @override
  String lessonsClassTime(String day, String start, String end) {
    return '$day, $start–$end';
  }

  @override
  String get lessonsReminder => 'Reminder';

  @override
  String get lessonsNoReminder => 'No reminder';

  @override
  String get lessonsRemindAtStart => 'When it starts';

  @override
  String lessonsRemindMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes before',
      one: '1 minute before',
    );
    return '$_temp0';
  }

  @override
  String get lessonsRemindHour => '1 hour before';

  @override
  String get lessonsRemindDay => '1 day before';

  @override
  String get lessonsNotes => 'Notes';

  @override
  String get lessonsGrades => 'Grades';

  @override
  String get lessonsAddGradeItem => 'Add a grade item';

  @override
  String get lessonsEditGradeItem => 'Grade item';

  @override
  String get lessonsDeleteGradeItem => 'Delete grade item';

  @override
  String get lessonsKindQuiz => 'Quiz';

  @override
  String get lessonsKindMidterm => 'Midterm';

  @override
  String get lessonsKindFinal => 'Final';

  @override
  String get lessonsKindAssignment => 'Assignment';

  @override
  String get lessonsKindOther => 'Other';

  @override
  String get lessonsScore => 'Score';

  @override
  String get lessonsFullMark => 'Full mark';

  @override
  String lessonsScoreOf(String score, String full) {
    return '$score / $full';
  }

  @override
  String get lessonsExamDate => 'Exam date';

  @override
  String get lessonsAllDay => 'All day';

  @override
  String get lessonsNeeded => 'What do I need?';

  @override
  String get lessonsNeededTarget => 'To reach';

  @override
  String lessonsNeededPass(String percent) {
    return 'Pass ($percent%)';
  }

  @override
  String lessonsNeededPoints(String points, String remaining, String percent) {
    return 'You need $points of the $remaining marks left ($percent%).';
  }

  @override
  String get lessonsNeededThere => 'You\'re already there.';

  @override
  String get lessonsNeededOut => 'Out of reach with the marks left.';

  @override
  String get lessonsNeededNone => 'Add grade items with full marks first.';

  @override
  String get lessonsMarkAttended => 'Attended';

  @override
  String get lessonsMarkAbsent => 'Absent';

  @override
  String get lessonsMarkCancelled => 'Cancelled';

  @override
  String get lessonsDefaultsSystem => 'New semesters grade with';

  @override
  String get lessonsDefaultsAbsence => 'Absence limit for new subjects (%)';

  @override
  String get lessonsDefaultsReminder => 'Class reminder for new subjects';

  @override
  String get lessonsDefaultsHelp =>
      'New semesters and subjects start with these. What you already made keeps its own.';

  @override
  String get lessonsInvalidDates => 'The semester has to end after it starts.';

  @override
  String get listsSeasonOptions => 'Season options';

  @override
  String get listsDeleteSeason => 'Delete season';

  @override
  String get listsSeasonDeleted => 'Season deleted';

  @override
  String get lessonsSubjectsHeader => 'Subjects';

  @override
  String get lessonsCreditsShort => 'credits';

  @override
  String get lessonsKind => 'Kind';

  @override
  String get lessonsClearDate => 'Clear the date';

  @override
  String get lessonsClearMark => 'Clear this mark';

  @override
  String get lessonsGradeItemDeleted => 'Grade item deleted';

  @override
  String get calendarFilterTooltip => 'Show in the calendar';

  @override
  String get calendarFilterAll => 'Everything';

  @override
  String get calendarFilterTasks => 'Tasks only';

  @override
  String get todayClass => 'Class';

  @override
  String get todayEpisode => 'New episode';

  @override
  String get todayExam => 'Exam';

  @override
  String get settingsShowLessonsInTasks => 'New episodes and exams in Today';

  @override
  String get settingsShowLessonsInTasksHelp =>
      'New episodes and exams at the top of Today. They never become tasks.';

  @override
  String get photoRemove => 'Remove photo';

  @override
  String get photoLabel => 'Photo';

  @override
  String get photoFull =>
      'Your photo space is full. Remove some photos to add more.';

  @override
  String get photoTooLarge => 'That photo is too large.';

  @override
  String get photoMissing => 'The photo isn\'t here yet.';

  @override
  String get photoLocked =>
      'This photo is locked. Unlock encryption on this device to see it.';

  @override
  String get listsNewAnime => 'New anime';

  @override
  String get listsNewSeries => 'New series';

  @override
  String get listsNewFilm => 'New film';

  @override
  String get listsNewWatchLater => 'New Watch later list';

  @override
  String get listsFilterAll => 'All';

  @override
  String get listsAddAny => 'Add';

  @override
  String get listsStartWatchingAs => 'Start watching as';

  @override
  String get listsKind => 'What is it?';

  @override
  String get listsEpisodes => 'Episodes';

  @override
  String get listsNoSeasons =>
      'Add a season to tick off and rate its episodes.';

  @override
  String get listsSetEpisodeCount => 'Change the number of episodes';

  @override
  String get listsPreviousSeason => 'Previous season';

  @override
  String listsSeasonAverage(String stars) {
    return 'Season $stars';
  }

  @override
  String listsShowAverage(String stars) {
    return 'Whole show $stars';
  }

  @override
  String listsEpisodeCountOf(int season) {
    return 'Episodes in season $season';
  }

  @override
  String listsEpisodeWatched(int number) {
    return 'Episode $number watched';
  }

  @override
  String get listsSeasonWatched => 'Season watched';

  @override
  String get listsMarkSeasonWatched => 'Mark season watched';

  @override
  String get groupClasses => 'Classes this week';

  @override
  String get lessonsOpenSubject => 'Open subject';

  @override
  String get listsEpisodesPerSeason => 'Episodes per season';

  @override
  String get listsPartsCount => 'Number of parts';

  @override
  String get listsParts => 'Parts';

  @override
  String listsSeasonsChip(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seasons',
      one: '1 season',
    );
    return '$_temp0';
  }

  @override
  String listsEpisodesChip(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return '$_temp0';
  }

  @override
  String listsPartsChip(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count parts',
      one: '1 part',
    );
    return '$_temp0';
  }

  @override
  String listsPartNumber(int number) {
    return 'Part $number';
  }

  @override
  String listsPartWatched(int number) {
    return 'Part $number watched';
  }

  @override
  String get listsMarkAllWatched => 'Mark all watched';

  @override
  String get listsAllWatched => 'All watched';

  @override
  String get listsSeasonsRemoved => 'Seasons removed';
}
