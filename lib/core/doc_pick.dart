import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import 'l10n.dart';
import 'theme.dart';

/// Un justificatif choisi (CIN, permis, diplôme…) : PDF, PNG ou JPG/JPEG.
class PickedDoc {
  final Uint8List bytes;
  final String name;

  /// 'pdf', 'png' ou 'jpg'
  final String ext;
  final String mime;
  const PickedDoc(this.bytes, this.name, this.ext, this.mime);
}

/// Le vrai type du fichier, d'après ses premiers octets (le nom peut mentir ou ne pas avoir d'extension)
String? docKindOf(Uint8List b) {
  if (b.length >= 4 && b[0] == 0x25 && b[1] == 0x50 && b[2] == 0x44 && b[3] == 0x46) return 'pdf'; // %PDF
  if (b.length >= 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return 'png';
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return 'jpg';
  return null;
}

/// Choisir un justificatif : photo (galerie ou appareil) ou fichier (PDF, PNG, JPG, JPEG).
/// Le type est vérifié sur le contenu ; une autre image lisible est convertie en JPG. null si annulé ou refusé.
Future<PickedDoc?> pickDocument(BuildContext context) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: Icon(Icons.photo_library_rounded, color: AppColors.primary),
          title: Text(tr('doc_pick_photo')),
          subtitle: const Text('JPG · JPEG · PNG'),
          onTap: () => Navigator.pop(ctx, 'photo'),
        ),
        ListTile(
          leading: const Icon(Icons.picture_as_pdf_rounded, color: AppColors.red),
          title: Text(tr('doc_pick_file')),
          subtitle: const Text('PDF · JPG · JPEG · PNG'),
          onTap: () => Navigator.pop(ctx, 'file'),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (choice == null) return null;
  FilePickerResult? res;
  try {
    res = choice == 'photo'
        ? await FilePicker.platform.pickFiles(type: FileType.image, withData: true)
        : await FilePicker.platform.pickFiles(
            type: FileType.custom,
            allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'PDF', 'JPG', 'JPEG', 'PNG'],
            withData: true);
  } catch (_) {
    // Certains téléphones refusent le filtre par extension : on ouvre tout, le contenu est vérifié ensuite
    res = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
  }
  final f = res?.files.firstOrNull;
  final bytes = f?.bytes;
  if (f == null || bytes == null) return null;
  final base = f.name.contains('.') ? f.name.substring(0, f.name.lastIndexOf('.')) : f.name;
  var kind = docKindOf(bytes);
  if (kind != null) {
    final mime = kind == 'pdf' ? 'application/pdf' : (kind == 'png' ? 'image/png' : 'image/jpeg');
    return PickedDoc(bytes, '$base.$kind', kind, mime);
  }
  // Autre image (WEBP, BMP…) : convertie en JPG si on sait la lire
  try {
    final pic = img.decodeImage(bytes);
    if (pic != null) {
      final jpg = Uint8List.fromList(img.encodeJpg(img.bakeOrientation(pic), quality: 85));
      return PickedDoc(jpg, '$base.jpg', 'jpg', 'image/jpeg');
    }
  } catch (_) {}
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('file_type'))));
  }
  return null;
}
