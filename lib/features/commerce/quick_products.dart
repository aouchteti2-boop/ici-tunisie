// Ajout rapide de produits : plusieurs photos d'un coup, liste collée (WhatsApp, Excel, notes…),
// ou lignes vides à remplir. Tout est enregistré en une seule fois.
import 'package:file_picker/file_picker.dart';
import '../../core/acting_shop.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;
import '../../core/config.dart';
import '../../core/glass.dart';
import '../../core/image_shrink.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../pro/pro_errors.dart';
import '../pro/pro_extras.dart' show publicPhotoUrl;

class _Row {
  final name = TextEditingController();
  final price = TextEditingController();
  final stock = TextEditingController();
  String? photo; // chemin dans le stockage une fois envoyée
  bool uploading = false;
  bool failed = false;

  bool get empty => name.text.trim().isEmpty && price.text.trim().isEmpty && photo == null;
  void dispose() {
    name.dispose();
    price.dispose();
    stock.dispose();
  }
}

/// Lit une ligne « Lait Délice 1L 1,350 » ou « Lait Délice 1L ; 1.350 ; 20 » ou « Pain 0.200 x50 ».
(String, String, String)? parseProductLine(String line) {
  var l = line.trim().replaceAll(RegExp(r'^[-•*\d]+[.)]\s+'), '');
  if (l.isEmpty) return null;
  final num = RegExp(r'^\d+([.,]\d{1,3})?$');
  // Séparateurs explicites (Excel colle des tabulations)
  final parts = l.split(RegExp(r'\s*[;\t|]\s*')).where((p) => p.trim().isNotEmpty).toList();
  if (parts.length >= 2 && num.hasMatch(parts[1].replaceAll(RegExp(r'\s*(dt|tnd|د\.ت)$', caseSensitive: false), ''))) {
    final price = parts[1].replaceAll(RegExp(r'\s*(dt|tnd|د\.ت)$', caseSensitive: false), '');
    final stock = parts.length >= 3 ? parts[2].replaceAll(RegExp(r'[^\d]'), '') : '';
    return (parts[0].trim(), price, stock);
  }
  // Sinon : le dernier nombre est le prix (un « x20 » à la fin = stock)
  var stock = '';
  final st = RegExp(r'\s+[xX×]\s*(\d{1,6})$').firstMatch(l);
  if (st != null) {
    stock = st.group(1)!;
    l = l.substring(0, st.start);
  }
  l = l.replaceAll(RegExp(r'\s*(dt|tnd|د\.ت)\s*$', caseSensitive: false), '');
  final m = RegExp(r'^(.*?)[\s:=-]+(\d+(?:[.,]\d{1,3})?)$').firstMatch(l);
  if (m == null) return (l, '', stock);
  return (m.group(1)!.trim(), m.group(2)!, stock);
}

class QuickAddProductsScreen extends StatefulWidget {
  const QuickAddProductsScreen({super.key});
  @override
  State<QuickAddProductsScreen> createState() => _QuickAddProductsScreenState();
}

