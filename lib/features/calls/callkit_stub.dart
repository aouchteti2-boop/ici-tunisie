class CallKit {
  static bool get available => false;
  static String? get platformTag => null;
  static void registerBackground() {}
  static Future<void> init() async {}
  static Future<void> end(String callId) async {}
  static Future<bool> canFullScreen() async => true;
  static Future<void> askFullScreen() async {}
}
