import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../logging/app_log.dart';
import '../../../state/providers.dart';
import '../../../sync/sync_api.dart';
import '../../../sync/sync_controller.dart';
import '../common/messages.dart';
import '../settings/sign_in_errors.dart';
import '../settings/web_notifications_section.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';

void showIphoneShortcutGuide(BuildContext context) => Navigator.of(context)
    .push(
      MaterialPageRoute<void>(builder: (_) => const IphoneShortcutGuidePage()),
    );

/// How to get location reminders on an iPhone (docs/
/// iphone-location-reminders.md). A web page can't watch the location, so an
/// Apple Shortcut opens a private link when the person arrives at a place or
/// leaves it, and the server pushes the reminders. This page makes the link
/// and explains the Shortcuts app step by step.
class IphoneShortcutGuidePage extends ConsumerStatefulWidget {
  const IphoneShortcutGuidePage({super.key});

  @override
  ConsumerState<IphoneShortcutGuidePage> createState() =>
      _IphoneShortcutGuidePageState();
}

/// A place and a direction: what one shortcut is for.
typedef _Target = ({String placeId, LocationTrigger trigger});

class _IphoneShortcutGuidePageState
    extends ConsumerState<IphoneShortcutGuidePage> {
  AppLifecycleListener? _lifecycle;
  bool _notificationsOn = false;

  /// Chosen here; until then the newest location reminder's.
  String? _placeId;
  LocationTrigger? _trigger;

  /// This iPhone's links; null until the server lists them.
  List<PlaceLink>? _links;
  bool _serverTooOld = false;

  /// The links made while this page is open. The server only keeps hashes,
  /// so an older link can't be shown again.
  final _made = <_Target, String>{};
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Back from the Shortcuts app: did it run?
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_load()));
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_load()));
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  SyncApi? get _api =>
      ref.read(syncControllerProvider.notifier).pushContext?.api;

  Future<void> _load() => _run((api) async => _links = await api.placeLinks());

  Future<void> _makeLink(_Target target) => _run((api) async {
    _made[target] = await api.createPlaceLink(target.placeId, target.trigger);
    _links = await api.placeLinks();
  });

  /// Runs [request] and explains what goes wrong.
  Future<void> _run(Future<void> Function(SyncApi api) request) async {
    final api = _api;
    if (!mounted || api == null || _busy) return;
    final l10n = context.l10n;
    setState(() => _busy = true);
    String? error;
    try {
      await request(api);
      _serverTooOld = false;
    } on SyncHttpException catch (e) {
      // `push_not_configured`: the notifications above say so.
      if (e.status == 404) {
        _serverTooOld = e.code == 'not_found';
      } else {
        error = signInErrorText(l10n, e);
      }
    } on SyncNetworkException {
      error = l10n.deviceActionFailed;
    } on Object catch (e, stack) {
      appLog.error('push', e, stack);
      error = signInErrorText(l10n, e);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  Future<void> _copy(String link) async {
    // Straight from the tap: Safari refuses to copy after a wait.
    await Clipboard.setData(ClipboardData(text: link));
    if (mounted) showMessage(context, context.l10n.linkCopied);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    var number = 0;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: Spacing.xl, bottom: Spacing.sm),
      child: Semantics(
        header: true,
        child: Text('${++number}. $text', style: theme.textTheme.titleMedium),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.shortcutGuideTitle)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Spacing.lg),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.shortcutGuideIntro),
                  heading(l10n.shortcutStepNotify),
                  WebNotificationsSection(
                    canTurnOff: false,
                    onChanged: (on) => setState(() => _notificationsOn = on),
                  ),
                  if (!_notificationsOn)
                    _hint(l10n.shortcutNotifyFirst)
                  else if (_serverTooOld)
                    _hint(l10n.shortcutServerOld, error: true)
                  else
                    ..._steps(heading),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _steps(Widget Function(String) heading) {
    final l10n = context.l10n;
    final places = ref.watch(placesProvider).value;
    if (places == null) return const [];
    if (places.isEmpty) {
      return [heading(l10n.shortcutStepPlace), Text(l10n.shortcutNoPlaces)];
    }
    final (place, trigger) = _target(places);
    final target = (placeId: place.id, trigger: trigger);
    return [
      heading(l10n.shortcutStepPlace),
      ..._placeStep(places, place, trigger),
      heading(l10n.shortcutStepLink),
      ..._linkStep(target),
      heading(l10n.shortcutStepMake),
      _list([
        l10n.shortcutMake1,
        l10n.shortcutMake2,
        l10n.shortcutMake3,
        l10n.shortcutMake4,
      ], numbered: true),
      heading(l10n.shortcutStepAuto),
      _list([
        switch (trigger) {
          LocationTrigger.arrive => l10n.shortcutAutoOpenArrive,
          LocationTrigger.leave => l10n.shortcutAutoOpenLeave,
        },
        l10n.shortcutAutoPlace(place.name),
        l10n.shortcutAutoConfirm,
        l10n.shortcutAutoLocked,
      ], numbered: true),
      _hint(l10n.shortcutAutoOld),
      heading(l10n.shortcutStepCheck),
      ..._checkStep(places),
      const SizedBox(height: Spacing.lg),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text(l10n.shortcutTrouble),
        children: [
          _list([
            l10n.shortcutTroubleLocation,
            l10n.shortcutTroubleInternet,
            l10n.shortcutTroubleQuiet,
            l10n.shortcutTroubleLimits,
            l10n.shortcutTroubleOwn,
          ]),
        ],
      ),
    ];
  }

  /// The chosen place and direction, or those of the newest location
  /// reminder (probably why this page was opened), or the first place.
  (Place, LocationTrigger) _target(List<Place> places) {
    final byId = {for (final p in places) p.id: p};
    Reminder? newest;
    for (final r
        in ref.watch(locationRemindersProvider).value ?? const <Reminder>[]) {
      if (!byId.containsKey(r.placeId)) continue;
      if (newest == null || r.updatedAt.isAfter(newest.updatedAt)) newest = r;
    }
    return (
      byId[_placeId] ?? byId[newest?.placeId] ?? places.first,
      _trigger ?? newest?.trigger ?? LocationTrigger.arrive,
    );
  }

  List<Widget> _placeStep(
    List<Place> places,
    Place place,
    LocationTrigger trigger,
  ) {
    final l10n = context.l10n;
    return [
      InputDecorator(
        decoration: InputDecoration(
          labelText: l10n.shortcutPlace,
          prefixIcon: const Icon(Icons.place_outlined),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: place.id,
            isDense: true,
            isExpanded: true,
            items: [
              for (final p in places)
                DropdownMenuItem(
                  value: p.id,
                  child: Text(p.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (id) => setState(() => _placeId = id),
          ),
        ),
      ),
      const SizedBox(height: Spacing.md),
      Text(l10n.locRemindWhen),
      const SizedBox(height: Spacing.xs),
      SegmentedButton<LocationTrigger>(
        showSelectedIcon: false,
        segments: [
          ButtonSegment(
            value: LocationTrigger.arrive,
            label: Text(l10n.locArrive),
          ),
          ButtonSegment(
            value: LocationTrigger.leave,
            label: Text(l10n.locLeave),
          ),
        ],
        selected: {trigger},
        onSelectionChanged: (value) => setState(() => _trigger = value.single),
      ),
      _hint(l10n.shortcutOnlySaved),
    ];
  }

  List<Widget> _linkStep(_Target target) {
    final l10n = context.l10n;
    if (_made[target] case final link?) {
      return [
        // A link reads left to right in Arabic too.
        SelectableText(
          link,
          textDirection: TextDirection.ltr,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: Spacing.sm),
        FilledButton.icon(
          icon: const Icon(Icons.copy),
          label: Text(l10n.copyLink),
          onPressed: () => _copy(link),
        ),
        _hint(l10n.shortcutLinkPrivate),
      ];
    }
    final had = (_links ?? const <PlaceLink>[]).any(
      (l) => (placeId: l.placeId, trigger: l.trigger) == target,
    );
    final onPressed = _busy ? null : () => _makeLink(target);
    return [
      if (had) ...[
        Text(l10n.shortcutHaveLink),
        const SizedBox(height: Spacing.sm),
        OutlinedButton.icon(
          icon: const Icon(Icons.link),
          label: Text(l10n.shortcutMakeNewLink),
          onPressed: onPressed,
        ),
      ] else
        FilledButton.icon(
          icon: const Icon(Icons.link),
          label: Text(l10n.shortcutMakeLink),
          onPressed: onPressed,
        ),
      if (_error case final error?) _hint(error, error: true),
    ];
  }

  /// Every link made, and when its shortcut last ran.
  List<Widget> _checkStep(List<Place> places) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final now = ref.read(clockProvider)();
    final names = {for (final p in places) p.id: p.name};
    return [
      Text(l10n.shortcutCheckText),
      for (final link in _links ?? const <PlaceLink>[])
        if (names[link.placeId] case final name?)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              link.calledAt == null
                  ? Icons.hourglass_empty
                  : Icons.check_circle_outline,
              color: link.calledAt == null ? null : scheme.primary,
            ),
            title: Text(switch (link.trigger) {
              LocationTrigger.arrive => l10n.locChipArrive(name),
              LocationTrigger.leave => l10n.locChipLeave(name),
            }),
            subtitle: Text(switch (link.calledAt) {
              null => l10n.shortcutNotRun,
              final at => l10n.shortcutLastRan(l10n.timeAgo(at, now)),
            }),
          ),
      const SizedBox(height: Spacing.sm),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          icon: const Icon(Icons.refresh),
          label: Text(l10n.shortcutCheckAgain),
          onPressed: _busy ? null : _load,
        ),
      ),
    ];
  }

  Widget _hint(String text, {bool error = false}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: Spacing.sm),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: error
              ? theme.colorScheme.error
              : theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _list(List<String> items, {bool numbered = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, text) in items.indexed)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 24, child: Text(numbered ? '${i + 1}.' : '•')),
              Expanded(child: Text(text)),
            ],
          ),
        ),
    ],
  );
}

/// In the settings of the web app: opens the guide. Only on an iPhone or
/// iPad (see `WebShell.isIos`).
class IphoneShortcutGuideTile extends StatelessWidget {
  const IphoneShortcutGuideTile({super.key});

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.my_location),
    title: Text(context.l10n.shortcutGuideTitle),
    subtitle: Text(context.l10n.shortcutGuideSubtitle),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => showIphoneShortcutGuide(context),
  );
}
