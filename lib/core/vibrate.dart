// Vibration du téléphone : navigator.vibrate sur le web (Android / Chrome), rien ailleurs
// (sur l'application installée, HapticFeedback suffit).
export 'vibrate_stub.dart' if (dart.library.js_interop) 'vibrate_web.dart';
