import '../app_info.dart';

enum AccountLinkKind {
  /// Make an account (from the server's owner).
  invite,

  /// Choose a new password (from the server's owner).
  reset,

  /// Sign in here, once the device that made the link agrees.
  device,
}

/// A link to an account on a server: an invite or a password reset from the
/// server's owner, or one of the person's own devices adding another. It
/// opens the web app; the server's address and the one-use token are behind
/// the `#`, which browsers don't send anywhere.
class AccountLink {
  const AccountLink.invite(this.server, this.token)
    : kind = AccountLinkKind.invite,
      username = null;

  const AccountLink.reset(this.server, this.token)
    : kind = AccountLinkKind.reset,
      username = null;

  const AccountLink.device(
    this.server,
    this.token, {
    required String this.username,
  }) : kind = AccountLinkKind.device;

  final AccountLinkKind kind;

  /// The sync server's address, e.g. `https://example.com`.
  final String server;

  /// The one-use token.
  final String token;

  /// Whose account it is; only in a link from a device. It comes from that
  /// device, so the new one needn't believe the server about it.
  final String? username;

  bool get isInvite => kind == AccountLinkKind.invite;

  String toUrl() => [
    '${AppInfo.webAppUrl}#server=${Uri.encodeQueryComponent(server)}',
    if (username case final name?) 'user=${Uri.encodeQueryComponent(name)}',
    // Last: a message may end its sentence right after the link.
    '${kind.name}=${Uri.encodeQueryComponent(token)}',
  ].join('&');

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
      // A message may end the sentence right after the link.
      String? token(String raw) {
        final clean = raw.replaceFirst(RegExp(r'[.,;:!?)\]}]+$'), '');
        return _token.hasMatch(clean) ? clean : null;
      }

      final address = server.toString();
      return switch (values) {
        {'invite': final raw} => switch (token(raw)) {
          final token? => AccountLink.invite(address, token),
          null => null,
        },
        {'reset': final raw} => switch (token(raw)) {
          final token? => AccountLink.reset(address, token),
          null => null,
        },
        {'device': final raw, 'user': final user} when user.trim().isNotEmpty =>
          switch (token(raw)) {
            final token? => AccountLink.device(
              address,
              token,
              username: user.trim(),
            ),
            null => null,
          },
        _ => null,
      };
    } on FormatException {
      return null;
    } on ArgumentError {
      return null; // A broken %-escape.
    }
  }

  @override
  bool operator ==(Object other) =>
      other is AccountLink &&
      other.kind == kind &&
      other.server == server &&
      other.token == token &&
      other.username == username;

  @override
  int get hashCode => Object.hash(kind, server, token, username);
}
