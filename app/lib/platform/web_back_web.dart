import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'web_back.dart';

/// `window.taskwiseHistory` from web/index.html, if the page has it.
JsHistory? browserHistory() {
  final page = globalContext.getProperty<JSObject?>('taskwiseHistory'.toJS);
  return page == null ? null : _PageHistory(page);
}

class _PageHistory implements JsHistory {
  _PageHistory(this._page);

  final JSObject _page;

  @override
  void push() => _page.callMethod<JSAny?>('push'.toJS);

  @override
  void popped() => _page.callMethod<JSAny?>('popped'.toJS);

  @override
  void reset() => _page.callMethod<JSAny?>('reset'.toJS);

  @override
  void listen(Future<void> Function(int steps) onBack) {
    globalContext.setProperty(
      'taskwiseBack'.toJS,
      ((JSNumber steps) {
        onBack(steps.toDartInt);
      }).toJS,
    );
  }
}
