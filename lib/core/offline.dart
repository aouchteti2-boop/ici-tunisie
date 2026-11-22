import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';

class OfflineQueue {
  static const _key = 'houmti_offline_queue';

  static Future<void> enqueue({
    required String entity,
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList(_key) ?? <String>[];
    values.add(jsonEncode({
      'entity': entity,
      'operation': operation,
      'payload': payload,
      'created_at': DateTime.now().toIso8601String(),
    }));
    await prefs.setStringList(_key, values);

    try {
      await supabase.rpc('enqueue_offline_action', params: {
        'p_entity': entity,
        'p_operation': operation,
        'p_payload': payload,
      });
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>> pending() async {
    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList(_key) ?? <String>[];
    return values
        .map((value) {
          try {
            return Map<String, dynamic>.from(jsonDecode(value) as Map);
          } catch (_) {
            return <String, dynamic>{};
          }
        })
        .where((value) => value.isNotEmpty)
        .toList();
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
