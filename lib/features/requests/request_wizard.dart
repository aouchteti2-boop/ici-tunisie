import 'package:ici_tunisie/core/lena_route.dart';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../addresses/addresses_screens.dart';
import '../catalog/catalog_repo.dart';
import 'requests_common.dart';
import '../../core/image_shrink.dart';
import '../../core/glass.dart';

class _Photo {
  final String path;
  final String name;
  final String mime;
  final int size;
  final Uint8List bytes;
  const _Photo(this.path, this.name, this.mime, this.size, this.bytes);
}

// C18 à C24 — Nouvelle demande de devis (1 à 5 professionnels)
class NewRequestScreen extends StatefulWidget implements AccountOnly {
  @override
  String get accountReason => 'acc_why_request';

  final List<DbRow> pros;
  final String? categoryId;
  /// Texte déjà écrit par le client (Houmti One Request)
  final String? initialDescription;
  const NewRequestScreen({super.key, required this.pros, this.categoryId, this.initialDescription});
  @override
  State<NewRequestScreen> createState() => _NewRequestScreenState();
}

class _NewRequestScreenState extends State<NewRequestScreen> {
  final String _uid = supabase.auth.currentUser!.id;
  final _type = TextEditingController();
  final _budget = TextEditingController();
  late final _desc = TextEditingController(text: widget.initialDescription ?? '');
  List<DbRow> _cats = [];
  List<DbRow> _subs = [];
  List<DbRow> _addrs = [];
  final List<_Photo> _photos = [];
  String? _cat;
  String? _sub;
  String? _addrId;
  String _urgency = 'flexible';
  DateTime? _date;
  String? _slot;
  bool _loading = true;
  bool _failed = false;
  String _error = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _type.dispose();
    _budget.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final ids = widget.pros.map((p) => p['user_id'] as String).toList();
      final sel = await supabase.from('professional_categories').select('user_id, category_id').inFilter('user_id', ids);
      final per = <String, Set<String>>{};
      for (final r in sel) {
        per.putIfAbsent(r['user_id'] as String, () => <String>{}).add(r['category_id'] as String);
      }
      Set<String>? common;
      for (final id in ids) {
        final s = per[id] ?? <String>{};
        common = common == null ? {...s} : common.intersection(s);
      }
      final all = await CatalogRepo.categories();
      final cats = all.where((c) => (common ?? <String>{}).contains(c['id'])).toList();
      String? cat;
      if (widget.categoryId != null && cats.any((c) => c['id'] == widget.categoryId)) {
        cat = widget.categoryId;
      } else if (cats.length == 1) {
        cat = cats.first['id'] as String;
      }
      final subs = cat == null ? <DbRow>[] : await CatalogRepo.subcategories(cat);
      await _loadAddresses();
      if (mounted) setState(() { _cats = cats; _cat = cat; _subs = subs; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _failed = true; _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _loadAddresses() async {
    final data = await supabase
        .from('addresses')
        .select('*, governorates(name_fr, name_ar), delegations(name_fr, name_ar)')
        .eq('user_id', _uid)
        .order('is_default', ascending: false)
        .order('created_at');
    final list = List<DbRow>.from(data);
    if (mounted) {
      setState(() {
        _addrs = list;
        if (_addrId == null || !list.any((a) => a['id'] == _addrId)) _addrId = list.isEmpty ? null : list.first['id'] as String;
      });
    }
  }

  Future<void> _pickCat(String? c) async {
    setState(() { _cat = c; _sub = null; _subs = []; });
    if (c == null) return;
    try {
      final subs = await CatalogRepo.subcategories(c);
      if (mounted) setState(() => _subs = subs);
    } catch (_) {}
  }

  Future<void> _addAddress() async {
    final saved = await Navigator.push<bool>(context, LenaRoute(builder: (_) => const AddressFormScreen()));
    if (saved == true) {
      try {
        await _loadAddresses();
      } catch (_) {}
    }
  }

  Future<void> _addPhoto() async {
    if (_photos.length >= 5) return;
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        withData: true,
      );
      if (!mounted) return;
      if (res == null || res.files.isEmpty) return;
      final f = res.files.first;
      final bytes = f.bytes;
      final nameExtension = f.name.contains('.') ? f.name.split('.').last : '';
      final ext = (f.extension ?? nameExtension).toLowerCase();
      if (bytes == null || !['jpg', 'jpeg', 'png', 'webp'].contains(ext)) {
        showMsg(context, tr('photo_formats'), error: true);
        return;
      }
      if (bytes.length > 20 * 1024 * 1024) {
        showMsg(context, tr('photo_too_big'), error: true);
        return;
      }
      final mime = ext == 'png' ? 'image/png' : (ext == 'webp' ? 'image/webp' : 'image/jpeg');
      final path = '$_uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
      setState(() => _busy = true);
      final light = await shrinkForUpload(bytes, mime);
      await supabase.storage.from('request-files').uploadBinary(path, light.$1, fileOptions: FileOptions(contentType: light.$2));
      if (mounted) setState(() => _photos.add(_Photo(path, f.name, mime, bytes.length, bytes)));
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removePhoto(_Photo p) async {
    setState(() => _photos.remove(p));
    try {
      await supabase.storage.from('request-files').remove([p.path]);
    } catch (_) {}
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: _date ?? now, firstDate: now, lastDate: now.add(const Duration(days: 180)));
    if (d != null) setState(() => _date = d);
  }

  String _addrLabel(DbRow a) {
    final del = nameOf(Map<String, dynamic>.from(a['delegations'] as Map));
    final label = (a['label'] as String?) ?? '';
    return '${label.isEmpty ? '' : '$label · '}${a['street']}, $del';
  }

  Future<void> _submit() async {
    final desc = _desc.text.trim();
    if (_cat == null || _addrId == null) {
      showMsg(context, tr('required'), error: true);
      return;
    }
    if (desc.length < 10) {
      showMsg(context, tr('desc_too_short'), error: true);
      return;
    }
    final addr = _addrs.firstWhere((a) => a['id'] == _addrId);
    final catName = nameOf(_cats.firstWhere((c) => c['id'] == _cat));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('recap')),
        content: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            kv(tr('request_to'), widget.pros.map((p) => p['business_name'] as String? ?? '').join(', ')),
            kv(tr('service_category'), catName),
            kv(tr('need_description'), desc),
            kv(tr('urgency'), tr('urg_$_urgency')),
            if (double.tryParse(_budget.text.trim().replaceAll(',', '.')) != null)
              kv(tr('budget_req'), '${_budget.text.trim()} ${tr('tnd')}'),
            kv(tr('intervention_address'), _addrLabel(addr)),
            if (_date != null) kv(tr('preferred_date'), fmtDate(_date!.toIso8601String()) + (_slot == null ? '' : ' · ${tr('slot_$_slot')}')),
            if (_photos.isNotEmpty) kv(tr('photos_section'), '${_photos.length}'),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('send_request'))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final id = await RequestsRepo.createQuote(
        categoryId: _cat!,
        subcategoryId: _sub,
        serviceType: _type.text,
        description: desc,
        urgency: _urgency,
        address: addr,
        date: _date,
        slot: _date == null ? null : _slot,
        proIds: widget.pros.map((p) => p['user_id'] as String).toList(),
        attachments: [for (final p in _photos) {'path': p.path, 'name': p.name, 'mime': p.mime, 'size': p.size}],
      );
      final budget = double.tryParse(_budget.text.trim().replaceAll(',', '.'));
      if (budget != null && budget > 0) {
        try {
          await supabase.rpc('set_request_budget', params: {'p_request': id, 'p_budget': budget});
        } catch (_) {}
      }
      final row = await supabase.from('requests').select('number').eq('id', id).single();
      if (!mounted) return;
      Navigator.pushReplacement(context, LenaRoute(builder: (_) => RequestSentScreen(number: row['number'] as String)));
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bar = GlassAppBar(title: Text(tr('new_request')));
    if (_loading) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    if (_failed) {
      return Scaffold(
        appBar: bar,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(tr('error_generic')),
              const SizedBox(height: 12),
              SelectableText(_error, style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              FilledButton(onPressed: () { setState(() { _failed = false; _loading = true; }); _init(); }, child: Text(tr('retry'))),
            ]),
          ),
        ),
      );
    }
    if (_cats.isEmpty) return Scaffold(appBar: bar, body: EmptyState(icon: Icons.category_outlined, message: tr('no_common_category')));
    return Scaffold(
      appBar: bar,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Text(tr('request_to'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final p in widget.pros) Chip(avatar: const Icon(Icons.person_rounded, size: 18), label: Text((p['business_name'] as String?) ?? ''))]),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _cat,
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('service_category')),
            items: [for (final c in _cats) DropdownMenuItem(value: c['id'] as String, child: Text(nameOf(c)))],
            onChanged: _pickCat,
          ),
          const SizedBox(height: 14),
          if (_subs.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              key: ValueKey('sub-$_cat'),
              initialValue: _sub,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('service_subcategory')),
              items: [for (final s in _subs) DropdownMenuItem(value: s['id'] as String, child: Text(nameOf(s)))],
              onChanged: (v) => setState(() => _sub = v),
            ),
            const SizedBox(height: 14),
          ],
          AppField(controller: _type, label: tr('service_type_opt')),
          AppField(controller: _desc, label: tr('need_description'), maxLines: 5),
          AppField(controller: _budget, label: tr('budget_req_opt'), keyboard: const TextInputType.numberWithOptions(decimal: true)),
          Text(tr('urgency'), style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: [for (final u in ['flexible', 'soon', 'urgent']) ButtonSegment(value: u, label: Text(tr('urg_$u')))],
            selected: {_urgency},
            onSelectionChanged: (s) => setState(() => _urgency = s.first),
          ),
          sectionTitle(context, tr('photos_section')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in _photos)
              Stack(children: [
                ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(p.bytes, width: 72, height: 72, fit: BoxFit.cover)),
                PositionedDirectional(top: 0, end: 0, child: InkWell(onTap: () => _removePhoto(p), child: const CircleAvatar(radius: 11, backgroundColor: Colors.black54, child: Icon(Icons.close_rounded, size: 14, color: Colors.white)))),
              ]),
            if (_photos.length < 5)
              InkWell(
                onTap: _busy ? null : _addPhoto,
                child: Container(width: 72, height: 72, decoration: cardBox(), child: Icon(Icons.photo_camera_outlined, color: AppColors.primary)),
              ),
          ]),
          sectionTitle(context, tr('intervention_address')),
          if (_addrs.isNotEmpty)
            DropdownButtonFormField<String>(
              initialValue: _addrId,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('choose_address')),
              items: [for (final a in _addrs) DropdownMenuItem(value: a['id'] as String, child: Text(_addrLabel(a), overflow: TextOverflow.ellipsis))],
              onChanged: (v) => setState(() => _addrId = v),
            ),
          TextButton.icon(onPressed: _addAddress, icon: const Icon(Icons.add_location_alt_outlined), label: Text(tr('add_address'))),
          sectionTitle(context, tr('preferred_date')),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: _pickDate, icon: const Icon(Icons.calendar_month_rounded), label: Text(_date == null ? tr('preferred_date') : fmtDate(_date!.toIso8601String())))),
            if (_date != null) IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() { _date = null; _slot = null; })),
          ]),
          if (_date != null) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              for (final s in ['morning', 'afternoon', 'evening'])
                ChoiceChip(label: Text(tr('slot_$s')), selected: _slot == s, onSelected: (v) => setState(() => _slot = v ? s : null)),
            ]),
          ],
          const SizedBox(height: 24),
          AppButton(label: tr('send_request'), loading: _busy, onPressed: _submit),
        ]),
      ),
    );
  }
}

// C24 — Demande envoyée
class RequestSentScreen extends StatelessWidget {
  final String number;
  const RequestSentScreen({super.key, required this.number});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.elasticOut,
                  builder: (context, v, child) => Transform.scale(scale: v, child: child),
                  child: Container(
                    width: 110,
                    height: 110,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: Color(0x55E62117), blurRadius: 30, offset: Offset(0, 12))],
                    ),
                    child: Icon(Icons.check_rounded, size: 70, color: AppColors.onPrimary),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              FadeSlideIn(delayMs: 200, child: Text(tr('request_sent'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900))),
              const SizedBox(height: 8),
              Text('${tr('request_number')} : $number', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 8),
              Center(child: statusChip('rs', 'submitted')),
              const SizedBox(height: 32),
              AppButton(label: tr('view_requests'), onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst)),
            ]),
          ),
        ),
      );
}
