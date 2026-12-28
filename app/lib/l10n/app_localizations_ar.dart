// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'Taskwise';

  @override
  String get navTasks => 'المهام';

  @override
  String get navSettings => 'الإعدادات';

  @override
  String get quickAddHint => 'أضف مهمة واضغط Enter';

  @override
  String get searchHint => 'ابحث في المهام';

  @override
  String get filter => 'تصفية';

  @override
  String filterWithCount(int count) {
    return 'تصفية ($count مفعّلة)';
  }

  @override
  String get clearFilters => 'مسح عوامل التصفية';

  @override
  String get sortBy => 'ترتيب حسب';

  @override
  String get sortDueDate => 'تاريخ الاستحقاق';

  @override
  String get sortPriority => 'الأولوية';

  @override
  String get sortTitle => 'العنوان';

  @override
  String get sortCreated => 'المضافة حديثًا';

  @override
  String get sortManual => 'ترتيبي';

  @override
  String get openLink => 'فتح الرابط';

  @override
  String get linkFailed => 'تعذّر فتح الرابط.';

  @override
  String get groupOverdue => 'متأخرة';

  @override
  String get groupToday => 'اليوم';

  @override
  String get groupTomorrow => 'غدًا';

  @override
  String get groupThisWeek => 'هذا الأسبوع';

  @override
  String get groupLater => 'لاحقًا';

  @override
  String get groupNoDate => 'بلا تاريخ';

  @override
  String get groupCompleted => 'مكتملة';

  @override
  String groupHeaderSemantics(String group, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$group، $count مهمة. اضغط للتوسيع أو الطي.',
      few: '$group، $count مهام. اضغط للتوسيع أو الطي.',
      two: '$group، مهمتان. اضغط للتوسيع أو الطي.',
      one: '$group، مهمة واحدة. اضغط للتوسيع أو الطي.',
      zero: '$group، لا توجد مهام. اضغط للتوسيع أو الطي.',
    );
    return '$_temp0';
  }

  @override
  String get emptyTasks => 'لا توجد مهام بعد. أضف أول مهمة من الأعلى.';

  @override
  String get emptyFiltered => 'لا توجد مهام تطابق البحث أو عوامل التصفية.';

  @override
  String get loadError => 'حدث خطأ أثناء التحميل.';

  @override
  String get today => 'اليوم';

  @override
  String get tomorrow => 'غدًا';

  @override
  String get yesterday => 'أمس';

  @override
  String markDone(String title) {
    return 'تعليم \"$title\" كمكتملة';
  }

  @override
  String markNotDone(String title) {
    return 'تعليم \"$title\" كغير مكتملة';
  }

  @override
  String subtaskProgress(int done, int total) {
    return '$done/$total';
  }

  @override
  String get taskDeleted => 'تم حذف المهمة';

  @override
  String get undo => 'تراجع';

  @override
  String taskMoved(String date) {
    return 'تم النقل. التاريخ الجديد: $date';
  }

  @override
  String get selectTaskHint => 'اختر مهمة لعرض تفاصيلها.';

  @override
  String get taskNotFound => 'هذه المهمة لم تعد موجودة.';

  @override
  String get close => 'إغلاق';

  @override
  String get titleLabel => 'العنوان';

  @override
  String get notesLabel => 'ملاحظات';

  @override
  String get dueDate => 'تاريخ الاستحقاق';

  @override
  String get noDueDate => 'بلا تاريخ استحقاق';

  @override
  String get dueTime => 'الوقت';

  @override
  String get allDay => 'طوال اليوم';

  @override
  String get addTime => 'إضافة وقت';

  @override
  String get clearDueDate => 'مسح تاريخ الاستحقاق';

  @override
  String get clearDueTime => 'مسح الوقت';

  @override
  String get priority => 'الأولوية';

  @override
  String get priorityNone => 'بلا';

  @override
  String get priorityLow => 'منخفضة';

  @override
  String get priorityMedium => 'متوسطة';

  @override
  String get priorityHigh => 'عالية';

  @override
  String get category => 'الفئة';

  @override
  String get noCategory => 'بلا فئة';

  @override
  String get tags => 'الوسوم';

  @override
  String get addTag => 'إضافة وسم';

  @override
  String get tagName => 'اسم الوسم';

  @override
  String removeTag(String name) {
    return 'إزالة الوسم $name';
  }

  @override
  String get subtasks => 'المهام الفرعية';

  @override
  String get addSubtaskHint => 'أضف مهمة فرعية';

  @override
  String get renameSubtask => 'إعادة تسمية المهمة الفرعية';

  @override
  String get deleteSubtask => 'حذف المهمة الفرعية';

  @override
  String get reorderSubtask => 'اسحب لإعادة الترتيب';

  @override
  String get deleteTask => 'حذف المهمة';

  @override
  String get markTaskDone => 'تعليم كمكتملة';

  @override
  String get markTaskNotDone => 'تعليم كغير مكتملة';

  @override
  String get settingsAppearance => 'المظهر';

  @override
  String get theme => 'السمة';

  @override
  String get themeSystem => 'النظام';

  @override
  String get themeLight => 'فاتح';

  @override
  String get themeDark => 'داكن';

  @override
  String get language => 'اللغة';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageArabic => 'العربية';

  @override
  String get settingsDateTime => 'التاريخ والوقت';

  @override
  String get weekStartsOn => 'يبدأ الأسبوع يوم';

  @override
  String get sunday => 'الأحد';

  @override
  String get saturday => 'السبت';

  @override
  String get monday => 'الإثنين';

  @override
  String get timeFormat => 'تنسيق الوقت';

  @override
  String get timeFormat12 => '12 ساعة';

  @override
  String get timeFormat24 => '24 ساعة';

  @override
  String get settingsOrganize => 'التنظيم';

  @override
  String get categories => 'الفئات';

  @override
  String get manageCategoriesSubtitle =>
      'إضافة الفئات أو إعادة تسميتها أو تغيير لونها أو حذفها';

  @override
  String get addCategory => 'إضافة فئة';

  @override
  String get editCategory => 'تعديل الفئة';

  @override
  String get categoryName => 'الاسم';

  @override
  String get color => 'اللون';

  @override
  String colorOption(int index) {
    return 'اللون $index';
  }

  @override
  String get noCategoriesYet => 'لا توجد فئات بعد.';

  @override
  String deleteCategoryTitle(String name) {
    return 'حذف \"$name\"؟';
  }

  @override
  String get deleteCategoryBody => 'ستصبح المهام في هذه الفئة بلا فئة.';

  @override
  String get cancel => 'إلغاء';

  @override
  String get tryAgain => 'حاول مجددًا';

  @override
  String get save => 'حفظ';

  @override
  String get add => 'إضافة';

  @override
  String get delete => 'حذف';

  @override
  String get edit => 'تعديل';

  @override
  String get repeat => 'التكرار';

  @override
  String get repeatNone => 'بدون تكرار';

  @override
  String get repeatDaily => 'يوميًا';

  @override
  String get repeatWeekdays => 'كل أيام العمل';

  @override
  String repeatWeeklyOn(String day) {
    return 'أسبوعيًا يوم $day';
  }

  @override
  String repeatMonthlyOnDay(int day) {
    return 'شهريًا في اليوم $day';
  }

  @override
  String repeatMonthlyOnNth(String nth, String weekday) {
    return 'شهريًا في $weekday $nth';
  }

  @override
  String repeatYearlyOn(String date) {
    return 'سنويًا في $date';
  }

  @override
  String get repeatCustom => 'مخصص…';

  @override
  String get repeatCustomTitle => 'تكرار مخصص';

  @override
  String everyNDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'كل $count يومًا',
      few: 'كل $count أيام',
      two: 'كل يومين',
      one: 'كل يوم',
    );
    return '$_temp0';
  }

  @override
  String everyNWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'كل $count أسبوعًا',
      few: 'كل $count أسابيع',
      two: 'كل أسبوعين',
      one: 'كل أسبوع',
    );
    return '$_temp0';
  }

  @override
  String everyNMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'كل $count شهرًا',
      few: 'كل $count أشهر',
      two: 'كل شهرين',
      one: 'كل شهر',
    );
    return '$_temp0';
  }

  @override
  String everyNYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'كل $count سنة',
      few: 'كل $count سنوات',
      two: 'كل سنتين',
      one: 'كل سنة',
    );
    return '$_temp0';
  }

  @override
  String repeatOnDays(String base, String days) {
    return '$base أيام $days';
  }

  @override
  String repeatOnMonthDay(String base, int day) {
    return '$base في اليوم $day';
  }

  @override
  String repeatOnNth(String base, String nth, String weekday) {
    return '$base في $weekday $nth';
  }

  @override
  String repeatOnDate(String base, String date) {
    return '$base في $date';
  }

  @override
  String repeatUntil(String summary, String date) {
    return '$summary، حتى $date';
  }

  @override
  String repeatTimes(String summary, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$summary، $count مرة',
      few: '$summary، $count مرات',
      two: '$summary، مرتين',
      one: '$summary، مرة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get ordinal1 => 'الأول';

  @override
  String get ordinal2 => 'الثاني';

  @override
  String get ordinal3 => 'الثالث';

  @override
  String get ordinal4 => 'الرابع';

  @override
  String get ordinalLast => 'الأخير';

  @override
  String get repeatEvery => 'كل';

  @override
  String unitDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'يومًا',
      few: 'أيام',
      two: 'يومين',
      one: 'يوم',
    );
    return '$_temp0';
  }

  @override
  String unitWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'أسبوعًا',
      few: 'أسابيع',
      two: 'أسبوعين',
      one: 'أسبوع',
    );
    return '$_temp0';
  }

  @override
  String unitMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'شهرًا',
      few: 'أشهر',
      two: 'شهرين',
      one: 'شهر',
    );
    return '$_temp0';
  }

  @override
  String unitYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'سنة',
      few: 'سنوات',
      two: 'سنتين',
      one: 'سنة',
    );
    return '$_temp0';
  }

  @override
  String get repeatOn => 'في';

  @override
  String monthlyByDay(int day) {
    return 'في اليوم $day';
  }

  @override
  String monthlyByNth(String nth, String weekday) {
    return 'في $weekday $nth';
  }

  @override
  String get repeatEnds => 'ينتهي';

  @override
  String get endsNever => 'أبدًا';

  @override
  String endsOnDate(String date) {
    return 'في $date';
  }

  @override
  String get endsAfter => 'بعد';

  @override
  String endsTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'مرة',
      few: 'مرات',
      two: 'مرتين',
      one: 'مرة',
    );
    return '$_temp0';
  }

  @override
  String get repeatingTask => 'مهمة متكررة';

  @override
  String doneNextOn(String date) {
    return 'تمت. القادمة: $date';
  }

  @override
  String get doneSeriesEnded => 'تمت. كانت هذه الأخيرة.';

  @override
  String get skip => 'تخطٍّ';

  @override
  String get skippedLabel => 'متخطّاة';

  @override
  String taskSkipped(String title) {
    return 'تم تخطي «$title»';
  }

  @override
  String skippedNextOn(String date) {
    return 'تم التخطي. القادمة: $date';
  }

  @override
  String get skippedSeriesEnded => 'تم التخطي. كانت هذه الأخيرة.';

  @override
  String get openDetails => 'فتح التفاصيل';

  @override
  String get showSubtasks => 'إظهار المهام الفرعية';

  @override
  String get hideSubtasks => 'إخفاء المهام الفرعية';

  @override
  String get settingsTasks => 'المهام';

  @override
  String get taskTapAction => 'عند الضغط على مهمة لها مهام فرعية';

  @override
  String get taskTapDetailsAndSubtasks => 'فتح التفاصيل وإظهار المهام الفرعية';

  @override
  String get taskTapSubtasksOnly => 'إظهار المهام الفرعية فقط';

  @override
  String get taskTapDetailsOnly => 'فتح التفاصيل فقط';

  @override
  String get openNewTaskDetails => 'فتح تفاصيل المهمة الجديدة';

  @override
  String get openNewTaskDetailsHint =>
      'بعد إضافة مهمة تُفتح تفاصيلها لتحدد التاريخ والتذكيرات وغيرها.';

  @override
  String get navCalendar => 'التقويم';

  @override
  String get calendarWeek => 'أسبوع';

  @override
  String get calendarMonth => 'شهر';

  @override
  String get calendarThisMonth => 'هذا الشهر';

  @override
  String get previousWeek => 'الأسبوع السابق';

  @override
  String get nextWeek => 'الأسبوع التالي';

  @override
  String get previousMonth => 'الشهر السابق';

  @override
  String get nextMonth => 'الشهر التالي';

  @override
  String get addTask => 'إضافة مهمة';

  @override
  String addTaskOn(String date) {
    return 'إضافة مهمة في $date';
  }

  @override
  String get newTaskHint => 'عنوان المهمة';

  @override
  String moreTasks(int count) {
    return '+$count';
  }

  @override
  String get noTasksThisDay => 'لا توجد مهام في هذا اليوم.';

  @override
  String upcomingOccurrence(String title) {
    return 'تكرار قادم لـ \"$title\"';
  }

  @override
  String get reminders => 'التذكيرات';

  @override
  String get addReminder => 'إضافة تذكير';

  @override
  String get reminderAtDueTime => 'في موعد الاستحقاق';

  @override
  String reminderBefore(String duration) {
    return 'قبل $duration';
  }

  @override
  String durationMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count دقيقة',
      few: '$count دقائق',
      two: 'دقيقتين',
      one: 'دقيقة واحدة',
    );
    return '$_temp0';
  }

  @override
  String durationHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ساعة',
      few: '$count ساعات',
      two: 'ساعتين',
      one: 'ساعة واحدة',
    );
    return '$_temp0';
  }

  @override
  String durationDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count يومًا',
      few: '$count أيام',
      two: 'يومين',
      one: 'يوم واحد',
    );
    return '$_temp0';
  }

  @override
  String get reminderCustom => 'تاريخ ووقت مخصصان…';

  @override
  String get reminderNeedsDueDate =>
      'حدّد تاريخ الاستحقاق لإضافة تذكيرات قبله.';

  @override
  String get removeReminder => 'إزالة التذكير';

  @override
  String get hasReminders => 'لها تذكيرات';

  @override
  String get notificationsDenied =>
      'الإشعارات متوقفة لتطبيق Taskwise. فعّلها من إعدادات الهاتف لتصلك التذكيرات.';

  @override
  String get notifDone => 'تمت';

  @override
  String notifSnooze(String duration) {
    return 'تأجيل $duration';
  }

  @override
  String snoozeMinutesShort(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count دقيقة',
      few: '$count دقائق',
      two: 'دقيقتين',
      one: 'دقيقة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get notifReminder => 'تذكير';

  @override
  String get notifOpen => 'فتح';

  @override
  String get notifChannel => 'التذكيرات';

  @override
  String notifDue(String when) {
    return 'الموعد: $when';
  }

  @override
  String notifEpisodeOut(String when) {
    return 'موعد الحلقة: $when';
  }

  @override
  String notifClassAt(String when) {
    return 'المحاضرة: $when';
  }

  @override
  String notifExamAt(String when) {
    return 'الامتحان: $when';
  }

  @override
  String notifSnoozed(String when) {
    return 'مؤجلة · الموعد: $when';
  }

  @override
  String get settingsNotifications => 'الإشعارات';

  @override
  String get defaultReminder => 'التذكير الافتراضي (عند تحديد وقت للمهمة)';

  @override
  String get defaultReminderNone => 'بدون';

  @override
  String get defaultReminderAtDue => 'في الموعد';

  @override
  String get defaultReminderMin15 => 'قبل 15 دقيقة';

  @override
  String get snoozeOptions => 'مدد التأجيل (حتى 3)';

  @override
  String minutesShort(int count) {
    return '$count د';
  }

  @override
  String get allDayReminderTime => 'وقت تذكير المهام طوال اليوم';

  @override
  String get settingsBackground => 'التشغيل في الخلفية';

  @override
  String get keepRunning => 'الاستمرار في العمل عند إغلاق النافذة';

  @override
  String get keepRunningHint =>
      'لا تظهر التذكيرات إلا أثناء تشغيل Taskwise. إغلاق النافذة يبقيه في شريط النظام.';

  @override
  String get startOnLogin => 'التشغيل عند تسجيل الدخول';

  @override
  String get linuxTrayHint =>
      'في GNOME تحتاج أيقونة شريط النظام إلى إضافة AppIndicator. بدونها افتح Taskwise من قائمة التطبيقات لإظهار النافذة.';

  @override
  String get trayShow => 'إظهار Taskwise';

  @override
  String get trayQuit => 'إنهاء Taskwise';

  @override
  String get settingsSync => 'المزامنة';

  @override
  String get syncNotConnectedHint =>
      'اجعل مهامك متطابقة على كل أجهزتك عبر خادم Taskwise الخاص بك.';

  @override
  String get syncConnect => 'الاتصال بخادمك';

  @override
  String syncSignedInAs(String username) {
    return 'تم تسجيل الدخول باسم $username';
  }

  @override
  String syncStatusSynced(String when) {
    return 'تمت المزامنة $when';
  }

  @override
  String get syncStatusNever => 'لم تتم المزامنة بعد';

  @override
  String get syncStatusSyncing => 'جارٍ المزامنة…';

  @override
  String get syncStatusOffline =>
      'غير متصل. ستُزامَن التغييرات عند الوصول إلى الخادم.';

  @override
  String get syncStatusSignedOut =>
      'تم تسجيل الخروج. سجّل الدخول مجددًا لمتابعة المزامنة.';

  @override
  String get syncStatusLocked => 'مقفل. أدخل مفتاح التشفير لمزامنة هذا الجهاز.';

  @override
  String get syncStatusEncryptionOff => 'أُوقف التشفير، فتوقفت المزامنة هنا.';

  @override
  String get syncStatusPaused =>
      'حسابك متوقف مؤقتًا. اسأل الشخص الذي يدير الخادم.';

  @override
  String syncStatusError(String message) {
    return 'مشكلة في المزامنة: $message';
  }

  @override
  String get syncNow => 'زامن الآن';

  @override
  String get syncSignOut => 'تسجيل الخروج';

  @override
  String syncSignOutConfirm(String server) {
    return 'تسجيل الخروج من $server؟ سيتوقف هذا الجهاز عن المزامنة، وتبقى مهامك عليه.';
  }

  @override
  String syncSignOutConfirmWeb(String server) {
    return 'تسجيل الخروج من $server؟ سيتوقف هذا المتصفح عن المزامنة.';
  }

  @override
  String get syncSignOutRemoveData => 'احذف مهامي من هذا المتصفح أيضًا';

  @override
  String get syncSignInAgain => 'سجّل الدخول مجددًا';

  @override
  String get timeJustNow => 'الآن';

  @override
  String timeMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'منذ $count دقيقة',
      few: 'منذ $count دقائق',
      two: 'منذ دقيقتين',
      one: 'منذ دقيقة',
    );
    return '$_temp0';
  }

  @override
  String timeHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'منذ $count ساعة',
      few: 'منذ $count ساعات',
      two: 'منذ ساعتين',
      one: 'منذ ساعة',
    );
    return '$_temp0';
  }

  @override
  String timeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'منذ $count يومًا',
      few: 'منذ $count أيام',
      two: 'منذ يومين',
      one: 'أمس',
    );
    return '$_temp0';
  }

  @override
  String get signInTitle => 'الاتصال بخادمك';

  @override
  String get signInServer => 'عنوان الخادم';

  @override
  String get signInServerHint => 'مثال: your-app.vercel.app';

  @override
  String get signInUsername => 'اسم المستخدم';

  @override
  String get signInPassword => 'كلمة المرور';

  @override
  String get signInDeviceName => 'اسم هذا الجهاز';

  @override
  String get signInButton => 'تسجيل الدخول';

  @override
  String get signInCreateAccount => 'هل هذا خادم جديد لك؟ أنشئ حسابه';

  @override
  String get signInCreateAccountHelp =>
      'أدخل سر الإعداد الذي وضعته على الخادم (SETUP_SECRET). اختر كلمة مرور من 10 أحرف على الأقل.';

  @override
  String get signInSetupSecret => 'سر الإعداد';

  @override
  String get signInCreateButton => 'إنشاء الحساب وتسجيل الدخول';

  @override
  String get signInHaveAccount => 'لدي حساب بالفعل';

  @override
  String get accountLinkHint =>
      'هل لديك رابط من جهازك الآخر، أو دعوة، أو رابط كلمة مرور؟';

  @override
  String get accountLinkHave => 'لدي رابط';

  @override
  String get accountLinkPasteTitle => 'الصق رابطك';

  @override
  String get accountLinkPasteLabel => 'رابطك';

  @override
  String get accountLinkPasteError =>
      'هذا ليس رابطًا من Taskwise. انسخ الرابط كاملًا وحاول مجددًا.';

  @override
  String get accountLinkOpen => 'متابعة';

  @override
  String get linkCopied => 'نُسخ الرابط';

  @override
  String get linkInvalid =>
      'لم يعد هذا الرابط يعمل، فقد استُخدم من قبل أو انتهت مدته. اطلب رابطًا جديدًا.';

  @override
  String get inviteRequestTitle => 'اطلب دعوة';

  @override
  String get inviteRequestIntro =>
      'ليس لديك حساب بعد؟ اطلب من الشخص الذي يدير الخادم. إن دعاك فستصلك رسالة بريد فيها رابط.';

  @override
  String get inviteRequestName => 'اسمك';

  @override
  String get inviteRequestEmail => 'بريدك الإلكتروني';

  @override
  String get inviteRequestEmailError => 'لا يبدو هذا عنوان بريد إلكتروني.';

  @override
  String get inviteRequestPrivacy =>
      'يصل اسمك وبريدك الإلكتروني إلى الشخص الذي يدير الخادم عبر البريد. ولا يحتفظ بهما الخادم.';

  @override
  String get inviteRequestSend => 'إرسال الطلب';

  @override
  String get inviteRequestSent => 'طلبك في الطريق';

  @override
  String inviteRequestSentText(String email) {
    return 'سيصل الرد إلى $email. عندما يصلك الرابط افتحه، أو اختر «لدي رابط» هنا.';
  }

  @override
  String get inviteRequestOff =>
      'هذا الخادم لا يستقبل الطلبات. اطلب رابطًا من الشخص الذي يديره.';

  @override
  String get inviteRequestTooMany =>
      'وصلت إلى هذا الخادم طلبات كثيرة. حاول مجددًا لاحقًا.';

  @override
  String get inviteRequestFailed =>
      'تعذّر على الخادم إرسال طلبك. حاول لاحقًا، أو اطلب رابطًا من الشخص الذي يديره.';

  @override
  String get inviteTitle => 'أهلًا بك في Taskwise';

  @override
  String inviteIntro(String server) {
    return 'أنت مدعو إلى $server. اختر اسم مستخدم وكلمة مرور لحسابك.';
  }

  @override
  String get inviteCreate => 'إنشاء حسابي';

  @override
  String get inviteCreated => 'حسابك جاهز، ولم يبقَ إلا تسجيل الدخول.';

  @override
  String get inviteUsernameTaken => 'اسم المستخدم هذا مأخوذ. اختر اسمًا آخر.';

  @override
  String get inviteServerFull =>
      'لا مكان لحسابات أخرى على هذا الخادم. أخبر الشخص الذي يديره.';

  @override
  String inviteSignedIn(String username, String server) {
    return 'أنت مسجّل الدخول باسم $username على $server. لاستخدام هذه الدعوة، سجّل الخروج أولًا.';
  }

  @override
  String get inviteForAppHelp =>
      'هل تطبيق Taskwise مثبّت على هذا الجهاز؟ انسخ الدعوة، ثم اختر «اتصال» و«لدي رابط» في التطبيق.';

  @override
  String get inviteForApp => 'انسخ الدعوة للتطبيق';

  @override
  String get resetTitle => 'كلمة مرور جديدة';

  @override
  String resetIntro(String username, String server) {
    return 'اختر كلمة مرور جديدة للحساب $username على $server.';
  }

  @override
  String get resetSignOut => 'سجّل الخروج من كل أجهزتي';

  @override
  String get resetButton => 'حفظ كلمة المرور';

  @override
  String get resetDone =>
      'تغيّرت كلمة مرورك. استخدمها عند تسجيل الدخول في المرة القادمة.';

  @override
  String get forgotPassword => 'هل نسيت كلمة المرور؟';

  @override
  String get forgotPasswordText =>
      'اطلب من الشخص الذي دعاك رابط كلمة مرور، وستختار به كلمة مرور جديدة.\n\nهل هذا خادمك؟ يمكنك ضبط كلمة مرور جديدة بسر الإعداد.';

  @override
  String get forgotPasswordOwner => 'هذا خادمي';

  @override
  String get ownerResetHelp =>
      'أدخل سر الإعداد الذي وضعته على الخادم (SETUP_SECRET)، وكلمة مرور جديدة لحسابك.';

  @override
  String get ownerResetButton => 'حفظ كلمة المرور وتسجيل الدخول';

  @override
  String get encryptionTitle => 'التشفير';

  @override
  String get encryptionStatusOff => 'متوقف';

  @override
  String get encryptionStatusOn => 'يعمل. أجهزتك وحدها تستطيع قراءة مهامك.';

  @override
  String get encryptionIntro =>
      'اقفل مهامك بمفتاح قبل أن تغادر جهازك، فلا يستطيع أحد قراءتها على الخادم، ولا حتى الشخص الذي يديره.';

  @override
  String get encryptionPointKey =>
      'تختار مفتاح تشفير، وتدخله مرة واحدة على كل جهاز.';

  @override
  String get encryptionPointLoss =>
      'إذا فقدت المفتاح ورمز الاسترداد وكل أجهزتك، ضاعت مهامك نهائيًا، ولا يستطيع أحد استعادتها.';

  @override
  String get encryptionPointDevices =>
      'تحتاج كل أجهزتك إلى الإصدار 1.8.0 من Taskwise أو أحدث. الإصدارات الأقدم تتوقف عن المزامنة.';

  @override
  String get encryptionPointVisible =>
      'يبقى الخادم يعرف عدد مهامك، ومتى تغيّرها، ومتى يجب أن يذكّرك متصفحك.';

  @override
  String get encryptionTurnOn => 'تشغيل التشفير';

  @override
  String get encryptionKey => 'مفتاح التشفير';

  @override
  String get encryptionKeyAgain => 'مفتاح التشفير مرة أخرى';

  @override
  String get encryptionKeyHint =>
      '12 حرفًا على الأقل. أربع كلمات عشوائية مفتاح جيد.';

  @override
  String get encryptionKeyTooShort => '12 حرفًا على الأقل';

  @override
  String get encryptionKeyMismatch => 'المفتاحان غير متطابقين.';

  @override
  String get encryptionKeyIsPassword =>
      'اختر مفتاحًا غير كلمة مرورك، فالخادم يرى كلمة مرورك عند تسجيل الدخول.';

  @override
  String get encryptionPassword => 'كلمة مرورك في Taskwise';

  @override
  String get encryptionContinue => 'متابعة';

  @override
  String get encryptionShowKey => 'إظهار المفتاح';

  @override
  String get encryptionHideKey => 'إخفاء المفتاح';

  @override
  String get recoveryTitle => 'احفظ رمز الاسترداد';

  @override
  String get recoveryText =>
      'إذا نسيت مفتاح التشفير، يفتح هذا الرمز مهامك. اكتبه أو احفظه في مكان آمن، فلن يظهر مرة أخرى.';

  @override
  String get recoveryCopy => 'نسخ الرمز';

  @override
  String get recoveryCopied => 'نُسخ رمز الاسترداد';

  @override
  String get recoveryConfirm => 'آخر 4 أحرف من الرمز';

  @override
  String get recoveryConfirmWrong =>
      'ليست هذه نهاية الرمز. احفظه أولًا، ثم اكتب آخر 4 أحرف منه.';

  @override
  String get encryptionTurnedOn => 'يعمل التشفير الآن';

  @override
  String get encryptionOnText =>
      'أجهزتك وحدها تستطيع قراءة مهامك. عند تسجيل الدخول على جهاز جديد، أدخل مفتاح التشفير هناك.';

  @override
  String get encryptionChangeKey => 'تغيير مفتاح التشفير';

  @override
  String get encryptionChangeKeyHint =>
      'وأيضًا إذا نسيته. ستحصل على رمز استرداد جديد كذلك.';

  @override
  String get encryptionChangeKeyText =>
      'يتوقف المفتاح القديم ورمز الاسترداد القديم عن العمل، وتبقى أجهزتك مفتوحة.';

  @override
  String get encryptionKeyChanged => 'تغيّر مفتاح التشفير';

  @override
  String get encryptionTurnOff => 'إيقاف التشفير';

  @override
  String get encryptionTurnOffText =>
      'تصبح مهامك مقروءة على الخادم من جديد. وتسألك أجهزتك الأخرى قبل أن تزامن دون تشفير.';

  @override
  String get encryptionTurnedOff => 'أُوقف التشفير';

  @override
  String get encryptionServerOld =>
      'خادمك لا يدعم التشفير بعد. اطلب من الشخص الذي يديره تحديثه.';

  @override
  String get encryptionAlreadyOn =>
      'شُغّل التشفير للتو على جهاز آخر. ارجع وأدخل ذلك المفتاح.';

  @override
  String get unlockTitle => 'افتح مهامك';

  @override
  String get unlockText =>
      'حسابك مشفّر. أدخل مفتاح التشفير أو رمز الاسترداد، مرة واحدة على هذا الجهاز.';

  @override
  String get unlockField => 'مفتاح التشفير أو رمز الاسترداد';

  @override
  String get unlockButton => 'فتح';

  @override
  String get unlockWrong => 'ليس هذا مفتاح التشفير ولا رمز الاسترداد.';

  @override
  String get unlockDone => 'فُتحت مهامك';

  @override
  String get unlockForgot => 'هل نسيته؟';

  @override
  String get unlockForgotText =>
      'هل أحد أجهزتك الأخرى مفتوح؟ افتح عليه الإعدادات ← المزامنة ← التشفير وغيّر المفتاح، ثم أدخل الجديد هنا.\n\nرمز الاسترداد يعمل أيضًا.\n\nإن لم يكن لديك أي منهما، فابدأ من جديد: تُحذف المهام المشفّرة على الخادم، ويتوقف التشفير، وتُرفع المهام الموجودة على هذا الجهاز من جديد. أما المهام التي ليست على أي من أجهزتك فتضيع.';

  @override
  String get startOver => 'البدء من جديد';

  @override
  String get startOverTitle => 'هل تريد حذف المهام المشفّرة؟';

  @override
  String get startOverText =>
      'يحذف هذا مهامك المشفّرة على الخادم، ولا يمكن التراجع عنه. تبقى المهام الموجودة على هذا الجهاز.';

  @override
  String get encryptionOffTitle => 'أُوقف التشفير';

  @override
  String get encryptionOffText =>
      'يقول خادمك إن حسابك لم يعد مشفّرًا.\n\nهل أوقفت التشفير أو بدأت من جديد على جهاز آخر؟ إذن أوقفه هنا أيضًا، وستُرفع مهامك دون تشفير.\n\nإن لم تفعل ذلك، فسجّل الخروج واسأل الشخص الذي يدير خادمك.';

  @override
  String get encryptionOffAccept => 'إيقافه هنا أيضًا';

  @override
  String get encryptionOffShow => 'ماذا أفعل؟';

  @override
  String get changePassword => 'تغيير كلمة المرور';

  @override
  String get currentPassword => 'كلمة المرور الحالية';

  @override
  String get newPassword => 'كلمة المرور الجديدة';

  @override
  String get wrongCurrentPassword => 'هذه ليست كلمة مرورك الحالية.';

  @override
  String get passwordSignOutOthers => 'سجّل الخروج من أجهزتي الأخرى';

  @override
  String get passwordChanged => 'تغيّرت كلمة المرور';

  @override
  String get passwordShow => 'إظهار كلمة المرور';

  @override
  String get passwordHide => 'إخفاء كلمة المرور';

  @override
  String get otherAccountTitle => 'توجد هنا مهام من حساب آخر';

  @override
  String get otherAccountText =>
      'سجّل شخص آخر الدخول على هذا الجهاز من قبل، ولا تزال مهامه عليه.\n\nهل تريد إزالتها من هذا الجهاز، أم إضافتها إلى الحساب الذي تسجّل الدخول إليه؟\n\nالإزالة لا تمس ما هو محفوظ في حسابه، لكن التغييرات التي لم تُزامَن بعد ستُفقد.';

  @override
  String get otherAccountMerge => 'أضفها إلى حسابي';

  @override
  String get otherAccountRemove => 'أزلها من هذا الجهاز';

  @override
  String get fieldRequired => 'مطلوب';

  @override
  String get passwordTooShort => '10 أحرف على الأقل';

  @override
  String get signInErrorUnreachable =>
      'تعذّر الوصول إلى الخادم. تحقّق من العنوان ومن اتصالك.';

  @override
  String get signInErrorNeedsHttps =>
      'يجب أن يستخدم هذا الخادم https:// ليعمل في المتصفح';

  @override
  String get signInErrorBlockedInBrowser =>
      'تعذّر الوصول إلى هذا الخادم من المتصفح. إن كان خادمك، حدّثه إلى Taskwise 1.3.0 أو أحدث.';

  @override
  String get signInErrorBadAddress => 'لا يبدو هذا عنوان خادم.';

  @override
  String get signInErrorNotTaskwise =>
      'أجاب هذا العنوان، لكنه ليس خادم Taskwise.';

  @override
  String get signInErrorWrongPassword =>
      'اسم المستخدم أو كلمة المرور غير صحيحة.';

  @override
  String signInErrorRateLimited(int minutes) {
    return 'محاولات فاشلة كثيرة. حاول مجددًا بعد $minutes د.';
  }

  @override
  String get signInErrorWrongSecret => 'سر الإعداد غير صحيح.';

  @override
  String get signInErrorAccountExists =>
      'الحساب موجود بالفعل. سجّل الدخول بدلًا من ذلك.';

  @override
  String get signInErrorSetupDisabled =>
      'إعداد الحساب معطّل على الخادم (لم يُضبط SETUP_SECRET).';

  @override
  String signInErrorOther(String message) {
    return 'حدث خطأ: $message';
  }

  @override
  String get syncBannerText => 'زامن أجهزتك: اتصل بخادم Taskwise الخاص بك.';

  @override
  String get syncBannerConnect => 'اتصال';

  @override
  String get syncBannerLater => 'ليس الآن';

  @override
  String get devicesTitle => 'الأجهزة';

  @override
  String get devicesSubtitle => 'أضف أجهزتك أو أعد تسميتها أو أزلها';

  @override
  String get deviceThis => 'هذا الجهاز';

  @override
  String deviceLastSeen(String when) {
    return 'آخر ظهور $when';
  }

  @override
  String get deviceRename => 'إعادة التسمية';

  @override
  String get deviceName => 'اسم الجهاز';

  @override
  String get deviceRemove => 'إزالة';

  @override
  String deviceRemoveConfirm(String name) {
    return 'إزالة $name؟ سيتوقف عن المزامنة حتى يسجّل الدخول مجددًا.';
  }

  @override
  String get addDevice => 'إضافة جهاز';

  @override
  String get addDeviceIntro =>
      'على الجهاز الجديد، امسح هذا الرمز بالكاميرا أو افتح الرابط.';

  @override
  String get addDeviceQr => 'رمز QR فيه رابط الجهاز الجديد';

  @override
  String get addDeviceForApp =>
      'لتطبيق Windows أو Linux أو Android: انسخ الرابط، ثم اختر «اتصال» و«لدي رابط» في التطبيق.';

  @override
  String get addDeviceHint =>
      'يعمل الرابط مرة واحدة خلال 10 دقائق. أبقِ هذه الصفحة مفتوحة: ستسألك قبل دخول الجهاز الجديد.';

  @override
  String get addDeviceServerOld =>
      'خادمك قديم ولا يدعم هذا. حدّثه، أو سجّل الدخول على الجهاز الجديد بكلمة مرورك.';

  @override
  String get addDeviceAsk => 'هل تسمح لهذا الجهاز بالدخول؟';

  @override
  String get addDeviceNumber => 'يجب أن يعرض الجهاز الجديد هذا الرقم:';

  @override
  String get addDeviceNumberHelp => 'رقم آخر، أو ليس جهازك؟ اختر «لا».';

  @override
  String get addDeviceYes => 'اسمح له';

  @override
  String get addDeviceNo => 'لا';

  @override
  String addDeviceDone(String name) {
    return 'سجّل $name الدخول.';
  }

  @override
  String get addDeviceDoneKey => 'أدخل مفتاح التشفير هناك لترى مهامك.';

  @override
  String get addDeviceOver => 'لم يعد هذا الرابط يعمل. لم يدخل أي جهاز.';

  @override
  String get addDeviceAgain => 'إنشاء رابط جديد';

  @override
  String get joinTitle => 'إضافة هذا الجهاز';

  @override
  String joinIntro(String username, String server) {
    return 'تسجيل الدخول باسم $username على $server. سيسألك جهازك الآخر إن كنت تسمح لهذا الجهاز بالدخول.';
  }

  @override
  String get joinWaiting => 'انظر إلى جهازك الآخر';

  @override
  String get joinWaitingText => 'يعرض الرقم أدناه. اختر «اسمح له» هناك.';

  @override
  String get joinOver =>
      'لم يعد هذا الرابط يعمل: استُخدم أو رُفض أو انتهت مدته. أنشئ رابطًا جديدًا على جهازك الآخر.';

  @override
  String get joinSameDevice =>
      'هذا هو الجهاز الذي أنشأ الرابط. افتحه على الجهاز الجديد.';

  @override
  String joinSignedIn(String username, String server) {
    return 'هذا الجهاز مسجّل الدخول باسم $username على $server. لاستخدام الرابط، سجّل الخروج أولًا.';
  }

  @override
  String get joinForAppHelp =>
      'هل تطبيق Taskwise مثبّت على هذا الجهاز؟ انسخ الرابط، ثم اختر «اتصال» و«لدي رابط» في التطبيق.';

  @override
  String get joinForApp => 'انسخ الرابط للتطبيق';

  @override
  String get deviceActionFailed =>
      'تعذّر الوصول إلى الخادم. حاول مجددًا عند الاتصال.';

  @override
  String get notifyOn => 'التنبيه على';

  @override
  String get notifyAllDevices => 'كل الأجهزة';

  @override
  String get notifyNotificationsOff => 'الإشعارات متوقفة';

  @override
  String get notifyNoDevice =>
      'لم يُختر أي جهاز: لن تذكّر هذه المهمة على أي جهاز.';

  @override
  String get notNotifiedHere => 'لا تذكّر على هذا الجهاز';

  @override
  String get notifTestButton => 'إرسال إشعار تجريبي';

  @override
  String get webNotifUnsupported => 'هذا المتصفح لا يستطيع عرض الإشعارات.';

  @override
  String get webNotifNeedsHomeScreen =>
      'أضف Taskwise إلى الشاشة الرئيسية أولًا، ثم فعّل الإشعارات من هناك.';

  @override
  String get webNotifHowToAdd => 'طريقة الإضافة';

  @override
  String get webNotifNotConfigured => 'هذا الخادم غير مُعدّ للتذكيرات بعد.';

  @override
  String get webNotifSetupLink => 'طريقة الإعداد';

  @override
  String get webNotifDenied =>
      'الإشعارات محظورة لهذا الموقع. اسمح بها من إعدادات المتصفح.';

  @override
  String get webNotifSignIn =>
      'سجّل الدخول إلى خادمك أولًا، ثم فعّل الإشعارات هنا.';

  @override
  String get webNotifTurnOn => 'تفعيل الإشعارات في هذا المتصفح';

  @override
  String get webNotifOn => 'الإشعارات مفعّلة في هذا المتصفح.';

  @override
  String webNotifPlannedUntil(String date) {
    return 'التذكيرات مخطّطة حتى $date';
  }

  @override
  String get webNotifNoUpcoming => 'لا تذكيرات قادمة';

  @override
  String get webNotifTurnOff => 'إيقاف';

  @override
  String get webNotifFailed =>
      'تعذّر تفعيل الإشعارات. تحقّق من الاتصال وحاول مجددًا.';

  @override
  String get webNotifTurnOffFailed => 'تعذّر إيقاف الإشعارات. حاول مجددًا.';

  @override
  String get webNotifPlanFailed =>
      'تعذّرت جدولة التذكيرات على الخادم. ستُعاد المحاولة.';

  @override
  String get notifTestBody => 'الإشعارات تعمل على هذا الجهاز.';

  @override
  String get notifTestDenied =>
      'الإشعارات معطّلة لـ Taskwise. فعّلها من إعدادات النظام.';

  @override
  String get notifTestSent =>
      'تم الإرسال. إن لم يظهر شيء، فتحقّق من إعدادات الإشعارات في النظام (ووضع التركيز / عدم الإزعاج).';

  @override
  String get reminderPassed => 'فات وقته';

  @override
  String get deviceMain => 'الجهاز الرئيسي';

  @override
  String get devicesMainHint =>
      'الجهاز الرئيسي يدير بقية الأجهزة: هو وحده يستطيع إزالتها أو إعادة تسميتها.';

  @override
  String get deviceMakeMain => 'جعله الجهاز الرئيسي';

  @override
  String deviceMakeMainConfirm(String name) {
    return 'جعل $name الجهاز الرئيسي؟ لن يستطيع هذا الجهاز بعدها إزالة الأجهزة الأخرى أو إعادة تسميتها.';
  }

  @override
  String get deviceClaimMain => 'اجعل هذا الجهاز الرئيسي';

  @override
  String get deviceClaimMainHelp =>
      'إذا فُقد الجهاز الرئيسي، أدخل كلمة مرور حسابك لجعل هذا الجهاز هو الرئيسي.';

  @override
  String get deviceWrongPassword => 'كلمة المرور غير صحيحة.';

  @override
  String get peopleTitle => 'الأشخاص';

  @override
  String get peopleSubtitle => 'ادعُ أشخاصًا إلى خادمك';

  @override
  String get peopleHint =>
      'لكل شخص حسابه ومهامه. لا أحد يرى مهامك، وأنت لا ترى مهامهم هنا.';

  @override
  String get peopleInvite => 'ادعُ شخصًا';

  @override
  String get peopleInviteLabel => 'لمن الدعوة؟';

  @override
  String get peopleInviteLabelHelp => 'هذا لك وحدك، ويمكنك تركه فارغًا.';

  @override
  String get peopleMakeLink => 'إنشاء رابط';

  @override
  String get copyLink => 'نسخ الرابط';

  @override
  String get peopleInviteReady => 'دعوتك جاهزة';

  @override
  String peopleInviteReadyText(String date) {
    return 'أرسل هذا الرابط إلى شخص واحد. يعمل مرة واحدة، حتى $date. لن تراه مجددًا بعد الإغلاق.';
  }

  @override
  String get peopleInviteOpen => 'دعوة';

  @override
  String peopleInviteFor(String name) {
    return 'دعوة إلى $name';
  }

  @override
  String peopleInviteExpires(String date) {
    return 'لم تُستخدم بعد. تعمل حتى $date';
  }

  @override
  String get peopleInviteCancel => 'إلغاء الدعوة';

  @override
  String get peopleInviteCancelText => 'سيتوقف الرابط الذي أرسلته عن العمل.';

  @override
  String get peopleInviteCancelConfirm => 'ألغِ الدعوة';

  @override
  String get peopleYou => 'أنت';

  @override
  String peopleDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count جهازًا',
      few: '$count أجهزة',
      two: 'جهازان',
      one: 'جهاز واحد',
      zero: 'لا أجهزة',
    );
    return '$_temp0';
  }

  @override
  String get peopleNeverSeen => 'لم يسجّل الدخول بعد';

  @override
  String get peoplePaused => 'متوقف مؤقتًا';

  @override
  String peopleDeletedOn(String date) {
    return 'أُزيل. ستُحذف مهامه في $date';
  }

  @override
  String get assistantsTitle => 'المساعدات المتصلة';

  @override
  String get assistantsSubtitle => 'ما يمكن لـ Claude رؤيته وتعديله';

  @override
  String get assistantsHint =>
      'المساعدات التي يمكنها استخدام مهامك. تربط المساعد من تطبيقه، ويمكنك فصله هنا في أي وقت.';

  @override
  String get assistantsNone => 'لا يوجد مساعد متصل.';

  @override
  String get assistantLocalAi => 'ذكاء اصطناعي محلي';

  @override
  String get assistantMayChange => 'القراءة والتعديل';

  @override
  String get assistantMayRead => 'القراءة فقط';

  @override
  String get assistantTasksOnly => 'المهام فقط';

  @override
  String get assistantTasksAndLists => 'المهام والقوائم';

  @override
  String get assistantTasksAndSemesters => 'المهام والفصول الدراسية';

  @override
  String get assistantEverything => 'المهام والقوائم والفصول الدراسية';

  @override
  String get assistantsAddLists =>
      'للسماح لمساعد باستخدام قوائمك وفصولك الدراسية أيضًا، افصله ثم اربطه من جديد من تطبيقه، وحدّد المربع الخاص بها عند تسجيل الدخول.';

  @override
  String assistantLastUsed(String when) {
    return 'آخر استخدام $when';
  }

  @override
  String get assistantNeverUsed => 'لم يُستخدم بعد';

  @override
  String get assistantDisconnect => 'فصل';

  @override
  String assistantDisconnectText(String name) {
    return 'لن يتمكن $name من رؤية أي شيء في Taskwise أو تعديله بعد الآن. تبقى مهامك وقوائمك وفصولك كما هي.';
  }

  @override
  String get assistantsConnect => 'ربط Claude';

  @override
  String get assistantsConnectHow =>
      'في claude.ai افتح Settings → Connectors → Add custom connector وأدخل هذا العنوان، ثم سجّل الدخول باسم المستخدم وكلمة المرور الخاصين بك في Taskwise.';

  @override
  String get assistantsCopyAddress => 'نسخ العنوان';

  @override
  String get assistantsAddressCopied => 'نُسخ العنوان';

  @override
  String get assistantsEncrypted =>
      'حسابك مشفّر، فلا يستطيع الخادم قراءة مهامك ولا يستطيع أي مساعد ذلك.';

  @override
  String get peopleYourPassword => 'كلمة مرورك';

  @override
  String get peopleReset => 'رابط كلمة مرور جديدة';

  @override
  String peopleResetText(String name) {
    return 'هل نسي $name كلمة المرور؟ أنشئ رابطًا لاختيار كلمة جديدة.';
  }

  @override
  String get peopleResetReady => 'الرابط جاهز';

  @override
  String peopleResetReadyText(String name) {
    return 'أرسل هذا الرابط إلى $name وحده، فمن يفتحه يستطيع اختيار كلمة المرور. يعمل مرة واحدة خلال 24 ساعة.';
  }

  @override
  String get peoplePause => 'إيقاف مؤقت';

  @override
  String peoplePauseText(String name) {
    return 'لن يستطيع $name المزامنة أو تسجيل الدخول، ولن تصله تذكيرات الويب، حتى تستأنف حسابه. لن يُحذف شيء.';
  }

  @override
  String peoplePauseConfirm(String name) {
    return 'أوقف $name مؤقتًا';
  }

  @override
  String get peopleResume => 'استئناف';

  @override
  String peopleRemoveTitle(String name) {
    return 'إزالة $name؟';
  }

  @override
  String get peopleRemoveText =>
      'سيُسجَّل خروج أجهزته الآن. وتُحذف مهامه من الخادم بعد 30 يومًا، ويمكنك التراجع حتى ذلك الحين.';

  @override
  String get notifSnoozedNoDate => 'مؤجَّل';

  @override
  String get reminderAtLocation => 'عند مكان…';

  @override
  String get locArrive => 'الوصول';

  @override
  String get locLeave => 'المغادرة';

  @override
  String locChipArrive(String place) {
    return 'عند الوصول إلى $place';
  }

  @override
  String locChipLeave(String place) {
    return 'عند مغادرة $place';
  }

  @override
  String get locDroppedPin => 'دبوس على الخريطة';

  @override
  String meters(int meters) {
    return '$meters م';
  }

  @override
  String get locOnlyPhones =>
      'يذكّر على الهواتف فقط (أندرويد، أو آيفون مع اختصار)';

  @override
  String get locPickerTitle => 'تذكير بالمكان';

  @override
  String get locSearchHint => 'ابحث عن عنوان أو مكان';

  @override
  String get locSearch => 'بحث';

  @override
  String get locSearchNoResults =>
      'لم يُعثر على شيء. جرّب كلمات أخرى، أو انقر على الخريطة.';

  @override
  String get locSearchFailed =>
      'لم ينجح البحث. تحقق من الاتصال، أو انقر على الخريطة.';

  @override
  String get locTapToDrop => 'انقر على الخريطة لوضع الدبوس حيث يقع المكان.';

  @override
  String get locRadius => 'نصف القطر';

  @override
  String get locRemindWhen => 'ذكّرني عند';

  @override
  String get locOnce => 'مرة واحدة';

  @override
  String get locRang => 'رنّ';

  @override
  String get locRangHint => 'رنّ هذا التذكير. احفظه ليعمل مرة أخرى.';

  @override
  String get locHours => 'ساعات محددة';

  @override
  String locHoursFrom(String time) {
    return 'من $time';
  }

  @override
  String locHoursUntil(String time) {
    return 'إلى $time';
  }

  @override
  String locHoursUntilNextDay(String time) {
    return 'إلى $time في اليوم التالي';
  }

  @override
  String locHoursRange(String from, String until) {
    return '$from – $until';
  }

  @override
  String get locHoursHint => 'لن يذكّرك إن وصلت أو غادرت في أوقات أخرى.';

  @override
  String get locHoursSame => 'اختر وقتين مختلفين.';

  @override
  String get locSaveAsPlace => 'حفظه كمكان';

  @override
  String get locPlaceName => 'اسم المكان';

  @override
  String get locUseMyLocation => 'استخدم موقعي';

  @override
  String get locNoFix => 'تعذّر الحصول على موقعك.';

  @override
  String get locNeedPin =>
      'اختر مكانًا أولًا: ابحث، أو انقر على الخريطة، أو اختر مكانًا محفوظًا.';

  @override
  String locNotifArrived(String place) {
    return 'أنت الآن في $place';
  }

  @override
  String get locNotifArrivedNoName => 'وصلت إلى مكان هذه المهمة';

  @override
  String locNotifLeft(String place) {
    return 'غادرت $place';
  }

  @override
  String get locNotifLeftNoName => 'غادرت مكان هذه المهمة';

  @override
  String get shortcutGuideTitle => 'تذكيرات المكان على iPhone';

  @override
  String get shortcutGuideSubtitle => 'كيف تحصل عليها على هذا الـ iPhone';

  @override
  String get shortcutGuideIntro =>
      'لا يستطيع تطبيق الويب متابعة موقعك، لكن iPhone يستطيع. تُعدّ اختصارًا مرة واحدة لكل مكان، فيُخبر Taskwise عند وصولك أو مغادرتك، ثم يرسل Taskwise تذكيراتك. يستغرق ذلك نحو 5 دقائق.';

  @override
  String get shortcutOfferText =>
      'ليذكّرك Taskwise في مكان ما، يحتاج iPhone إلى اختصار تُعدّه مرة واحدة لكل مكان.\n\nيمكنك فعل ذلك لاحقًا من الإعدادات ← تذكيرات المكان.';

  @override
  String get shortcutOfferShow => 'أرني كيف';

  @override
  String get shortcutStepNotify => 'شغّل الإشعارات';

  @override
  String get shortcutNotifyFirst => 'تظهر الخطوات التالية بعد تشغيل الإشعارات.';

  @override
  String get shortcutStepPlace => 'اختر المكان';

  @override
  String get shortcutPlace => 'المكان';

  @override
  String get shortcutNoPlaces =>
      'لا توجد أماكن محفوظة بعد. أضف مكانًا من الإعدادات ← الأماكن المحفوظة، ثم عد إلى هنا.';

  @override
  String get shortcutOnlySaved =>
      'يعمل هذا مع الأماكن المحفوظة. إن اخترت نقطة على الخريطة، فاضغط على تذكيرها داخل المهمة واحفظها كمكان.';

  @override
  String get shortcutStepLink => 'انسخ رابطك';

  @override
  String get shortcutLinkPrivate =>
      'لا تشاركه مع أحد: من يملك هذا الرابط يستطيع إطلاق هذه التذكيرات على جهازك.';

  @override
  String get shortcutMakeLink => 'أنشئ رابطي';

  @override
  String get shortcutHaveLink =>
      'أنشأت رابطًا لهذا من قبل. الرابط الجديد يحل محله، ويتوقف الاختصار الذي فيه الرابط القديم.';

  @override
  String get shortcutMakeNewLink => 'أنشئ رابطًا جديدًا';

  @override
  String get shortcutStepMake => 'أنشئ الاختصار';

  @override
  String get shortcutMake1 =>
      'افتح تطبيق الاختصارات (Shortcuts) من Apple واضغط +.';

  @override
  String get shortcutMake2 =>
      'ابحث عن «إحضار محتويات عنوان URL‏» (Get Contents of URL) واضغط عليه.';

  @override
  String get shortcutMake3 => 'اضغط على كلمة «URL» فيه والصق رابطك.';

  @override
  String get shortcutMake4 =>
      'اضغط زر التشغيل لتجربته. إن طلب iPhone الإذن، فاضغط «السماح».';

  @override
  String get shortcutStepAuto => 'اجعله يعمل تلقائيًا';

  @override
  String get shortcutAutoOpenArrive =>
      'في الاختصار نفسه، اضغط «التحكم التلقائي» (Automation) واختر «وصول» (Arrive). إن كنت قد أغلقته، فاضغط «تحرير» أولًا.';

  @override
  String get shortcutAutoOpenLeave =>
      'في الاختصار نفسه، اضغط «التحكم التلقائي» (Automation) واختر «مغادرة» (Leave). إن كنت قد أغلقته، فاضغط «تحرير» أولًا.';

  @override
  String shortcutAutoPlace(String place) {
    return 'حدد موقع $place. الأفضل دائرة نصف قطرها 100 متر أو أكثر.';
  }

  @override
  String get shortcutAutoConfirm =>
      'اضغط السهم المجاور له وأوقف «التأكيد قبل التشغيل» (Confirm Before Run).';

  @override
  String get shortcutAutoLocked =>
      'اضغط زر المعلومات (حرف i داخل دائرة) ثم «الخصوصية» (Privacy)، وشغّل «السماح بالتشغيل عند القفل» (Allow Running When Locked). ثم اضغط «تم».';

  @override
  String get shortcutAutoOld =>
      'في iOS 26 أو أقدم، افعل هذا بدلًا من ذلك: في تطبيق الاختصارات اضغط «التحكم التلقائي» (Automation) ثم +. اختر «وصول» أو «مغادرة» والمكان، واختر التشغيل فورًا (Run Immediately)، واضغط «التالي»، ثم اختر الاختصار الذي أنشأته.';

  @override
  String get shortcutStepCheck => 'تأكد من أنه يعمل';

  @override
  String get shortcutCheckText =>
      'بعد تجربة الاختصار، عد إلى هنا. يجب أن ترى أنه عمل.';

  @override
  String get shortcutCheckAgain => 'تحقق مرة أخرى';

  @override
  String get shortcutNotRun => 'لم يعمل بعد';

  @override
  String shortcutLastRan(String when) {
    return 'آخر تشغيل: $when';
  }

  @override
  String get shortcutTrouble => 'إن لم يعمل';

  @override
  String get shortcutTroubleLocation =>
      'لا يعمل تلقائيًا: على iPhone افتح الإعدادات ← الخصوصية والأمن ← خدمات الموقع ← الاختصارات، واسمح بالوصول إلى موقعك.';

  @override
  String get shortcutTroubleInternet =>
      'يحتاج iPhone إلى الإنترنت في تلك اللحظة.';

  @override
  String get shortcutTroubleQuiet =>
      'عمل الاختصار ولم يصلك شيء: تأكد من وجود مهمة مفتوحة لها تذكير في هذا المكان، ومن إيقاف نمط التركيز. يذكّرك Taskwise مرة ثم يصمت 30 دقيقة.';

  @override
  String get shortcutTroubleLimits =>
      'في الحساب المشفّر لا يستطيع خادمك قراءة \"مرة واحدة\" و\"ساعات محددة\"، لذا يذكّرك هذا iPhone عند كل زيارة.';

  @override
  String get shortcutTroubleOwn =>
      'قد يعرض iPhone أيضًا إشعاره الخاص بأن الاختصار عمل. هذا طبيعي.';

  @override
  String get shortcutServerOld =>
      'يحتاج خادمك إلى Taskwise 1.7.0 أو أحدث. اطلب ذلك ممن يديره.';

  @override
  String get placesTitle => 'الأماكن المحفوظة';

  @override
  String get placesSubtitle => 'المنزل والعمل وأماكن أخرى للتذكير بالمكان';

  @override
  String get placesEmpty => 'لا توجد أماكن محفوظة بعد.';

  @override
  String get addPlace => 'إضافة مكان';

  @override
  String get editPlace => 'تعديل المكان';

  @override
  String get deletePlaceTitle => 'حذف المكان؟';

  @override
  String deletePlaceBody(String name) {
    return 'حذف \"$name\"؟ تبقى تذكيرات المكان التي تستخدمه تعمل.';
  }

  @override
  String get defaultLocationRadius => 'نصف القطر الافتراضي لتذكيرات المكان';

  @override
  String get settingsLocation => 'تذكيرات المكان';

  @override
  String get locPermissionStatus => 'الوصول إلى الموقع';

  @override
  String get locPermAlways => 'دائمًا';

  @override
  String get locPermWhenInUse => 'أثناء استخدام التطبيق';

  @override
  String get locPermDenied => 'متوقف';

  @override
  String get locPermNotDetermined => 'لم يُطلب بعد';

  @override
  String get locPermRestricted => 'مقيَّد';

  @override
  String get locPermDialogTitle => 'الموقع في الخلفية';

  @override
  String get locPermDialogBody =>
      'يذكّرك Taskwise عند وصولك إلى مكان أو مغادرته، حتى والتطبيق مغلق. لذلك يجب أن يسمح iOS بالوصول إلى الموقع \"دائمًا\".\n\nيسأل iOS مرتين: اختر أولًا \"السماح أثناء استخدام التطبيق\". لاحقًا يسأل iOS مرة أخرى؛ عندها اختر \"التغيير إلى السماح دائمًا\". إن لم يسأل، افتح الإعدادات ← Taskwise ← الموقع واختر \"دائمًا\".\n\nموقعك يبقى على هاتفك.';

  @override
  String get locPermDialogBodyAndroid =>
      'يذكّرك Taskwise عند وصولك إلى مكان أو مغادرته، حتى والتطبيق مغلق. لذلك يجب أن يسمح أندرويد بالوصول إلى الموقع \"طوال الوقت\".\n\nاختر أولًا \"أثناء استخدام التطبيق\" وأبقِ \"الموقع الدقيق\" مفعّلًا. بعدها يفتح أندرويد إعدادات الموقع لتطبيق Taskwise: اختر \"السماح طوال الوقت\" ثم ارجع.\n\nموقعك يبقى على هاتفك.';

  @override
  String get locPermAlwaysAndroid => 'طوال الوقت';

  @override
  String get locBannerNotAlwaysAndroid =>
      'تحتاج تذكيرات المواقع إلى ضبط الوصول إلى الموقع على \"السماح طوال الوقت\".';

  @override
  String get locBatteryHint =>
      'إذا تأخرت التذكيرات أو لم تصل، اضبط استهلاك البطارية لتطبيق Taskwise على \"غير مقيّد\": الإعدادات ← التطبيقات ← Taskwise ← البطارية.';

  @override
  String get locPermContinue => 'متابعة';

  @override
  String get locBannerNotAlways =>
      'تحتاج تذكيرات المكان إلى ضبط الوصول إلى الموقع على \"دائمًا\".';

  @override
  String get locBannerDenied =>
      'الوصول إلى الموقع متوقف لـ Taskwise، لذا لا تستطيع تذكيرات المكان تذكيرك.';

  @override
  String get openSettings => 'فتح الإعدادات';

  @override
  String get locDebugTitle => 'تشخيص الموقع';

  @override
  String get locDebugSubtitle => 'ما يراقبه الهاتف وما حدث';

  @override
  String locDebugEntries(int count) {
    return 'تذكيرات المكان على هذا الهاتف: $count';
  }

  @override
  String get locDebugRegions => 'المناطق المراقَبة';

  @override
  String get locDebugEvents => 'آخر الأحداث';

  @override
  String get locDebugNoEvents => 'لا توجد أحداث بعد.';

  @override
  String get locDebugPrecise => 'التتبع الدقيق يعمل الآن';

  @override
  String locDebugLastFix(int accuracy) {
    return 'آخر موقع: ±$accuracy م';
  }

  @override
  String locDebugAway(int distance) {
    return 'على بعد $distance م';
  }

  @override
  String get refresh => 'تحديث';

  @override
  String get lapisEmptyTasks => 'اكتب مهمة في الحقل أعلاه ثم اضغط Enter';

  @override
  String get lapisEmptyTasksTitle => 'لا توجد مهام بعد';

  @override
  String get shortcutNewTask => 'مهمة جديدة';

  @override
  String get shortcutSearch => 'بحث';

  @override
  String todayLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'بقيت $count مهمة اليوم',
      few: 'بقيت $count مهام اليوم',
      two: 'بقيت مهمتان اليوم',
      one: 'بقيت مهمة واحدة اليوم',
    );
    return '$_temp0';
  }

  @override
  String todayDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'أنجزت $count ',
      two: 'أنجزت اثنتين',
      one: 'أنجزت واحدة',
      zero: 'لم تُنجز أي مهمة بعد',
    );
    return '$_temp0';
  }

  @override
  String get todayAllDone => 'أنجزت كل مهام اليوم';

  @override
  String todayProgressSemantics(int done, int total) {
    return 'أنجزت $done من $total من مهام اليوم';
  }

  @override
  String progressSummary(int done, int total) {
    return '$done من $total مكتملة';
  }

  @override
  String get progressAllDone => 'أنجزت جميع مهام اليوم!';

  @override
  String get quickAddSubmitTooltip => 'إضافة المهمة (Enter)';

  @override
  String get quickAddNoDate => 'ليس تاريخًا: أبقِ الكلمات في العنوان';

  @override
  String get todayOverview => 'تركيز اليوم';

  @override
  String statOpen(int count) {
    return 'متبقية: $count';
  }

  @override
  String statOverdue(int count) {
    return 'متأخرة: $count';
  }

  @override
  String get brutalEmptyTasksTitle => 'قائمتك فارغة';

  @override
  String get shortcutsTitle => 'اختصارات لوحة المفاتيح';

  @override
  String get shortcutCloseTask => 'إغلاق المهمة';

  @override
  String get settingsDesign => 'التصميم';

  @override
  String get designClassic => 'كلاسيكي';

  @override
  String get designLapis => 'لازورد';

  @override
  String get designSlate => 'أردواز ونيلي';

  @override
  String get designBrutal => 'جريء';

  @override
  String get settingsBackup => 'النسخ الاحتياطي';

  @override
  String get backupExport => 'تصدير إلى ملف';

  @override
  String get backupExportSubtitle => 'احفظ كل مهامك في ملف JSON';

  @override
  String get backupImport => 'استيراد من ملف';

  @override
  String get backupImportSubtitle =>
      'يضيف مهام النسخة الاحتياطية، وتبقى التعديلات الأحدث على هذا الجهاز.';

  @override
  String backupSaved(String path) {
    return 'حُفظت النسخة الاحتياطية: $path';
  }

  @override
  String backupSavedIos(String name) {
    return 'حُفظت النسخة الاحتياطية. افتح تطبيق الملفات ← على iPhone ← Taskwise ← $name';
  }

  @override
  String fileSaved(String name) {
    return 'تم حفظ $name';
  }

  @override
  String fileDownloaded(String name) {
    return 'تم تنزيل $name';
  }

  @override
  String backupImported(int changed, int kept, int skipped) {
    return 'اكتمل الاستيراد: $changed أُضيفت أو حُدّثت، $kept أحدث هنا، $skipped تُخطّيت';
  }

  @override
  String get backupNotABackup => 'هذا الملف ليس نسخة احتياطية من Taskwise.';

  @override
  String get backupTooNew =>
      'هذه النسخة من إصدار أحدث من Taskwise. حدّث Taskwise أولًا.';

  @override
  String get importTitle => 'استيراد من تطبيق آخر';

  @override
  String get importSubtitle => 'Todoist أو Google Tasks أو ملف تقويم';

  @override
  String get importIntro =>
      'انقل مهامك من تطبيق آخر. ترى ما في الملف قبل إضافة أي شيء، واستيراد الملف نفسه مرتين لا يكرر مهامه.';

  @override
  String get importHowTodoist =>
      'في موقع todoist.com افتح مشروعًا، ثم افتح قائمته (⋯) واختر Export as CSV. كرر ذلك لكل مشروع. يمكنك اختيار عدة ملفات معًا. تصلح أيضًا النسخة الاحتياطية من Todoist بعد فك ضغطها.\n\nتصبح المشاريع فئات، وتصبح التصنيفات (labels) والأقسام وسومًا.';

  @override
  String get importHowGoogle =>
      'افتح takeout.google.com واختر Tasks فقط ثم أنشئ عملية التصدير. فك ضغط الملف الذي يصلك واختر Tasks.json.\n\nتصبح القوائم فئات. يحفظ Google يوم الاستحقاق فقط، دون الوقت.';

  @override
  String get importCalendarFile => 'ملف تقويم (ICS)';

  @override
  String get importHowCalendar =>
      'يمكن لتقويم Google وتقويم Apple وOutlook وغيرها حفظ التقويم في ملف ICS. إذا حصلت على ملف ZIP ففك ضغطه أولًا.\n\nتصبح المهام والأحداث القادمة مهامًا، مع تكرارها وتذكيراتها.';

  @override
  String get importChoose => 'اختيار ملفات';

  @override
  String get importChooseOther => 'اختيار ملفات أخرى';

  @override
  String importRefused(String name) {
    return 'الملف $name ليس من Todoist أو Google Tasks أو تقويم.';
  }

  @override
  String importFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مهمة',
      few: '$count مهام',
      two: 'مهمتان',
      one: 'مهمة واحدة',
      zero: 'لا توجد مهام لإضافتها',
    );
    return '$_temp0';
  }

  @override
  String importUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تعذرت قراءة $count موعدًا أو تكرارًا. تجدها في ملاحظات المهام.',
      few: 'تعذرت قراءة $count مواعيد أو تكرارات. تجدها في ملاحظات المهام.',
      two: 'تعذرت قراءة موعدين أو تكرارين. تجدهما في ملاحظات المهام.',
      one: 'تعذرت قراءة موعد أو تكرار واحد. تجده في ملاحظات المهمة.',
    );
    return '$_temp0';
  }

  @override
  String importLeftOut(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'لن يُضاف $count حدثًا لأنها انتهت أو أُلغيت أو نُقلت.',
      few: 'لن تُضاف $count أحداث لأنها انتهت أو أُلغيت أو نُقلت.',
      two: 'لن يُضاف حدثان لأنهما انتهيا أو أُلغيا أو نُقلا.',
      one: 'لن يُضاف حدث واحد لأنه انتهى أو أُلغي أو نُقل.',
    );
    return '$_temp0';
  }

  @override
  String importWithDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'إضافة $count مهمة منجزة أيضًا',
      few: 'إضافة $count مهام منجزة أيضًا',
      two: 'إضافة مهمتين منجزتين أيضًا',
      one: 'إضافة مهمة منجزة واحدة أيضًا',
    );
    return '$_temp0';
  }

  @override
  String importAdd(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'إضافة $count مهمة',
      few: 'إضافة $count مهام',
      two: 'إضافة مهمتين',
      one: 'إضافة مهمة واحدة',
    );
    return '$_temp0';
  }

  @override
  String importMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'و$count مهمة أخرى',
      few: 'و$count مهام أخرى',
      two: 'ومهمتان أخريان',
      one: 'ومهمة أخرى',
    );
    return '$_temp0';
  }

  @override
  String importSubtasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مهمة فرعية',
      few: '$count مهام فرعية',
      two: 'مهمتان فرعيتان',
      one: 'مهمة فرعية واحدة',
    );
    return '$_temp0';
  }

  @override
  String importAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'أُضيفت $count مهمة.',
      few: 'أُضيفت $count مهام.',
      two: 'أُضيفت مهمتان.',
      one: 'أُضيفت مهمة واحدة.',
      zero: 'لا جديد لإضافته.',
    );
    return '$_temp0';
  }

  @override
  String importKept(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count موجودة من قبل.',
      two: 'اثنتان موجودتان من قبل.',
      one: 'واحدة موجودة من قبل.',
    );
    return '$_temp0';
  }

  @override
  String get actionFailed =>
      'حدث خطأ. التفاصيل في الإعدادات ← حول ← عرض السجلات.';

  @override
  String get settingsAbout => 'حول';

  @override
  String aboutVersion(String version) {
    return 'Taskwise $version';
  }

  @override
  String get aboutWebApp => 'تطبيق الويب';

  @override
  String get aboutSharedComputer =>
      'على جهاز مشترك، سجّل الخروج عند الانتهاء مع تحديد «احذف مهامي من هذا المتصفح أيضًا».';

  @override
  String get aboutViewLogs => 'عرض السجلات';

  @override
  String get aboutViewLogsSubtitle =>
      'للبحث عن المشكلات. لا تحتوي السجلات على مهامك أبدًا.';

  @override
  String get logsTitle => 'السجلات';

  @override
  String get logsEmpty => 'لا شيء في السجل بعد.';

  @override
  String get logsCopy => 'نسخ الكل';

  @override
  String get logsCopied => 'نُسخت السجلات';

  @override
  String get logsSave => 'حفظ في ملف';

  @override
  String get logsClear => 'مسح';

  @override
  String get logsFilterAll => 'الكل';

  @override
  String get logsFilterProblems => 'المشكلات فقط';

  @override
  String sharedTaskAdded(String title) {
    return 'تمت إضافة «$title»';
  }

  @override
  String updateAvailable(String version) {
    return 'يتوفر Taskwise $version';
  }

  @override
  String get updateLater => 'لاحقًا';

  @override
  String get updateSee => 'ما الجديد';

  @override
  String updateTitle(String version) {
    return 'Taskwise $version';
  }

  @override
  String updateCurrent(String version) {
    return 'لديك الإصدار $version.';
  }

  @override
  String get updateNow => 'حدّث الآن';

  @override
  String get updateNowRestart => 'حدّث وأعد التشغيل';

  @override
  String updateDownloading(int percent) {
    return 'جارٍ التنزيل… $percent٪';
  }

  @override
  String get updateDownloadingNoSize => 'جارٍ التنزيل…';

  @override
  String get updateInstalling => 'جارٍ التثبيت…';

  @override
  String get updateOpenPage => 'افتح صفحة التنزيل';

  @override
  String get updateIosHint =>
      'لا يمكن لتطبيقات iPhone تحديث نفسها. نزّل ملف ‎.ipa الجديد وثبّته باستخدام iloader (أو SideStore) كالمعتاد. مهامك تبقى كما هي.';

  @override
  String get updateManualHint =>
      'لا تستطيع هذه النسخة من Taskwise تحديث نفسها. نزّل الإصدار الجديد من صفحة الإصدار.';

  @override
  String get updateAndroidHint =>
      'سيطلب منك Android تأكيد التحديث. مهامك تبقى كما هي.';

  @override
  String get updateDesktopHint =>
      'ينزّل Taskwise التحديث ويتحقق من أنه صادر فعلًا عن إصدارات Taskwise، ثم يعيد التشغيل. مهامك تبقى كما هي.';

  @override
  String get updateCheck => 'التحقق من التحديثات';

  @override
  String get updateChecking => 'جارٍ التحقق…';

  @override
  String get updateUpToDate => 'Taskwise محدَّث';

  @override
  String get updateAuto => 'التحقق من التحديثات تلقائيًا';

  @override
  String get updateAutoSubtitle => 'مرة في اليوم تقريبًا، من GitHub';

  @override
  String get updateErrorCheck =>
      'تعذّر التحقق من التحديثات. هل أنت متصل بالإنترنت؟';

  @override
  String get updateErrorDownload => 'فشل التنزيل. حاول لاحقًا.';

  @override
  String get updateErrorVerification =>
      'لم يجتز التنزيل فحص الأمان، فلم يُثبَّت شيء.';

  @override
  String get updateErrorInstall => 'تعذّر تثبيت التحديث.';

  @override
  String get updateErrorPermission =>
      'اسمح لـ Taskwise بتثبيت التطبيقات (\"السماح من هذا المصدر\")، ثم اضغط تحديث مرة أخرى.';

  @override
  String get updateTryAgain => 'حاول مرة أخرى';

  @override
  String get storageTemporaryWarning =>
      'هذا المتصفح لا يحفظ مهامك. سجّل الدخول لمزامنتها، أو اخرج من التصفح الخاص.';

  @override
  String get startErrorTitle => 'تعذّر تشغيل Taskwise في هذا المتصفح';

  @override
  String get startErrorMessage =>
      'أعد تحميل الصفحة. إن تكرّر ذلك، جرّب متصفحًا آخر.';

  @override
  String get startErrorReload => 'أعد التحميل';

  @override
  String get homeScreenGuideTitle => 'أضف Taskwise إلى الشاشة الرئيسية';

  @override
  String get homeScreenGuideWhy =>
      'على iPhone يعمل Taskwise أفضل من الشاشة الرئيسية: يُفتح كتطبيق ويحتفظ بمهامك ويستطيع تذكيرك. أما علامة تبويب Safari فتحتفظ بنسخة منفصلة من مهامك قد يمسحها Safari.';

  @override
  String get homeScreenGuideStep1 =>
      'اضغط زر المشاركة. إن لم تجده، فاضغط «المزيد» (النقاط الثلاث) أولًا.';

  @override
  String get homeScreenGuideStep2 => 'اختر «إضافة إلى الشاشة الرئيسية».';

  @override
  String get homeScreenGuideStep3 =>
      'افتح Taskwise من الشاشة الرئيسية وسجّل الدخول هناك.';

  @override
  String get homeScreenInviteCopy => 'انسخ دعوتك، فستحتاجها في النهاية.';

  @override
  String get homeScreenInviteCopyButton => 'انسخ دعوتي';

  @override
  String get homeScreenInvitePaste =>
      'افتح Taskwise من الشاشة الرئيسية. اضغط «اتصال» ثم «لدي رابط» والصق دعوتك.';

  @override
  String get homeScreenLinkCopy =>
      'انسخ رابطك، فستحتاجه في النهاية خلال 10 دقائق.';

  @override
  String get homeScreenLinkPaste =>
      'افتح Taskwise من الشاشة الرئيسية. اضغط «اتصال» ثم «لدي رابط» والصقه.';

  @override
  String get homeScreenGuideContinue => 'المتابعة في المتصفح على أي حال';

  @override
  String get newVersionReady => 'إصدار جديد من Taskwise جاهز.';

  @override
  String get newVersionReload => 'أعد التحميل';

  @override
  String listsNewEpisode(String title) {
    return 'حلقة جديدة: $title';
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
  String get navLists => 'القوائم';

  @override
  String get listsEmpty =>
      'لا شيء هنا بعد. أضف أنمي أو مسلسلًا أو فيلمًا أو قائمة للمشاهدة لاحقًا.';

  @override
  String get listsAdd => 'قائمة جديدة';

  @override
  String get listsEdit => 'تعديل القائمة';

  @override
  String get listsName => 'الاسم';

  @override
  String get listTypeSeries => 'مسلسلات';

  @override
  String get listTypeAnime => 'أنمي';

  @override
  String get listTypeFilms => 'أفلام';

  @override
  String get listTypeWatchLater => 'للمشاهدة لاحقًا';

  @override
  String listsItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count عنصر',
      many: '$count عنصرًا',
      few: '$count عناصر',
      two: 'عنصران',
      one: 'عنصر واحد',
      zero: 'فارغة',
    );
    return '$_temp0';
  }

  @override
  String get listsSearchHint => 'ابحث في كل القوائم';

  @override
  String get listsNoResults => 'لا نتائج';

  @override
  String get listsPick => 'اختر لي';

  @override
  String get listsPickNothing => 'لا شيء للاختيار. أضف أشياء لم تبدأها بعد.';

  @override
  String get listsPickAnother => 'غيره';

  @override
  String get listsOpen => 'افتح';

  @override
  String get listsDelete => 'حذف القائمة';

  @override
  String listsDeleteConfirm(String name) {
    return 'حذف «$name» وكل ما فيها؟';
  }

  @override
  String get listsDeleted => 'حُذفت القائمة';

  @override
  String get listsItemDeleted => 'أُزيل من القائمة';

  @override
  String get listsAddItemHint => 'أضف إلى هذه القائمة';

  @override
  String get listsListEmpty => 'لا شيء هنا بعد.';

  @override
  String get listsStatusAll => 'الكل';

  @override
  String get listsStatusPlanned => 'سأشاهده';

  @override
  String get listsStatusWatching => 'أشاهده';

  @override
  String get listsStatusCompleted => 'أنهيته';

  @override
  String get listsStatusOnHold => 'متوقف مؤقتًا';

  @override
  String get listsStatusDropped => 'تركته';

  @override
  String get listsStatus => 'الحالة';

  @override
  String get listsSort => 'الترتيب';

  @override
  String get listsSortManual => 'ترتيبي';

  @override
  String get listsSortTitle => 'العنوان';

  @override
  String get listsSortRating => 'التقييم';

  @override
  String get listsSortRecent => 'آخر تعديل';

  @override
  String listsProgress(int season, int episode) {
    return 'م$season · ح$episode';
  }

  @override
  String get listsNextSeason => 'الموسم التالي';

  @override
  String get listsRating => 'التقييم';

  @override
  String listsRatingStars(String stars) {
    return '$stars من 5 نجوم';
  }

  @override
  String get listsFavourite => 'مفضّل';

  @override
  String get listsWhereToWatch => 'أين أشاهده';

  @override
  String get listsRecommendedBy => 'رشّحه';

  @override
  String get listsRewatches => 'مرات إعادة المشاهدة';

  @override
  String get listsWatchedOn => 'تاريخ المشاهدة';

  @override
  String get listsLength => 'المدة بالدقائق';

  @override
  String get listsCollection => 'السلسلة';

  @override
  String get listsPart => 'الجزء';

  @override
  String get listsNotes => 'ملاحظات';

  @override
  String get listsSeasons => 'عدد المواسم';

  @override
  String listsSeason(int number) {
    return 'الموسم $number';
  }

  @override
  String listsEpisode(int number) {
    return 'الحلقة $number';
  }

  @override
  String get listsAddSeason => 'أضف موسمًا';

  @override
  String get listsEpisodeCount => 'عدد الحلقات';

  @override
  String get listsContinuing => 'مسلسل مستمر';

  @override
  String get listsContinuingHelp => 'تصدر حلقات جديدة بموعد ثابت';

  @override
  String get listsNextEpisode => 'الحلقة الجديدة التالية';

  @override
  String get listsRemindMe => 'ذكّرني';

  @override
  String get listsStartWatching => 'ابدأ المشاهدة';

  @override
  String get listsShowTab => 'إظهار تبويب القوائم';

  @override
  String get listsShowTabHelp => 'المسلسلات والأنمي والأفلام وقوائم أخرى';

  @override
  String get listsMoreDetails => 'تفاصيل أخرى';

  @override
  String get listsDecrease => 'أقل';

  @override
  String get listsIncrease => 'أكثر';

  @override
  String get listsClearDate => 'مسح التاريخ';

  @override
  String get lessonsTitle => 'الفصول الدراسية';

  @override
  String get lessonsCardType => 'المحاضرات والحضور والدرجات';

  @override
  String lessonsSemesterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count فصل',
      many: '$count فصلًا',
      few: '$count فصول',
      two: 'فصلان',
      one: 'فصل واحد',
      zero: 'لا فصول',
    );
    return '$_temp0';
  }

  @override
  String get lessonsEmpty => 'لا فصول بعد. أضف الفصل الذي تدرسه الآن.';

  @override
  String get lessonsAddSemester => 'فصل جديد';

  @override
  String get lessonsEditSemester => 'تعديل الفصل';

  @override
  String get lessonsDeleteSemester => 'حذف الفصل';

  @override
  String get lessonsSemesterDeleted => 'حُذف الفصل';

  @override
  String get lessonsToday => 'اليوم';

  @override
  String get lessonsUpcomingExams => 'الامتحانات القادمة';

  @override
  String get lessonsSemesters => 'الفصول';

  @override
  String get lessonsAverage => 'المعدل';

  @override
  String get lessonsAverageAll => 'معدل كل الفصول';

  @override
  String get lessonsCredits => 'الوحدات';

  @override
  String lessonsCreditsOf(String done, String total) {
    return '$done / $total';
  }

  @override
  String get lessonsDefaults => 'إعدادات الفصول الافتراضية';

  @override
  String get lessonsName => 'الاسم';

  @override
  String get lessonsStarts => 'يبدأ';

  @override
  String get lessonsEnds => 'ينتهي';

  @override
  String get lessonsTotalCredits => 'مجموع الوحدات';

  @override
  String get lessonsGrading => 'نظام الدرجات';

  @override
  String get lessonsSystemCustom => 'مخصص';

  @override
  String get lessonsSystemBologna => 'بولونيا';

  @override
  String get lessonsSystemSemester => 'فصلي (معدل بالوحدات)';

  @override
  String get lessonsPassMark => 'درجة النجاح (%)';

  @override
  String get lessonsBands => 'التقديرات';

  @override
  String get lessonsBandLabel => 'التقدير';

  @override
  String get lessonsBandFrom => 'من (%)';

  @override
  String get lessonsAddBand => 'إضافة تقدير';

  @override
  String get lessonsRemoveBand => 'إزالة هذا التقدير';

  @override
  String get lessonsResetBands => 'إعادة إلى الافتراضي';

  @override
  String get lessonsBandExcellent => 'امتياز';

  @override
  String get lessonsBandVeryGood => 'جيد جدًا';

  @override
  String get lessonsBandGood => 'جيد';

  @override
  String get lessonsBandFair => 'متوسط';

  @override
  String get lessonsBandPass => 'مقبول';

  @override
  String get lessonsBandFail => 'راسب';

  @override
  String get lessonsAddSubject => 'مادة جديدة';

  @override
  String get lessonsEditSubject => 'تعديل المادة';

  @override
  String get lessonsDeleteSubject => 'حذف المادة';

  @override
  String get lessonsSubjectDeleted => 'حُذفت المادة';

  @override
  String get lessonsNoSubjects => 'لا مواد بعد.';

  @override
  String get lessonsAbsenceLimit => 'حد الغياب (%)';

  @override
  String lessonsAbsent(String absent, String total, String percent) {
    return 'غياب $absent من $total · $percent%';
  }

  @override
  String get lessonsNoClasses => 'لا محاضرات بعد';

  @override
  String get lessonsAbsenceWarn => 'قريب من حد الغياب';

  @override
  String get lessonsAbsenceOver => 'تجاوزت حد الغياب';

  @override
  String lessonsGradeSoFar(String percent) {
    return 'حتى الآن $percent%';
  }

  @override
  String lessonsGradeWithBand(String percent, String band) {
    return 'حتى الآن $percent% · $band';
  }

  @override
  String get lessonsPassing => 'ناجح';

  @override
  String get lessonsFailing => 'دون درجة النجاح';

  @override
  String get lessonsAttendance => 'الحضور';

  @override
  String get lessonsShowAllClasses => 'عرض كل المحاضرات';

  @override
  String get lessonsOtherMarks => 'علامات أخرى';

  @override
  String get lessonsOtherMarksHelp => 'تغيّر وقت محاضراتها، فلا تُحتسب.';

  @override
  String get lessonsClassTimes => 'أوقات المحاضرات';

  @override
  String get lessonsAddClassTime => 'إضافة وقت محاضرة';

  @override
  String get lessonsEditClassTime => 'وقت المحاضرة';

  @override
  String get lessonsRemoveClassTime => 'إزالة وقت المحاضرة';

  @override
  String get lessonsDay => 'اليوم';

  @override
  String get lessonsRoom => 'القاعة';

  @override
  String lessonsClassTime(String day, String start, String end) {
    return '$day، $start–$end';
  }

  @override
  String get lessonsReminder => 'التذكير';

  @override
  String get lessonsNoReminder => 'بلا تذكير';

  @override
  String get lessonsRemindAtStart => 'عند البدء';

  @override
  String lessonsRemindMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'قبل $count دقيقة',
      many: 'قبل $count دقيقة',
      few: 'قبل $count دقائق',
      two: 'قبل دقيقتين',
      one: 'قبل دقيقة',
    );
    return '$_temp0';
  }

  @override
  String get lessonsRemindHour => 'قبل ساعة';

  @override
  String get lessonsRemindDay => 'قبل يوم';

  @override
  String get lessonsNotes => 'ملاحظات';

  @override
  String get lessonsGrades => 'الدرجات';

  @override
  String get lessonsAddGradeItem => 'إضافة درجة';

  @override
  String get lessonsEditGradeItem => 'الدرجة';

  @override
  String get lessonsDeleteGradeItem => 'حذف الدرجة';

  @override
  String get lessonsKindQuiz => 'اختبار قصير';

  @override
  String get lessonsKindMidterm => 'امتحان نصف الفصل';

  @override
  String get lessonsKindFinal => 'الامتحان النهائي';

  @override
  String get lessonsKindAssignment => 'واجب';

  @override
  String get lessonsKindOther => 'أخرى';

  @override
  String get lessonsScore => 'الدرجة';

  @override
  String get lessonsFullMark => 'الدرجة الكاملة';

  @override
  String lessonsScoreOf(String score, String full) {
    return '$score / $full';
  }

  @override
  String get lessonsExamDate => 'موعد الامتحان';

  @override
  String get lessonsAllDay => 'طوال اليوم';

  @override
  String get lessonsNeeded => 'كم أحتاج؟';

  @override
  String get lessonsNeededTarget => 'للوصول إلى';

  @override
  String lessonsNeededPass(String percent) {
    return 'النجاح ($percent%)';
  }

  @override
  String lessonsNeededPoints(String points, String remaining, String percent) {
    return 'تحتاج $points من أصل $remaining درجة متبقية ($percent%).';
  }

  @override
  String get lessonsNeededThere => 'وصلت إليها بالفعل.';

  @override
  String get lessonsNeededOut => 'لا يمكن الوصول إليها بالدرجات المتبقية.';

  @override
  String get lessonsNeededNone => 'أضف درجات بدرجاتها الكاملة أولًا.';

  @override
  String get lessonsMarkAttended => 'حاضر';

  @override
  String get lessonsMarkAbsent => 'غائب';

  @override
  String get lessonsMarkCancelled => 'ملغاة';

  @override
  String get lessonsDefaultsSystem => 'الفصول الجديدة تستخدم';

  @override
  String get lessonsDefaultsAbsence => 'حد الغياب للمواد الجديدة (%)';

  @override
  String get lessonsDefaultsReminder => 'تذكير المحاضرات للمواد الجديدة';

  @override
  String get lessonsDefaultsHelp =>
      'تبدأ الفصول والمواد الجديدة بهذه القيم. ما أنشأته سابقًا يحتفظ بقيمه.';

  @override
  String get lessonsInvalidDates => 'يجب أن ينتهي الفصل بعد أن يبدأ.';

  @override
  String get listsSeasonOptions => 'خيارات الموسم';

  @override
  String get listsDeleteSeason => 'حذف الموسم';

  @override
  String get listsSeasonDeleted => 'حُذف الموسم';

  @override
  String get lessonsSubjectsHeader => 'المواد';

  @override
  String get lessonsCreditsShort => 'وحدات';

  @override
  String get lessonsKind => 'النوع';

  @override
  String get lessonsClearDate => 'مسح التاريخ';

  @override
  String get lessonsClearMark => 'مسح هذه العلامة';

  @override
  String get lessonsGradeItemDeleted => 'حُذف بند الدرجة';

  @override
  String get calendarFilterTooltip => 'ما يظهر في التقويم';

  @override
  String get calendarFilterAll => 'كل شيء';

  @override
  String get calendarFilterTasks => 'المهام فقط';

  @override
  String get todayClass => 'محاضرة';

  @override
  String get todayEpisode => 'حلقة جديدة';

  @override
  String get todayExam => 'امتحان';

  @override
  String get settingsShowLessonsInTasks =>
      'الحلقات الجديدة والامتحانات في «اليوم»';

  @override
  String get settingsShowLessonsInTasksHelp =>
      'الحلقات الجديدة والامتحانات في أعلى «اليوم». لا تصبح مهامًا أبدًا.';

  @override
  String get photoRemove => 'احذف الصورة';

  @override
  String get photoLabel => 'الصورة';

  @override
  String get photoFull => 'مساحة صورك ممتلئة. احذف بعض الصور لتضيف غيرها.';

  @override
  String get photoTooLarge => 'هذه الصورة كبيرة جدًا.';

  @override
  String get photoMissing => 'الصورة لم تصل بعد.';

  @override
  String get photoLocked =>
      'هذه الصورة مقفلة. افتح التشفير على هذا الجهاز لتراها.';

  @override
  String get listsNewAnime => 'أنمي جديد';

  @override
  String get listsNewSeries => 'مسلسل جديد';

  @override
  String get listsNewFilm => 'فيلم جديد';

  @override
  String get listsNewWatchLater => 'قائمة جديدة للمشاهدة لاحقًا';

  @override
  String get listsFilterAll => 'الكل';

  @override
  String get listsAddAny => 'إضافة';

  @override
  String get listsStartWatchingAs => 'ابدأ مشاهدته كـ';

  @override
  String get listsKind => 'ما هو؟';

  @override
  String get listsEpisodes => 'الحلقات';

  @override
  String get listsNoSeasons => 'أضف موسمًا لتعلّم حلقاته وتقيّمها.';

  @override
  String get listsSetEpisodeCount => 'غيّر عدد الحلقات';

  @override
  String get listsPreviousSeason => 'الموسم السابق';

  @override
  String listsSeasonAverage(String stars) {
    return 'الموسم $stars';
  }

  @override
  String listsShowAverage(String stars) {
    return 'العمل كله $stars';
  }

  @override
  String listsEpisodeCountOf(int season) {
    return 'عدد حلقات الموسم $season';
  }

  @override
  String listsEpisodeWatched(int number) {
    return 'شوهدت الحلقة $number';
  }

  @override
  String get listsSeasonWatched => 'شوهد الموسم';

  @override
  String get listsMarkSeasonWatched => 'علّم الموسم كمشاهَد';

  @override
  String get groupClasses => 'محاضرات هذا الأسبوع';

  @override
  String get lessonsOpenSubject => 'افتح المادة';

  @override
  String get listsEpisodesPerSeason => 'الحلقات في كل موسم';

  @override
  String get listsPartsCount => 'عدد الأجزاء';

  @override
  String get listsParts => 'الأجزاء';

  @override
  String listsSeasonsChip(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count موسم',
      many: '$count موسمًا',
      few: '$count مواسم',
      two: 'موسمان',
      one: 'موسم واحد',
    );
    return '$_temp0';
  }

  @override
  String listsEpisodesChip(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count حلقة',
      many: '$count حلقة',
      few: '$count حلقات',
      two: 'حلقتان',
      one: 'حلقة واحدة',
    );
    return '$_temp0';
  }

  @override
  String listsPartsChip(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count جزء',
      many: '$count جزءًا',
      few: '$count أجزاء',
      two: 'جزآن',
      one: 'جزء واحد',
    );
    return '$_temp0';
  }

  @override
  String listsPartNumber(int number) {
    return 'الجزء $number';
  }

  @override
  String listsPartWatched(int number) {
    return 'شوهد الجزء $number';
  }

  @override
  String get listsMarkAllWatched => 'علّم الكل كمشاهَد';

  @override
  String get listsAllWatched => 'شوهدت كلها';

  @override
  String get listsSeasonsRemoved => 'حُذفت المواسم';
}
