import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

/// Optional end-to-end encryption (M18, docs/encryption.md).
///
/// A random **data key** seals what people wrote before it goes to the
/// server. The server keeps the data key only wrapped: once with the
/// **encryption key** the person chose (Argon2id), once with the **recovery
/// code** the app made (HKDF). It can open neither.

/// Something sealed that doesn't open: the wrong vault, or it was changed.
class VaultException implements Exception {
  const VaultException(this.message);

  final String message;

  @override
  String toString() => 'VaultException: $message';
}

/// The data key wrapped for the server ([toJson] is what it stores).
@immutable
class WrappedKeys {
  const WrappedKeys._(this.keyId, this._salt, this._byKey, this._byCode);

  /// Throws [VaultException] for anything that isn't what [toJson] makes.
  factory WrappedKeys.fromJson(String keyId, Map<String, Object?> json) {
    try {
      if (json['v'] != 1) throw const VaultException('Unknown version');
      return WrappedKeys._(
        keyId,
        base64Decode(json['salt']! as String),
        base64Decode(json['byKey']! as String),
        base64Decode(json['byCode']! as String),
      );
    } on VaultException {
      rethrow;
    } on Object {
      throw const VaultException('Not a wrapped key');
    }
  }

  /// Names the data key. Not secret.
  final String keyId;
  final List<int> _salt;
  final List<int> _byKey;
  final List<int> _byCode;

  Map<String, Object?> toJson() => {
    'v': 1,
    'salt': base64Encode(_salt),
    'byKey': base64Encode(_byKey),
    'byCode': base64Encode(_byCode),
  };
}

/// The data key, on a device that may read the person's tasks.
@immutable
class Vault {
  Vault._(this.keyId, List<int> key) : _key = SecretKeyData(key);

  /// What [encode] made, or null.
  static Vault? decode(String text) {
    final match = RegExp(r'^1\.([0-9a-f]{32})\.(.+)$').firstMatch(text);
    if (match == null) return null;
    try {
      final key = base64Decode(match[2]!);
      return key.length == 32 ? Vault._(match[1]!, key) : null;
    } on FormatException {
      return null;
    }
  }

  final String keyId;
  final SecretKeyData _key;

  /// For this device's keychain. **Secret.**
  String encode() => '1.$keyId.${base64Encode(_key.bytes)}';

  /// What the server may see of a record: what syncing and its clean-up of
  /// deleted tasks need.
  static const _visible = {
    'id',
    'updatedAt',
    'deleted',
    'updatedByDevice',
    'taskId',
  };

  /// While encryption is being turned off, a record made readable keeps its
  /// sealed form in `encCopy`: proof that it comes from the person, not from
  /// the server.
  static const sealedCopyField = 'encCopy';

  /// [sealed] made readable again: [opened] with the proof.
  static Map<String, Object?> withSealedCopy(
    Map<String, Object?> opened,
    Map<String, Object?> sealed,
  ) => {...opened, sealedCopyField: sealed['enc']};

  /// The sealed form a readable [record] carries; null if it has none.
  static Map<String, Object?>? sealedCopyOf(Map<String, Object?> record) =>
      switch (record[sealedCopyField]) {
        final String enc => {
          for (final name in _visible)
            if (record.containsKey(name)) name: record[name],
          'enc': enc,
        },
        _ => null,
      };

  /// [record] with everything but [_visible] sealed in `enc`.
  Future<Map<String, Object?>> seal(
    String type,
    Map<String, Object?> record,
  ) async {
    if (record.containsKey('enc')) return record;
    final visible = <String, Object?>{};
    final contents = <String, Object?>{};
    record.forEach((name, value) {
      (_visible.contains(name) ? visible : contents)[name] = value;
    });
    final box = await _seal(
      _key,
      utf8.encode(jsonEncode(contents)),
      _aad(type, visible),
    );
    return {...visible, 'enc': '1.$keyId.${base64Encode(box)}'};
  }

  /// What [seal] got; a record that isn't sealed comes back as it is.
  /// Throws [VaultException] if it was sealed with another key, or any part
  /// of it was changed since.
  Future<Map<String, Object?>> open(
    String type,
    Map<String, Object?> record,
  ) async {
    if (!record.containsKey('enc')) return record;
    final enc = record['enc'];
    final prefix = '1.$keyId.';
    if (enc is! String || !enc.startsWith(prefix)) {
      throw const VaultException('Sealed with another key');
    }
    final visible = {...record}..remove('enc');
    final Object? contents;
    try {
      contents = jsonDecode(
        utf8.decode(
          await _open(
            _key,
            base64Decode(enc.substring(prefix.length)),
            _aad(type, visible),
          ),
        ),
      );
    } on FormatException {
      throw const VaultException('Not readable');
    }
    if (contents is! Map<String, Object?>) {
      throw const VaultException('Not a record');
    }
    return {...contents, ...visible};
  }

