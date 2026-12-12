/// Écran d'appel natif (Android) : le téléphone sonne en plein écran, même verrouillé.
/// Sur le web, rien (fichier vide) : l'appel s'ouvre dans l'app comme avant.
export 'callkit_stub.dart' if (dart.library.io) 'callkit_io.dart';
