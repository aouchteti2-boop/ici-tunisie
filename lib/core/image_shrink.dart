import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// Rend une photo plus légère avant l'envoi : 1600 px maximum de côté, JPEG qualité 80.
/// Une photo de téléphone (3 à 8 Mo) passe à environ 200-400 Ko : moins de place et des pages plus rapides.
/// Les PDF et les fichiers illisibles sont envoyés tels quels.
Future<(Uint8List, String)> shrinkForUpload(Uint8List bytes, String mime) async {
  if (!mime.startsWith('image/')) return (bytes, mime);
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return (bytes, mime);
    const maxSide = 1600;
    var pic = img.bakeOrientation(decoded);
    final big = pic.width > maxSide || pic.height > maxSide;
    if (big) {
      pic = pic.width >= pic.height
          ? img.copyResize(pic, width: maxSide, interpolation: img.Interpolation.average)
          : img.copyResize(pic, height: maxSide, interpolation: img.Interpolation.average);
    }
    final out = Uint8List.fromList(img.encodeJpg(pic, quality: 80));
    // Déjà petite et pas redimensionnée : on garde l'original si c'est plus léger
    if (!big && out.length >= bytes.length) return (bytes, mime);
    return (out, 'image/jpeg');
  } catch (_) {
    return (bytes, mime);
  }
}
