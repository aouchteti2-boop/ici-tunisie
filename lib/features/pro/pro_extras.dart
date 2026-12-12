import 'package:ici_tunisie/core/lena_route.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/acting_shop.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../geo/geo_picker.dart';
import '../map/position_picker.dart';
import 'pro_errors.dart';
import 'pro_screens.dart';
import '../../core/art.dart';
import '../../core/image_shrink.dart';
import '../../core/glass.dart';
import '../plus/quartier_plus.dart' show addBeforeAfter;

const _bucket = 'pro-portfolio';

String publicPhotoUrl(String path) => supabase.storage.from(_bucket).getPublicUrl(path);

/// Choisit une photo (JPG/PNG/WEBP, 5 Mo max) et l'envoie dans le dossier public du professionnel.
/// Retourne le chemin enregistré, ou null (annulation ou erreur déjà affichée).
Future<String?> pickAndUploadProPhoto(BuildContext context, String folder) => _pickAndUpload(context, folder);

/// Supprime une photo du dossier public du professionnel (sans message en cas d'échec).
Future<void> removeProPhotoQuietly(String? path) => _removeQuietly(path);

Future<String?> _pickAndUpload(BuildContext context, String folder) async {
  try {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) {
      if (context.mounted) showMsg(context, tr('error_generic'), error: true);
      return null;
    }
    final res = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
      withData: true,
    );
    if (!context.mounted) return null;
    if (res == null || res.files.isEmpty) return null;

    final f = res.files.first;
    final bytes = f.bytes;
    final nameExtension = f.name.contains('.') ? f.name.split('.').last : '';
    final ext = (f.extension ?? nameExtension).toLowerCase();
    if (bytes == null || !['jpg', 'jpeg', 'png', 'webp'].contains(ext)) {
      showMsg(context, tr('photo_formats'), error: true);
      return null;
    }
    if (bytes.length > 20 * 1024 * 1024) {
      showMsg(context, tr('photo_too_big'), error: true);
      return null;
    }
    final mime = ext == 'png'
        ? 'image/png'
        : (ext == 'webp' ? 'image/webp' : 'image/jpeg');
    final path = '$uid/$folder/${DateTime.now().millisecondsSinceEpoch}.$ext';
    final light = await shrinkForUpload(bytes, mime);
    await supabase.storage.from(_bucket).uploadBinary(path, light.$1, fileOptions: FileOptions(contentType: light.$2));
    return path;
  } catch (e) {
    if (context.mounted) showMsg(context, proErrMsg(e), error: true);
    return null;
  }
}

Future<void> _removeQuietly(String? path) async {
  if (path == null) return;
  try {
    await supabase.storage.from(_bucket).remove([path]);
  } catch (_) {}
}

// P20 — Portfolio : photos de réalisations
class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({super.key});
  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends State<PortfolioScreen> {
  final String _uid = myUid;
  List<DbRow>? _items;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await supabase.from('portfolio_items').select().eq('user_id', _uid).order('created_at', ascending: false);
      if (mounted) setState(() { _items = List<DbRow>.from(data); _failed = false; });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _add() async {
    final path = await _pickAndUpload(context, 'portfolio');
    if (path == null) return;
    setState(() => _busy = true);
    try {
      await supabase.from('portfolio_items').insert({'user_id': _uid, 'storage_path': path});
      await _load();
    } catch (e) {
      await _removeQuietly(path);
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(DbRow item) async {
    final caption = TextEditingController(text: (item['caption'] as String?) ?? '');
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(publicPhotoUrl(item['storage_path'] as String), height: 200, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.image_outlined, size: 64)),
          ),
          const SizedBox(height: 12),
          TextField(controller: caption, decoration: InputDecoration(labelText: tr('caption'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: Text(tr('delete'), style: const TextStyle(color: AppColors.error))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, 'save'), child: Text(tr('save'))),
        ],
      ),
    );
    final text = caption.text.trim();
    caption.dispose();
    if (action == null) return;
    try {
      if (action == 'save') {
        await supabase.from('portfolio_items').update({'caption': text.isEmpty ? null : text}).eq('id', item['id']);
      } else {
        await supabase.from('portfolio_items').delete().eq('id', item['id']);
        await _removeQuietly(item['storage_path'] as String);
        await _removeQuietly(item['before_path'] as String?);
      }
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('portfolio')), actions: [
        TextButton.icon(
          onPressed: _busy
              ? null
              : () async {
                  if (await addBeforeAfter(context)) _load();
                },
          icon: const Icon(Icons.compare_rounded),
          label: Text(tr('ba_add')),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(onPressed: _busy ? null : _add, icon: const Icon(Icons.photo_camera_outlined), label: Text(tr('add_photo'))),
      body: _failed
          ? Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
          : items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? EmptyState(icon: Icons.photo_library_outlined, message: tr('no_photos'))
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 8, crossAxisSpacing: 8),
                      itemCount: items.length,
                      itemBuilder: (_, i) => InkWell(
                        onTap: () => _open(items[i]),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(publicPhotoUrl(items[i]['storage_path'] as String), fit: BoxFit.cover, errorBuilder: (_, __, ___) => ColoredBox(color: AppColors.border, child: Icon(Icons.image_outlined))),
                        ),
                      ),
                    ),
    );
  }
}

