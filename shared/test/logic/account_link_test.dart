import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:test/test.dart';

void main() {
  const token = 'tw_abcdefghijklmnopqrstuvwxyz-0123456789_ABCDEF';
  const invite = AccountLink.invite('https://my.example', token);
  const reset = AccountLink.reset('http://localhost:8787', token);

  test('an invite and a reset survive the round trip', () {
    for (final link in [invite, reset]) {
      expect(link.toUrl(), startsWith('${AppInfo.webAppUrl}#server='));
      expect(AccountLink.tryParse(link.toUrl()), link);
    }
    expect(AccountLink.tryParse(invite.toUrl())!.invite, token);
    expect(AccountLink.tryParse(reset.toUrl())!.reset, token);
    expect(invite.isInvite, isTrue);
    expect(reset.isInvite, isFalse);
  });

  test('the token stays behind the #', () {
    final uri = Uri.parse(invite.toUrl());
    expect(uri.fragment, contains(token));
    expect(uri.removeFragment().toString(), isNot(contains(token)));
  });

  test('is found inside a message', () {
    expect(
      AccountLink.tryParse('Hi!\nJoin me: ${invite.toUrl()}. See you'),
      invite,
    );
    expect(AccountLink.tryParse('  ${reset.toUrl()}\n'), reset);
    expect(AccountLink.tryParse('(${reset.toUrl()})'), reset);
    // Copied without its escapes.
    expect(
      AccountLink.tryParse('#server=https://my.example&invite=$token'),
      invite,
    );
  });

  test('anything else is not a link', () {
    for (final text in [
      '',
      'hello',
      'https://my.example',
      AppInfo.webAppUrl,
      '${AppInfo.webAppUrl}#server=https://my.example',
      '${AppInfo.webAppUrl}#server=https://my.example&invite=',
      '${AppInfo.webAppUrl}#server=https://my.example&invite=short',
      '${AppInfo.webAppUrl}#server=&invite=$token',
      '${AppInfo.webAppUrl}#server=javascript:alert(1)&invite=$token',
      '${AppInfo.webAppUrl}#server=https://%&invite=$token',
      '${AppInfo.webAppUrl}#server=%E0%A4%A&invite=$token',
      '${AppInfo.webAppUrl}#task=1',
    ]) {
      expect(AccountLink.tryParse(text), isNull, reason: text);
    }
  });
}
