import 'package:flutter/foundation.dart';

/// Whether Taskwise's window is hidden in the tray (Windows and Linux; set by
/// `DesktopShell`). On Windows, Flutter's lifecycle doesn't report it.
final windowHidden = ValueNotifier<bool>(false);
