import 'package:flutter/material.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../data/app_settings.dart';
import '../../../l10n/app_localizations.dart';
import '../tasks/labels.dart';

// What the map picker (location_picker_page.dart) shares with the screens
// that open it. Those import the picker itself deferred, so the web app
// downloads the map only when it's opened.

/// What the picker returns.
final class PickedLocation {
  const PickedLocation({
    required this.latitude,
    required this.longitude,
    required this.radiusMeters,
    this.placeId,
    this.label,
    this.trigger = LocationTrigger.arrive,
    this.newPlaceName,
    this.once = false,
    this.fromMinutes,
    this.untilMinutes,
  });

  /// A saved place, when one was picked as it is.
  final String? placeId;
  final double latitude;
  final double longitude;

  /// The search result's name for a spot (not a saved place).
  final String? label;
  final int radiusMeters;
  final LocationTrigger trigger;

  /// The place's name: in place mode, or when "Save as a place" was on (the
  /// caller then saves the place first).
  final String? newPlaceName;

  /// Rings only once, and only at these hours ([Reminder.fromMinutes]).
  final bool once;
  final int? fromMinutes;
  final int? untilMinutes;
}

/// What a design changes in the location picker. The default is the plain
/// Material look (Classic, Lapis, Slate & Indigo); Brutal has its own
/// (`designs/brutal/location/brutal_picker_look.dart`).
class LocationPickerLook {
  const LocationPickerLook();

  /// The button that runs the address search.
  Widget searchButton(
    BuildContext context, {
    required String tooltip,
    required VoidCallback onPressed,
  }) => IconButton.filledTonal(
    tooltip: tooltip,
    icon: const Icon(Icons.arrow_forward),
    onPressed: onPressed,
  );

  /// Drawn over the map (it lets taps through), e.g. rules along its edges.
  Widget? mapFrame(BuildContext context) => null;

  /// Extra room at the end of the cards over the map (for a shadow drawn
  /// beside them).
  double get cardEndInset => 0;

  /// The search results card's elevation (null: the theme's).
  double? get resultsElevation => 4;
}

/// Name of the place a location reminder points to: the saved place's
/// name, the reminder's label, or "dropped pin".
String locationName(
  AppLocalizations l10n,
  Reminder reminder,
  List<Place> places,
) {
  if (reminder.placeId case final id?) {
    for (final p in places) {
      if (p.id == id) return p.name;
    }
  }
  return reminder.label ?? l10n.locDroppedPin;
}

/// "Arrive at Home · 30 m".
String locationReminderLabel(
  AppLocalizations l10n,
  Reminder reminder,
  List<Place> places,
) {
  final name = locationName(l10n, reminder, places);
  final what = reminder.trigger == LocationTrigger.leave
      ? l10n.locChipLeave(name)
      : l10n.locChipArrive(name);
  return '$what · ${l10n.meters(reminder.radiusMeters ?? Place.defaultRadiusMeters)}';
}

/// "Only once · 9:00 AM – 5:00 PM", or null for a reminder that rings at
/// every visit and any hour.
String? locationReminderLimits(
  AppLocalizations l10n,
  Reminder reminder,
  TimeFormat timeFormat,
) {
  final limits = [
    if (hasRung(reminder)) l10n.locRang else if (reminder.once) l10n.locOnce,
    if ((reminder.fromMinutes, reminder.untilMinutes) case (
      final from?,
      final until?,
    ))
      l10n.locHoursRange(
        l10n.clockTime(from, timeFormat),
        l10n.clockTime(until, timeFormat),
      ),
  ];
  return limits.isEmpty ? null : limits.join(' · ');
}
