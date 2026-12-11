import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/ui/designs/design.dart';
import 'package:taskwise/ui/shared/theme/design_fonts.dart';

/// Serves the real font files from assets/fonts/, counting what is asked
/// for. While [gate] is set, every file waits for it.
class _Fonts extends CachingAssetBundle {
  final asked = <String>[];
  Completer<void>? gate;
  final missing = <String>{};

  @override
  Future<ByteData> load(String key) async {
    asked.add(key);
    await gate?.future;
    if (missing.contains(key)) throw StateError('no $key');
    final bytes = await File(key).readAsBytes();
    return ByteData.sublistView(bytes);
  }
}

/// The chosen design, changeable from a test.
class _Chosen extends Notifier<AppDesign> {
  @override
  AppDesign build() => AppDesign.brutal;

  void pick(AppDesign design) => state = design;
}

final _chosen = NotifierProvider<_Chosen, AppDesign>(_Chosen.new);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DesignFonts', () {
    test('loads only the families of the design, once', () async {
      final bundle = _Fonts();
      final fonts = DesignFonts(bundle: bundle);
      expect(fonts.isLoaded(AppDesign.brutal), isFalse);

      await fonts.load(AppDesign.brutal);
      await fonts.load(AppDesign.brutal);

      expect(fonts.isLoaded(AppDesign.brutal), isTrue);
      expect(fonts.isLoaded(AppDesign.lapis), isFalse);
      expect(bundle.asked, hasLength(6));
      expect(
        bundle.asked.every(
          (k) => k.contains('SpaceGrotesk') || k.contains('Alexandria'),
        ),
        isTrue,
      );
    });

    test('Classic and Slate share their fonts', () async {
      final bundle = _Fonts();
      final fonts = DesignFonts(bundle: bundle);
      await fonts.load(AppDesign.classic);
      expect(fonts.isLoaded(AppDesign.slate), isTrue);
      await fonts.load(AppDesign.slate);
      expect(bundle.asked, hasLength(6));
    });

    test('every listed font file is in the app', () {
      for (final MapEntry(key: family, value: styles)
          in DesignFonts.files.entries) {
        for (final style in styles) {
          expect(
            File('assets/fonts/$family-$style.ttf').existsSync(),
            isTrue,
            reason: '$family-$style',
          );
        }
      }
    });

    test('a font that fails is left out, and the design still shows', () async {
      final bundle = _Fonts()
        ..missing.add('assets/fonts/IBMPlexSansArabic-Bold.ttf');
      final fonts = DesignFonts(bundle: bundle);
      await fonts.load(AppDesign.lapis);
      expect(fonts.isLoaded(AppDesign.lapis), isTrue);
    });
  });

  group('shownDesignProvider', () {
    ProviderContainer container(DesignFonts? fonts, {required bool web}) {
      final c = ProviderContainer(
        overrides: [
          appDesignProvider.overrideWith((ref) => ref.watch(_chosen)),
          designFontsProvider.overrideWithValue(fonts),
          shownDesignProvider.overrideWith(() => ShownDesign(web: web)),
        ],
      );
      addTearDown(c.dispose);
      c.listen(shownDesignProvider, (_, _) {});
      return c;
    }

    test('without a font loader, it is the chosen design', () {
      final c = container(null, web: true);
      expect(c.read(shownDesignProvider), AppDesign.brutal);
      c.read(_chosen.notifier).pick(AppDesign.lapis);
      expect(c.read(shownDesignProvider), AppDesign.lapis);
    });

    test(
      'on the web, the design before stays until the new fonts are in',
      () async {
        final bundle = _Fonts();
        final fonts = DesignFonts(bundle: bundle);
        await fonts.load(AppDesign.brutal);
        final c = container(fonts, web: true);
        expect(c.read(shownDesignProvider), AppDesign.brutal);

        bundle.gate = Completer();
        c.read(_chosen.notifier).pick(AppDesign.lapis);
        expect(c.read(shownDesignProvider), AppDesign.brutal);

        bundle.gate!.complete();
        await fonts.load(AppDesign.lapis);
        await pumpEventQueue();
        expect(c.read(shownDesignProvider), AppDesign.lapis);
      },
    );

    test('on the web, a design picked again before its fonts are in '
        'is not shown late', () async {
      final bundle = _Fonts();
      final fonts = DesignFonts(bundle: bundle);
      await fonts.load(AppDesign.brutal);
      final c = container(fonts, web: true);
      c.read(shownDesignProvider);

      bundle.gate = Completer();
      c.read(_chosen.notifier).pick(AppDesign.lapis);
      c.read(_chosen.notifier).pick(AppDesign.brutal);
      expect(c.read(shownDesignProvider), AppDesign.brutal);

      bundle.gate!.complete();
      await fonts.load(AppDesign.lapis);
      await pumpEventQueue();
      expect(c.read(shownDesignProvider), AppDesign.brutal);
    });

    test('in the apps, the new design shows at once', () {
      final bundle = _Fonts()..gate = Completer();
      final fonts = DesignFonts(bundle: bundle);
      final c = container(fonts, web: false);
      expect(c.read(shownDesignProvider), AppDesign.brutal);
      c.read(_chosen.notifier).pick(AppDesign.lapis);
      expect(c.read(shownDesignProvider), AppDesign.lapis);
      bundle.gate!.complete();
    });
  });
}
