import 'package:shared_preferences/shared_preferences.dart';

class ChatSettings {
  const ChatSettings({
    required this.baseUrl,
    required this.apiKey,
    required this.agentId,
  });

  final String baseUrl;
  final String apiKey;
  final String agentId;
}

class ChatSettingsStore {
  static const String _baseUrlKey = 'chat.base_url';
  static const String _apiKeyKey = 'chat.api_key';
  static const String _agentIdKey = 'chat.agent_id';

  static Future<ChatSettings> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return ChatSettings(
      baseUrl: prefs.getString(_baseUrlKey) ?? '',
      apiKey: prefs.getString(_apiKeyKey) ?? '',
      agentId: prefs.getString(_agentIdKey) ?? 'main',
    );
  }

  static Future<void> save({
    required String baseUrl,
    required String apiKey,
    required String agentId,
  }) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_baseUrlKey, baseUrl);
    await prefs.setString(_apiKeyKey, apiKey);
    await prefs.setString(_agentIdKey, agentId);
  }
}
