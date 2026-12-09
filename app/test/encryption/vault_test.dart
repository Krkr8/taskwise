import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/encryption/vault.dart';

void main() {
  setUp(() => debugKeyStretch = (memory: 64, iterations: 1));
  tearDown(() => debugKeyStretch = null);

  const key = 'correct horse battery';

  Map<String, Object?> record([Map<String, Object?> more = const {}]) => {
    'id': 'r1',
    'updatedAt': '2026-12-09T10:00:00.000Z',
    'deleted': false,
    'updatedByDevice': 'laptop',
    ...more,
  };

  group('a record', () {
    late Vault vault;
    setUp(() async => vault = (await createVault(key)).vault);

    test('of every type opens as it was', () async {
      final fixtures = jsonDecode(
        File('../shared/test/fixtures/sync/records.json').readAsStringSync(),
      ) as Map<String, Object?>;
      final all = (fixtures['records']! as Map<String, Object?>)
          .cast<String, Map<String, Object?>>();
      expect(all.keys.toSet(), {
        'task',
        'subtask',
        'category',
        'tag',
        'taskTag',
        'reminder',
        'place',
        'setting',
        'taskTargetDevice',
        'list',
        'listItem',
        'listPart',
        'watchLog',
        'semester',
        'subject',
        'classMark',
        'lecture',
        'gradeItem',
      });
      for (final MapEntry(key: type, value: record) in all.entries) {
        final sealed = await vault.seal(type, record);
        expect(await vault.open(type, sealed), record, reason: type);
      }
    });

    test('shows the server nothing but what it needs', () async {
      final sealed = await vault.seal(
        'subtask',
        record({'taskId': 't1', 'title': 'Secret', 'done': true}),
      );
      expect(sealed.keys.toSet(), {
        'id',
        'updatedAt',
        'deleted',
        'updatedByDevice',
        'taskId',
        'enc',
      });
      expect(sealed['enc'], startsWith('1.${vault.keyId}.'));
      expect(jsonEncode(sealed), isNot(contains('Secret')));
    });

    test('of a list item hides which list it is in', () async {
      final sealed = await vault.seal(
        'listItem',
        // A "-" never appears in base64, so the id can't show up by chance.
        record({'listId': 'list-1', 'title': 'Secret', 'rating': 9}),
      );
      expect(sealed.keys.toSet(), {
        'id',
        'updatedAt',
        'deleted',
        'updatedByDevice',
        'enc',
      });
      expect(jsonEncode(sealed), isNot(contains('list-1')));
    });

    test('is sealed differently every time', () async {
      final a = await vault.seal('task', record({'title': 'x'}));
      final b = await vault.seal('task', record({'title': 'x'}));
      expect(a['enc'], isNot(b['enc']));
    });

    test('sealed twice is sealed once', () async {
      final sealed = await vault.seal('task', record({'title': 'x'}));
      expect(await vault.seal('task', sealed), sealed);
    });

    test('that was never sealed opens as it is', () async {
      final plain = record({'title': 'x'});
      expect(await vault.open('task', plain), plain);
    });

    test('does not open if the server changed anything', () async {
      final sealed = await vault.seal(
        'subtask',
        record({'taskId': 't1', 'title': 'x'}),
      );
      final changes = <Map<String, Object?>>[
        {'id': 'r2'},
        {'updatedAt': '2026-12-09T10:00:00.001Z'},
        {'deleted': true},
        {'taskId': 't2'},
        {'enc': '${sealed['enc']}'.replaceFirst('1.', '2.')},
        {'enc': '1.${vault.keyId}.AAAA'},
        {'enc': 7},
        {'enc': 'junk'},
      ];
      for (final change in changes) {
        await expectLater(
          vault.open('subtask', {...sealed, ...change}),
          throwsA(isA<VaultException>()),
          reason: '$change',
        );
      }
      await expectLater(
        vault.open('reminder', sealed),
        throwsA(isA<VaultException>()),
      );
      // Who wrote it is the server's to say.
      await vault.open('subtask', {...sealed, 'updatedByDevice': 'phone'});
    });

    test('does not open with another vault', () async {
      final sealed = await vault.seal('task', record({'title': 'x'}));
      final other = (await createVault(key)).vault;
      await expectLater(
        other.open('task', sealed),
        throwsA(isA<VaultException>()),
      );
      final renamed = {
        ...sealed,
        'enc': '${sealed['enc']}'.replaceFirst(vault.keyId, other.keyId),
      };
      await expectLater(
        other.open('task', renamed),
        throwsA(isA<VaultException>()),
      );
    });

    test('cannot hide an id or a date inside', () async {
      // Contents never replace what the server and the app agreed on.
      final sealed = await vault.seal('task', record({'title': 'x'}));
      final opened = await vault.open('task', sealed);
      expect(opened['id'], 'r1');
    });
  });

  group('the vault opens with', () {
    test('the encryption key, also with spaces around it', () async {
      final made = await createVault(key);
      for (final text in [key, '  $key ']) {
        final vault = await unlockVault(made.wrapped, text);
        expect(vault!.encode(), made.vault.encode());
      }
    });

    test('the recovery code, however it is typed', () async {
      final made = await createVault(key);
      expect(
        made.recoveryCode,
        matches(RegExp(r'^[0-9A-HJKMNP-TV-Z]{4}(-[0-9A-HJKMNP-TV-Z]{4}){5}$')),
      );
      final plain = made.recoveryCode.replaceAll('-', '');
      for (final text in [
        made.recoveryCode,
        plain,
        plain.toLowerCase(),
        ' ${made.recoveryCode.replaceAll('-', ' ')} ',
        plain.replaceAll('0', 'O').replaceAll('1', 'l'),
      ]) {
        final vault = await unlockVault(made.wrapped, text);
        expect(vault?.encode(), made.vault.encode(), reason: 'typed');
      }
    });

    test('nothing else', () async {
      final made = await createVault(key);
      for (final text in ['', 'wrong', '${key}x', 'AAAA-' * 5 + 'AAAA']) {
        expect(await unlockVault(made.wrapped, text), isNull);
      }
    });

    test('a key that looks like a recovery code', () async {
      const odd = 'abcd-efgh-jkmn-pqrs-tvwx-yz01';
      final made = await createVault(odd);
      expect(await unlockVault(made.wrapped, odd), isNotNull);
    });

    test('a new key or code, and no longer the old ones', () async {
      final made = await createVault(key);
      final again = await rewrapVault(made.vault, 'another long key');
      expect(again.recoveryCode, isNot(made.recoveryCode));
      final vault = await unlockVault(again.wrapped, 'another long key');
      expect(vault!.encode(), made.vault.encode());
      expect(await unlockVault(again.wrapped, again.recoveryCode), isNotNull);
      expect(await unlockVault(again.wrapped, key), isNull);
      expect(await unlockVault(again.wrapped, made.recoveryCode), isNull);
    });

    test('wrapped keys that went through the server', () async {
      final made = await createVault(key);
      final text = jsonEncode(made.wrapped.toJson());
      expect(text, isNot(contains(key)));
      final wrapped = WrappedKeys.fromJson(
        made.wrapped.keyId,
        jsonDecode(text) as Map<String, Object?>,
      );
      expect(await unlockVault(wrapped, key), isNotNull);
    });

    test('junk from the server never opens, nor crashes', () async {
      for (final json in <Map<String, Object?>>[
        {},
        {'v': 2, 'salt': 'AAAA', 'byKey': 'AAAA', 'byCode': 'AAAA'},
        {'v': 1, 'salt': 'not base64!', 'byKey': '', 'byCode': ''},
      ]) {
        expect(
          () => unlockVault(WrappedKeys.fromJson('k', json), key),
          throwsA(isA<VaultException>()),
        );
      }
    });
  });

  test('a device keeps the vault as text', () async {
    final vault = (await createVault(key)).vault;
    final again = Vault.decode(vault.encode())!;
    expect(again.keyId, vault.keyId);
    final sealed = await vault.seal('task', record({'title': 'x'}));
    expect((await again.open('task', sealed))['title'], 'x');
    for (final junk in ['', 'x', '1.a.b', '2.${vault.keyId}.AAAA']) {
      expect(Vault.decode(junk), isNull);
    }
  });

  test('a notification text is sealed with its own key', () async {
    final vault = (await createVault(key)).vault;
    final sealed = await vault.sealText('Pay rent');
    expect(sealed, startsWith('enc1:'));
    expect(sealed, isNot(contains('Pay')));
    final pushKey = await vault.pushKey();
    expect(pushKey, hasLength(32));
    expect(vault.encode(), isNot(contains(base64Encode(pushKey))));
    expect(await Vault.openText(sealed, pushKey), 'Pay rent');
  });

  test('a record sealed by an older version still opens', () async {
    final fixture = jsonDecode(
      File('../shared/test/fixtures/sync/encrypted.json').readAsStringSync(),
    ) as Map<String, Object?>;
    debugKeyStretch = null; // The real strength.
    final vault = await unlockVault(
      WrappedKeys.fromJson(
        fixture['keyId']! as String,
        fixture['wrapped']! as Map<String, Object?>,
      ),
      fixture['key']! as String,
    );
    expect(vault!.encode(), fixture['vault']);
    final opened = await vault.open(
      fixture['type']! as String,
      fixture['sealed']! as Map<String, Object?>,
    );
    expect(opened, fixture['record']);
    expect(
      await Vault.openText(
        fixture['sealedText']! as String,
        await vault.pushKey(),
      ),
      fixture['text'],
    );
  });
}