class _QuickAddProductsScreenState extends State<QuickAddProductsScreen> {
  final List<_Row> _rows = [_Row(), _Row(), _Row()];
  final _defaultStock = TextEditingController(text: '10');
  bool _saving = false;

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    _defaultStock.dispose();
    super.dispose();
  }

  void _clearEmptyStart() {
    // Les 3 lignes vides de départ disparaissent dès qu'on importe quelque chose
    if (_rows.every((r) => r.empty)) {
      for (final r in _rows) {
        r.dispose();
      }
      _rows.clear();
    }
  }

  Future<void> _pickPhotos() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    final res = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: true, withData: true);
    if (res == null || res.files.isEmpty || !mounted) return;
    final files = res.files.where((f) => f.bytes != null).take(60).toList();
    setState(() {
      _clearEmptyStart();
      for (final _ in files) {
        _rows.add(_Row()..uploading = true);
      }
    });
    final start = _rows.length - files.length;
    for (var i = 0; i < files.length; i++) {
      final row = _rows[start + i];
      final f = files[i];
      try {
        final ext = (f.extension ?? 'jpg').toLowerCase();
        final mime = ext == 'png' ? 'image/png' : (ext == 'webp' ? 'image/webp' : 'image/jpeg');
        final light = await shrinkForUpload(f.bytes!, mime);
        final path = '$uid/products/${DateTime.now().millisecondsSinceEpoch}_$i.${light.$2 == 'image/png' ? 'png' : light.$2 == 'image/webp' ? 'webp' : 'jpg'}';
        await supabase.storage.from('pro-portfolio').uploadBinary(path, light.$1, fileOptions: FileOptions(contentType: light.$2));
        row.photo = path;
      } catch (_) {
        row.failed = true;
      }
      row.uploading = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _paste() async {
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('qa_paste')),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('qa_paste_hint'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            const SizedBox(height: 8),
            TextField(
              controller: c,
              autofocus: true,
              minLines: 8,
              maxLines: 14,
              decoration: const InputDecoration(
                hintText: 'Lait Délice 1L 1.350\nPain 0.200 x50\nHuile Safia 1L ; 5.900 ; 12',
                border: OutlineInputBorder(),
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('qa_paste_go'))),
        ],
      ),
    );
    c.dispose();
    if (text == null || text.trim().isEmpty || !mounted) return;
    final lines = text.split(RegExp(r'\r?\n')).map(parseProductLine).whereType<(String, String, String)>().take(300).toList();
    if (lines.isEmpty) return;
    setState(() {
      _clearEmptyStart();
      for (final (name, price, stock) in lines) {
        final r = _Row();
        r.name.text = name;
        r.price.text = price;
        r.stock.text = stock;
        _rows.add(r);
      }
    });
    showMsg(context, tr('qa_pasted').replaceAll('{n}', '${lines.length}'));
  }

  Future<void> _save() async {
    final rows = _rows.where((r) => !r.empty).toList();
    if (rows.isEmpty) {
      showMsg(context, tr('qa_nothing'), error: true);
      return;
    }
    if (rows.any((r) => r.uploading)) {
      showMsg(context, tr('qa_wait_photos'), error: true);
      return;
    }
    final defStock = int.tryParse(_defaultStock.text.trim()) ?? 0;
    final bad = <int>[];
    final data = <Map<String, dynamic>>[];
    final uid = myUid;
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      final name = r.name.text.trim();
      final priceText = r.price.text.trim().replaceAll(',', '.');
      final price = double.tryParse(priceText);
      final stock = r.stock.text.trim().isEmpty ? defStock : int.tryParse(r.stock.text.trim());
      if (name.isEmpty || name.length > 120 || price == null || price < 0 ||
          !RegExp(r'^\d+(\.\d{1,3})?$').hasMatch(priceText) || stock == null || stock < 0 || stock > 1000000) {
        bad.add(_rows.indexOf(r) + 1);
        continue;
      }
      data.add({'commerce_id': uid, 'title': name, 'price': price, 'stock': stock, 'image_path': r.photo});
    }
    if (bad.isNotEmpty) {
      showMsg(context, tr('qa_bad_rows').replaceAll('{rows}', bad.take(10).join(', ')), error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      for (var i = 0; i < data.length; i += 50) {
        await supabase.from('commerce_products').insert(data.sublist(i, i + 50 > data.length ? data.length : i + 50));
      }
      if (!mounted) return;
      showMsg(context, tr('qa_saved').replaceAll('{n}', '${data.length}'));
      Navigator.pop(context, data.length);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showMsg(context, proErrMsg(e), error: true);
      }
    }
  }

  Widget _rowTile(int i) {
    final r = _rows[i];
    return Card(
      key: ObjectKey(r),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 56,
            height: 56,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: r.uploading
                  ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
                  : r.photo != null
                      ? Image.network(publicPhotoUrl(r.photo!), fit: BoxFit.cover)
                      : Container(
                          color: AppColors.surface,
                          child: Icon(r.failed ? Icons.broken_image_outlined : Icons.inventory_2_outlined,
                              color: r.failed ? AppColors.error : AppColors.textSecondary),
                        ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(children: [
              TextField(
                controller: r.name,
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(isDense: true, counterText: '', labelText: '${i + 1}. ${tr('product_name')}'),
              ),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: r.price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(isDense: true, labelText: tr('qa_price'), suffixText: 'DT'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: r.stock,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(isDense: true, labelText: tr('product_stock'), hintText: _defaultStock.text),
                  ),
                ),
              ]),
            ]),
          ),
          IconButton(
            tooltip: tr('delete'),
            icon: const Icon(Icons.close_rounded),
            onPressed: () => setState(() => _rows.removeAt(i).dispose()),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filled = _rows.where((r) => !r.empty).length;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('qa_title'))),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Row(children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _saving ? null : _pickPhotos,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(tr('qa_photos'), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _saving ? null : _paste,
                  icon: const Icon(Icons.content_paste_rounded),
                  label: Text(tr('qa_paste'), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Row(children: [
              Expanded(child: Text(tr('qa_default_stock'), style: TextStyle(color: AppColors.textSecondary, fontSize: 13))),
              SizedBox(
                width: 70,
                child: TextField(
                  controller: _defaultStock,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(isDense: true),
                ),
              ),
            ]),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(8, 8, 8, 16), children: [
              for (var i = 0; i < _rows.length; i++) _rowTile(i),
              TextButton.icon(
                onPressed: () => setState(() => _rows.add(_Row())),
                icon: const Icon(Icons.add_rounded),
                label: Text(tr('qa_add_row')),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: AppButton(
              label: tr('qa_save').replaceAll('{n}', '$filled'),
              icon: Icons.save_rounded,
              loading: _saving,
              onPressed: filled == 0 ? null : _save,
            ),
          ),
        ]),
      ),
    );
  }
}
