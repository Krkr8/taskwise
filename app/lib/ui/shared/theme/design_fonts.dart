import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/app_settings.dart';
import '../../../logging/app_log.dart';
import '../../designs/design.dart';

/// Every design's own fonts (assets/fonts/, SIL Open Font License; cut down
/// by tool/subset_fonts.sh), loaded the first time the design shows (M22).
///
/// They used to be listed under `fonts:` in pubspec.yaml, and the web app
/// then waited for all 13 files of all four designs before its first frame.
/// Now it downloads only the chosen design's. The apps read theirs from
/// the bundle, which takes a few milliseconds.
class DesignFonts {
  DesignFonts({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;

  /// The font files of each family.
  static const files = <String, List<String>>{
    'NotoSans': ['Regular', 'Medium', 'Bold'],
    'NotoSansArabic': ['Regular', 'Medium', 'Bold'],
    'IBMPlexSansArabic': ['Regular', 'Medium', 'SemiBold', 'Bold'],
    'SpaceGrotesk': ['Regular', 'Medium', 'Bold'],
    'Alexandria': ['Regular', 'Medium', 'Bold'],
  };

  /// The families each design's themes name.
  static const families = <AppDesign, List<String>>{
    AppDesign.classic: ['NotoSans', 'NotoSansArabic'],
    AppDesign.slate: ['NotoSans', 'NotoSansArabic'],
    AppDesign.lapis: ['IBMPlexSansArabic'],
    AppDesign.brutal: ['SpaceGrotesk', 'Alexandria'],
  };

  final _loading = <String, Future<void>>{};
  final _loaded = <String>{};

  /// Whether every font of [design] is in.
  bool isLoaded(AppDesign design) => families[design]!.every(_loaded.contains);

  /// Loads [design]'s fonts (once). A font file that fails to load is
  /// logged and left out: its text shows in another weight of the family,
  /// or in the platform's font.
  Future<void> load(AppDesign design) => Future.wait([
    for (final family in families[design]!)
      _loading.putIfAbsent(family, () => _loadFamily(family)),
  ]);

  Future<void> _loadFamily(String family) async {
    // Every file is read first, each with its own error handling:
    // FontLoader awaits its files one by one, so a file failing while an
    // earlier one loads would be an uncaught error.
    final files = await Future.wait([
      for (final style in DesignFonts.files[family]!)
        _bundle
            .load('assets/fonts/$family-$style.ttf')
            .then<ByteData?>(
              (bytes) => bytes,
              onError: (Object error, StackTrace stack) {
                appLog.error('app', error, stack, 'No $family-$style font');
                return null;
              },
            ),
    ]);
    try {
      final loader = FontLoader(family);
      for (final bytes in files.nonNulls) {
        loader.addFont(Future.value(bytes));
      }
      await loader.load();
    } on Object catch (error, stack) {
      appLog.error('app', error, stack, 'Loading the $family font failed');
    }
    _loaded.add(family);
  }
}

/// The app's font loader. Null in widget tests, which draw every text in
/// the test font; the app (`AppBootstrap`) and the integration tests set it.
final designFontsProvider = Provider<DesignFonts?>((ref) => null);

/// The design to draw. The chosen one, once its fonts are in. On the web,
/// where they come over the network, the one before stays on screen until
/// then: text in a font that isn't there makes Flutter web look for
/// fallback fonts the app doesn't host (app/web_README.md). The apps switch
/// at once; their fonts arrive within a frame or two.
final shownDesignProvider = NotifierProvider<ShownDesign, AppDesign>(
  ShownDesign.new,
);

class ShownDesign extends Notifier<AppDesign> {
  ShownDesign({this.web = kIsWeb});

  /// Whether to keep the design before on screen while fonts load.
  final bool web;

  @override
  AppDesign build() {
    final wanted = ref.watch(appDesignProvider);
    final fonts = ref.watch(designFontsProvider);
    if (fonts == null || fonts.isLoaded(wanted)) return wanted;
    unawaited(
      fonts.load(wanted).then((_) {
        if (ref.mounted && ref.read(appDesignProvider) == wanted) {
          state = wanted;
        }
      }),
    );
    return web ? stateOrNull ?? wanted : wanted;
  }
}
