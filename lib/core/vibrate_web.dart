import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Fait vibrer le téléphone (Android Chrome). Sans effet sur iPhone (Safari ne le permet pas).
void vibratePattern(List<int> ms) {
  try {
    final nav = globalContext.getProperty<JSObject?>('navigator'.toJS);
    if (nav == null || !nav.has('vibrate')) return;
    nav.callMethod<JSAny?>('vibrate'.toJS, [for (final m in ms) m.toJS].toJS);
  } catch (_) {}
}
