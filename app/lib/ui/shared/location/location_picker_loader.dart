import 'package:flutter/widgets.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'location_picker_page.dart' deferred as picker;
import 'location_picker_types.dart';

// The map picker, loaded when it's first opened: the web app downloads the
// map (flutter_map) only then (M22). The apps have it at once.

var _loaded = false;

/// Loads the picker (once). Tests call it before their fake clock starts:
/// inside it, a load never completes.
Future<void> preloadLocationPicker() async {
  if (_loaded) return;
  await picker.loadLibrary();
  _loaded = true;
}

/// Opens the picker for a location reminder (see `pickReminderLocation`).
Future<PickedLocation?> openReminderLocationPicker(
  BuildContext context, {
  Reminder? initial,
  LocationPickerLook look = const LocationPickerLook(),
}) async {
  if (!_loaded) {
    await preloadLocationPicker();
    if (!context.mounted) return null;
  }
  return picker.pickReminderLocation(context, initial: initial, look: look);
}

/// Opens the picker to add or edit a saved place (see `pickPlace`).
Future<PickedLocation?> openPlacePicker(
  BuildContext context, {
  Place? place,
  LocationPickerLook look = const LocationPickerLook(),
}) async {
  if (!_loaded) {
    await preloadLocationPicker();
    if (!context.mounted) return null;
  }
  return picker.pickPlace(context, place: place, look: look);
}
