import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/encryption/vault.dart';
import 'package:taskwise/sync/sync_controller.dart';
import 'package:taskwise/ui/shared/settings/encryption_page.dart';
import 'package:taskwise/ui/shared/settings/sync_section.dart';
import 'package:taskwise/ui/shared/settings/unlock_page.dart';

import '../sync/fake_server.dart';
import 'account_test_app.dart';

const _key = 'four random words here';

void main() {
  setUp(() => debugKeyStretch = (memory: 64, iterations: 1));
  tearDown(() => debugKeyStretch = null);

  SyncController controller(AccountTestApp app) =>
      app.container.read(syncControllerProvider.notifier);

  /// The key is stretched on another isolate, so this takes real time.
  Future<void> wait(AccountTestApp app, bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await app.tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await app.tester.pump(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue);
    await app.settle();
  }

  bool shows(String text) => find.text(text).evaluate().isNotEmpty;

  /// Encrypts the account from another device; returns the recovery code.
  Future<String> encryptElsewhere(AccountTestApp app) async {
    late String code;
    await app.tester.runAsync(() async {
      final made = await createVault(_key);
      app.server
        ..keyId = made.vault.keyId
        ..wrapped = made.wrapped.toJson();
      code = made.recoveryCode;
      await controller(app).syncNow();
    });
    expect(app.sync.phase, SyncPhase.locked);
    return code;
  }

  Future<void> turnOn(AccountTestApp app) async {
    await app.tester.runAsync(() async {
      final made = await createVault(_key);
      await controller(app).turnOnEncryption(
        vault: made.vault,
        wrapped: made.wrapped,
        password: app.server.password,
      );
    });
    expect(app.sync.encrypted, isTrue);
  }

  Future<void> fillKey(
    AccountTestApp app, {
    String key = _key,
    String? again,
    String password = 'a long password',
  }) async {
    await app.type('Encryption key', key);
    await app.type('Encryption key again', again ?? key);
    await app.type('Your Taskwise password', password);
    await app.tap('Continue');
  }

  String shownCode(AccountTestApp app) =>
      app.tester.widget<SelectableText>(find.byType(SelectableText)).data!;

  group('turning it on', () {
    accountTest('from Settings, with the recovery code', signedIn: true, (
      app,
    ) async {
      String? copied;
      app.tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await app.open(const Scaffold(body: SyncSection()));
      expect(find.text('Off'), findsOneWidget);
      await app.tap('Encryption');
      await app.tap('Turn on encryption');
      await fillKey(app);
      await wait(app, () => shows('Save your recovery code'));
      expect(app.server.keyId, isNull, reason: 'not before it is confirmed');

      final code = shownCode(app);
      await app.tap('Copy the code');
      expect(copied, code);
      await app.type('The last 4 characters of the code', 'WXYZ');
      await app.tap('Turn on encryption');
      expect(find.textContaining("That isn't how the code ends"), findsOne);
      expect(app.server.keyId, isNull);

      await app.type(
        'The last 4 characters of the code',
        code.substring(code.length - 4).toLowerCase(),
      );
      await app.tap('Turn on encryption');
      await wait(app, () => find.byType(EncryptionKeyPage).evaluate().isEmpty);
      expect(app.server.keyId, isNotNull);
      expect(app.sync.encrypted, isTrue);
      expect(find.text('Change the encryption key'), findsOneWidget);

      // Both open it.
      for (final text in [_key, code]) {
        final vault = await app.tester.runAsync(
          () => unlockVault(
            WrappedKeys.fromJson(app.server.keyId!, app.server.wrapped!),
            text,
          ),
        );
        expect(vault, isNotNull);
      }
    });

    accountTest('refuses a bad key', signedIn: true, (app) async {
      await app.open(const EncryptionKeyPage(change: false));
      await fillKey(app, key: 'short');
      expect(find.text('At least 12 characters'), findsOneWidget);
      await fillKey(app, again: 'something else entirely');
      expect(find.text("The two keys aren't the same."), findsOneWidget);
      await fillKey(app, key: 'a long password');
      expect(find.textContaining("a key that isn't your password"), findsOne);
      await fillKey(app, password: '');
      expect(find.text('Required'), findsOneWidget);
      expect(find.text('Save your recovery code'), findsNothing);
    });

    accountTest(
      'a wrong password: back to it, and the code stays',
      signedIn: true,
      (app) async {
        await app.open(const EncryptionKeyPage(change: false));
        await fillKey(app, password: 'not the password');
        await wait(app, () => shows('Save your recovery code'));
        final code = shownCode(app);
        Future<void> finish() async {
          await app.type(
            'The last 4 characters of the code',
            code.substring(code.length - 4),
          );
          await app.tap('Turn on encryption');
        }

        await finish();
        await wait(app, () => shows('Wrong password.'));
        expect(find.text('Encryption key again'), findsOneWidget);
        await app.type('Your Taskwise password', 'a long password');
        await app.tap('Continue');
        await wait(app, () => shows('Save your recovery code'));
        expect(shownCode(app), code);
        await finish();
        await wait(app, () => app.sync.encrypted);
      },
    );

    accountTest('going back from the code changes nothing', signedIn: true, (
      app,
    ) async {
      await app.open(const EncryptionKeyPage(change: false));
      await fillKey(app);
      await wait(app, () => shows('Save your recovery code'));
      await app.tester.binding.handlePopRoute();
      await app.settle();
      expect(find.text('Encryption key again'), findsOneWidget);
      await app.tester.binding.handlePopRoute();
      await app.settle();
      expect(find.byType(EncryptionKeyPage), findsNothing);
      expect(app.server.keyId, isNull);
    });
  });

  accountTest('changing the key', signedIn: true, (app) async {
    await turnOn(app);
    await app.open(const EncryptionPage());
    await app.tap('Change the encryption key');
    await fillKey(app, key: 'a completely new key');
    await wait(app, () => shows('Save your recovery code'));
    final code = shownCode(app);
    await app.type(
      'The last 4 characters of the code',
      code.substring(code.length - 4),
    );
    await app.tap('Change the encryption key');
    await wait(app, () => find.byType(EncryptionKeyPage).evaluate().isEmpty);
    final wrapped = WrappedKeys.fromJson(
      app.server.keyId!,
      app.server.wrapped!,
    );
    Future<Vault?> opens(String text) =>
        app.tester.runAsync<Vault?>(() => unlockVault(wrapped, text));
    expect(await opens(_key), isNull);
    expect(await opens('a completely new key'), isNotNull);
    expect(await opens(code), isNotNull);
  });

  accountTest('turning it off asks for the password', signedIn: true, (
    app,
  ) async {
    await turnOn(app);
    await app.open(const EncryptionPage());
    Future<void> turnOff(String password) async {
      await app.tap('Turn off encryption');
      await app.type('Your Taskwise password', password);
      await app.tester.tap(
        find.widgetWithText(FilledButton, 'Turn off encryption'),
      );
      await app.settle();
    }

    await turnOff('not the password');
    await wait(app, () => shows('Wrong password.'));
    expect(app.server.keyId, isNotNull);
    await turnOff('a long password');
    await wait(app, () => !app.sync.encrypted);
    expect(app.server.keyId, isNull);
    expect(find.text('Turn on encryption'), findsOneWidget);
  });

  group('a locked device', () {
    accountTest('unlocks with the key, from the bar', signedIn: true, (
      app,
    ) async {
      await encryptElsewhere(app);
      await app.open(const UnlockBar(child: Scaffold()));
      expect(find.textContaining('Enter your encryption key'), findsOneWidget);
      await app.tap('Unlock');
      expect(find.byType(UnlockPage), findsOneWidget);

      await app.type('Encryption key or recovery code', 'not the key');
      await app.tester.tap(find.widgetWithText(FilledButton, 'Unlock').last);
      await wait(
        app,
        () => shows("That isn't your encryption key or your recovery code."),
      );
      await app.type('Encryption key or recovery code', ' $_key ');
      await app.tester.tap(find.widgetWithText(FilledButton, 'Unlock').last);
      await wait(app, () => find.byType(UnlockPage).evaluate().isEmpty);
      expect(app.sync.phase, SyncPhase.idle);
      expect(find.textContaining('Enter your encryption key'), findsNothing);
    });

    accountTest(
      'unlocks with the recovery code, from Settings',
      signedIn: true,
      (app) async {
        final code = await encryptElsewhere(app);
        await app.open(const Scaffold(body: SyncSection()));
        expect(find.text('Sync now'), findsNothing);
        await app.tap('Unlock');
        await app.type('Encryption key or recovery code', code.toLowerCase());
        await app.tester.tap(find.widgetWithText(FilledButton, 'Unlock').last);
        await wait(app, () => find.byType(UnlockPage).evaluate().isEmpty);
        expect(app.sync.phase, SyncPhase.idle);
      },
    );

    accountTest('can start over', signedIn: true, (app) async {
      await encryptElsewhere(app);
      await app.open(const UnlockPage());
      await app.tap('Forgot it?');
      expect(find.textContaining('Your recovery code works too'), findsOne);
      await app.tap('Start over');
      expect(app.server.keyId, isNotNull);
      await app.type('Your Taskwise password', 'not the password');
      await app.tap('Start over');
      await wait(app, () => shows('Wrong password.'));
      expect(app.server.keyId, isNotNull);

      await app.tap('Forgot it?');
      await app.tap('Start over');
      await app.type('Your Taskwise password', 'a long password');
      await app.tap('Start over');
      await wait(app, () => find.byType(UnlockPage).evaluate().isEmpty);
      expect(app.server.keyId, isNull);
      expect(app.sync.phase, SyncPhase.idle);
      expect(app.sync.encrypted, isFalse);
    });

    accountTest(
      'closes by itself when it was settled elsewhere',
      signedIn: true,
      (app) async {
        await encryptElsewhere(app);
        await app.open(const UnlockPage());
        await app.tester.runAsync(() => controller(app).unlock(_key));
        await app.tester.runAsync(() => controller(app).syncNow());
        await wait(app, () => find.byType(UnlockPage).evaluate().isEmpty);
      },
    );
  });

  accountTest('encryption was turned off: asks first', signedIn: true, (
    app,
  ) async {
    await turnOn(app);
    app.server
      ..keyId = null
      ..wrapped = null;
    await app.tester.runAsync(() => controller(app).syncNow());
    expect(app.sync.phase, SyncPhase.encryptionOff);
    await app.open(const UnlockBar(child: Scaffold()));
    await app.tap('What now?');
    expect(find.text('Encryption was turned off'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    await app.tap('Turn it off here too');
    await wait(app, () => find.byType(UnlockPage).evaluate().isEmpty);
    expect(app.sync.encrypted, isFalse);
    expect(app.sync.phase, SyncPhase.idle);
  });

  accountTest(
    'no encryption with a server from before accounts',
    signedIn: true,
    makeServer: () => FakeSyncServer()..beforeAccounts = true,
    (app) async {
      await app.open(const Scaffold(body: SyncSection()));
      expect(find.text('Encryption'), findsNothing);
    },
  );

  group('in Arabic', () {
    accountTest('every page', signedIn: true, (app) async {
      const ar = Locale('ar');
      app.tester.view.physicalSize = const Size(360, 700);
      await app.open(const EncryptionPage(), locale: ar);
      expect(find.text('التشفير'), findsOneWidget);
      expect(app.tester.takeException(), isNull);
      await app.tap('تشغيل التشفير');
      await app.type('مفتاح التشفير', _key);
      await app.type('مفتاح التشفير مرة أخرى', _key);
      await app.type('كلمة مرورك في Taskwise', 'a long password');
      await app.tap('متابعة');
      await wait(app, () => shows('احفظ رمز الاسترداد'));
      expect(
        app.tester
            .widget<SelectableText>(find.byType(SelectableText))
            .textDirection,
        TextDirection.ltr,
      );
      expect(app.tester.takeException(), isNull);
    });

    accountTest('unlocking', signedIn: true, (app) async {
      app.tester.view.physicalSize = const Size(360, 700);
      await encryptElsewhere(app);
      await app.open(
        const UnlockBar(child: Scaffold()),
        locale: const Locale('ar'),
      );
      expect(app.tester.takeException(), isNull);
      await app.tap('فتح');
      expect(find.text('افتح مهامك'), findsOneWidget);
      await app.tap('هل نسيته؟');
      expect(app.tester.takeException(), isNull);
      expect(find.text('البدء من جديد'), findsOneWidget);
    });
  });
}
