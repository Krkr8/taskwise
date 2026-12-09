import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../platform/web_shell.dart';
import '../common/top_bar.dart';
import '../tasks/labels.dart';

/// On the web: a banner at the top once the service worker has a new
/// version waiting ("A new version of Taskwise is ready. · Reload"), in the
/// update banner's style (`UpdateListener`), in every design. Wraps the
/// design's shell (see app.dart).
class NewVersionBar extends ConsumerStatefulWidget {
  const NewVersionBar({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<NewVersionBar> createState() => _NewVersionBarState();
}

class _NewVersionBarState extends ConsumerState<NewVersionBar> {
  StreamSubscription<void>? _sub;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _sub = ref.read(webShellProvider).newVersionReady.listen((_) => _show());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _show() {
    if (mounted) setState(() => _ready = true);
  }

  void _reload() {
    setState(() => _ready = false);
    ref.read(webShellProvider).reload();
  }

  @override
  Widget build(BuildContext context) => TopBar(
    color: topBannerColor(context),
    bar: _ready
        ? MaterialBanner(
            leading: const Icon(Icons.refresh),
            content: Text(context.l10n.newVersionReady),
            actions: [
              TextButton(
                onPressed: _reload,
                child: Text(context.l10n.newVersionReload),
              ),
            ],
          )
        : null,
    child: widget.child,
  );
}
