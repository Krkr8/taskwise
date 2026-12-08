import '../app_info.dart';

/// A link the server's owner sends to someone: an invite (make an account)
/// or a password reset. It opens the web app; the server's address and the
/// one-use token are behind the `#`, which browsers don't send anywhere.
class AccountLink {
  const AccountLink.invite(this.server, String token)
    : invite = token,
      reset = null;

  const AccountLink.reset(this.server, String token)
    : invite = null,
      reset = token;

  /// The sync server's address, e.g. `https://example.com`.
  final String server;

  /// One of the two is set.
  final String? invite;
  final String? reset;

  bool get isInvite => invite != null;

  /// The one-use token of either kind.
  String get token => invite ?? reset!;

  String toUrl() =>
      '${AppInfo.webAppUrl}#server=${Uri.encodeQueryComponent(server)}'
      '&${isInvite ? 'invite' : 'reset'}=${Uri.encodeQueryComponent(token)}';

  static final _link = RegExp(r'#(server=[^\s<>"]+)');
  static final _token = RegExp(r'^[\w-]{20,200}$');

  /// The link in [text], which may have more around it (a pasted message).
  /// Null if there is none.
  static AccountLink? tryParse(String text) {
    final match = _link.firstMatch(text);
    if (match == null) return null;
    try {
      final values = Uri.splitQueryString(match.group(1)!);
      final server = Uri.parse(values['server']!.trim());
      if (!(server.isScheme('https') || server.isScheme('http')) ||
          server.host.isEmpty) {
        return null;
      }
      final (kind, raw) = switch (values) {
        {'invite': final token} => (AccountLink.invite, token),
        {'reset': final token} => (AccountLink.reset, token),
        _ => (null, ''),
      };
      // A message may end the sentence right after the link.
      final token = raw.replaceFirst(RegExp(r'[.,;:!?)\]}]+$'), '');
      if (kind == null || !_token.hasMatch(token)) return null;
      return kind(server.toString(), token);
    } on FormatException {
      return null;
    } on ArgumentError {
      return null; // A broken %-escape.
    }
  }

  @override
  bool operator ==(Object other) =>
      other is AccountLink &&
      other.server == server &&
      other.invite == invite &&
      other.reset == reset;

  @override
  int get hashCode => Object.hash(server, invite, reset);
}
