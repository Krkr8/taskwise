import '../../../l10n/app_localizations.dart';
import '../../../sync/sync_api.dart';

/// Plain-words explanation of a failed sign-in, account or password request.
String signInErrorText(AppLocalizations l10n, Object error) => switch (error) {
  FormatException() => l10n.signInErrorBadAddress,
  SyncNetworkException(kind: SyncNetworkKind.blockedOrUnreachable) =>
    l10n.signInErrorBlockedInBrowser,
  SyncNetworkException() => l10n.signInErrorUnreachable,
  SyncHttpException(code: 'bad_response' || 'not_found') =>
    l10n.signInErrorNotTaskwise,
  SyncHttpException(code: 'rate_limited', :final retryAfter) =>
    l10n.signInErrorRateLimited(((retryAfter?.inSeconds ?? 900) / 60).ceil()),
  SyncHttpException(code: 'forbidden') => l10n.signInErrorWrongSecret,
  SyncHttpException(code: 'conflict') => l10n.signInErrorAccountExists,
  SyncHttpException(code: 'setup_disabled') => l10n.signInErrorSetupDisabled,
  SyncHttpException(code: 'account_paused') => l10n.syncStatusPaused,
  SyncHttpException(code: 'link_invalid') => l10n.linkInvalid,
  SyncHttpException(code: 'username_taken') => l10n.inviteUsernameTaken,
  SyncHttpException(code: 'account_limit') => l10n.inviteServerFull,
  SyncHttpException(status: 401) => l10n.signInErrorWrongPassword,
  SyncHttpException(:final code, :final message) => l10n.signInErrorOther(
    '$code: $message',
  ),
  _ => l10n.signInErrorOther('$error'),
};