// P19 — Zones de travail (modifiables après approbation, au moins une zone)
class ZonesScreen extends StatefulWidget {
  const ZonesScreen({super.key});
  @override
  State<ZonesScreen> createState() => _ZonesScreenState();
}

class _ZonesScreenState extends State<ZonesScreen> {
  final String _uid = myUid;
  List<DbRow>? _areas;
  bool _failed = false;
  bool _nationwide = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await supabase
          .from('professional_areas')
          .select('*, governorates(name_fr, name_ar), delegations(name_fr, name_ar)')
          .eq('user_id', _uid);
      final me = await supabase.from('professional_profiles').select('nationwide').eq('user_id', _uid).maybeSingle();
      if (mounted) {
        setState(() {
          _areas = List<DbRow>.from(data);
          _nationwide = me?['nationwide'] == true;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _add() async {
    int? g;
    int? d;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(24, 8, 24, 24 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          GeoPicker(requireDelegation: false, onChanged: (gg, dd) { g = gg; d = dd; }),
          AppButton(label: tr('confirm'), onPressed: () => Navigator.pop(ctx, true)),
        ]),
      ),
    );
    if (ok != true || g == null) return;
    try {
      await supabase.from('professional_areas').insert({'user_id': _uid, 'governorate_id': g, 'delegation_id': d});
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _remove(String id) async {
    try {
      await supabase.from('professional_areas').delete().eq('id', id);
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _setNationwide(bool v) async {
    setState(() => _nationwide = v);
    try {
      await supabase.rpc('set_nationwide', params: {'p_on': v});
      if (mounted) showMsg(context, tr(v ? 'nw_on_done' : 'nw_off_done'));
    } catch (e) {
      if (mounted) {
        setState(() => _nationwide = !v);
        showMsg(context, proErrMsg(e), error: true);
      }
    }
  }

  String _label(DbRow a) {
    final gov = nameOf(Map<String, dynamic>.from(a['governorates'] as Map));
    if (a['delegations'] == null) return '$gov (${tr('whole_governorate')})';
    return '${nameOf(Map<String, dynamic>.from(a['delegations'] as Map))}, $gov';
  }

  @override
  Widget build(BuildContext context) {
    final areas = _areas;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('areas_section'))),
      floatingActionButton: _nationwide
          ? null
          : FloatingActionButton.extended(onPressed: _add, icon: const Icon(Icons.add_location_alt_outlined), label: Text(tr('add_area'))),
      body: _failed
          ? Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
          : areas == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 8, 16, 96), children: [
                  // Deux choix simples : toute la Tunisie (en ligne, livraison nationale) ou mes quartiers
                  Text(tr('nw_question'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                  const SizedBox(height: 10),
                  for (final v in const [true, false])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Material(
                        color: _nationwide == v ? const Color(0xFF1565D8).withValues(alpha: 0.08) : AppColors.card,
                        borderRadius: BorderRadius.circular(18),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () {
                            if (_nationwide != v) _setNationwide(v);
                          },
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                  color: _nationwide == v ? const Color(0xFF1565D8) : AppColors.border, width: _nationwide == v ? 2 : 1.5),
                            ),
                            child: Row(children: [
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                    color: v ? const Color(0xFFF2551D) : const Color(0xFF1565D8), borderRadius: BorderRadius.circular(14)),
                                child: Icon(v ? Icons.public_rounded : Icons.place_rounded, color: Colors.white),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(tr(v ? 'nw_all' : 'nw_local'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
                                  Text(tr(v ? 'nw_all_sub' : 'nw_local_sub'),
                                      style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                                ]),
                              ),
                              if (_nationwide == v) const Icon(Icons.check_circle_rounded, color: Color(0xFF1565D8)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  if (!_nationwide) ...[
                    const SizedBox(height: 6),
                    Text(tr('nw_my_areas'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (areas.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(tr('nw_no_areas'), style: TextStyle(color: AppColors.textSecondary)),
                      ),
                  ],
                  if (!_nationwide)
                  for (final a in areas)
                    ListTile(
                      leading: const ArtIcon(Icons.place_outlined),
                      title: Text(_label(a)),
                      trailing: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => _remove(a['id'] as String)),
                    ),
                ]),
    );
  }
}

// P27 — Profil public : photo et description (le reste demande une nouvelle validation)
class PublicProfileScreen extends StatefulWidget {
  const PublicProfileScreen({super.key});
  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  final String _uid = myUid;
  final _desc = TextEditingController();
  DbRow? _pro;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _desc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final pro = await ensureProRow();
      if (mounted) setState(() { _pro = pro; _desc.text = (pro['description'] as String?) ?? ''; _failed = false; });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _changePhoto() async {
    final path = await _pickAndUpload(context, 'avatar');
    if (path == null) return;
    final old = _pro?['photo_path'] as String?;
    setState(() => _busy = true);
    try {
      await supabase.from('professional_profiles').update({'photo_path': path}).eq('user_id', _uid);
      await _removeQuietly(old);
      await _load();
    } catch (e) {
      await _removeQuietly(path);
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final text = _desc.text.trim();
    if (text.isEmpty) {
      showMsg(context, tr('required'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await supabase.from('professional_profiles').update({'description': text}).eq('user_id', _uid);
      if (mounted) showMsg(context, tr('saved'));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bar = GlassAppBar(title: Text(tr('public_profile')));
    if (_failed) return Scaffold(appBar: bar, body: Center(child: FilledButton(onPressed: _load, child: Text(tr('retry')))));
    final pro = _pro;
    if (pro == null) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    final photo = pro['photo_path'] as String?;
    return Scaffold(
      appBar: bar,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          Center(
            child: CircleAvatar(
              radius: 52,
              backgroundColor: AppColors.primary.withValues(alpha: 0.1),
              backgroundImage: photo == null ? null : NetworkImage(publicPhotoUrl(photo)),
              child: photo == null ? Icon(Icons.person_rounded, size: 48, color: AppColors.primary) : null,
            ),
          ),
          const SizedBox(height: 8),
          TextButton.icon(onPressed: _busy ? null : _changePhoto, icon: const Icon(Icons.photo_camera_outlined), label: Text(tr('change_photo'))),
          const SizedBox(height: 8),
          Text((pro['business_name'] as String?) ?? '', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
          const SizedBox(height: 16),
          AppField(controller: _desc, label: tr('description'), maxLines: 5),
          AppButton(label: tr('save'), loading: _busy, onPressed: _save),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const ArtIcon(Icons.location_on_outlined),
            title: Text(tr('set_position')),
            subtitle: Text(pro['latitude'] == null ? tr('position_none') : tr('position_set')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              await Navigator.push(context, LenaRoute(builder: (_) => const PositionPickerScreen()));
              _load();
            },
          ),
          const SizedBox(height: 8),
          Text(tr('sensitive_note'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ]),
      ),
    );
  }
}
