import 'package:flutter/widgets.dart';

import 'web_back_stub.dart'
    if (dart.library.js_interop) 'web_back_web.dart'
    as impl;

/// The browser's Back (and the iPhone's swipe from the edge) for the web
/// app (2.0.0). Flutter keeps a single history entry of its own and treats
/// pages without a name as invisible, so Back left the app, or on the
/// iPhone did nothing useful. Now each page the app opens adds an entry
/// (`taskwiseHistory` in web/index.html), and Back closes the top page.
///
/// - A page opened: an entry is added ([JsHistory.push]).
/// - A page closed inside the app (its back arrow, Flutter's own swipe): the
///   entry goes too ([JsHistory.popped]); the page script swallows that
///   step so it isn't taken for a Back.
/// - Back in the browser: the page script calls [onBrowserBack] with the
///   number of steps, and that many pages close. A page that refuses
///   (unsaved changes) gets its entry back.
/// - A new navigator (another design picked): the entries are dropped.
class WebBackObserver extends NavigatorObserver {
  WebBackObserver({JsHistory? history})
    : _history = history ?? impl.browserHistory() {
    _latest = this;
    _history?.listen(onBrowserBack);
  }

  /// One observer per design: the app's navigator for that design keeps it
  /// across builds.
  static WebBackObserver forDesign(Object design) =>
      _byDesign.putIfAbsent(design, WebBackObserver.new);

  static final _byDesign = <Object, WebBackObserver>{};

  final JsHistory? _history;

  /// The observer of the app's navigator now (the app builds a new one with
  /// each build; the page script only knows one callback).
  static WebBackObserver? _latest;

  /// Pages being closed because of a Back in the browser: their entries are
  /// gone already.
  static int _browserPops = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null) {
      // A navigator's first page: a fresh app (a new design).
      _latest = this;
      _history?.reset();
      return;
    }
    _history?.push();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _closed();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _closed();

  void _closed() {
    if (_browserPops > 0) {
      _browserPops--;
      return;
    }
    _history?.popped();
  }

  /// Back in the browser, [steps] entries at once.
  static Future<void> onBrowserBack(int steps) async {
    final observer = _latest;
    final navigator = observer?.navigator;
    if (observer == null || navigator == null) return;
    for (var i = 0; i < steps; i++) {
      _browserPops++;
      final closed = await navigator.maybePop();
      if (!closed) {
        // Nothing to close, or the page said no: its entry comes back.
        _browserPops--;
        observer._history?.push();
        return;
      }
    }
  }
}

/// The page script's side (web/index.html), or null outside the browser.
abstract class JsHistory {
  void push();
  void popped();
  void reset();

  /// [onBack] runs on each Back in the browser, with its number of steps.
  void listen(Future<void> Function(int steps) onBack);
}
