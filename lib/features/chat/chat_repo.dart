import '../../core/config.dart';

class ChatRepo {
  /// Ouvre (ou crée) la conversation liée à une demande entre le client et un professionnel.
  static Future<String> open(String requestId, String proId) async {
    final id = await supabase.rpc('open_conversation',
        params: {'p_request_id': requestId, 'p_professional_id': proId});
    return id as String;
  }

  static Future<void> send(String conversationId,
      {String? body, String? attachment}) async {
    await supabase.rpc('send_message', params: {
      'p_conversation': conversationId,
      'p_body': body,
      'p_attachment': attachment
    });
  }

  static Future<void> markRead(String conversationId) async {
    try {
      await supabase.rpc('mark_conversation_read',
          params: {'p_conversation': conversationId});
    } catch (_) {}
  }

  static Future<List<DbRow>> conversations() async {
    final data = await supabase.rpc('my_conversations');
    return List<DbRow>.from(data as List);
  }

  /// Dernière lecture de la conversation par l'autre personne (pour afficher « Vu »).
  static Future<DateTime?> otherReadAt(String conversationId) async {
    try {
      final v = await supabase.rpc('conversation_other_read',
          params: {'p_conversation': conversationId});
      return v is String ? DateTime.tryParse(v) : null;
    } catch (_) {
      return null;
    }
  }

  static Future<String> openCommerce(String commerceId,
      {String? orderId}) async {
    final id = await supabase.rpc('open_commerce_conversation', params: {
      'p_commerce': commerceId,
      'p_order': orderId,
    });
    return id as String;
  }

  static Future<void> sendCommerce(String conversationId, String body, {String? attachment}) async {
    await supabase.rpc('send_commerce_message', params: {
      'p_conversation': conversationId,
      'p_body': body,
      'p_attachment': attachment,
    });
  }

  /// Toutes mes discussions : devis (pros) et boutiques, la plus récente d'abord.
  static Future<List<DbRow>> allConversations() async {
    // Une seule boîte : devis, boutiques, courses (livreur) et l'équipe Lena
    final data = await supabase.rpc('my_inbox');
    return List<DbRow>.from(data as List);
  }

  /// kind : 'quote' (discussion de devis) ou 'shop' (discussion boutique)
  static Future<Map<String, dynamic>> blockState(String conversationId, String kind) async {
    final r = await supabase.rpc('conversation_block_state', params: {'p_conversation': conversationId, 'p_kind': kind});
    return Map<String, dynamic>.from(r as Map);
  }

  static Future<bool> toggleBlock(String conversationId, String kind) async =>
      await supabase.rpc('toggle_block_conversation', params: {'p_conversation': conversationId, 'p_kind': kind}) == true;

  static Future<List<Map<String, dynamic>>> commerceMessages(
      String conversationId) async {
    final data = await supabase.rpc('my_commerce_messages',
        params: {'p_conversation': conversationId});
    // La discussion est ouverte : ses messages ne sont plus « nouveaux » (pastille Messages)
    markRead(conversationId);
    return List<Map<String, dynamic>>.from((data as List?) ?? const []);
  }
}
