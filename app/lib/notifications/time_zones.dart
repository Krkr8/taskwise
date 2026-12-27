import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

tz.Location? _location(String name) {
  if (!tz.timeZoneDatabase.isInitialized) tzdata.initializeTimeZones();
  try {
    return tz.getLocation(name);
  } on tz.LocationNotFoundException {
    return null;
  }
}

/// What this device's clock shows when clocks in [zone] (an IANA name) show
/// [wallClock]; null for an unknown zone.
DateTime? fromTimeZone(DateTime wallClock, String zone) {
  final location = zone == 'UTC' ? tz.UTC : _location(zone);
  if (location == null) return null;
  final there = tz.TZDateTime(
    location,
    wallClock.year,
    wallClock.month,
    wallClock.day,
    wallClock.hour,
    wallClock.minute,
  );
  return DateTime.fromMillisecondsSinceEpoch(there.millisecondsSinceEpoch);
}

/// Whether two IANA time zones show the same wall-clock time at every hour
/// boundary from [from] to [from] + [horizon] (a push plan's span): then a
/// plan built in one is right for the other, e.g. `Asia/Riyadh` and
/// `Asia/Baghdad`, or `Asia/Kolkata` and its old name `Asia/Calcutta`. An
/// unknown name is never the same as another.
bool sameTimeZones(
  String a,
  String b, {
  required DateTime from,
  Duration horizon = const Duration(days: 60),
}) {
  if (a == b) return true;
  final first = _location(a);
  final second = _location(b);
  if (first == null || second == null) return false;
  const hour = 3600 * 1000;
  final start = from.millisecondsSinceEpoch ~/ hour * hour;
  final end = start + horizon.inMilliseconds;
  for (var t = start; t <= end; t += hour) {
    if (first.timeZone(t).offset != second.timeZone(t).offset) return false;
  }
  return true;
}