  /// Ties sealed contents to their record, so the server can't put them
  /// into another one, or back-date them.
  List<int> _aad(String type, Map<String, Object?> visible) => utf8.encode(
    jsonEncode([
      1,
      keyId,
      type,
      visible['id'],
      visible['updatedAt'],
      visible['deleted'],
      visible['taskId'],
    ]),
  );

  // ---------------------------------------------------------------- photos

  static List<int> _photoAad(String photoId) =>
      utf8.encode('taskwise photo 1:$photoId');

  /// [plain] sealed for the photo storage: `TWP1`, the key id's length, the
  /// key id, then nonce, ciphertext and tag. Tied to [photoId], so the server
  /// can't swap two photos.
  Future<Uint8List> sealPhoto(String photoId, List<int> plain) async {
    final id = ascii.encode(keyId);
    final box = await _seal(_key, plain, _photoAad(photoId));
    return Uint8List.fromList([
      ...ascii.encode('TWP1'),
      id.length,
      ...id,
      ...box,
    ]);
  }

  /// What [sealPhoto] got. Throws [VaultException] for another key, another
  /// photo, or a changed byte.
  Future<Uint8List> openPhoto(String photoId, List<int> sealed) async {
    final head = [
      ...ascii.encode('TWP1'),
      keyId.length,
      ...ascii.encode(keyId),
    ];
    if (sealed.length < head.length) throw const VaultException('Too short');
    for (var i = 0; i < head.length; i++) {
      if (sealed[i] != head[i]) {
        throw const VaultException('Sealed with another key');
      }
    }
    return Uint8List.fromList(
      await _open(_key, sealed.sublist(head.length), _photoAad(photoId)),
    );
  }

  // --------------------------------------------------------- notifications

  static const _textPrefix = 'enc1:';
  static final _textAad = utf8.encode('taskwise push 1');

  /// Opens [sealText]'s texts and nothing else: the key the browser's
  /// service worker gets.
  Future<List<int>> pushKey() async {
    final key = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: _key,
      info: utf8.encode('taskwise push key 1'),
      nonce: const [],
    );
    return key.extractBytes();
  }

  /// A web reminder for the server to pass on, short enough for it.
  Future<String> sealReminder({required String title, required String body}) =>
      sealText(
        jsonEncode({
          'title': _shorten(title, 100),
          'body': _shorten(body, 150),
        }),
      );

  static String _shorten(String text, int max) {
    final clean = text.replaceAll(RegExp(r'[\x00-\x1f]'), ' ').runes;
    return clean.length <= max
        ? String.fromCharCodes(clean)
        : '${String.fromCharCodes(clean.take(max - 1))}…';
  }

  Future<String> sealText(String text) async {
    final key = SecretKeyData(await pushKey());
    return _textPrefix +
        base64Encode(await _seal(key, utf8.encode(text), _textAad));
  }

  /// What `app/web/sw.js` does, for the tests.
  @visibleForTesting
  static Future<String> openText(String sealed, List<int> pushKey) async =>
      utf8.decode(
        await _open(
          SecretKeyData(pushKey),
          base64Decode(sealed.substring(_textPrefix.length)),
          _textAad,
        ),
      );
}

/// A new vault that opens with [key] or the recovery code. Takes a moment
/// (on purpose: it makes guessing the key slow).
Future<({Vault vault, WrappedKeys wrapped, String recoveryCode})> createVault(
  String key,
) async {
  final keyId = [
    for (final byte in _random(16)) byte.toRadixString(16).padLeft(2, '0'),
  ].join();
  final vault = Vault._(keyId, _random(32));
  final made = await rewrapVault(vault, key);
  return (vault: vault, wrapped: made.wrapped, recoveryCode: made.recoveryCode);
}

/// A new encryption key and recovery code for the same [vault]; nothing has
/// to be sealed again.
Future<({WrappedKeys wrapped, String recoveryCode})> rewrapVault(
  Vault vault,
  String key,
) async {
  final salt = _random(16);
  final code = [
    for (final byte in _random(_codeLength)) _codeLetters[byte % 32],
  ].join();
  final wrapped = WrappedKeys._(
    vault.keyId,
    salt,
    await _seal(
      await _stretch(key, salt),
      vault._key.bytes,
      _wrapAad(vault.keyId, 'key'),
    ),
    await _seal(
      await _fromCode(code, salt),
      vault._key.bytes,
      _wrapAad(vault.keyId, 'code'),
    ),
  );
  return (
    wrapped: wrapped,
    recoveryCode: [
      for (var i = 0; i < _codeLength; i += 4) code.substring(i, i + 4),
    ].join('-'),
  );
}

