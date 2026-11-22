import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'community_repo.dart';

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  List<Map<String, dynamic>>? _posts;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await supabase
          .from('community_posts')
          .select('id, author_id, kind, title, body, image_path, created_at')
          .eq('status', 'approved')
          .order('created_at', ascending: false)
          .limit(50);
      if (!mounted) return;
      setState(() {
        _posts = List<Map<String, dynamic>>.from(rows);
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _compose() async {
    final title = TextEditingController();
    final body = TextEditingController();
    var kind = 'recommendation';
    final form = GlobalKey<FormState>();
    final data = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(tr('community_create')),
          content: Form(
            key: form,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                DropdownButtonFormField<String>(
                  initialValue: kind,
                  decoration: InputDecoration(labelText: tr('community_type')),
                  items: [
                    for (final value in [
                      'recommendation',
                      'event',
                      'question',
                      'offer'
                    ])
                      DropdownMenuItem(
                          value: value, child: Text(tr('community_$value'))),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => kind = value ?? kind),
                ),
                TextFormField(
                  controller: title,
                  maxLength: 120,
                  decoration: InputDecoration(labelText: tr('community_title')),
                  validator: (value) =>
                      (value?.trim().length ?? 0) < 2 ? tr('required') : null,
                ),
                TextFormField(
                  controller: body,
                  maxLength: 3000,
                  minLines: 3,
                  maxLines: 6,
                  decoration: InputDecoration(labelText: tr('community_body')),
                  validator: (value) =>
                      (value?.trim().length ?? 0) < 3 ? tr('required') : null,
                ),
                Text(tr('community_moderation'),
                    style: const TextStyle(
                        color: AppColors.textSecondary, fontSize: 12)),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(tr('cancel'))),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(dialogContext, {
                    'kind': kind,
                    'title': title.text.trim(),
                    'body': body.text.trim(),
                  });
                }
              },
              child: Text(tr('send')),
            ),
          ],
        ),
      ),
    );
    title.dispose();
    body.dispose();
    if (data == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await CommunityRepo.createPost(
        kind: data['kind']!,
        title: data['title']!,
        body: data['body']!,
      );
      if (mounted) showMsg(context, tr('community_submitted'));
    } catch (e) {
      if (mounted) showMsg(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('community'))),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _busy ? null : _compose,
          icon: const Icon(Icons.add),
          label: Text(tr('community_create')),
        ),
        body: _failed
            ? Center(
                child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
            : _posts == null
                ? const Center(child: CircularProgressIndicator())
                : _posts!.isEmpty
                    ? Center(child: Text(tr('community_empty')))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            for (final post in _posts!)
                              Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Chip(
                                          label: Text(
                                              tr('community_${post['kind']}'))),
                                      Text(post['title'] as String,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                  fontWeight: FontWeight.w800)),
                                      const SizedBox(height: 8),
                                      Text(post['body'] as String),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
      );
}
