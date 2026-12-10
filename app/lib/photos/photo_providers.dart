import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/app_log.dart';
import '../state/providers.dart';
import '../sync/sync_api.dart';
import '../sync/sync_controller.dart';
import 'photo_service.dart';

/// The photo service, run after every sync (kept alive by `app.dart`).
final photoServiceProvider = Provider<PhotoService>((ref) {
  final service = PhotoService(
    lists: ref.watch(listRepositoryProvider),
    context: () =>
        switch (ref.read(syncControllerProvider.notifier).pushContext) {
          (:final api, devices: _, :final vault) => (api: api, vault: vault),
          null => null,
        },
    locked: () => ref.read(syncControllerProvider).phase == SyncPhase.locked,
    clock: ref.read(clockProvider),
    onProblem: (problem) =>
        ref.read(photoProblemProvider.notifier).report(problem),
  );
  ref.read(syncControllerProvider.notifier)
    ..fetchPhotos = service.fetchAll
    ..matchPhotos = service.run;
  ref
    ..onDispose(service.dispose)
    ..listen(
      syncControllerProvider.select((s) => s.lastSyncedAt),
      (_, _) => unawaited(
        service.run().then((_) => ref.invalidate(photoQuotaProvider)),
      ),
    );
  return service;
});

/// The account's photo space, or null when photos can't be added: signed
/// out, a server without photos, or not reachable since the app started.
final photoQuotaProvider = FutureProvider<PhotoQuota?>((ref) async {
  final signedIn = ref.watch(
    syncControllerProvider.select(
      (s) => s.lastSyncedAt != null && s.serverUrl != null,
    ),
  );
  if (!signedIn) return null;
  final context = ref.read(syncControllerProvider.notifier).pushContext;
  if (context == null) return null;
  try {
    return await context.api.photoQuota();
  } on SyncApiException catch (e) {
    if (e is! SyncHttpException || e.status != 404) {
      appLog.info('photos', 'Could not ask for the photo space: ${e.message}');
    }
    return null;
  }
});

/// A photo as the screens show it; asked again after each sync while it's
/// missing.
final photoViewProvider = FutureProvider.family<PhotoView, String>((
  ref,
  id,
) async {
  final view = await ref.watch(photoServiceProvider).load(id);
  if (view is PhotoMissing) {
    ref.watch(syncControllerProvider.select((s) => s.lastSyncedAt));
  }
  return view;
});

/// A photo's thumbnail (list rows); asked again after each sync while it's
/// missing.
final photoThumbProvider = FutureProvider.family<PhotoView, String>((
  ref,
  id,
) async {
  final view = await ref.watch(photoServiceProvider).loadThumb(id);
  if (view is PhotoMissing) {
    ref.watch(syncControllerProvider.select((s) => s.lastSyncedAt));
  }
  return view;
});

/// The last photo the server refused (the screens show it once).
final photoProblemProvider =
    NotifierProvider<PhotoProblemNotifier, PhotoProblem?>(
      PhotoProblemNotifier.new,
    );

class PhotoProblemNotifier extends Notifier<PhotoProblem?> {
  @override
  PhotoProblem? build() => null;

  void report(PhotoProblem problem) => state = problem;

  void clear() => state = null;
}
