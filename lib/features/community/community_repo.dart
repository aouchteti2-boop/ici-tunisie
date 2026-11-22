import '../../core/config.dart';

class CommunityRepo {
  static Future<String> createPost({
    String? commerceId,
    int? governorateId,
    int? delegationId,
    required String kind,
    required String title,
    required String body,
    String? imagePath,
  }) async {
    final id = await supabase.rpc('create_community_post', params: {
      'p_commerce': commerceId,
      'p_governorate': governorateId,
      'p_delegation': delegationId,
      'p_kind': kind,
      'p_title': title,
      'p_body': body,
      'p_image': imagePath,
    });
    return id as String;
  }

  static Future<Map<String, dynamic>> askAssistant(
      String commerceId, String question) async {
    final result = await supabase.rpc('ask_commerce_assistant', params: {
      'p_commerce': commerceId,
      'p_question': question,
    });
    return Map<String, dynamic>.from(result as Map);
  }

  static Future<String> reserveProduct({
    required String commerceId,
    String? branchId,
    required String productId,
    String? variantId,
    required int quantity,
    required int hours,
  }) async {
    final id = await supabase.rpc('reserve_commerce_product', params: {
      'p_commerce': commerceId,
      'p_branch': branchId,
      'p_product': productId,
      'p_variant': variantId,
      'p_quantity': quantity,
      'p_hours': hours,
    });
    return id as String;
  }

  static Future<void> recordAnalytics({
    required String commerceId,
    String? productId,
    required String kind,
    Map<String, dynamic>? metadata,
  }) async {
    await supabase.rpc('record_commerce_analytics', params: {
      'p_commerce': commerceId,
      'p_product': productId,
      'p_kind': kind,
      'p_metadata': metadata ?? const {},
    });
  }

  static Future<int> saveEcoProfile({
    required bool localProduct,
    required bool recyclablePackaging,
    required bool lowImpactDelivery,
  }) async {
    final score = await supabase.rpc('save_commerce_eco_profile', params: {
      'p_local': localProduct,
      'p_recyclable': recyclablePackaging,
      'p_low_delivery': lowImpactDelivery,
    });
    return (score as num).toInt();
  }
}
