import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Après lecture du partage (?title=&text=&url=), on enlève ces paramètres de l'adresse :
/// un rafraîchissement ne refait pas la même demande.
void cleanShareUrl() {
  try {
    final loc = globalContext.getProperty<JSObject>('location'.toJS);
    final path = (loc.getProperty<JSString>('pathname'.toJS)).toDart;
    final hash = (loc.getProperty<JSString>('hash'.toJS)).toDart;
    final hist = globalContext.getProperty<JSObject>('history'.toJS);
    hist.callMethod<JSAny?>('replaceState'.toJS, [null, ''.toJS, '$path$hash'.toJS].toJS);
  } catch (_) {}
}

String _ua() {
  try {
    final nav = globalContext.getProperty<JSObject>('navigator'.toJS);
    return nav.getProperty<JSString>('userAgent'.toJS).toDart;
  } catch (_) {
    return '';
  }
}

/// Navigateur Android (Chrome) : on peut proposer d'installer Lena pour la voir dans « Partager »
bool get isAndroidBrowser => _ua().contains('Android');

/// Lena est déjà installée comme application (PWA)
bool get isInstalledPwa {
  try {
    final mm = globalContext.callMethod<JSObject>('matchMedia'.toJS, ['(display-mode: standalone)'.toJS]);
    return mm.getProperty<JSBoolean>('matches'.toJS).toDart;
  } catch (_) {
    return false;
  }
}
