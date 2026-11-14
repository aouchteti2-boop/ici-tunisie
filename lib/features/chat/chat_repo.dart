import '../../core/config.dart';
import '../geo/geo_repo.dart';

class ChatRepo {
  /// Ouvre (ou crée) la conversation liée à une demande entre le client et un professionnel.
  static Future<String> open(String requestId, String proId) async {
    final id = await supabase.rpc('open_conversation', params: {'p_request_id': requestId, 'p_professional_id': proId});
    return id as String;
  }

  static Future<void> send(String conversationId, {String? body, String? attachment}) async {
    await supabase.rpc('send_message', params: {'p_conversation': conversationId, 'p_body': body, 'p_attachment': attachment});
  }

  static Future<void> markRead(String conversationId) async {
    try {
      await supabase.rpc('mark_conversation_read', params: {'p_conversation': conversationId});
    } catch (_) {}
  }

  static Future<List<DbRow>> conversations() async {
    final data = await supabase.rpc('my_conversations');
    return List<DbRow>.from(data as List);
  }
}
