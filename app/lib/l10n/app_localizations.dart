import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Taskwise'**
  String get appTitle;

  /// No description provided for @navTasks.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get navTasks;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @quickAddHint.
  ///
  /// In en, this message translates to:
  /// **'Add a task and press Enter'**
  String get quickAddHint;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search tasks'**
  String get searchHint;

  /// No description provided for @filter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filter;

  /// No description provided for @filterWithCount.
  ///
  /// In en, this message translates to:
  /// **'Filter ({count} active)'**
  String filterWithCount(int count);

  /// No description provided for @clearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get clearFilters;

  /// No description provided for @sortBy.
  ///
  /// In en, this message translates to:
  /// **'Sort by'**
  String get sortBy;

  /// No description provided for @sortDueDate.
  ///
  /// In en, this message translates to:
  /// **'Due date'**
  String get sortDueDate;

  /// No description provided for @sortPriority.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get sortPriority;

  /// No description provided for @sortTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get sortTitle;

  /// No description provided for @sortCreated.
  ///
  /// In en, this message translates to:
  /// **'Recently added'**
  String get sortCreated;

  /// No description provided for @sortManual.
  ///
  /// In en, this message translates to:
  /// **'My order'**
  String get sortManual;

  /// No description provided for @openLink.
  ///
  /// In en, this message translates to:
  /// **'Open link'**
  String get openLink;

  /// No description provided for @linkFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the link.'**
  String get linkFailed;

  /// No description provided for @groupOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get groupOverdue;

  /// No description provided for @groupToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get groupToday;

  /// No description provided for @groupTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get groupTomorrow;

  /// No description provided for @groupThisWeek.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get groupThisWeek;

  /// No description provided for @groupLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get groupLater;

  /// No description provided for @groupNoDate.
  ///
  /// In en, this message translates to:
  /// **'No date'**
  String get groupNoDate;

  /// No description provided for @groupCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get groupCompleted;

  /// No description provided for @groupHeaderSemantics.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{group}, 1 task. Tap to expand or collapse.} other{{group}, {count} tasks. Tap to expand or collapse.}}'**
  String groupHeaderSemantics(String group, int count);

  /// No description provided for @emptyTasks.
  ///
  /// In en, this message translates to:
  /// **'No tasks yet. Add your first one above.'**
  String get emptyTasks;

  /// No description provided for @emptyFiltered.
  ///
  /// In en, this message translates to:
  /// **'No tasks match your search or filters.'**
  String get emptyFiltered;

  /// No description provided for @loadError.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong while loading.'**
  String get loadError;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @tomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get tomorrow;

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// No description provided for @markDone.
  ///
  /// In en, this message translates to:
  /// **'Mark \"{title}\" as done'**
  String markDone(String title);

  /// No description provided for @markNotDone.
  ///
  /// In en, this message translates to:
  /// **'Mark \"{title}\" as not done'**
  String markNotDone(String title);

  /// No description provided for @subtaskProgress.
  ///
  /// In en, this message translates to:
  /// **'{done}/{total}'**
  String subtaskProgress(int done, int total);

  /// No description provided for @taskDeleted.
  ///
  /// In en, this message translates to:
  /// **'Task deleted'**
  String get taskDeleted;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// After dragging a task to another day in the calendar
  ///
  /// In en, this message translates to:
  /// **'Moved. New date: {date}'**
  String taskMoved(String date);

  /// No description provided for @selectTaskHint.
  ///
  /// In en, this message translates to:
  /// **'Select a task to see its details.'**
  String get selectTaskHint;

  /// No description provided for @taskNotFound.
  ///
  /// In en, this message translates to:
  /// **'This task no longer exists.'**
  String get taskNotFound;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @titleLabel.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get titleLabel;

  /// No description provided for @notesLabel.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get notesLabel;

  /// No description provided for @dueDate.
  ///
  /// In en, this message translates to:
  /// **'Due date'**
  String get dueDate;

  /// No description provided for @noDueDate.
  ///
  /// In en, this message translates to:
  /// **'No due date'**
  String get noDueDate;

  /// No description provided for @dueTime.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get dueTime;

  /// No description provided for @allDay.
  ///
  /// In en, this message translates to:
  /// **'All day'**
  String get allDay;

  /// No description provided for @addTime.
  ///
  /// In en, this message translates to:
  /// **'Add time'**
  String get addTime;

  /// No description provided for @clearDueDate.
  ///
  /// In en, this message translates to:
  /// **'Clear due date'**
  String get clearDueDate;

  /// No description provided for @clearDueTime.
  ///
  /// In en, this message translates to:
  /// **'Clear time'**
  String get clearDueTime;

  /// No description provided for @priority.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get priority;

  /// No description provided for @priorityNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get priorityNone;

  /// No description provided for @priorityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get priorityLow;

  /// No description provided for @priorityMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get priorityMedium;

  /// No description provided for @priorityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get priorityHigh;

  /// No description provided for @category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get category;

  /// No description provided for @noCategory.
  ///
  /// In en, this message translates to:
  /// **'No category'**
  String get noCategory;

  /// No description provided for @tags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tags;

  /// No description provided for @addTag.
  ///
  /// In en, this message translates to:
  /// **'Add tag'**
  String get addTag;

  /// No description provided for @tagName.
  ///
  /// In en, this message translates to:
  /// **'Tag name'**
  String get tagName;

  /// No description provided for @removeTag.
  ///
  /// In en, this message translates to:
  /// **'Remove tag {name}'**
  String removeTag(String name);

  /// No description provided for @subtasks.
  ///
  /// In en, this message translates to:
  /// **'Subtasks'**
  String get subtasks;

  /// No description provided for @addSubtaskHint.
  ///
  /// In en, this message translates to:
  /// **'Add a subtask'**
  String get addSubtaskHint;

  /// No description provided for @renameSubtask.
  ///
  /// In en, this message translates to:
  /// **'Rename subtask'**
  String get renameSubtask;

  /// No description provided for @deleteSubtask.
  ///
  /// In en, this message translates to:
  /// **'Delete subtask'**
  String get deleteSubtask;

  /// No description provided for @reorderSubtask.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder'**
  String get reorderSubtask;

  /// No description provided for @deleteTask.
  ///
  /// In en, this message translates to:
  /// **'Delete task'**
  String get deleteTask;

  /// No description provided for @markTaskDone.
  ///
  /// In en, this message translates to:
  /// **'Mark as done'**
  String get markTaskDone;

  /// No description provided for @markTaskNotDone.
  ///
  /// In en, this message translates to:
  /// **'Mark as not done'**
  String get markTaskNotDone;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageArabic.
  ///
  /// In en, this message translates to:
  /// **'العربية'**
  String get languageArabic;

  /// No description provided for @settingsDateTime.
  ///
  /// In en, this message translates to:
  /// **'Date & time'**
  String get settingsDateTime;

  /// No description provided for @weekStartsOn.
  ///
  /// In en, this message translates to:
  /// **'Week starts on'**
  String get weekStartsOn;

  /// No description provided for @sunday.
  ///
  /// In en, this message translates to:
  /// **'Sunday'**
  String get sunday;

  /// No description provided for @saturday.
  ///
  /// In en, this message translates to:
  /// **'Saturday'**
  String get saturday;

  /// No description provided for @monday.
  ///
  /// In en, this message translates to:
  /// **'Monday'**
  String get monday;

  /// No description provided for @timeFormat.
  ///
  /// In en, this message translates to:
  /// **'Time format'**
  String get timeFormat;

  /// No description provided for @timeFormat12.
  ///
  /// In en, this message translates to:
  /// **'12-hour'**
  String get timeFormat12;

  /// No description provided for @timeFormat24.
  ///
  /// In en, this message translates to:
  /// **'24-hour'**
  String get timeFormat24;

  /// No description provided for @settingsOrganize.
  ///
  /// In en, this message translates to:
  /// **'Organize'**
  String get settingsOrganize;

  /// No description provided for @categories.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get categories;

  /// No description provided for @manageCategoriesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Add, rename, recolor or delete categories'**
  String get manageCategoriesSubtitle;

  /// No description provided for @addCategory.
  ///
  /// In en, this message translates to:
  /// **'Add category'**
  String get addCategory;

  /// No description provided for @editCategory.
  ///
  /// In en, this message translates to:
  /// **'Edit category'**
  String get editCategory;

  /// No description provided for @categoryName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get categoryName;

  /// No description provided for @color.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get color;

  /// No description provided for @colorOption.
  ///
  /// In en, this message translates to:
  /// **'Color {index}'**
  String colorOption(int index);

  /// No description provided for @noCategoriesYet.
  ///
  /// In en, this message translates to:
  /// **'No categories yet.'**
  String get noCategoriesYet;

  /// No description provided for @deleteCategoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String deleteCategoryTitle(String name);

  /// No description provided for @deleteCategoryBody.
  ///
  /// In en, this message translates to:
  /// **'Tasks in this category will have no category.'**
  String get deleteCategoryBody;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @repeat.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get repeat;

  /// No description provided for @repeatNone.
  ///
  /// In en, this message translates to:
  /// **'Does not repeat'**
  String get repeatNone;

  /// No description provided for @repeatDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily'**
  String get repeatDaily;

  /// No description provided for @repeatWeekdays.
  ///
  /// In en, this message translates to:
  /// **'Every weekday'**
  String get repeatWeekdays;

  /// No description provided for @repeatWeeklyOn.
  ///
  /// In en, this message translates to:
  /// **'Weekly on {day}'**
  String repeatWeeklyOn(String day);

  /// No description provided for @repeatMonthlyOnDay.
  ///
  /// In en, this message translates to:
  /// **'Monthly on day {day}'**
  String repeatMonthlyOnDay(int day);

  /// No description provided for @repeatMonthlyOnNth.
  ///
  /// In en, this message translates to:
  /// **'Monthly on the {nth} {weekday}'**
  String repeatMonthlyOnNth(String nth, String weekday);

  /// No description provided for @repeatYearlyOn.
  ///
  /// In en, this message translates to:
  /// **'Yearly on {date}'**
  String repeatYearlyOn(String date);

  /// No description provided for @repeatCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom…'**
  String get repeatCustom;

  /// No description provided for @repeatCustomTitle.
  ///
  /// In en, this message translates to:
  /// **'Custom repeat'**
  String get repeatCustomTitle;

  /// No description provided for @everyNDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Every day} other{Every {count} days}}'**
  String everyNDays(int count);

  /// No description provided for @everyNWeeks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Every week} other{Every {count} weeks}}'**
  String everyNWeeks(int count);

  /// No description provided for @everyNMonths.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Every month} other{Every {count} months}}'**
  String everyNMonths(int count);

  /// No description provided for @everyNYears.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Every year} other{Every {count} years}}'**
  String everyNYears(int count);

  /// No description provided for @repeatOnDays.
  ///
  /// In en, this message translates to:
  /// **'{base} on {days}'**
  String repeatOnDays(String base, String days);

  /// No description provided for @repeatOnMonthDay.
  ///
  /// In en, this message translates to:
  /// **'{base} on day {day}'**
  String repeatOnMonthDay(String base, int day);

  /// No description provided for @repeatOnNth.
  ///
  /// In en, this message translates to:
  /// **'{base} on the {nth} {weekday}'**
  String repeatOnNth(String base, String nth, String weekday);

  /// No description provided for @repeatOnDate.
  ///
  /// In en, this message translates to:
  /// **'{base} on {date}'**
  String repeatOnDate(String base, String date);

  /// No description provided for @repeatUntil.
  ///
  /// In en, this message translates to:
  /// **'{summary}, until {date}'**
  String repeatUntil(String summary, String date);

  /// No description provided for @repeatTimes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{summary}, once} other{{summary}, {count} times}}'**
  String repeatTimes(String summary, int count);

  /// No description provided for @ordinal1.
  ///
  /// In en, this message translates to:
  /// **'first'**
  String get ordinal1;

  /// No description provided for @ordinal2.
  ///
  /// In en, this message translates to:
  /// **'second'**
  String get ordinal2;

  /// No description provided for @ordinal3.
  ///
  /// In en, this message translates to:
  /// **'third'**
  String get ordinal3;

  /// No description provided for @ordinal4.
  ///
  /// In en, this message translates to:
  /// **'fourth'**
  String get ordinal4;

  /// No description provided for @ordinalLast.
  ///
  /// In en, this message translates to:
  /// **'last'**
  String get ordinalLast;

  /// No description provided for @repeatEvery.
  ///
  /// In en, this message translates to:
  /// **'Every'**
  String get repeatEvery;

  /// No description provided for @unitDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{day} other{days}}'**
  String unitDays(int count);

  /// No description provided for @unitWeeks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{week} other{weeks}}'**
  String unitWeeks(int count);

  /// No description provided for @unitMonths.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{month} other{months}}'**
  String unitMonths(int count);

  /// No description provided for @unitYears.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{year} other{years}}'**
  String unitYears(int count);

  /// No description provided for @repeatOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get repeatOn;

  /// No description provided for @monthlyByDay.
  ///
  /// In en, this message translates to:
  /// **'On day {day}'**
  String monthlyByDay(int day);

  /// No description provided for @monthlyByNth.
  ///
  /// In en, this message translates to:
  /// **'On the {nth} {weekday}'**
  String monthlyByNth(String nth, String weekday);

  /// No description provided for @repeatEnds.
  ///
  /// In en, this message translates to:
  /// **'Ends'**
  String get repeatEnds;

  /// No description provided for @endsNever.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get endsNever;

  /// No description provided for @endsOnDate.
  ///
  /// In en, this message translates to:
  /// **'On {date}'**
  String endsOnDate(String date);

  /// No description provided for @endsAfter.
  ///
  /// In en, this message translates to:
  /// **'After'**
  String get endsAfter;

  /// No description provided for @endsTimes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{time} other{times}}'**
  String endsTimes(int count);

  /// No description provided for @repeatingTask.
  ///
  /// In en, this message translates to:
  /// **'Repeating task'**
  String get repeatingTask;

  /// No description provided for @doneNextOn.
  ///
  /// In en, this message translates to:
  /// **'Done. Next: {date}'**
  String doneNextOn(String date);

  /// No description provided for @doneSeriesEnded.
  ///
  /// In en, this message translates to:
  /// **'Done. That was the last one.'**
  String get doneSeriesEnded;

  /// No description provided for @skip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skip;

  /// No description provided for @skippedLabel.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get skippedLabel;

  /// No description provided for @taskSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped “{title}”'**
  String taskSkipped(String title);

  /// No description provided for @skippedNextOn.
  ///
  /// In en, this message translates to:
  /// **'Skipped. Next: {date}'**
  String skippedNextOn(String date);

  /// No description provided for @skippedSeriesEnded.
  ///
  /// In en, this message translates to:
  /// **'Skipped. That was the last one.'**
  String get skippedSeriesEnded;

  /// No description provided for @openDetails.
  ///
  /// In en, this message translates to:
  /// **'Open details'**
  String get openDetails;

  /// No description provided for @showSubtasks.
  ///
  /// In en, this message translates to:
  /// **'Show subtasks'**
  String get showSubtasks;

  /// No description provided for @hideSubtasks.
  ///
  /// In en, this message translates to:
  /// **'Hide subtasks'**
  String get hideSubtasks;

  /// No description provided for @settingsTasks.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get settingsTasks;

  /// No description provided for @taskTapAction.
  ///
  /// In en, this message translates to:
  /// **'Tapping a task with subtasks'**
  String get taskTapAction;

  /// No description provided for @taskTapDetailsAndSubtasks.
  ///
  /// In en, this message translates to:
  /// **'Open details and show subtasks'**
  String get taskTapDetailsAndSubtasks;

  /// No description provided for @taskTapSubtasksOnly.
  ///
  /// In en, this message translates to:
  /// **'Show subtasks only'**
  String get taskTapSubtasksOnly;

  /// No description provided for @taskTapDetailsOnly.
  ///
  /// In en, this message translates to:
  /// **'Open details only'**
  String get taskTapDetailsOnly;

  /// No description provided for @openNewTaskDetails.
  ///
  /// In en, this message translates to:
  /// **'Open details of a new task'**
  String get openNewTaskDetails;

  /// No description provided for @openNewTaskDetailsHint.
  ///
  /// In en, this message translates to:
  /// **'After you add a task, its details open so you can set the date, reminders and more.'**
  String get openNewTaskDetailsHint;

  /// No description provided for @navCalendar.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get navCalendar;

  /// No description provided for @calendarWeek.
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get calendarWeek;

  /// No description provided for @calendarMonth.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get calendarMonth;

  /// No description provided for @calendarThisMonth.
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get calendarThisMonth;

  /// No description provided for @previousWeek.
  ///
  /// In en, this message translates to:
  /// **'Previous week'**
  String get previousWeek;

  /// No description provided for @nextWeek.
  ///
  /// In en, this message translates to:
  /// **'Next week'**
  String get nextWeek;

  /// No description provided for @previousMonth.
  ///
  /// In en, this message translates to:
  /// **'Previous month'**
  String get previousMonth;

  /// No description provided for @nextMonth.
  ///
  /// In en, this message translates to:
  /// **'Next month'**
  String get nextMonth;

  /// No description provided for @addTask.
  ///
  /// In en, this message translates to:
  /// **'Add task'**
  String get addTask;

  /// No description provided for @addTaskOn.
  ///
  /// In en, this message translates to:
  /// **'Add a task on {date}'**
  String addTaskOn(String date);

  /// No description provided for @newTaskHint.
  ///
  /// In en, this message translates to:
  /// **'Task title'**
  String get newTaskHint;

  /// No description provided for @moreTasks.
  ///
  /// In en, this message translates to:
  /// **'+{count}'**
  String moreTasks(int count);

  /// No description provided for @noTasksThisDay.
  ///
  /// In en, this message translates to:
  /// **'No tasks on this day.'**
  String get noTasksThisDay;

  /// No description provided for @upcomingOccurrence.
  ///
  /// In en, this message translates to:
  /// **'Upcoming repeat of \"{title}\"'**
  String upcomingOccurrence(String title);

  /// No description provided for @reminders.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get reminders;

  /// No description provided for @addReminder.
  ///
  /// In en, this message translates to:
  /// **'Add reminder'**
  String get addReminder;

  /// No description provided for @reminderAtDueTime.
  ///
  /// In en, this message translates to:
  /// **'At due time'**
  String get reminderAtDueTime;

  /// No description provided for @reminderBefore.
  ///
  /// In en, this message translates to:
  /// **'{duration} before'**
  String reminderBefore(String duration);

  /// No description provided for @durationMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute} other{{count} minutes}}'**
  String durationMinutes(int count);

  /// No description provided for @durationHours.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour} other{{count} hours}}'**
  String durationHours(int count);

  /// No description provided for @durationDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String durationDays(int count);

  /// No description provided for @reminderCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom date & time…'**
  String get reminderCustom;

  /// No description provided for @reminderNeedsDueDate.
  ///
  /// In en, this message translates to:
  /// **'Set a due date to add reminders before it.'**
  String get reminderNeedsDueDate;

  /// No description provided for @removeReminder.
  ///
  /// In en, this message translates to:
  /// **'Remove reminder'**
  String get removeReminder;

  /// No description provided for @hasReminders.
  ///
  /// In en, this message translates to:
  /// **'Has reminders'**
  String get hasReminders;

  /// No description provided for @notificationsDenied.
  ///
  /// In en, this message translates to:
  /// **'Notifications are off for Taskwise. Turn them on in the phone\'s Settings to get reminders.'**
  String get notificationsDenied;

  /// No description provided for @notifDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get notifDone;

  /// No description provided for @notifSnooze.
  ///
  /// In en, this message translates to:
  /// **'Snooze {duration}'**
  String notifSnooze(String duration);

  /// No description provided for @snoozeMinutesShort.
  ///
  /// In en, this message translates to:
  /// **'{count} min'**
  String snoozeMinutesShort(int count);

  /// No description provided for @notifReminder.
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get notifReminder;

  /// No description provided for @notifOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get notifOpen;

  /// No description provided for @notifChannel.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get notifChannel;

  /// No description provided for @notifDue.
  ///
  /// In en, this message translates to:
  /// **'Due: {when}'**
  String notifDue(String when);

  /// Under a continuing series' notification: when the new episode comes out.
  ///
  /// In en, this message translates to:
  /// **'Comes out: {when}'**
  String notifEpisodeOut(String when);

  /// No description provided for @notifClassAt.
  ///
  /// In en, this message translates to:
  /// **'Class: {when}'**
  String notifClassAt(String when);

  /// No description provided for @notifExamAt.
  ///
  /// In en, this message translates to:
  /// **'Exam: {when}'**
  String notifExamAt(String when);

  /// No description provided for @notifSnoozed.
  ///
  /// In en, this message translates to:
  /// **'Snoozed · Due: {when}'**
  String notifSnoozed(String when);

  /// No description provided for @settingsNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get settingsNotifications;

  /// No description provided for @defaultReminder.
  ///
  /// In en, this message translates to:
  /// **'Default reminder (when a task gets a time)'**
  String get defaultReminder;

  /// No description provided for @defaultReminderNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get defaultReminderNone;

  /// No description provided for @defaultReminderAtDue.
  ///
  /// In en, this message translates to:
  /// **'At due time'**
  String get defaultReminderAtDue;

  /// No description provided for @defaultReminderMin15.
  ///
  /// In en, this message translates to:
  /// **'15 min before'**
  String get defaultReminderMin15;

  /// No description provided for @snoozeOptions.
  ///
  /// In en, this message translates to:
  /// **'Snooze options (up to 3)'**
  String get snoozeOptions;

  /// No description provided for @minutesShort.
  ///
  /// In en, this message translates to:
  /// **'{count} min'**
  String minutesShort(int count);

  /// No description provided for @allDayReminderTime.
  ///
  /// In en, this message translates to:
  /// **'All-day tasks remind at'**
  String get allDayReminderTime;

  /// No description provided for @settingsBackground.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get settingsBackground;

  /// No description provided for @keepRunning.
  ///
  /// In en, this message translates to:
  /// **'Keep running when the window is closed'**
  String get keepRunning;

  /// No description provided for @keepRunningHint.
  ///
  /// In en, this message translates to:
  /// **'Reminders only appear while Taskwise is running. Closing the window keeps it in the tray.'**
  String get keepRunningHint;

  /// No description provided for @startOnLogin.
  ///
  /// In en, this message translates to:
  /// **'Start when I log in'**
  String get startOnLogin;

  /// No description provided for @linuxTrayHint.
  ///
  /// In en, this message translates to:
  /// **'On GNOME the tray icon needs the AppIndicator extension. Without it, open Taskwise from the app menu to bring the window back.'**
  String get linuxTrayHint;

  /// No description provided for @trayShow.
  ///
  /// In en, this message translates to:
  /// **'Show Taskwise'**
  String get trayShow;

  /// No description provided for @trayQuit.
  ///
  /// In en, this message translates to:
  /// **'Quit Taskwise'**
  String get trayQuit;

  /// No description provided for @settingsSync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get settingsSync;

  /// No description provided for @syncNotConnectedHint.
  ///
  /// In en, this message translates to:
  /// **'Keep your tasks the same on all your devices through your own Taskwise server.'**
  String get syncNotConnectedHint;

  /// No description provided for @syncConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect to your server'**
  String get syncConnect;

  /// No description provided for @syncSignedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {username}'**
  String syncSignedInAs(String username);

  /// No description provided for @syncStatusSynced.
  ///
  /// In en, this message translates to:
  /// **'Synced {when}'**
  String syncStatusSynced(String when);

  /// No description provided for @syncStatusNever.
  ///
  /// In en, this message translates to:
  /// **'Not synced yet'**
  String get syncStatusNever;

  /// No description provided for @syncStatusSyncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get syncStatusSyncing;

  /// No description provided for @syncStatusOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline. Changes will sync when the server can be reached.'**
  String get syncStatusOffline;

  /// No description provided for @syncStatusSignedOut.
  ///
  /// In en, this message translates to:
  /// **'Signed out. Sign in again to keep syncing.'**
  String get syncStatusSignedOut;

  /// No description provided for @syncStatusLocked.
  ///
  /// In en, this message translates to:
  /// **'Locked. Enter your encryption key to sync this device.'**
  String get syncStatusLocked;

  /// No description provided for @syncStatusEncryptionOff.
  ///
  /// In en, this message translates to:
  /// **'Encryption was turned off. Syncing has stopped here.'**
  String get syncStatusEncryptionOff;

  /// No description provided for @syncStatusPaused.
  ///
  /// In en, this message translates to:
  /// **'Your account is paused. Ask the person who runs your server.'**
  String get syncStatusPaused;

  /// No description provided for @syncStatusError.
  ///
  /// In en, this message translates to:
  /// **'Sync problem: {message}'**
  String syncStatusError(String message);

  /// No description provided for @syncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncNow;

  /// No description provided for @syncSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get syncSignOut;

  /// No description provided for @syncSignOutConfirm.
  ///
  /// In en, this message translates to:
  /// **'Sign out of {server}? This device stops syncing. Your tasks stay on it.'**
  String syncSignOutConfirm(String server);

  /// No description provided for @syncSignOutConfirmWeb.
  ///
  /// In en, this message translates to:
  /// **'Sign out of {server}? This browser stops syncing.'**
  String syncSignOutConfirmWeb(String server);

  /// No description provided for @syncSignOutRemoveData.
  ///
  /// In en, this message translates to:
  /// **'Also remove my tasks from this browser'**
  String get syncSignOutRemoveData;

  /// No description provided for @syncSignInAgain.
  ///
  /// In en, this message translates to:
  /// **'Sign in again'**
  String get syncSignInAgain;

  /// No description provided for @timeJustNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get timeJustNow;

  /// No description provided for @timeMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 min ago} other{{count} min ago}}'**
  String timeMinutesAgo(int count);

  /// No description provided for @timeHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour ago} other{{count} hours ago}}'**
  String timeHoursAgo(int count);

  /// No description provided for @timeDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{yesterday} other{{count} days ago}}'**
  String timeDaysAgo(int count);

  /// No description provided for @signInTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect to your server'**
  String get signInTitle;

  /// No description provided for @signInServer.
  ///
  /// In en, this message translates to:
  /// **'Server address'**
  String get signInServer;

  /// No description provided for @signInServerHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. your-app.vercel.app'**
  String get signInServerHint;

  /// No description provided for @signInUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get signInUsername;

  /// No description provided for @signInPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get signInPassword;

  /// No description provided for @signInDeviceName.
  ///
  /// In en, this message translates to:
  /// **'Name of this device'**
  String get signInDeviceName;

  /// No description provided for @signInButton.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signInButton;

  /// No description provided for @signInCreateAccount.
  ///
  /// In en, this message translates to:
  /// **'Is it a new server of yours? Create its account'**
  String get signInCreateAccount;

  /// No description provided for @signInCreateAccountHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter the setup secret you set on the server (SETUP_SECRET). Choose a password of at least 10 characters.'**
  String get signInCreateAccountHelp;

  /// No description provided for @signInSetupSecret.
  ///
  /// In en, this message translates to:
  /// **'Setup secret'**
  String get signInSetupSecret;

  /// No description provided for @signInCreateButton.
  ///
  /// In en, this message translates to:
  /// **'Create account and sign in'**
  String get signInCreateButton;

  /// No description provided for @signInHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'I already have an account'**
  String get signInHaveAccount;

  /// No description provided for @accountLinkHint.
  ///
  /// In en, this message translates to:
  /// **'Do you have a link from your other device, an invite or a password link?'**
  String get accountLinkHint;

  /// No description provided for @accountLinkHave.
  ///
  /// In en, this message translates to:
  /// **'I have a link'**
  String get accountLinkHave;

  /// No description provided for @accountLinkPasteTitle.
  ///
  /// In en, this message translates to:
  /// **'Paste your link'**
  String get accountLinkPasteTitle;

  /// No description provided for @accountLinkPasteLabel.
  ///
  /// In en, this message translates to:
  /// **'Your link'**
  String get accountLinkPasteLabel;

  /// No description provided for @accountLinkPasteError.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a Taskwise link. Copy the whole link and try again.'**
  String get accountLinkPasteError;

  /// No description provided for @accountLinkOpen.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get accountLinkOpen;

  /// No description provided for @linkCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get linkCopied;

  /// No description provided for @linkInvalid.
  ///
  /// In en, this message translates to:
  /// **'This link doesn\'t work any more. It was used already, or it\'s too old. Ask for a new one.'**
  String get linkInvalid;

  /// No description provided for @inviteRequestTitle.
  ///
  /// In en, this message translates to:
  /// **'Ask for an invite'**
  String get inviteRequestTitle;

  /// No description provided for @inviteRequestIntro.
  ///
  /// In en, this message translates to:
  /// **'No account yet? Ask the person who runs the server. If they invite you, you get an email with a link.'**
  String get inviteRequestIntro;

  /// No description provided for @inviteRequestName.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get inviteRequestName;

  /// No description provided for @inviteRequestEmail.
  ///
  /// In en, this message translates to:
  /// **'Your email address'**
  String get inviteRequestEmail;

  /// No description provided for @inviteRequestEmailError.
  ///
  /// In en, this message translates to:
  /// **'That doesn\'t look like an email address.'**
  String get inviteRequestEmailError;

  /// No description provided for @inviteRequestPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Your name and email address go to the person who runs the server, by email. The server doesn\'t keep them.'**
  String get inviteRequestPrivacy;

  /// No description provided for @inviteRequestSend.
  ///
  /// In en, this message translates to:
  /// **'Send request'**
  String get inviteRequestSend;

  /// No description provided for @inviteRequestSent.
  ///
  /// In en, this message translates to:
  /// **'Your request is on its way'**
  String get inviteRequestSent;

  /// No description provided for @inviteRequestSentText.
  ///
  /// In en, this message translates to:
  /// **'The answer comes to {email}. When you have a link, open it, or choose “I have a link” here.'**
  String inviteRequestSentText(String email);

  /// No description provided for @inviteRequestOff.
  ///
  /// In en, this message translates to:
  /// **'This server doesn\'t take requests. Ask the person who runs it for a link.'**
  String get inviteRequestOff;

  /// No description provided for @inviteRequestTooMany.
  ///
  /// In en, this message translates to:
  /// **'This server got too many requests. Try again later.'**
  String get inviteRequestTooMany;

  /// No description provided for @inviteRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'The server couldn\'t send your request. Try again later, or ask the person who runs it for a link.'**
  String get inviteRequestFailed;

  /// No description provided for @inviteTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Taskwise'**
  String get inviteTitle;

  /// No description provided for @inviteIntro.
  ///
  /// In en, this message translates to:
  /// **'You\'re invited to {server}. Choose a username and a password for your account.'**
  String inviteIntro(String server);

  /// No description provided for @inviteCreate.
  ///
  /// In en, this message translates to:
  /// **'Create my account'**
  String get inviteCreate;

  /// No description provided for @inviteCreated.
  ///
  /// In en, this message translates to:
  /// **'Your account is ready. You only need to sign in.'**
  String get inviteCreated;

  /// No description provided for @inviteUsernameTaken.
  ///
  /// In en, this message translates to:
  /// **'That username is taken. Choose another one.'**
  String get inviteUsernameTaken;

  /// No description provided for @inviteServerFull.
  ///
  /// In en, this message translates to:
  /// **'This server has no room for more accounts. Tell the person who runs it.'**
  String get inviteServerFull;

  /// No description provided for @inviteSignedIn.
  ///
  /// In en, this message translates to:
  /// **'You\'re already signed in as {username} on {server}. To use this invite, sign out first.'**
  String inviteSignedIn(String username, String server);

  /// No description provided for @inviteForAppHelp.
  ///
  /// In en, this message translates to:
  /// **'Is Taskwise installed on this device? Copy the invite, then choose Connect and “I have a link” in the app.'**
  String get inviteForAppHelp;

  /// No description provided for @inviteForApp.
  ///
  /// In en, this message translates to:
  /// **'Copy the invite for the app'**
  String get inviteForApp;

  /// No description provided for @resetTitle.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get resetTitle;

  /// No description provided for @resetIntro.
  ///
  /// In en, this message translates to:
  /// **'Choose a new password for {username} on {server}.'**
  String resetIntro(String username, String server);

  /// No description provided for @resetSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out all my devices'**
  String get resetSignOut;

  /// No description provided for @resetButton.
  ///
  /// In en, this message translates to:
  /// **'Set password'**
  String get resetButton;

  /// No description provided for @resetDone.
  ///
  /// In en, this message translates to:
  /// **'Your password is changed. Use it the next time you sign in.'**
  String get resetDone;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot your password?'**
  String get forgotPassword;

  /// No description provided for @forgotPasswordText.
  ///
  /// In en, this message translates to:
  /// **'Ask the person who invited you for a password link. It lets you choose a new password.\n\nIs it your own server? You can set a new password with its setup secret.'**
  String get forgotPasswordText;

  /// No description provided for @forgotPasswordOwner.
  ///
  /// In en, this message translates to:
  /// **'It\'s my server'**
  String get forgotPasswordOwner;

  /// No description provided for @ownerResetHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter the setup secret you set on the server (SETUP_SECRET), and a new password for your account.'**
  String get ownerResetHelp;

  /// No description provided for @ownerResetButton.
  ///
  /// In en, this message translates to:
  /// **'Set password and sign in'**
  String get ownerResetButton;

  /// No description provided for @encryptionTitle.
  ///
  /// In en, this message translates to:
  /// **'Encryption'**
  String get encryptionTitle;

  /// No description provided for @encryptionStatusOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get encryptionStatusOff;

  /// No description provided for @encryptionStatusOn.
  ///
  /// In en, this message translates to:
  /// **'On. Only your devices can read your tasks.'**
  String get encryptionStatusOn;

  /// No description provided for @encryptionIntro.
  ///
  /// In en, this message translates to:
  /// **'Lock your tasks with a key before they leave your device, so that nobody can read them on the server. Not even the person who runs it.'**
  String get encryptionIntro;

  /// No description provided for @encryptionPointKey.
  ///
  /// In en, this message translates to:
  /// **'You choose an encryption key and enter it once on each device.'**
  String get encryptionPointKey;

  /// No description provided for @encryptionPointLoss.
  ///
  /// In en, this message translates to:
  /// **'If you lose the key, the recovery code and all your devices, your tasks are gone for good. Nobody can bring them back.'**
  String get encryptionPointLoss;

  /// No description provided for @encryptionPointDevices.
  ///
  /// In en, this message translates to:
  /// **'All your devices need Taskwise 1.8.0 or newer. Older ones stop syncing.'**
  String get encryptionPointDevices;

  /// No description provided for @encryptionPointVisible.
  ///
  /// In en, this message translates to:
  /// **'The server still knows how many tasks you have, when you change them and when your browser should remind you.'**
  String get encryptionPointVisible;

  /// No description provided for @encryptionTurnOn.
  ///
  /// In en, this message translates to:
  /// **'Turn on encryption'**
  String get encryptionTurnOn;

  /// No description provided for @encryptionKey.
  ///
  /// In en, this message translates to:
  /// **'Encryption key'**
  String get encryptionKey;

  /// No description provided for @encryptionKeyAgain.
  ///
  /// In en, this message translates to:
  /// **'Encryption key again'**
  String get encryptionKeyAgain;

  /// No description provided for @encryptionKeyHint.
  ///
  /// In en, this message translates to:
  /// **'At least 12 characters. Four random words are a good key.'**
  String get encryptionKeyHint;

  /// No description provided for @encryptionKeyTooShort.
  ///
  /// In en, this message translates to:
  /// **'At least 12 characters'**
  String get encryptionKeyTooShort;

  /// No description provided for @encryptionKeyMismatch.
  ///
  /// In en, this message translates to:
  /// **'The two keys aren\'t the same.'**
  String get encryptionKeyMismatch;

  /// No description provided for @encryptionKeyIsPassword.
  ///
  /// In en, this message translates to:
  /// **'Choose a key that isn\'t your password. The server sees your password when you sign in.'**
  String get encryptionKeyIsPassword;

  /// No description provided for @encryptionPassword.
  ///
  /// In en, this message translates to:
  /// **'Your Taskwise password'**
  String get encryptionPassword;

  /// No description provided for @encryptionContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get encryptionContinue;

  /// No description provided for @encryptionShowKey.
  ///
  /// In en, this message translates to:
  /// **'Show key'**
  String get encryptionShowKey;

  /// No description provided for @encryptionHideKey.
  ///
  /// In en, this message translates to:
  /// **'Hide key'**
  String get encryptionHideKey;

  /// No description provided for @recoveryTitle.
  ///
  /// In en, this message translates to:
  /// **'Save your recovery code'**
  String get recoveryTitle;

  /// No description provided for @recoveryText.
  ///
  /// In en, this message translates to:
  /// **'If you forget your encryption key, this code opens your tasks. Write it down, or save it somewhere safe. Taskwise won\'t show it again.'**
  String get recoveryText;

  /// No description provided for @recoveryCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy the code'**
  String get recoveryCopy;

  /// No description provided for @recoveryCopied.
  ///
  /// In en, this message translates to:
  /// **'Recovery code copied'**
  String get recoveryCopied;

  /// No description provided for @recoveryConfirm.
  ///
  /// In en, this message translates to:
  /// **'The last 4 characters of the code'**
  String get recoveryConfirm;

  /// No description provided for @recoveryConfirmWrong.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t how the code ends. Save it first, then type its last 4 characters.'**
  String get recoveryConfirmWrong;

  /// No description provided for @encryptionTurnedOn.
  ///
  /// In en, this message translates to:
  /// **'Encryption is on'**
  String get encryptionTurnedOn;

  /// No description provided for @encryptionOnText.
  ///
  /// In en, this message translates to:
  /// **'Only your devices can read your tasks. When you sign in on a new device, enter your encryption key there.'**
  String get encryptionOnText;

  /// No description provided for @encryptionChangeKey.
  ///
  /// In en, this message translates to:
  /// **'Change the encryption key'**
  String get encryptionChangeKey;

  /// No description provided for @encryptionChangeKeyHint.
  ///
  /// In en, this message translates to:
  /// **'Also if you forgot it. You get a new recovery code too.'**
  String get encryptionChangeKeyHint;

  /// No description provided for @encryptionChangeKeyText.
  ///
  /// In en, this message translates to:
  /// **'The old key and the old recovery code stop working. Your devices stay unlocked.'**
  String get encryptionChangeKeyText;

  /// No description provided for @encryptionKeyChanged.
  ///
  /// In en, this message translates to:
  /// **'Encryption key changed'**
  String get encryptionKeyChanged;

  /// No description provided for @encryptionTurnOff.
  ///
  /// In en, this message translates to:
  /// **'Turn off encryption'**
  String get encryptionTurnOff;

  /// No description provided for @encryptionTurnOffText.
  ///
  /// In en, this message translates to:
  /// **'Your tasks become readable on the server again. Your other devices ask before they sync without encryption.'**
  String get encryptionTurnOffText;

  /// No description provided for @encryptionTurnedOff.
  ///
  /// In en, this message translates to:
  /// **'Encryption is off'**
  String get encryptionTurnedOff;

  /// No description provided for @encryptionServerOld.
  ///
  /// In en, this message translates to:
  /// **'Your server doesn\'t have encryption yet. Ask the person who runs it to update it.'**
  String get encryptionServerOld;

  /// No description provided for @encryptionAlreadyOn.
  ///
  /// In en, this message translates to:
  /// **'Encryption was just turned on on another device. Go back and enter that key.'**
  String get encryptionAlreadyOn;

  /// No description provided for @unlockTitle.
  ///
  /// In en, this message translates to:
  /// **'Unlock your tasks'**
  String get unlockTitle;

  /// No description provided for @unlockText.
  ///
  /// In en, this message translates to:
  /// **'Your account is encrypted. Enter your encryption key or your recovery code, once on this device.'**
  String get unlockText;

  /// No description provided for @unlockField.
  ///
  /// In en, this message translates to:
  /// **'Encryption key or recovery code'**
  String get unlockField;

  /// No description provided for @unlockButton.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlockButton;

  /// No description provided for @unlockWrong.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t your encryption key or your recovery code.'**
  String get unlockWrong;

  /// No description provided for @unlockDone.
  ///
  /// In en, this message translates to:
  /// **'Unlocked'**
  String get unlockDone;

  /// No description provided for @unlockForgot.
  ///
  /// In en, this message translates to:
  /// **'Forgot it?'**
  String get unlockForgot;

  /// No description provided for @unlockForgotText.
  ///
  /// In en, this message translates to:
  /// **'Is one of your other devices unlocked? Open Settings → Sync → Encryption there and change the key. Then enter the new one here.\n\nYour recovery code works too.\n\nIf you have neither, start over: the encrypted tasks on the server are deleted, encryption is turned off, and the tasks on this device are uploaded again. Tasks that aren\'t on any of your devices are lost.'**
  String get unlockForgotText;

  /// No description provided for @startOver.
  ///
  /// In en, this message translates to:
  /// **'Start over'**
  String get startOver;

  /// No description provided for @startOverTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete the encrypted tasks?'**
  String get startOverTitle;

  /// No description provided for @startOverText.
  ///
  /// In en, this message translates to:
  /// **'This deletes your encrypted tasks on the server. It can\'t be undone. The tasks on this device stay.'**
  String get startOverText;

  /// No description provided for @encryptionOffTitle.
  ///
  /// In en, this message translates to:
  /// **'Encryption was turned off'**
  String get encryptionOffTitle;

  /// No description provided for @encryptionOffText.
  ///
  /// In en, this message translates to:
  /// **'Your server says that your account isn\'t encrypted any more.\n\nDid you turn it off or start over on another device? Then turn it off here too. Your tasks are uploaded without encryption.\n\nIf it wasn\'t you, sign out and ask the person who runs your server.'**
  String get encryptionOffText;

  /// No description provided for @encryptionOffAccept.
  ///
  /// In en, this message translates to:
  /// **'Turn it off here too'**
  String get encryptionOffAccept;

  /// No description provided for @encryptionOffShow.
  ///
  /// In en, this message translates to:
  /// **'What now?'**
  String get encryptionOffShow;

  /// No description provided for @changePassword.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get changePassword;

  /// No description provided for @currentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get currentPassword;

  /// No description provided for @newPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newPassword;

  /// No description provided for @wrongCurrentPassword.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t your current password.'**
  String get wrongCurrentPassword;

  /// No description provided for @passwordSignOutOthers.
  ///
  /// In en, this message translates to:
  /// **'Sign out my other devices'**
  String get passwordSignOutOthers;

  /// No description provided for @passwordChanged.
  ///
  /// In en, this message translates to:
  /// **'Password changed'**
  String get passwordChanged;

  /// No description provided for @passwordShow.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get passwordShow;

  /// No description provided for @passwordHide.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get passwordHide;

  /// No description provided for @otherAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'There are tasks from another account here'**
  String get otherAccountTitle;

  /// No description provided for @otherAccountText.
  ///
  /// In en, this message translates to:
  /// **'Someone else signed in on this device before, and their tasks are still on it.\n\nRemove them from this device, or add them to the account you\'re signing in to?\n\nRemoving keeps what their account already has. Changes that haven\'t synced yet are lost.'**
  String get otherAccountText;

  /// No description provided for @otherAccountMerge.
  ///
  /// In en, this message translates to:
  /// **'Add them to my account'**
  String get otherAccountMerge;

  /// No description provided for @otherAccountRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from this device'**
  String get otherAccountRemove;

  /// No description provided for @fieldRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get fieldRequired;

  /// No description provided for @passwordTooShort.
  ///
  /// In en, this message translates to:
  /// **'At least 10 characters'**
  String get passwordTooShort;

  /// No description provided for @signInErrorUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach the server. Check the address and your connection.'**
  String get signInErrorUnreachable;

  /// No description provided for @signInErrorNeedsHttps.
  ///
  /// In en, this message translates to:
  /// **'This server must use https:// to work in the browser'**
  String get signInErrorNeedsHttps;

  /// No description provided for @signInErrorBlockedInBrowser.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach this server from the browser. If it\'s yours, update it to Taskwise 1.3.0 or later.'**
  String get signInErrorBlockedInBrowser;

  /// No description provided for @signInErrorBadAddress.
  ///
  /// In en, this message translates to:
  /// **'That doesn\'t look like a server address.'**
  String get signInErrorBadAddress;

  /// No description provided for @signInErrorNotTaskwise.
  ///
  /// In en, this message translates to:
  /// **'That address answered, but it isn\'t a Taskwise server.'**
  String get signInErrorNotTaskwise;

  /// No description provided for @signInErrorWrongPassword.
  ///
  /// In en, this message translates to:
  /// **'Wrong username or password.'**
  String get signInErrorWrongPassword;

  /// No description provided for @signInErrorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many failed tries. Try again in {minutes} min.'**
  String signInErrorRateLimited(int minutes);

  /// No description provided for @signInErrorWrongSecret.
  ///
  /// In en, this message translates to:
  /// **'Wrong setup secret.'**
  String get signInErrorWrongSecret;

  /// No description provided for @signInErrorAccountExists.
  ///
  /// In en, this message translates to:
  /// **'The account already exists. Sign in instead.'**
  String get signInErrorAccountExists;

  /// No description provided for @signInErrorSetupDisabled.
  ///
  /// In en, this message translates to:
  /// **'Account setup is turned off on the server (SETUP_SECRET isn\'t set).'**
  String get signInErrorSetupDisabled;

  /// No description provided for @signInErrorOther.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong: {message}'**
  String signInErrorOther(String message);

  /// No description provided for @syncBannerText.
  ///
  /// In en, this message translates to:
  /// **'Sync your devices: connect to your Taskwise server.'**
  String get syncBannerText;

  /// No description provided for @syncBannerConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get syncBannerConnect;

  /// No description provided for @syncBannerLater.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get syncBannerLater;

  /// No description provided for @devicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get devicesTitle;

  /// No description provided for @devicesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Add, rename or remove your devices'**
  String get devicesSubtitle;

  /// No description provided for @deviceThis.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get deviceThis;

  /// No description provided for @deviceLastSeen.
  ///
  /// In en, this message translates to:
  /// **'Last seen {when}'**
  String deviceLastSeen(String when);

  /// No description provided for @deviceRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get deviceRename;

  /// No description provided for @deviceName.
  ///
  /// In en, this message translates to:
  /// **'Device name'**
  String get deviceName;

  /// No description provided for @deviceRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get deviceRemove;

  /// No description provided for @deviceRemoveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}? It stops syncing until it signs in again.'**
  String deviceRemoveConfirm(String name);

  /// No description provided for @addDevice.
  ///
  /// In en, this message translates to:
  /// **'Add a device'**
  String get addDevice;

  /// No description provided for @addDeviceIntro.
  ///
  /// In en, this message translates to:
  /// **'On the new device, scan this with the camera, or open the link.'**
  String get addDeviceIntro;

  /// No description provided for @addDeviceQr.
  ///
  /// In en, this message translates to:
  /// **'QR code with the link for the new device'**
  String get addDeviceQr;

  /// No description provided for @addDeviceForApp.
  ///
  /// In en, this message translates to:
  /// **'For the Windows, Linux or Android app: copy the link, then choose Connect and “I have a link” in the app.'**
  String get addDeviceForApp;

  /// No description provided for @addDeviceHint.
  ///
  /// In en, this message translates to:
  /// **'The link works once, for 10 minutes. Keep this page open: it asks you before the new device gets in.'**
  String get addDeviceHint;

  /// No description provided for @addDeviceServerOld.
  ///
  /// In en, this message translates to:
  /// **'Your server is too old for this. Update it, or sign in on the new device with your password.'**
  String get addDeviceServerOld;

  /// No description provided for @addDeviceAsk.
  ///
  /// In en, this message translates to:
  /// **'Let this device in?'**
  String get addDeviceAsk;

  /// No description provided for @addDeviceNumber.
  ///
  /// In en, this message translates to:
  /// **'The new device has to show this number:'**
  String get addDeviceNumber;

  /// No description provided for @addDeviceNumberHelp.
  ///
  /// In en, this message translates to:
  /// **'Another number, or not your device? Choose No.'**
  String get addDeviceNumberHelp;

  /// No description provided for @addDeviceYes.
  ///
  /// In en, this message translates to:
  /// **'Let it in'**
  String get addDeviceYes;

  /// No description provided for @addDeviceNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get addDeviceNo;

  /// No description provided for @addDeviceDone.
  ///
  /// In en, this message translates to:
  /// **'{name} is signed in.'**
  String addDeviceDone(String name);

  /// No description provided for @addDeviceDoneKey.
  ///
  /// In en, this message translates to:
  /// **'Enter your encryption key there to see your tasks.'**
  String get addDeviceDoneKey;

  /// No description provided for @addDeviceOver.
  ///
  /// In en, this message translates to:
  /// **'This link doesn\'t work any more. No device got in.'**
  String get addDeviceOver;

  /// No description provided for @addDeviceAgain.
  ///
  /// In en, this message translates to:
  /// **'Make a new link'**
  String get addDeviceAgain;

  /// No description provided for @joinTitle.
  ///
  /// In en, this message translates to:
  /// **'Add this device'**
  String get joinTitle;

  /// No description provided for @joinIntro.
  ///
  /// In en, this message translates to:
  /// **'Sign in as {username} on {server}. Your other device asks you whether to let this one in.'**
  String joinIntro(String username, String server);

  /// No description provided for @joinWaiting.
  ///
  /// In en, this message translates to:
  /// **'Look at your other device'**
  String get joinWaiting;

  /// No description provided for @joinWaitingText.
  ///
  /// In en, this message translates to:
  /// **'It shows the number below. Choose “Let it in” there.'**
  String get joinWaitingText;

  /// No description provided for @joinOver.
  ///
  /// In en, this message translates to:
  /// **'This link doesn\'t work any more: it was used or refused, or it is too old. Make a new one on your other device.'**
  String get joinOver;

  /// No description provided for @joinSameDevice.
  ///
  /// In en, this message translates to:
  /// **'This device made the link. Open it on the new one.'**
  String get joinSameDevice;

  /// No description provided for @joinSignedIn.
  ///
  /// In en, this message translates to:
  /// **'This device is already signed in as {username} on {server}. To use the link, sign out first.'**
  String joinSignedIn(String username, String server);

  /// No description provided for @joinForAppHelp.
  ///
  /// In en, this message translates to:
  /// **'Is Taskwise installed on this device? Copy the link, then choose Connect and “I have a link” in the app.'**
  String get joinForAppHelp;

  /// No description provided for @joinForApp.
  ///
  /// In en, this message translates to:
  /// **'Copy the link for the app'**
  String get joinForApp;

  /// No description provided for @deviceActionFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the server. Try again when you\'re online.'**
  String get deviceActionFailed;

  /// No description provided for @notifyOn.
  ///
  /// In en, this message translates to:
  /// **'Notify on'**
  String get notifyOn;

  /// No description provided for @notifyAllDevices.
  ///
  /// In en, this message translates to:
  /// **'All devices'**
  String get notifyAllDevices;

  /// No description provided for @notifyNotificationsOff.
  ///
  /// In en, this message translates to:
  /// **'notifications off'**
  String get notifyNotificationsOff;

  /// No description provided for @notifyNoDevice.
  ///
  /// In en, this message translates to:
  /// **'No device chosen: this task won\'t remind anywhere.'**
  String get notifyNoDevice;

  /// No description provided for @notNotifiedHere.
  ///
  /// In en, this message translates to:
  /// **'Doesn\'t remind on this device'**
  String get notNotifiedHere;

  /// No description provided for @notifTestButton.
  ///
  /// In en, this message translates to:
  /// **'Send a test notification'**
  String get notifTestButton;

  /// No description provided for @webNotifUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This browser can\'t show notifications.'**
  String get webNotifUnsupported;

  /// No description provided for @webNotifNeedsHomeScreen.
  ///
  /// In en, this message translates to:
  /// **'Add Taskwise to your Home Screen first, then turn on notifications there.'**
  String get webNotifNeedsHomeScreen;

  /// No description provided for @webNotifHowToAdd.
  ///
  /// In en, this message translates to:
  /// **'How to add it'**
  String get webNotifHowToAdd;

  /// No description provided for @webNotifNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'This server isn\'t set up for reminders yet.'**
  String get webNotifNotConfigured;

  /// No description provided for @webNotifSetupLink.
  ///
  /// In en, this message translates to:
  /// **'How to set it up'**
  String get webNotifSetupLink;

  /// No description provided for @webNotifDenied.
  ///
  /// In en, this message translates to:
  /// **'Notifications are blocked for this site. Allow them in the browser\'s settings.'**
  String get webNotifDenied;

  /// No description provided for @webNotifSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in to your server first, then turn on notifications here.'**
  String get webNotifSignIn;

  /// No description provided for @webNotifTurnOn.
  ///
  /// In en, this message translates to:
  /// **'Turn on notifications in this browser'**
  String get webNotifTurnOn;

  /// No description provided for @webNotifOn.
  ///
  /// In en, this message translates to:
  /// **'Notifications are on in this browser.'**
  String get webNotifOn;

  /// No description provided for @webNotifPlannedUntil.
  ///
  /// In en, this message translates to:
  /// **'Reminders planned until {date}'**
  String webNotifPlannedUntil(String date);

  /// No description provided for @webNotifNoUpcoming.
  ///
  /// In en, this message translates to:
  /// **'No upcoming reminders'**
  String get webNotifNoUpcoming;

  /// No description provided for @webNotifTurnOff.
  ///
  /// In en, this message translates to:
  /// **'Turn off'**
  String get webNotifTurnOff;

  /// No description provided for @webNotifFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t turn on notifications. Check your connection and try again.'**
  String get webNotifFailed;

  /// No description provided for @webNotifTurnOffFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t turn off notifications. Try again.'**
  String get webNotifTurnOffFailed;

  /// No description provided for @webNotifPlanFailed.
  ///
  /// In en, this message translates to:
  /// **'Reminders couldn\'t be planned on the server. They\'ll be retried.'**
  String get webNotifPlanFailed;

  /// No description provided for @notifTestBody.
  ///
  /// In en, this message translates to:
  /// **'Notifications work on this device.'**
  String get notifTestBody;

  /// No description provided for @notifTestDenied.
  ///
  /// In en, this message translates to:
  /// **'Notifications are turned off for Taskwise. Turn them on in the system settings.'**
  String get notifTestDenied;

  /// No description provided for @notifTestSent.
  ///
  /// In en, this message translates to:
  /// **'Sent. If nothing appeared, check the system\'s notification settings (and Focus / Do Not Disturb).'**
  String get notifTestSent;

  /// No description provided for @reminderPassed.
  ///
  /// In en, this message translates to:
  /// **'time passed'**
  String get reminderPassed;

  /// No description provided for @deviceMain.
  ///
  /// In en, this message translates to:
  /// **'Main device'**
  String get deviceMain;

  /// No description provided for @devicesMainHint.
  ///
  /// In en, this message translates to:
  /// **'The main device manages the others: only it can remove or rename them.'**
  String get devicesMainHint;

  /// No description provided for @deviceMakeMain.
  ///
  /// In en, this message translates to:
  /// **'Make main device'**
  String get deviceMakeMain;

  /// No description provided for @deviceMakeMainConfirm.
  ///
  /// In en, this message translates to:
  /// **'Make {name} the main device? This device then can\'t remove or rename other devices any more.'**
  String deviceMakeMainConfirm(String name);

  /// No description provided for @deviceClaimMain.
  ///
  /// In en, this message translates to:
  /// **'Make this the main device'**
  String get deviceClaimMain;

  /// No description provided for @deviceClaimMainHelp.
  ///
  /// In en, this message translates to:
  /// **'If the main device is lost, enter your account password to make this one the main device.'**
  String get deviceClaimMainHelp;

  /// No description provided for @deviceWrongPassword.
  ///
  /// In en, this message translates to:
  /// **'Wrong password.'**
  String get deviceWrongPassword;

  /// No description provided for @peopleTitle.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get peopleTitle;

  /// No description provided for @peopleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Invite people to your server'**
  String get peopleSubtitle;

  /// No description provided for @peopleHint.
  ///
  /// In en, this message translates to:
  /// **'Everyone has their own account and their own tasks. Nobody sees yours, and you don\'t see theirs here.'**
  String get peopleHint;

  /// No description provided for @peopleInvite.
  ///
  /// In en, this message translates to:
  /// **'Invite someone'**
  String get peopleInvite;

  /// No description provided for @peopleInviteLabel.
  ///
  /// In en, this message translates to:
  /// **'Who is it for?'**
  String get peopleInviteLabel;

  /// No description provided for @peopleInviteLabelHelp.
  ///
  /// In en, this message translates to:
  /// **'Only you see this. You can leave it empty.'**
  String get peopleInviteLabelHelp;

  /// No description provided for @peopleMakeLink.
  ///
  /// In en, this message translates to:
  /// **'Make a link'**
  String get peopleMakeLink;

  /// No description provided for @copyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get copyLink;

  /// No description provided for @peopleInviteReady.
  ///
  /// In en, this message translates to:
  /// **'Your invite is ready'**
  String get peopleInviteReady;

  /// No description provided for @peopleInviteReadyText.
  ///
  /// In en, this message translates to:
  /// **'Send this link to one person. It works once, until {date}. You can\'t see it again after closing this.'**
  String peopleInviteReadyText(String date);

  /// No description provided for @peopleInviteOpen.
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get peopleInviteOpen;

  /// No description provided for @peopleInviteFor.
  ///
  /// In en, this message translates to:
  /// **'Invite for {name}'**
  String peopleInviteFor(String name);

  /// No description provided for @peopleInviteExpires.
  ///
  /// In en, this message translates to:
  /// **'Not used yet. Works until {date}'**
  String peopleInviteExpires(String date);

  /// No description provided for @peopleInviteCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel invite'**
  String get peopleInviteCancel;

  /// No description provided for @peopleInviteCancelText.
  ///
  /// In en, this message translates to:
  /// **'The link you sent stops working.'**
  String get peopleInviteCancelText;

  /// No description provided for @peopleInviteCancelConfirm.
  ///
  /// In en, this message translates to:
  /// **'Cancel the invite'**
  String get peopleInviteCancelConfirm;

  /// No description provided for @peopleYou.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get peopleYou;

  /// No description provided for @peopleDevices.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No devices} =1{1 device} other{{count} devices}}'**
  String peopleDevices(int count);

  /// No description provided for @peopleNeverSeen.
  ///
  /// In en, this message translates to:
  /// **'Never signed in'**
  String get peopleNeverSeen;

  /// No description provided for @peoplePaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get peoplePaused;

  /// No description provided for @peopleDeletedOn.
  ///
  /// In en, this message translates to:
  /// **'Removed. Their tasks are deleted on {date}'**
  String peopleDeletedOn(String date);

  /// No description provided for @assistantsTitle.
  ///
  /// In en, this message translates to:
  /// **'Connected assistants'**
  String get assistantsTitle;

  /// No description provided for @assistantsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'What Claude may see and change'**
  String get assistantsSubtitle;

  /// No description provided for @assistantsHint.
  ///
  /// In en, this message translates to:
  /// **'Assistants that can use your tasks. You connect one in its own app, and can end it here at any time.'**
  String get assistantsHint;

  /// No description provided for @assistantsNone.
  ///
  /// In en, this message translates to:
  /// **'Nothing is connected.'**
  String get assistantsNone;

  /// No description provided for @assistantLocalAi.
  ///
  /// In en, this message translates to:
  /// **'Local AI'**
  String get assistantLocalAi;

  /// No description provided for @assistantMayChange.
  ///
  /// In en, this message translates to:
  /// **'Read and change'**
  String get assistantMayChange;

  /// No description provided for @assistantMayRead.
  ///
  /// In en, this message translates to:
  /// **'Read only'**
  String get assistantMayRead;

  /// No description provided for @assistantTasksOnly.
  ///
  /// In en, this message translates to:
  /// **'Only tasks'**
  String get assistantTasksOnly;

  /// No description provided for @assistantTasksAndLists.
  ///
  /// In en, this message translates to:
  /// **'Tasks and lists'**
  String get assistantTasksAndLists;

  /// No description provided for @assistantTasksAndSemesters.
  ///
  /// In en, this message translates to:
  /// **'Tasks and semesters'**
  String get assistantTasksAndSemesters;

  /// No description provided for @assistantEverything.
  ///
  /// In en, this message translates to:
  /// **'Tasks, lists and semesters'**
  String get assistantEverything;

  /// No description provided for @assistantsAddLists.
  ///
  /// In en, this message translates to:
  /// **'To let an assistant use your lists and semesters too, disconnect it, connect it again in its own app, and tick the box for them when you sign in.'**
  String get assistantsAddLists;

  /// No description provided for @assistantLastUsed.
  ///
  /// In en, this message translates to:
  /// **'Last used {when}'**
  String assistantLastUsed(String when);

  /// No description provided for @assistantNeverUsed.
  ///
  /// In en, this message translates to:
  /// **'Not used yet'**
  String get assistantNeverUsed;

  /// No description provided for @assistantDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get assistantDisconnect;

  /// No description provided for @assistantDisconnectText.
  ///
  /// In en, this message translates to:
  /// **'{name} can\'t see or change anything in Taskwise any more. Your tasks, lists and semesters stay as they are.'**
  String assistantDisconnectText(String name);

  /// No description provided for @assistantsConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect Claude'**
  String get assistantsConnect;

  /// No description provided for @assistantsConnectHow.
  ///
  /// In en, this message translates to:
  /// **'On claude.ai, open Settings → Connectors → Add custom connector, and enter this address. Then sign in with your Taskwise username and password.'**
  String get assistantsConnectHow;

  /// No description provided for @assistantsCopyAddress.
  ///
  /// In en, this message translates to:
  /// **'Copy address'**
  String get assistantsCopyAddress;

  /// No description provided for @assistantsAddressCopied.
  ///
  /// In en, this message translates to:
  /// **'Address copied'**
  String get assistantsAddressCopied;

  /// No description provided for @assistantsEncrypted.
  ///
  /// In en, this message translates to:
  /// **'Your account is encrypted, so the server can\'t read your tasks, and neither can an assistant.'**
  String get assistantsEncrypted;

  /// No description provided for @peopleYourPassword.
  ///
  /// In en, this message translates to:
  /// **'Your password'**
  String get peopleYourPassword;

  /// No description provided for @peopleReset.
  ///
  /// In en, this message translates to:
  /// **'Password reset link'**
  String get peopleReset;

  /// No description provided for @peopleResetText.
  ///
  /// In en, this message translates to:
  /// **'{name} forgot their password? Make a link for choosing a new one.'**
  String peopleResetText(String name);

  /// No description provided for @peopleResetReady.
  ///
  /// In en, this message translates to:
  /// **'The link is ready'**
  String get peopleResetReady;

  /// No description provided for @peopleResetReadyText.
  ///
  /// In en, this message translates to:
  /// **'Send this link to {name} and nobody else: whoever opens it can choose the password. It works once, for 24 hours.'**
  String peopleResetReadyText(String name);

  /// No description provided for @peoplePause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get peoplePause;

  /// No description provided for @peoplePauseText.
  ///
  /// In en, this message translates to:
  /// **'{name} can\'t sync or sign in, and gets no web reminders, until you resume the account. Nothing is deleted.'**
  String peoplePauseText(String name);

  /// No description provided for @peoplePauseConfirm.
  ///
  /// In en, this message translates to:
  /// **'Pause {name}'**
  String peoplePauseConfirm(String name);

  /// No description provided for @peopleResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get peopleResume;

  /// No description provided for @peopleRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}?'**
  String peopleRemoveTitle(String name);

  /// No description provided for @peopleRemoveText.
  ///
  /// In en, this message translates to:
  /// **'Their devices are signed out now. Their tasks are deleted from the server after 30 days; until then you can undo it.'**
  String get peopleRemoveText;

  /// No description provided for @notifSnoozedNoDate.
  ///
  /// In en, this message translates to:
  /// **'Snoozed'**
  String get notifSnoozedNoDate;

  /// No description provided for @reminderAtLocation.
  ///
  /// In en, this message translates to:
  /// **'At a location…'**
  String get reminderAtLocation;

  /// No description provided for @locArrive.
  ///
  /// In en, this message translates to:
  /// **'Arrive'**
  String get locArrive;

  /// No description provided for @locLeave.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get locLeave;

  /// No description provided for @locChipArrive.
  ///
  /// In en, this message translates to:
  /// **'Arrive at {place}'**
  String locChipArrive(String place);

  /// No description provided for @locChipLeave.
  ///
  /// In en, this message translates to:
  /// **'Leave {place}'**
  String locChipLeave(String place);

  /// No description provided for @locDroppedPin.
  ///
  /// In en, this message translates to:
  /// **'dropped pin'**
  String get locDroppedPin;

  /// No description provided for @meters.
  ///
  /// In en, this message translates to:
  /// **'{meters} m'**
  String meters(int meters);

  /// No description provided for @locOnlyPhones.
  ///
  /// In en, this message translates to:
  /// **'Only reminds on phones (Android, or an iPhone with a shortcut)'**
  String get locOnlyPhones;

  /// No description provided for @locPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Location reminder'**
  String get locPickerTitle;

  /// No description provided for @locSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search for an address or place'**
  String get locSearchHint;

  /// No description provided for @locSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get locSearch;

  /// No description provided for @locSearchNoResults.
  ///
  /// In en, this message translates to:
  /// **'Nothing found. Try other words, or tap the map.'**
  String get locSearchNoResults;

  /// No description provided for @locSearchFailed.
  ///
  /// In en, this message translates to:
  /// **'Search didn\'t work. Check your connection, or tap the map.'**
  String get locSearchFailed;

  /// No description provided for @locTapToDrop.
  ///
  /// In en, this message translates to:
  /// **'Tap the map to put the pin where the place is.'**
  String get locTapToDrop;

  /// No description provided for @locRadius.
  ///
  /// In en, this message translates to:
  /// **'Radius'**
  String get locRadius;

  /// No description provided for @locRemindWhen.
  ///
  /// In en, this message translates to:
  /// **'Remind me when I'**
  String get locRemindWhen;

  /// No description provided for @locOnce.
  ///
  /// In en, this message translates to:
  /// **'Only once'**
  String get locOnce;

  /// No description provided for @locRang.
  ///
  /// In en, this message translates to:
  /// **'Has rung'**
  String get locRang;

  /// No description provided for @locRangHint.
  ///
  /// In en, this message translates to:
  /// **'This reminder has rung. Save it to use it once more.'**
  String get locRangHint;

  /// No description provided for @locHours.
  ///
  /// In en, this message translates to:
  /// **'Certain hours'**
  String get locHours;

  /// No description provided for @locHoursFrom.
  ///
  /// In en, this message translates to:
  /// **'From {time}'**
  String locHoursFrom(String time);

  /// No description provided for @locHoursUntil.
  ///
  /// In en, this message translates to:
  /// **'To {time}'**
  String locHoursUntil(String time);

  /// No description provided for @locHoursUntilNextDay.
  ///
  /// In en, this message translates to:
  /// **'To {time} the next day'**
  String locHoursUntilNextDay(String time);

  /// No description provided for @locHoursRange.
  ///
  /// In en, this message translates to:
  /// **'{from} – {until}'**
  String locHoursRange(String from, String until);

  /// No description provided for @locHoursHint.
  ///
  /// In en, this message translates to:
  /// **'Arriving or leaving at other times doesn\'t remind you.'**
  String get locHoursHint;

  /// No description provided for @locHoursSame.
  ///
  /// In en, this message translates to:
  /// **'Choose two different times.'**
  String get locHoursSame;

  /// No description provided for @locSaveAsPlace.
  ///
  /// In en, this message translates to:
  /// **'Save as a place'**
  String get locSaveAsPlace;

  /// No description provided for @locPlaceName.
  ///
  /// In en, this message translates to:
  /// **'Place name'**
  String get locPlaceName;

  /// No description provided for @locUseMyLocation.
  ///
  /// In en, this message translates to:
  /// **'Use my location'**
  String get locUseMyLocation;

  /// No description provided for @locNoFix.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t get your location.'**
  String get locNoFix;

  /// No description provided for @locNeedPin.
  ///
  /// In en, this message translates to:
  /// **'Choose a place first: search, tap the map or pick a saved place.'**
  String get locNeedPin;

  /// No description provided for @locNotifArrived.
  ///
  /// In en, this message translates to:
  /// **'You\'re at {place}'**
  String locNotifArrived(String place);

  /// No description provided for @locNotifArrivedNoName.
  ///
  /// In en, this message translates to:
  /// **'You\'re at the place for this task'**
  String get locNotifArrivedNoName;

  /// No description provided for @locNotifLeft.
  ///
  /// In en, this message translates to:
  /// **'You left {place}'**
  String locNotifLeft(String place);

  /// No description provided for @locNotifLeftNoName.
  ///
  /// In en, this message translates to:
  /// **'You left the place for this task'**
  String get locNotifLeftNoName;

  /// No description provided for @shortcutGuideTitle.
  ///
  /// In en, this message translates to:
  /// **'Location reminders on iPhone'**
  String get shortcutGuideTitle;

  /// No description provided for @shortcutGuideSubtitle.
  ///
  /// In en, this message translates to:
  /// **'How to get them on this iPhone'**
  String get shortcutGuideSubtitle;

  /// No description provided for @shortcutGuideIntro.
  ///
  /// In en, this message translates to:
  /// **'A web app can\'t follow your location, but your iPhone can. You set up a shortcut once for each place. It tells Taskwise when you arrive or leave, and Taskwise sends your reminders. It takes about 5 minutes.'**
  String get shortcutGuideIntro;

  /// No description provided for @shortcutOfferText.
  ///
  /// In en, this message translates to:
  /// **'To remind you at a place, your iPhone needs a shortcut. You set it up once for each place.\n\nYou can do it later from Settings → Location reminders.'**
  String get shortcutOfferText;

  /// No description provided for @shortcutOfferShow.
  ///
  /// In en, this message translates to:
  /// **'Show me how'**
  String get shortcutOfferShow;

  /// No description provided for @shortcutStepNotify.
  ///
  /// In en, this message translates to:
  /// **'Turn on notifications'**
  String get shortcutStepNotify;

  /// No description provided for @shortcutNotifyFirst.
  ///
  /// In en, this message translates to:
  /// **'The next steps appear once notifications are on.'**
  String get shortcutNotifyFirst;

  /// No description provided for @shortcutStepPlace.
  ///
  /// In en, this message translates to:
  /// **'Choose the place'**
  String get shortcutStepPlace;

  /// No description provided for @shortcutPlace.
  ///
  /// In en, this message translates to:
  /// **'Place'**
  String get shortcutPlace;

  /// No description provided for @shortcutNoPlaces.
  ///
  /// In en, this message translates to:
  /// **'You have no saved places yet. Add one in Settings → Saved places, then come back.'**
  String get shortcutNoPlaces;

  /// No description provided for @shortcutOnlySaved.
  ///
  /// In en, this message translates to:
  /// **'This works for saved places. For a spot you picked on the map, tap its reminder in the task and save it as a place.'**
  String get shortcutOnlySaved;

  /// No description provided for @shortcutStepLink.
  ///
  /// In en, this message translates to:
  /// **'Copy your link'**
  String get shortcutStepLink;

  /// No description provided for @shortcutLinkPrivate.
  ///
  /// In en, this message translates to:
  /// **'Keep it to yourself: whoever has this link can set off these reminders on your iPhone.'**
  String get shortcutLinkPrivate;

  /// No description provided for @shortcutMakeLink.
  ///
  /// In en, this message translates to:
  /// **'Make my link'**
  String get shortcutMakeLink;

  /// No description provided for @shortcutHaveLink.
  ///
  /// In en, this message translates to:
  /// **'You\'ve made a link for this already. A new one replaces it, and a shortcut with the old one stops working.'**
  String get shortcutHaveLink;

  /// No description provided for @shortcutMakeNewLink.
  ///
  /// In en, this message translates to:
  /// **'Make a new link'**
  String get shortcutMakeNewLink;

  /// No description provided for @shortcutStepMake.
  ///
  /// In en, this message translates to:
  /// **'Make the shortcut'**
  String get shortcutStepMake;

  /// No description provided for @shortcutMake1.
  ///
  /// In en, this message translates to:
  /// **'Open Apple\'s Shortcuts app and tap +.'**
  String get shortcutMake1;

  /// No description provided for @shortcutMake2.
  ///
  /// In en, this message translates to:
  /// **'Search for “Get Contents of URL” and tap it.'**
  String get shortcutMake2;

  /// No description provided for @shortcutMake3.
  ///
  /// In en, this message translates to:
  /// **'Tap “URL” in it and paste your link.'**
  String get shortcutMake3;

  /// No description provided for @shortcutMake4.
  ///
  /// In en, this message translates to:
  /// **'Tap the play button to try it. If your iPhone asks, tap Allow.'**
  String get shortcutMake4;

  /// No description provided for @shortcutStepAuto.
  ///
  /// In en, this message translates to:
  /// **'Make it run by itself'**
  String get shortcutStepAuto;

  /// No description provided for @shortcutAutoOpenArrive.
  ///
  /// In en, this message translates to:
  /// **'In the same shortcut, tap Automation and choose Arrive. If you closed it, tap Edit first.'**
  String get shortcutAutoOpenArrive;

  /// No description provided for @shortcutAutoOpenLeave.
  ///
  /// In en, this message translates to:
  /// **'In the same shortcut, tap Automation and choose Leave. If you closed it, tap Edit first.'**
  String get shortcutAutoOpenLeave;

  /// No description provided for @shortcutAutoPlace.
  ///
  /// In en, this message translates to:
  /// **'Choose where {place} is. A circle of 100 m or more works best.'**
  String shortcutAutoPlace(String place);

  /// No description provided for @shortcutAutoConfirm.
  ///
  /// In en, this message translates to:
  /// **'Tap the arrow next to it and turn off Confirm Before Run.'**
  String get shortcutAutoConfirm;

  /// No description provided for @shortcutAutoLocked.
  ///
  /// In en, this message translates to:
  /// **'Tap the info button (an i in a circle), then Privacy, and turn on Allow Running When Locked. Then tap Done.'**
  String get shortcutAutoLocked;

  /// No description provided for @shortcutAutoOld.
  ///
  /// In en, this message translates to:
  /// **'On iOS 26 or older, do this instead: in Shortcuts, tap Automation, then +. Choose Arrive or Leave and the place, choose Run Immediately, tap Next, and pick the shortcut you made.'**
  String get shortcutAutoOld;

  /// No description provided for @shortcutStepCheck.
  ///
  /// In en, this message translates to:
  /// **'Check that it works'**
  String get shortcutStepCheck;

  /// No description provided for @shortcutCheckText.
  ///
  /// In en, this message translates to:
  /// **'After you try the shortcut, come back here. It should say that it ran.'**
  String get shortcutCheckText;

  /// No description provided for @shortcutCheckAgain.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get shortcutCheckAgain;

  /// No description provided for @shortcutNotRun.
  ///
  /// In en, this message translates to:
  /// **'Not run yet'**
  String get shortcutNotRun;

  /// No description provided for @shortcutLastRan.
  ///
  /// In en, this message translates to:
  /// **'Last ran {when}'**
  String shortcutLastRan(String when);

  /// No description provided for @shortcutTrouble.
  ///
  /// In en, this message translates to:
  /// **'If it doesn\'t work'**
  String get shortcutTrouble;

  /// No description provided for @shortcutTroubleLocation.
  ///
  /// In en, this message translates to:
  /// **'It doesn\'t run: on your iPhone, open Settings → Privacy & Security → Location Services → Shortcuts and allow your location.'**
  String get shortcutTroubleLocation;

  /// No description provided for @shortcutTroubleInternet.
  ///
  /// In en, this message translates to:
  /// **'Your iPhone needs internet at that moment.'**
  String get shortcutTroubleInternet;

  /// No description provided for @shortcutTroubleQuiet.
  ///
  /// In en, this message translates to:
  /// **'It ran, but nothing came: check that an open task has a reminder for this place, and that Focus is off. Taskwise reminds you once, then stays quiet for 30 minutes.'**
  String get shortcutTroubleQuiet;

  /// No description provided for @shortcutTroubleLimits.
  ///
  /// In en, this message translates to:
  /// **'On an encrypted account your server can\'t read \"Only once\" and \"Certain hours\", so this iPhone is reminded at every visit.'**
  String get shortcutTroubleLimits;

  /// No description provided for @shortcutTroubleOwn.
  ///
  /// In en, this message translates to:
  /// **'Your iPhone may also show its own notification that the shortcut ran. That\'s normal.'**
  String get shortcutTroubleOwn;

  /// No description provided for @shortcutServerOld.
  ///
  /// In en, this message translates to:
  /// **'Your server needs Taskwise 1.7.0 or later for this. Ask the person who runs it.'**
  String get shortcutServerOld;

  /// No description provided for @placesTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved places'**
  String get placesTitle;

  /// No description provided for @placesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Home, work and other places for location reminders'**
  String get placesSubtitle;

  /// No description provided for @placesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No saved places yet.'**
  String get placesEmpty;

  /// No description provided for @addPlace.
  ///
  /// In en, this message translates to:
  /// **'Add place'**
  String get addPlace;

  /// No description provided for @editPlace.
  ///
  /// In en, this message translates to:
  /// **'Edit place'**
  String get editPlace;

  /// No description provided for @deletePlaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete place?'**
  String get deletePlaceTitle;

  /// No description provided for @deletePlaceBody.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"? Location reminders that use it keep working.'**
  String deletePlaceBody(String name);

  /// No description provided for @defaultLocationRadius.
  ///
  /// In en, this message translates to:
  /// **'Default radius for location reminders'**
  String get defaultLocationRadius;

  /// No description provided for @settingsLocation.
  ///
  /// In en, this message translates to:
  /// **'Location reminders'**
  String get settingsLocation;

  /// No description provided for @locPermissionStatus.
  ///
  /// In en, this message translates to:
  /// **'Location access'**
  String get locPermissionStatus;

  /// No description provided for @locPermAlways.
  ///
  /// In en, this message translates to:
  /// **'Always'**
  String get locPermAlways;

  /// No description provided for @locPermWhenInUse.
  ///
  /// In en, this message translates to:
  /// **'While using the app'**
  String get locPermWhenInUse;

  /// No description provided for @locPermDenied.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get locPermDenied;

  /// No description provided for @locPermNotDetermined.
  ///
  /// In en, this message translates to:
  /// **'Not asked yet'**
  String get locPermNotDetermined;

  /// No description provided for @locPermRestricted.
  ///
  /// In en, this message translates to:
  /// **'Restricted'**
  String get locPermRestricted;

  /// No description provided for @locPermDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Location in the background'**
  String get locPermDialogTitle;

  /// No description provided for @locPermDialogBody.
  ///
  /// In en, this message translates to:
  /// **'Taskwise reminds you when you arrive at or leave a place, even when the app is closed. For that, iOS needs to allow location access \"Always\".\n\niOS asks twice: first choose \"Allow While Using App\". Later iOS asks again; then choose \"Change to Always Allow\". If it doesn\'t ask, open Settings → Taskwise → Location and choose \"Always\".\n\nYour location stays on your phone.'**
  String get locPermDialogBody;

  /// No description provided for @locPermDialogBodyAndroid.
  ///
  /// In en, this message translates to:
  /// **'Taskwise reminds you when you arrive at or leave a place, even when the app is closed. For that, Android needs to allow location access \"all the time\".\n\nFirst choose \"While using the app\" and keep \"Precise\" on. Then Android opens Taskwise\'s location settings: choose \"Allow all the time\" and go back.\n\nYour location stays on your phone.'**
  String get locPermDialogBodyAndroid;

  /// No description provided for @locPermAlwaysAndroid.
  ///
  /// In en, this message translates to:
  /// **'All the time'**
  String get locPermAlwaysAndroid;

  /// No description provided for @locBannerNotAlwaysAndroid.
  ///
  /// In en, this message translates to:
  /// **'Location reminders need location access set to \"Allow all the time\".'**
  String get locBannerNotAlwaysAndroid;

  /// No description provided for @locBatteryHint.
  ///
  /// In en, this message translates to:
  /// **'If reminders come late or not at all, set Taskwise\'s battery use to \"Unrestricted\": Settings → Apps → Taskwise → Battery.'**
  String get locBatteryHint;

  /// No description provided for @locPermContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get locPermContinue;

  /// No description provided for @locBannerNotAlways.
  ///
  /// In en, this message translates to:
  /// **'Location reminders need location access set to \"Always\".'**
  String get locBannerNotAlways;

  /// No description provided for @locBannerDenied.
  ///
  /// In en, this message translates to:
  /// **'Location access is off for Taskwise, so location reminders can\'t remind you.'**
  String get locBannerDenied;

  /// No description provided for @openSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get openSettings;

  /// No description provided for @locDebugTitle.
  ///
  /// In en, this message translates to:
  /// **'Location debug'**
  String get locDebugTitle;

  /// No description provided for @locDebugSubtitle.
  ///
  /// In en, this message translates to:
  /// **'What the phone watches and what happened'**
  String get locDebugSubtitle;

  /// No description provided for @locDebugEntries.
  ///
  /// In en, this message translates to:
  /// **'Location reminders on this phone: {count}'**
  String locDebugEntries(int count);

  /// No description provided for @locDebugRegions.
  ///
  /// In en, this message translates to:
  /// **'Watched areas'**
  String get locDebugRegions;

  /// No description provided for @locDebugEvents.
  ///
  /// In en, this message translates to:
  /// **'Recent events'**
  String get locDebugEvents;

  /// No description provided for @locDebugNoEvents.
  ///
  /// In en, this message translates to:
  /// **'No events yet.'**
  String get locDebugNoEvents;

  /// No description provided for @locDebugPrecise.
  ///
  /// In en, this message translates to:
  /// **'Precise tracking is running'**
  String get locDebugPrecise;

  /// No description provided for @locDebugLastFix.
  ///
  /// In en, this message translates to:
  /// **'Last position: ±{accuracy} m'**
  String locDebugLastFix(int accuracy);

  /// No description provided for @locDebugAway.
  ///
  /// In en, this message translates to:
  /// **'{distance} m away'**
  String locDebugAway(int distance);

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @lapisEmptyTasks.
  ///
  /// In en, this message translates to:
  /// **'Type one in the box above and press Enter.'**
  String get lapisEmptyTasks;

  /// No description provided for @lapisEmptyTasksTitle.
  ///
  /// In en, this message translates to:
  /// **'No tasks yet'**
  String get lapisEmptyTasksTitle;

  /// No description provided for @shortcutNewTask.
  ///
  /// In en, this message translates to:
  /// **'New task'**
  String get shortcutNewTask;

  /// No description provided for @shortcutSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get shortcutSearch;

  /// No description provided for @todayLeft.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 left today} other{{count} left today} }'**
  String todayLeft(int count);

  /// No description provided for @todayDone.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{None done yet} other{{count} done} }'**
  String todayDone(int count);

  /// No description provided for @todayAllDone.
  ///
  /// In en, this message translates to:
  /// **'All done for today'**
  String get todayAllDone;

  /// No description provided for @todayProgressSemantics.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} tasks for today done'**
  String todayProgressSemantics(int done, int total);

  /// No description provided for @progressSummary.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} completed'**
  String progressSummary(int done, int total);

  /// No description provided for @progressAllDone.
  ///
  /// In en, this message translates to:
  /// **'All tasks completed for today!'**
  String get progressAllDone;

  /// No description provided for @quickAddSubmitTooltip.
  ///
  /// In en, this message translates to:
  /// **'Add task (Enter)'**
  String get quickAddSubmitTooltip;

  /// No description provided for @quickAddNoDate.
  ///
  /// In en, this message translates to:
  /// **'Not a date: keep the words in the title'**
  String get quickAddNoDate;

  /// No description provided for @todayOverview.
  ///
  /// In en, this message translates to:
  /// **'Today\'s Focus'**
  String get todayOverview;

  /// No description provided for @statOpen.
  ///
  /// In en, this message translates to:
  /// **'{count} open'**
  String statOpen(int count);

  /// No description provided for @statOverdue.
  ///
  /// In en, this message translates to:
  /// **'{count} overdue'**
  String statOverdue(int count);

  /// No description provided for @brutalEmptyTasksTitle.
  ///
  /// In en, this message translates to:
  /// **'Your list is empty'**
  String get brutalEmptyTasksTitle;

  /// No description provided for @shortcutsTitle.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcuts'**
  String get shortcutsTitle;

  /// No description provided for @shortcutCloseTask.
  ///
  /// In en, this message translates to:
  /// **'Close the task'**
  String get shortcutCloseTask;

  /// No description provided for @settingsDesign.
  ///
  /// In en, this message translates to:
  /// **'Design'**
  String get settingsDesign;

  /// No description provided for @designClassic.
  ///
  /// In en, this message translates to:
  /// **'Classic'**
  String get designClassic;

  /// No description provided for @designLapis.
  ///
  /// In en, this message translates to:
  /// **'Lapis'**
  String get designLapis;

  /// No description provided for @designSlate.
  ///
  /// In en, this message translates to:
  /// **'Slate & Indigo'**
  String get designSlate;

  /// No description provided for @designBrutal.
  ///
  /// In en, this message translates to:
  /// **'Brutal'**
  String get designBrutal;

  /// No description provided for @settingsBackup.
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get settingsBackup;

  /// No description provided for @backupExport.
  ///
  /// In en, this message translates to:
  /// **'Export to a file'**
  String get backupExport;

  /// No description provided for @backupExportSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Save all your tasks in a JSON file'**
  String get backupExportSubtitle;

  /// No description provided for @backupImport.
  ///
  /// In en, this message translates to:
  /// **'Import from a file'**
  String get backupImport;

  /// No description provided for @backupImportSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Adds the tasks from a backup. Newer changes on this device are kept.'**
  String get backupImportSubtitle;

  /// No description provided for @backupSaved.
  ///
  /// In en, this message translates to:
  /// **'Backup saved: {path}'**
  String backupSaved(String path);

  /// No description provided for @backupSavedIos.
  ///
  /// In en, this message translates to:
  /// **'Backup saved. Open the Files app → On My iPhone → Taskwise → {name}'**
  String backupSavedIos(String name);

  /// No description provided for @fileSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved {name}'**
  String fileSaved(String name);

  /// No description provided for @fileDownloaded.
  ///
  /// In en, this message translates to:
  /// **'Downloaded {name}'**
  String fileDownloaded(String name);

  /// No description provided for @backupImported.
  ///
  /// In en, this message translates to:
  /// **'Import done: {changed} added or updated, {kept} already newer here, {skipped} skipped'**
  String backupImported(int changed, int kept, int skipped);

  /// No description provided for @backupNotABackup.
  ///
  /// In en, this message translates to:
  /// **'This file isn\'t a Taskwise backup.'**
  String get backupNotABackup;

  /// No description provided for @backupTooNew.
  ///
  /// In en, this message translates to:
  /// **'This backup is from a newer Taskwise. Update Taskwise first.'**
  String get backupTooNew;

  /// No description provided for @importTitle.
  ///
  /// In en, this message translates to:
  /// **'Import from another app'**
  String get importTitle;

  /// No description provided for @importSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Todoist, Google Tasks or a calendar file'**
  String get importSubtitle;

  /// No description provided for @importIntro.
  ///
  /// In en, this message translates to:
  /// **'Bring your tasks from another app. You see what\'s in the file before anything is added, and importing the same file twice doesn\'t add its tasks twice.'**
  String get importIntro;

  /// No description provided for @importHowTodoist.
  ///
  /// In en, this message translates to:
  /// **'On todoist.com, open a project, open its menu (⋯) and choose Export as CSV. Do this for each project. You can pick several files at once. A backup from Todoist works too, once you unzip it.\n\nProjects become categories. Labels and sections become tags.'**
  String get importHowTodoist;

  /// No description provided for @importHowGoogle.
  ///
  /// In en, this message translates to:
  /// **'Go to takeout.google.com, select only Tasks and create the export. Unzip the file you get and pick Tasks.json.\n\nLists become categories. Google saves only the day a task is due, not the time.'**
  String get importHowGoogle;

  /// No description provided for @importCalendarFile.
  ///
  /// In en, this message translates to:
  /// **'Calendar file (.ics)'**
  String get importCalendarFile;

  /// No description provided for @importHowCalendar.
  ///
  /// In en, this message translates to:
  /// **'Google Calendar, Apple Calendar, Outlook and others can save a calendar as an .ics file. If you get a .zip, unzip it first.\n\nTo-dos and coming events become tasks, with their repeats and reminders.'**
  String get importHowCalendar;

  /// No description provided for @importChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose files'**
  String get importChoose;

  /// No description provided for @importChooseOther.
  ///
  /// In en, this message translates to:
  /// **'Choose other files'**
  String get importChooseOther;

  /// No description provided for @importRefused.
  ///
  /// In en, this message translates to:
  /// **'{name} isn\'t from Todoist, Google Tasks or a calendar.'**
  String importRefused(String name);

  /// No description provided for @importFound.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No tasks to add} =1{1 task} other{{count} tasks}}'**
  String importFound(int count);

  /// No description provided for @importUnread.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 date or repeat couldn\'t be read. It\'s in the task\'s notes.} other{{count} dates or repeats couldn\'t be read. They\'re in the tasks\' notes.}}'**
  String importUnread(int count);

  /// No description provided for @importLeftOut.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 past, cancelled or moved event is left out.} other{{count} past, cancelled or moved events are left out.}}'**
  String importLeftOut(int count);

  /// No description provided for @importWithDone.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Also add 1 finished task} other{Also add {count} finished tasks}}'**
  String importWithDone(int count);

  /// No description provided for @importAdd.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Add 1 task} other{Add {count} tasks}}'**
  String importAdd(int count);

  /// No description provided for @importMore.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{and 1 more} other{and {count} more}}'**
  String importMore(int count);

  /// No description provided for @importSubtasks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 subtask} other{{count} subtasks}}'**
  String importSubtasks(int count);

  /// No description provided for @importAdded.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Nothing new to add.} =1{Added 1 task.} other{Added {count} tasks.}}'**
  String importAdded(int count);

  /// No description provided for @importKept.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 was already here.} other{{count} were already here.}}'**
  String importKept(int count);

  /// No description provided for @actionFailed.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Details are in Settings → About → View logs.'**
  String get actionFailed;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAbout;

  /// No description provided for @aboutVersion.
  ///
  /// In en, this message translates to:
  /// **'Taskwise {version}'**
  String aboutVersion(String version);

  /// No description provided for @aboutWebApp.
  ///
  /// In en, this message translates to:
  /// **'Web app'**
  String get aboutWebApp;

  /// No description provided for @aboutSharedComputer.
  ///
  /// In en, this message translates to:
  /// **'On a shared computer, sign out when you\'re done, with “Also remove my tasks from this browser” ticked.'**
  String get aboutSharedComputer;

  /// No description provided for @aboutViewLogs.
  ///
  /// In en, this message translates to:
  /// **'View logs'**
  String get aboutViewLogs;

  /// No description provided for @aboutViewLogsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'For finding problems. Logs never contain your tasks.'**
  String get aboutViewLogsSubtitle;

  /// No description provided for @logsTitle.
  ///
  /// In en, this message translates to:
  /// **'Logs'**
  String get logsTitle;

  /// No description provided for @logsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing logged yet.'**
  String get logsEmpty;

  /// No description provided for @logsCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy all'**
  String get logsCopy;

  /// No description provided for @logsCopied.
  ///
  /// In en, this message translates to:
  /// **'Logs copied'**
  String get logsCopied;

  /// No description provided for @logsSave.
  ///
  /// In en, this message translates to:
  /// **'Save to file'**
  String get logsSave;

  /// No description provided for @logsClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get logsClear;

  /// No description provided for @logsFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get logsFilterAll;

  /// No description provided for @logsFilterProblems.
  ///
  /// In en, this message translates to:
  /// **'Problems only'**
  String get logsFilterProblems;

  /// No description provided for @sharedTaskAdded.
  ///
  /// In en, this message translates to:
  /// **'Added “{title}”'**
  String sharedTaskAdded(String title);

  /// No description provided for @updateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Taskwise {version} is available'**
  String updateAvailable(String version);

  /// No description provided for @updateLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get updateLater;

  /// No description provided for @updateSee.
  ///
  /// In en, this message translates to:
  /// **'See what\'s new'**
  String get updateSee;

  /// No description provided for @updateTitle.
  ///
  /// In en, this message translates to:
  /// **'Taskwise {version}'**
  String updateTitle(String version);

  /// No description provided for @updateCurrent.
  ///
  /// In en, this message translates to:
  /// **'You have {version}.'**
  String updateCurrent(String version);

  /// No description provided for @updateNow.
  ///
  /// In en, this message translates to:
  /// **'Update now'**
  String get updateNow;

  /// No description provided for @updateNowRestart.
  ///
  /// In en, this message translates to:
  /// **'Update and restart'**
  String get updateNowRestart;

  /// No description provided for @updateDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading… {percent}%'**
  String updateDownloading(int percent);

  /// No description provided for @updateDownloadingNoSize.
  ///
  /// In en, this message translates to:
  /// **'Downloading…'**
  String get updateDownloadingNoSize;

  /// No description provided for @updateInstalling.
  ///
  /// In en, this message translates to:
  /// **'Installing…'**
  String get updateInstalling;

  /// No description provided for @updateOpenPage.
  ///
  /// In en, this message translates to:
  /// **'Open download page'**
  String get updateOpenPage;

  /// No description provided for @updateIosHint.
  ///
  /// In en, this message translates to:
  /// **'iPhone apps can\'t update themselves. Download the new .ipa and install it with iloader (or SideStore), as before. Your tasks are kept.'**
  String get updateIosHint;

  /// No description provided for @updateManualHint.
  ///
  /// In en, this message translates to:
  /// **'This copy of Taskwise can\'t update itself. Download the new version from the release page.'**
  String get updateManualHint;

  /// No description provided for @updateAndroidHint.
  ///
  /// In en, this message translates to:
  /// **'Android asks you to confirm the update. Your tasks are kept.'**
  String get updateAndroidHint;

  /// No description provided for @updateDesktopHint.
  ///
  /// In en, this message translates to:
  /// **'Taskwise downloads the update, checks that it really comes from Taskwise\'s releases, then restarts. Your tasks are kept.'**
  String get updateDesktopHint;

  /// No description provided for @updateCheck.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get updateCheck;

  /// No description provided for @updateChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get updateChecking;

  /// No description provided for @updateUpToDate.
  ///
  /// In en, this message translates to:
  /// **'Taskwise is up to date'**
  String get updateUpToDate;

  /// No description provided for @updateAuto.
  ///
  /// In en, this message translates to:
  /// **'Check for updates automatically'**
  String get updateAuto;

  /// No description provided for @updateAutoSubtitle.
  ///
  /// In en, this message translates to:
  /// **'About once a day, on GitHub'**
  String get updateAutoSubtitle;

  /// No description provided for @updateErrorCheck.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check for updates. Are you online?'**
  String get updateErrorCheck;

  /// No description provided for @updateErrorDownload.
  ///
  /// In en, this message translates to:
  /// **'The download failed. Try again later.'**
  String get updateErrorDownload;

  /// No description provided for @updateErrorVerification.
  ///
  /// In en, this message translates to:
  /// **'The download didn\'t pass the safety check, so nothing was installed.'**
  String get updateErrorVerification;

  /// No description provided for @updateErrorInstall.
  ///
  /// In en, this message translates to:
  /// **'The update couldn\'t be installed.'**
  String get updateErrorInstall;

  /// No description provided for @updateErrorPermission.
  ///
  /// In en, this message translates to:
  /// **'Allow Taskwise to install apps (\"Allow from this source\"), then tap Update again.'**
  String get updateErrorPermission;

  /// No description provided for @updateTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get updateTryAgain;

  /// No description provided for @storageTemporaryWarning.
  ///
  /// In en, this message translates to:
  /// **'This browser isn\'t keeping your tasks. Sign in to sync them, or leave private browsing.'**
  String get storageTemporaryWarning;

  /// No description provided for @startErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Taskwise couldn\'t start in this browser'**
  String get startErrorTitle;

  /// No description provided for @startErrorMessage.
  ///
  /// In en, this message translates to:
  /// **'Reload the page. If it keeps happening, try another browser.'**
  String get startErrorMessage;

  /// No description provided for @startErrorReload.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get startErrorReload;

  /// No description provided for @homeScreenGuideTitle.
  ///
  /// In en, this message translates to:
  /// **'Add Taskwise to your Home Screen'**
  String get homeScreenGuideTitle;

  /// No description provided for @homeScreenGuideWhy.
  ///
  /// In en, this message translates to:
  /// **'On iPhone, Taskwise works best from your Home Screen: it opens like an app, keeps your tasks and can remind you. A Safari tab keeps a separate copy of your tasks, which Safari may clear.'**
  String get homeScreenGuideWhy;

  /// No description provided for @homeScreenGuideStep1.
  ///
  /// In en, this message translates to:
  /// **'Tap the Share button. If you can\'t see it, tap More (the three dots) first.'**
  String get homeScreenGuideStep1;

  /// No description provided for @homeScreenGuideStep2.
  ///
  /// In en, this message translates to:
  /// **'Choose “Add to Home Screen”.'**
  String get homeScreenGuideStep2;

  /// No description provided for @homeScreenGuideStep3.
  ///
  /// In en, this message translates to:
  /// **'Open Taskwise from your Home Screen and sign in there.'**
  String get homeScreenGuideStep3;

  /// No description provided for @homeScreenInviteCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy your invite. You\'ll need it at the end.'**
  String get homeScreenInviteCopy;

  /// No description provided for @homeScreenInviteCopyButton.
  ///
  /// In en, this message translates to:
  /// **'Copy my invite'**
  String get homeScreenInviteCopyButton;

  /// No description provided for @homeScreenInvitePaste.
  ///
  /// In en, this message translates to:
  /// **'Open Taskwise from your Home Screen. Tap Connect, then “I have a link”, and paste your invite.'**
  String get homeScreenInvitePaste;

  /// No description provided for @homeScreenLinkCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy your link. You\'ll need it at the end, within 10 minutes.'**
  String get homeScreenLinkCopy;

  /// No description provided for @homeScreenLinkPaste.
  ///
  /// In en, this message translates to:
  /// **'Open Taskwise from your Home Screen. Tap Connect, then “I have a link”, and paste it.'**
  String get homeScreenLinkPaste;

  /// No description provided for @homeScreenGuideContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue in the browser anyway'**
  String get homeScreenGuideContinue;

  /// No description provided for @newVersionReady.
  ///
  /// In en, this message translates to:
  /// **'A new version of Taskwise is ready.'**
  String get newVersionReady;

  /// No description provided for @newVersionReload.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get newVersionReload;

  /// No description provided for @listsNewEpisode.
  ///
  /// In en, this message translates to:
  /// **'New episode: {title}'**
  String listsNewEpisode(String title);

  /// A class in a notification and the calendar: the subject and its room.
  ///
  /// In en, this message translates to:
  /// **'{subject} · {room}'**
  String lessonsClassTitle(String subject, String room);

  /// No description provided for @lessonsExamTitle.
  ///
  /// In en, this message translates to:
  /// **'{exam}: {subject}'**
  String lessonsExamTitle(String exam, String subject);

  /// No description provided for @navLists.
  ///
  /// In en, this message translates to:
  /// **'Lists'**
  String get navLists;

  /// No description provided for @listsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet. Add an anime, a series, a film or a Watch later list.'**
  String get listsEmpty;

  /// No description provided for @listsAdd.
  ///
  /// In en, this message translates to:
  /// **'New list'**
  String get listsAdd;

  /// No description provided for @listsEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit list'**
  String get listsEdit;

  /// No description provided for @listsName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get listsName;

  /// No description provided for @listTypeSeries.
  ///
  /// In en, this message translates to:
  /// **'Series'**
  String get listTypeSeries;

  /// No description provided for @listTypeAnime.
  ///
  /// In en, this message translates to:
  /// **'Anime'**
  String get listTypeAnime;

  /// No description provided for @listTypeFilms.
  ///
  /// In en, this message translates to:
  /// **'Films'**
  String get listTypeFilms;

  /// No description provided for @listTypeWatchLater.
  ///
  /// In en, this message translates to:
  /// **'Watch later'**
  String get listTypeWatchLater;

  /// No description provided for @listsItemCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Empty} =1{1 item} other{{count} items}}'**
  String listsItemCount(int count);

  /// No description provided for @listsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search all lists'**
  String get listsSearchHint;

  /// No description provided for @listsNoResults.
  ///
  /// In en, this message translates to:
  /// **'Nothing found'**
  String get listsNoResults;

  /// No description provided for @listsPick.
  ///
  /// In en, this message translates to:
  /// **'Pick for me'**
  String get listsPick;

  /// No description provided for @listsPickNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing to pick. Add things you haven\'t started yet.'**
  String get listsPickNothing;

  /// No description provided for @listsPickAnother.
  ///
  /// In en, this message translates to:
  /// **'Another'**
  String get listsPickAnother;

  /// No description provided for @listsOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get listsOpen;

  /// No description provided for @listsDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete list'**
  String get listsDelete;

  /// No description provided for @listsDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}” and everything in it?'**
  String listsDeleteConfirm(String name);

  /// No description provided for @listsDeleted.
  ///
  /// In en, this message translates to:
  /// **'List deleted'**
  String get listsDeleted;

  /// No description provided for @listsItemDeleted.
  ///
  /// In en, this message translates to:
  /// **'Removed from the list'**
  String get listsItemDeleted;

  /// No description provided for @listsAddItemHint.
  ///
  /// In en, this message translates to:
  /// **'Add to this list'**
  String get listsAddItemHint;

  /// No description provided for @listsListEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet.'**
  String get listsListEmpty;

  /// No description provided for @listsStatusAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get listsStatusAll;

  /// No description provided for @listsStatusPlanned.
  ///
  /// In en, this message translates to:
  /// **'Plan to watch'**
  String get listsStatusPlanned;

  /// No description provided for @listsStatusWatching.
  ///
  /// In en, this message translates to:
  /// **'Watching'**
  String get listsStatusWatching;

  /// No description provided for @listsStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get listsStatusCompleted;

  /// No description provided for @listsStatusOnHold.
  ///
  /// In en, this message translates to:
  /// **'On hold'**
  String get listsStatusOnHold;

  /// No description provided for @listsStatusDropped.
  ///
  /// In en, this message translates to:
  /// **'Dropped'**
  String get listsStatusDropped;

  /// No description provided for @listsStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get listsStatus;

  /// No description provided for @listsSort.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get listsSort;

  /// No description provided for @listsSortManual.
  ///
  /// In en, this message translates to:
  /// **'My order'**
  String get listsSortManual;

  /// No description provided for @listsSortTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get listsSortTitle;

  /// No description provided for @listsSortRating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get listsSortRating;

  /// No description provided for @listsSortRecent.
  ///
  /// In en, this message translates to:
  /// **'Last changed'**
  String get listsSortRecent;

  /// No description provided for @listsProgress.
  ///
  /// In en, this message translates to:
  /// **'S{season} · E{episode}'**
  String listsProgress(int season, int episode);

  /// No description provided for @listsNextSeason.
  ///
  /// In en, this message translates to:
  /// **'Next season'**
  String get listsNextSeason;

  /// No description provided for @listsRating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get listsRating;

  /// No description provided for @listsRatingStars.
  ///
  /// In en, this message translates to:
  /// **'{stars} of 5 stars'**
  String listsRatingStars(String stars);

  /// No description provided for @listsFavourite.
  ///
  /// In en, this message translates to:
  /// **'Favourite'**
  String get listsFavourite;

  /// No description provided for @listsWhereToWatch.
  ///
  /// In en, this message translates to:
  /// **'Where to watch'**
  String get listsWhereToWatch;

  /// No description provided for @listsRecommendedBy.
  ///
  /// In en, this message translates to:
  /// **'Recommended by'**
  String get listsRecommendedBy;

  /// No description provided for @listsRewatches.
  ///
  /// In en, this message translates to:
  /// **'Times rewatched'**
  String get listsRewatches;

  /// No description provided for @listsWatchedOn.
  ///
  /// In en, this message translates to:
  /// **'Date watched'**
  String get listsWatchedOn;

  /// No description provided for @listsLength.
  ///
  /// In en, this message translates to:
  /// **'Length in minutes'**
  String get listsLength;

  /// No description provided for @listsCollection.
  ///
  /// In en, this message translates to:
  /// **'Collection'**
  String get listsCollection;

  /// No description provided for @listsPart.
  ///
  /// In en, this message translates to:
  /// **'Part'**
  String get listsPart;

  /// No description provided for @listsNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get listsNotes;

  /// No description provided for @listsSeasons.
  ///
  /// In en, this message translates to:
  /// **'Number of seasons'**
  String get listsSeasons;

  /// No description provided for @listsSeason.
  ///
  /// In en, this message translates to:
  /// **'Season {number}'**
  String listsSeason(int number);

  /// No description provided for @listsEpisode.
  ///
  /// In en, this message translates to:
  /// **'Episode {number}'**
  String listsEpisode(int number);

  /// No description provided for @listsAddSeason.
  ///
  /// In en, this message translates to:
  /// **'Add a season'**
  String get listsAddSeason;

  /// No description provided for @listsEpisodeCount.
  ///
  /// In en, this message translates to:
  /// **'Number of episodes'**
  String get listsEpisodeCount;

  /// No description provided for @listsContinuing.
  ///
  /// In en, this message translates to:
  /// **'Continuing series'**
  String get listsContinuing;

  /// No description provided for @listsContinuingHelp.
  ///
  /// In en, this message translates to:
  /// **'New episodes come out on a schedule'**
  String get listsContinuingHelp;

  /// No description provided for @listsNextEpisode.
  ///
  /// In en, this message translates to:
  /// **'Next new episode'**
  String get listsNextEpisode;

  /// No description provided for @listsRemindMe.
  ///
  /// In en, this message translates to:
  /// **'Remind me'**
  String get listsRemindMe;

  /// No description provided for @listsStartWatching.
  ///
  /// In en, this message translates to:
  /// **'Start watching'**
  String get listsStartWatching;

  /// No description provided for @listsShowTab.
  ///
  /// In en, this message translates to:
  /// **'Show the Lists tab'**
  String get listsShowTab;

  /// No description provided for @listsShowTabHelp.
  ///
  /// In en, this message translates to:
  /// **'Series, anime, films and other lists'**
  String get listsShowTabHelp;

  /// No description provided for @listsMoreDetails.
  ///
  /// In en, this message translates to:
  /// **'More details'**
  String get listsMoreDetails;

  /// No description provided for @listsDecrease.
  ///
  /// In en, this message translates to:
  /// **'Less'**
  String get listsDecrease;

  /// No description provided for @listsIncrease.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get listsIncrease;

  /// No description provided for @listsClearDate.
  ///
  /// In en, this message translates to:
  /// **'Clear date'**
  String get listsClearDate;

  /// No description provided for @lessonsTitle.
  ///
  /// In en, this message translates to:
  /// **'Semesters'**
  String get lessonsTitle;

  /// No description provided for @lessonsCardType.
  ///
  /// In en, this message translates to:
  /// **'Classes, attendance and grades'**
  String get lessonsCardType;

  /// No description provided for @lessonsSemesterCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No semesters} =1{1 semester} other{{count} semesters}}'**
  String lessonsSemesterCount(int count);

  /// No description provided for @lessonsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No semesters yet. Add the one you\'re in.'**
  String get lessonsEmpty;

  /// No description provided for @lessonsAddSemester.
  ///
  /// In en, this message translates to:
  /// **'New semester'**
  String get lessonsAddSemester;

  /// No description provided for @lessonsEditSemester.
  ///
  /// In en, this message translates to:
  /// **'Edit semester'**
  String get lessonsEditSemester;

  /// No description provided for @lessonsDeleteSemester.
  ///
  /// In en, this message translates to:
  /// **'Delete semester'**
  String get lessonsDeleteSemester;

  /// No description provided for @lessonsSemesterDeleted.
  ///
  /// In en, this message translates to:
  /// **'Semester deleted'**
  String get lessonsSemesterDeleted;

  /// No description provided for @lessonsToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get lessonsToday;

  /// No description provided for @lessonsUpcomingExams.
  ///
  /// In en, this message translates to:
  /// **'Upcoming exams'**
  String get lessonsUpcomingExams;

  /// No description provided for @lessonsSemesters.
  ///
  /// In en, this message translates to:
  /// **'Semesters'**
  String get lessonsSemesters;

  /// No description provided for @lessonsAverage.
  ///
  /// In en, this message translates to:
  /// **'Average'**
  String get lessonsAverage;

  /// No description provided for @lessonsAverageAll.
  ///
  /// In en, this message translates to:
  /// **'Average of all semesters'**
  String get lessonsAverageAll;

  /// No description provided for @lessonsCredits.
  ///
  /// In en, this message translates to:
  /// **'Credits'**
  String get lessonsCredits;

  /// No description provided for @lessonsCreditsOf.
  ///
  /// In en, this message translates to:
  /// **'{done} / {total}'**
  String lessonsCreditsOf(String done, String total);

  /// No description provided for @lessonsDefaults.
  ///
  /// In en, this message translates to:
  /// **'Semester defaults'**
  String get lessonsDefaults;

  /// No description provided for @lessonsName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get lessonsName;

  /// No description provided for @lessonsStarts.
  ///
  /// In en, this message translates to:
  /// **'Starts'**
  String get lessonsStarts;

  /// No description provided for @lessonsEnds.
  ///
  /// In en, this message translates to:
  /// **'Ends'**
  String get lessonsEnds;

  /// No description provided for @lessonsTotalCredits.
  ///
  /// In en, this message translates to:
  /// **'Total credits'**
  String get lessonsTotalCredits;

  /// No description provided for @lessonsGrading.
  ///
  /// In en, this message translates to:
  /// **'Grading'**
  String get lessonsGrading;

  /// No description provided for @lessonsSystemCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get lessonsSystemCustom;

  /// No description provided for @lessonsSystemBologna.
  ///
  /// In en, this message translates to:
  /// **'Bologna'**
  String get lessonsSystemBologna;

  /// No description provided for @lessonsSystemSemester.
  ///
  /// In en, this message translates to:
  /// **'Semester (credit average)'**
  String get lessonsSystemSemester;

  /// No description provided for @lessonsPassMark.
  ///
  /// In en, this message translates to:
  /// **'Pass mark (%)'**
  String get lessonsPassMark;

  /// No description provided for @lessonsBands.
  ///
  /// In en, this message translates to:
  /// **'Grades'**
  String get lessonsBands;

  /// No description provided for @lessonsBandLabel.
  ///
  /// In en, this message translates to:
  /// **'Grade'**
  String get lessonsBandLabel;

  /// No description provided for @lessonsBandFrom.
  ///
  /// In en, this message translates to:
  /// **'From (%)'**
  String get lessonsBandFrom;

  /// No description provided for @lessonsAddBand.
  ///
  /// In en, this message translates to:
  /// **'Add a grade'**
  String get lessonsAddBand;

  /// No description provided for @lessonsRemoveBand.
  ///
  /// In en, this message translates to:
  /// **'Remove this grade'**
  String get lessonsRemoveBand;

  /// No description provided for @lessonsResetBands.
  ///
  /// In en, this message translates to:
  /// **'Reset to the preset'**
  String get lessonsResetBands;

  /// No description provided for @lessonsBandExcellent.
  ///
  /// In en, this message translates to:
  /// **'Excellent'**
  String get lessonsBandExcellent;

  /// No description provided for @lessonsBandVeryGood.
  ///
  /// In en, this message translates to:
  /// **'Very good'**
  String get lessonsBandVeryGood;

  /// No description provided for @lessonsBandGood.
  ///
  /// In en, this message translates to:
  /// **'Good'**
  String get lessonsBandGood;

  /// No description provided for @lessonsBandFair.
  ///
  /// In en, this message translates to:
  /// **'Fair'**
  String get lessonsBandFair;

  /// No description provided for @lessonsBandPass.
  ///
  /// In en, this message translates to:
  /// **'Pass'**
  String get lessonsBandPass;

  /// No description provided for @lessonsBandFail.
  ///
  /// In en, this message translates to:
  /// **'Fail'**
  String get lessonsBandFail;

  /// No description provided for @lessonsAddSubject.
  ///
  /// In en, this message translates to:
  /// **'New subject'**
  String get lessonsAddSubject;

  /// No description provided for @lessonsEditSubject.
  ///
  /// In en, this message translates to:
  /// **'Edit subject'**
  String get lessonsEditSubject;

  /// No description provided for @lessonsDeleteSubject.
  ///
  /// In en, this message translates to:
  /// **'Delete subject'**
  String get lessonsDeleteSubject;

  /// No description provided for @lessonsSubjectDeleted.
  ///
  /// In en, this message translates to:
  /// **'Subject deleted'**
  String get lessonsSubjectDeleted;

  /// No description provided for @lessonsNoSubjects.
  ///
  /// In en, this message translates to:
  /// **'No subjects yet.'**
  String get lessonsNoSubjects;

  /// No description provided for @lessonsAbsenceLimit.
  ///
  /// In en, this message translates to:
  /// **'Absence limit (%)'**
  String get lessonsAbsenceLimit;

  /// No description provided for @lessonsAbsent.
  ///
  /// In en, this message translates to:
  /// **'Absent {absent} of {total} · {percent}%'**
  String lessonsAbsent(String absent, String total, String percent);

  /// No description provided for @lessonsNoClasses.
  ///
  /// In en, this message translates to:
  /// **'No classes yet'**
  String get lessonsNoClasses;

  /// No description provided for @lessonsAbsenceWarn.
  ///
  /// In en, this message translates to:
  /// **'Close to your absence limit'**
  String get lessonsAbsenceWarn;

  /// No description provided for @lessonsAbsenceOver.
  ///
  /// In en, this message translates to:
  /// **'Over your absence limit'**
  String get lessonsAbsenceOver;

  /// No description provided for @lessonsGradeSoFar.
  ///
  /// In en, this message translates to:
  /// **'So far {percent}%'**
  String lessonsGradeSoFar(String percent);

  /// No description provided for @lessonsGradeWithBand.
  ///
  /// In en, this message translates to:
  /// **'So far {percent}% · {band}'**
  String lessonsGradeWithBand(String percent, String band);

  /// No description provided for @lessonsPassing.
  ///
  /// In en, this message translates to:
  /// **'Passing'**
  String get lessonsPassing;

  /// No description provided for @lessonsFailing.
  ///
  /// In en, this message translates to:
  /// **'Below the pass mark'**
  String get lessonsFailing;

  /// No description provided for @lessonsAttendance.
  ///
  /// In en, this message translates to:
  /// **'Attendance'**
  String get lessonsAttendance;

  /// No description provided for @lessonsShowAllClasses.
  ///
  /// In en, this message translates to:
  /// **'Show all classes'**
  String get lessonsShowAllClasses;

  /// No description provided for @lessonsOtherMarks.
  ///
  /// In en, this message translates to:
  /// **'Other marks'**
  String get lessonsOtherMarks;

  /// No description provided for @lessonsOtherMarksHelp.
  ///
  /// In en, this message translates to:
  /// **'Their class time moved; they don\'t count.'**
  String get lessonsOtherMarksHelp;

  /// No description provided for @lessonsClassTimes.
  ///
  /// In en, this message translates to:
  /// **'Class times'**
  String get lessonsClassTimes;

  /// No description provided for @lessonsAddClassTime.
  ///
  /// In en, this message translates to:
  /// **'Add a class time'**
  String get lessonsAddClassTime;

  /// No description provided for @lessonsEditClassTime.
  ///
  /// In en, this message translates to:
  /// **'Class time'**
  String get lessonsEditClassTime;

  /// No description provided for @lessonsRemoveClassTime.
  ///
  /// In en, this message translates to:
  /// **'Remove this class time'**
  String get lessonsRemoveClassTime;

  /// No description provided for @lessonsDay.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get lessonsDay;

  /// No description provided for @lessonsRoom.
  ///
  /// In en, this message translates to:
  /// **'Room'**
  String get lessonsRoom;

  /// No description provided for @lessonsClassTime.
  ///
  /// In en, this message translates to:
  /// **'{day}, {start}–{end}'**
  String lessonsClassTime(String day, String start, String end);

  /// No description provided for @lessonsReminder.
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get lessonsReminder;

  /// No description provided for @lessonsNoReminder.
  ///
  /// In en, this message translates to:
  /// **'No reminder'**
  String get lessonsNoReminder;

  /// No description provided for @lessonsRemindAtStart.
  ///
  /// In en, this message translates to:
  /// **'When it starts'**
  String get lessonsRemindAtStart;

  /// No description provided for @lessonsRemindMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute before} other{{count} minutes before}}'**
  String lessonsRemindMinutes(int count);

  /// No description provided for @lessonsRemindHour.
  ///
  /// In en, this message translates to:
  /// **'1 hour before'**
  String get lessonsRemindHour;

  /// No description provided for @lessonsRemindDay.
  ///
  /// In en, this message translates to:
  /// **'1 day before'**
  String get lessonsRemindDay;

  /// No description provided for @lessonsNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get lessonsNotes;

  /// No description provided for @lessonsGrades.
  ///
  /// In en, this message translates to:
  /// **'Grades'**
  String get lessonsGrades;

  /// No description provided for @lessonsAddGradeItem.
  ///
  /// In en, this message translates to:
  /// **'Add a grade item'**
  String get lessonsAddGradeItem;

  /// No description provided for @lessonsEditGradeItem.
  ///
  /// In en, this message translates to:
  /// **'Grade item'**
  String get lessonsEditGradeItem;

  /// No description provided for @lessonsDeleteGradeItem.
  ///
  /// In en, this message translates to:
  /// **'Delete grade item'**
  String get lessonsDeleteGradeItem;

  /// No description provided for @lessonsKindQuiz.
  ///
  /// In en, this message translates to:
  /// **'Quiz'**
  String get lessonsKindQuiz;

  /// No description provided for @lessonsKindMidterm.
  ///
  /// In en, this message translates to:
  /// **'Midterm'**
  String get lessonsKindMidterm;

  /// No description provided for @lessonsKindFinal.
  ///
  /// In en, this message translates to:
  /// **'Final'**
  String get lessonsKindFinal;

  /// No description provided for @lessonsKindAssignment.
  ///
  /// In en, this message translates to:
  /// **'Assignment'**
  String get lessonsKindAssignment;

  /// No description provided for @lessonsKindOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get lessonsKindOther;

  /// No description provided for @lessonsScore.
  ///
  /// In en, this message translates to:
  /// **'Score'**
  String get lessonsScore;

  /// No description provided for @lessonsFullMark.
  ///
  /// In en, this message translates to:
  /// **'Full mark'**
  String get lessonsFullMark;

  /// No description provided for @lessonsScoreOf.
  ///
  /// In en, this message translates to:
  /// **'{score} / {full}'**
  String lessonsScoreOf(String score, String full);

  /// No description provided for @lessonsExamDate.
  ///
  /// In en, this message translates to:
  /// **'Exam date'**
  String get lessonsExamDate;

  /// No description provided for @lessonsAllDay.
  ///
  /// In en, this message translates to:
  /// **'All day'**
  String get lessonsAllDay;

  /// No description provided for @lessonsNeeded.
  ///
  /// In en, this message translates to:
  /// **'What do I need?'**
  String get lessonsNeeded;

  /// No description provided for @lessonsNeededTarget.
  ///
  /// In en, this message translates to:
  /// **'To reach'**
  String get lessonsNeededTarget;

  /// No description provided for @lessonsNeededPass.
  ///
  /// In en, this message translates to:
  /// **'Pass ({percent}%)'**
  String lessonsNeededPass(String percent);

  /// No description provided for @lessonsNeededPoints.
  ///
  /// In en, this message translates to:
  /// **'You need {points} of the {remaining} marks left ({percent}%).'**
  String lessonsNeededPoints(String points, String remaining, String percent);

  /// No description provided for @lessonsNeededThere.
  ///
  /// In en, this message translates to:
  /// **'You\'re already there.'**
  String get lessonsNeededThere;

  /// No description provided for @lessonsNeededOut.
  ///
  /// In en, this message translates to:
  /// **'Out of reach with the marks left.'**
  String get lessonsNeededOut;

  /// No description provided for @lessonsNeededNone.
  ///
  /// In en, this message translates to:
  /// **'Add grade items with full marks first.'**
  String get lessonsNeededNone;

  /// No description provided for @lessonsMarkAttended.
  ///
  /// In en, this message translates to:
  /// **'Attended'**
  String get lessonsMarkAttended;

  /// No description provided for @lessonsMarkAbsent.
  ///
  /// In en, this message translates to:
  /// **'Absent'**
  String get lessonsMarkAbsent;

  /// No description provided for @lessonsMarkCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get lessonsMarkCancelled;

  /// No description provided for @lessonsDefaultsSystem.
  ///
  /// In en, this message translates to:
  /// **'New semesters grade with'**
  String get lessonsDefaultsSystem;

  /// No description provided for @lessonsDefaultsAbsence.
  ///
  /// In en, this message translates to:
  /// **'Absence limit for new subjects (%)'**
  String get lessonsDefaultsAbsence;

  /// No description provided for @lessonsDefaultsReminder.
  ///
  /// In en, this message translates to:
  /// **'Class reminder for new subjects'**
  String get lessonsDefaultsReminder;

  /// No description provided for @lessonsDefaultsHelp.
  ///
  /// In en, this message translates to:
  /// **'New semesters and subjects start with these. What you already made keeps its own.'**
  String get lessonsDefaultsHelp;

  /// No description provided for @lessonsInvalidDates.
  ///
  /// In en, this message translates to:
  /// **'The semester has to end after it starts.'**
  String get lessonsInvalidDates;

  /// No description provided for @listsSeasonOptions.
  ///
  /// In en, this message translates to:
  /// **'Season options'**
  String get listsSeasonOptions;

  /// No description provided for @listsDeleteSeason.
  ///
  /// In en, this message translates to:
  /// **'Delete season'**
  String get listsDeleteSeason;

  /// No description provided for @listsSeasonDeleted.
  ///
  /// In en, this message translates to:
  /// **'Season deleted'**
  String get listsSeasonDeleted;

  /// No description provided for @lessonsSubjectsHeader.
  ///
  /// In en, this message translates to:
  /// **'Subjects'**
  String get lessonsSubjectsHeader;

  /// No description provided for @lessonsCreditsShort.
  ///
  /// In en, this message translates to:
  /// **'credits'**
  String get lessonsCreditsShort;

  /// No description provided for @lessonsKind.
  ///
  /// In en, this message translates to:
  /// **'Kind'**
  String get lessonsKind;

  /// No description provided for @lessonsClearDate.
  ///
  /// In en, this message translates to:
  /// **'Clear the date'**
  String get lessonsClearDate;

  /// No description provided for @lessonsClearMark.
  ///
  /// In en, this message translates to:
  /// **'Clear this mark'**
  String get lessonsClearMark;

  /// No description provided for @lessonsGradeItemDeleted.
  ///
  /// In en, this message translates to:
  /// **'Grade item deleted'**
  String get lessonsGradeItemDeleted;

  /// No description provided for @calendarFilterTooltip.
  ///
  /// In en, this message translates to:
  /// **'Show in the calendar'**
  String get calendarFilterTooltip;

  /// No description provided for @calendarFilterAll.
  ///
  /// In en, this message translates to:
  /// **'Everything'**
  String get calendarFilterAll;

  /// No description provided for @calendarFilterTasks.
  ///
  /// In en, this message translates to:
  /// **'Tasks only'**
  String get calendarFilterTasks;

  /// No description provided for @todayClass.
  ///
  /// In en, this message translates to:
  /// **'Class'**
  String get todayClass;

  /// No description provided for @todayEpisode.
  ///
  /// In en, this message translates to:
  /// **'New episode'**
  String get todayEpisode;

  /// No description provided for @todayExam.
  ///
  /// In en, this message translates to:
  /// **'Exam'**
  String get todayExam;

  /// No description provided for @settingsShowLessonsInTasks.
  ///
  /// In en, this message translates to:
  /// **'New episodes and exams in Today'**
  String get settingsShowLessonsInTasks;

  /// No description provided for @settingsShowLessonsInTasksHelp.
  ///
  /// In en, this message translates to:
  /// **'New episodes and exams at the top of Today. They never become tasks.'**
  String get settingsShowLessonsInTasksHelp;

  /// No description provided for @photoRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove photo'**
  String get photoRemove;

  /// No description provided for @photoLabel.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get photoLabel;

  /// No description provided for @photoFull.
  ///
  /// In en, this message translates to:
  /// **'Your photo space is full. Remove some photos to add more.'**
  String get photoFull;

  /// No description provided for @photoTooLarge.
  ///
  /// In en, this message translates to:
  /// **'That photo is too large.'**
  String get photoTooLarge;

  /// No description provided for @photoMissing.
  ///
  /// In en, this message translates to:
  /// **'The photo isn\'t here yet.'**
  String get photoMissing;

  /// No description provided for @photoLocked.
  ///
  /// In en, this message translates to:
  /// **'This photo is locked. Unlock encryption on this device to see it.'**
  String get photoLocked;

  /// No description provided for @listsNewAnime.
  ///
  /// In en, this message translates to:
  /// **'New anime'**
  String get listsNewAnime;

  /// No description provided for @listsNewSeries.
  ///
  /// In en, this message translates to:
  /// **'New series'**
  String get listsNewSeries;

  /// No description provided for @listsNewFilm.
  ///
  /// In en, this message translates to:
  /// **'New film'**
  String get listsNewFilm;

  /// No description provided for @listsNewWatchLater.
  ///
  /// In en, this message translates to:
  /// **'New Watch later list'**
  String get listsNewWatchLater;

  /// No description provided for @listsFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get listsFilterAll;

  /// No description provided for @listsAddAny.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get listsAddAny;

  /// No description provided for @listsStartWatchingAs.
  ///
  /// In en, this message translates to:
  /// **'Start watching as'**
  String get listsStartWatchingAs;

  /// No description provided for @listsKind.
  ///
  /// In en, this message translates to:
  /// **'What is it?'**
  String get listsKind;

  /// No description provided for @listsEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Episodes'**
  String get listsEpisodes;

  /// No description provided for @listsNoSeasons.
  ///
  /// In en, this message translates to:
  /// **'Add a season to tick off and rate its episodes.'**
  String get listsNoSeasons;

  /// No description provided for @listsSetEpisodeCount.
  ///
  /// In en, this message translates to:
  /// **'Change the number of episodes'**
  String get listsSetEpisodeCount;

  /// No description provided for @listsPreviousSeason.
  ///
  /// In en, this message translates to:
  /// **'Previous season'**
  String get listsPreviousSeason;

  /// No description provided for @listsSeasonAverage.
  ///
  /// In en, this message translates to:
  /// **'Season {stars}'**
  String listsSeasonAverage(String stars);

  /// No description provided for @listsShowAverage.
  ///
  /// In en, this message translates to:
  /// **'Whole show {stars}'**
  String listsShowAverage(String stars);

  /// No description provided for @listsEpisodeCountOf.
  ///
  /// In en, this message translates to:
  /// **'Episodes in season {season}'**
  String listsEpisodeCountOf(int season);

  /// No description provided for @listsEpisodeWatched.
  ///
  /// In en, this message translates to:
  /// **'Episode {number} watched'**
  String listsEpisodeWatched(int number);

  /// No description provided for @listsSeasonWatched.
  ///
  /// In en, this message translates to:
  /// **'Season watched'**
  String get listsSeasonWatched;

  /// No description provided for @listsMarkSeasonWatched.
  ///
  /// In en, this message translates to:
  /// **'Mark season watched'**
  String get listsMarkSeasonWatched;

  /// No description provided for @groupClasses.
  ///
  /// In en, this message translates to:
  /// **'Classes this week'**
  String get groupClasses;

  /// No description provided for @lessonsOpenSubject.
  ///
  /// In en, this message translates to:
  /// **'Open subject'**
  String get lessonsOpenSubject;

  /// No description provided for @listsEpisodesPerSeason.
  ///
  /// In en, this message translates to:
  /// **'Episodes per season'**
  String get listsEpisodesPerSeason;

  /// No description provided for @listsPartsCount.
  ///
  /// In en, this message translates to:
  /// **'Number of parts'**
  String get listsPartsCount;

  /// No description provided for @listsParts.
  ///
  /// In en, this message translates to:
  /// **'Parts'**
  String get listsParts;

  /// No description provided for @listsSeasonsChip.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 season} other{{count} seasons}}'**
  String listsSeasonsChip(int count);

  /// No description provided for @listsEpisodesChip.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 episode} other{{count} episodes}}'**
  String listsEpisodesChip(int count);

  /// No description provided for @listsPartsChip.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 part} other{{count} parts}}'**
  String listsPartsChip(int count);

  /// No description provided for @listsPartNumber.
  ///
  /// In en, this message translates to:
  /// **'Part {number}'**
  String listsPartNumber(int number);

  /// No description provided for @listsPartWatched.
  ///
  /// In en, this message translates to:
  /// **'Part {number} watched'**
  String listsPartWatched(int number);

  /// No description provided for @listsMarkAllWatched.
  ///
  /// In en, this message translates to:
  /// **'Mark all watched'**
  String get listsMarkAllWatched;

  /// No description provided for @listsAllWatched.
  ///
  /// In en, this message translates to:
  /// **'All watched'**
  String get listsAllWatched;

  /// No description provided for @listsSeasonsRemoved.
  ///
  /// In en, this message translates to:
  /// **'Seasons removed'**
  String get listsSeasonsRemoved;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