/// The vault, if [keyOrCode] is its encryption key or recovery code.
Future<Vault?> unlockVault(WrappedKeys wrapped, String keyOrCode) async {
  Future<Vault?> open(SecretKeyData key, List<int> box, String by) async {
    try {
      return Vault._(
        wrapped.keyId,
        await _open(key, box, _wrapAad(wrapped.keyId, by)),
      );
    } on VaultException {
      return null;
    }
  }

  final salt = wrapped._salt;
  final code = _parseCode(keyOrCode);
  return (code == null
          ? null
          : await open(await _fromCode(code, salt), wrapped._byCode, 'code')) ??
      await open(await _stretch(keyOrCode, salt), wrapped._byKey, 'key');
}

List<int> _wrapAad(String keyId, String by) =>
    utf8.encode('taskwise key 1|$keyId|$by');

// --------------------------------------------------------- the recovery code

/// Crockford's base 32: no I, L, O or U, so it can be read out and typed.
const _codeLetters = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const _codeLength = 24; // 120 bits.

String _plainCode(String text) => text
    .toUpperCase()
    .replaceAll(RegExp(r'[\s\-–—]'), '')
    .replaceAll('O', '0')
    .replaceAll(RegExp('[IL]'), '1');

/// A typed recovery code without its dashes, or null if it can't be one.
String? _parseCode(String text) {
  final code = _plainCode(text);
  return RegExp('^[$_codeLetters]{$_codeLength}\$').hasMatch(code)
      ? code
      : null;
}

/// Whether [typed] is how [code] ends (its last 4 characters): what a person
/// who saved it can tell.
bool isEndOfCode(String typed, String code) {
  final plain = _plainCode(typed);
  return plain.length == 4 && _plainCode(code).endsWith(plain);
}

Future<SecretKeyData> _fromCode(String code, List<int> salt) async {
  final key = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
    secretKey: SecretKeyData(utf8.encode(code)),
    nonce: salt,
    info: utf8.encode('taskwise recovery code 1'),
  );
  return SecretKeyData(await key.extractBytes());
}

// --------------------------------------------------------------- primitives

/// How hard guessing an encryption key is made: OWASP's first choice for
/// Argon2id. More would freeze a phone's browser for too long (it takes a
/// second or two in Chrome on a laptop). Fixed here, never the server's word.
const _keyStretch = (memory: 46 * 1024, iterations: 1);

/// Tests: a quick one instead.
@visibleForTesting
({int memory, int iterations})? debugKeyStretch;

Future<SecretKeyData> _stretch(String key, List<int> salt) async {
  final strength = debugKeyStretch ?? _keyStretch;
  final bytes = await compute(_argon2id, (
    key: utf8.encode(key.trim()),
    salt: salt,
    memory: strength.memory,
    iterations: strength.iterations,
  ));
  return SecretKeyData(bytes);
}

/// Off the app's own thread, except in a browser, which has only one.
Future<List<int>> _argon2id(
  ({List<int> key, List<int> salt, int memory, int iterations}) input,
) async {
  final key = await Argon2id(
    memory: input.memory,
    iterations: input.iterations,
    parallelism: 1,
    hashLength: 32,
  ).deriveKey(secretKey: SecretKeyData(input.key), nonce: input.salt);
  return key.extractBytes();
}

final _cipher = AesGcm.with256bits();

/// Nonce, ciphertext and tag in one.
Future<List<int>> _seal(
  SecretKeyData key,
  List<int> plain,
  List<int> aad,
) async {
  final box = await _cipher.encrypt(
    plain,
    secretKey: key,
    nonce: _random(_cipher.nonceLength),
    aad: aad,
  );
  return box.concatenation();
}

Future<List<int>> _open(SecretKeyData key, List<int> box, List<int> aad) async {
  if (box.length < _cipher.nonceLength + _cipher.macAlgorithm.macLength) {
    throw const VaultException('Too short');
  }
  try {
    return await _cipher.decrypt(
      SecretBox.fromConcatenation(
        box,
        nonceLength: _cipher.nonceLength,
        macLength: _cipher.macAlgorithm.macLength,
      ),
      secretKey: key,
      aad: aad,
    );
  } on SecretBoxAuthenticationError {
    throw const VaultException('Wrong key, or changed');
  }
}

List<int> _random(int length) {
  final random = Random.secure();
  return [for (var i = 0; i < length; i++) random.nextInt(256)];
}
