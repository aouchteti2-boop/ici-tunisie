import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/acting_shop.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../requests/requests_common.dart';
import 'reviews_common.dart';
import '../pro/pro_extras.dart' show pickAndUploadProPhoto, publicPhotoUrl;
import '../../core/glass.dart';

// C32 — Évaluer une prestation terminée
class ReviewFormScreen extends StatefulWidget {
  final String bookingId;
  final String proName;
  const ReviewFormScreen({super.key, required this.bookingId, required this.proName});
  @override
  State<ReviewFormScreen> createState() => _ReviewFormScreenState();
}

class _ReviewFormScreenState extends State<ReviewFormScreen> {
  final _comment = TextEditingController();
  int _rating = 5;
  bool _busy = false;
  String? _photo;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      final id = await supabase.rpc('submit_review', params: {
        'p_booking': widget.bookingId,
        'p_rating': _rating,
        'p_comment': _comment.text.trim().isEmpty ? null : _comment.text.trim(),
      });
      if (_photo != null && id is String) {
        try {
          await supabase.rpc('set_review_photo', params: {'p_kind': 'pro', 'p_review': id, 'p_path': _photo});
        } catch (_) {}
      }
      if (mounted) {
        showMsg(context, tr('review_thanks'));
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('rate_service'))),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            Text(widget.proName, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
            sectionTitle(context, tr('your_rating')),
            Center(child: StarPicker(value: _rating, onChanged: (v) => setState(() => _rating = v))),
            const SizedBox(height: 16),
            AppField(controller: _comment, label: tr('comment_opt'), maxLines: 4),
            if (_photo != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(publicPhotoUrl(_photo!), height: 140, fit: BoxFit.cover)),
              ),
            TextButton.icon(
              onPressed: () async {
                final p = await pickAndUploadProPhoto(context, 'reviews');
                if (p != null && mounted) setState(() => _photo = p);
              },
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(tr(_photo == null ? 'review_add_photo' : 'change_photo')),
            ),
            AppButton(label: tr('send_review'), loading: _busy, onPressed: _submit),
          ]),
        ),
      );
}

// P25 — Mes avis (professionnel) : réponse et signalement
class ProReviewsScreen extends StatefulWidget {
  const ProReviewsScreen({super.key});
  @override
  State<ProReviewsScreen> createState() => _ProReviewsScreenState();
}

class _ProReviewsScreenState extends State<ProReviewsScreen> {
  List<DbRow>? _items;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await supabase.from('reviews').select().eq('professional_id', myUid).eq('is_hidden', false).order('created_at', ascending: false);
      if (mounted) setState(() { _items = List<DbRow>.from(data); _failed = false; });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _reply(DbRow r) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('your_reply')),
        content: TextField(controller: ctrl, maxLines: 4, decoration: InputDecoration(labelText: tr('your_reply'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('send'))),
        ],
      ),
    );
    final text = ctrl.text.trim();
    ctrl.dispose();
    if (ok != true) return;
    try {
      await supabase.rpc('reply_review', params: {'p_review': r['id'], 'p_reply': text});
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bar = GlassAppBar(title: Text(tr('reviews')));
    if (_failed) return Scaffold(appBar: bar, body: Center(child: FilledButton(onPressed: _load, child: Text(tr('retry')))));
    final items = _items;
    if (items == null) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    final avg = items.isEmpty ? 0.0 : items.map((r) => (r['rating'] as num).toDouble()).reduce((a, b) => a + b) / items.length;
    return Scaffold(
      appBar: bar,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (items.isNotEmpty)
            Row(children: [
              Text(avg.toStringAsFixed(1), style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: AppColors.dark)),
              const SizedBox(width: 10),
              Stars(value: avg, size: 22),
              const SizedBox(width: 8),
              Text('(${items.length})', style: TextStyle(color: AppColors.textSecondary)),
            ]),
          if (items.isEmpty) SizedBox(height: 320, child: EmptyState(icon: Icons.star_border, message: tr('no_reviews'))),
          for (final r in items)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(14),
              decoration: cardBox(),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Stars(value: (r['rating'] as num).toDouble()),
                  const Spacer(),
                  Text(fmtDate(r['created_at'] as String?), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                ]),
                if (((r['comment'] as String?) ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(r['comment'] as String)),
                if (((r['reply'] as String?) ?? '').isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(tr('pro_reply'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                  Text(r['reply'] as String),
                ],
                Row(children: [
                  if (((r['reply'] as String?) ?? '').isEmpty) TextButton(onPressed: () => _reply(r), child: Text(tr('reply'))),
                  const Spacer(),
                  TextButton(onPressed: () => showReportDialog(context, type: 'review', targetId: r['id'] as String), child: Text(tr('report'))),
                ]),
              ]),
            ),
        ]),
      ),
    );
  }
}
