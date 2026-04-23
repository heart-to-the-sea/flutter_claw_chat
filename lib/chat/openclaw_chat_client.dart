import 'dart:convert';

import 'package:http/http.dart' as http;

class ChatReply {
  const ChatReply({
    required this.reply,
    required this.sessionId,
    required this.raw,
  });

  final String reply;
  final String sessionId;
  final Map<String, dynamic> raw;
}

class PairingResult {
  const PairingResult({
    required this.baseUrl,
    required this.apiKey,
    required this.agentId,
    required this.raw,
  });

  final String baseUrl;
  final String apiKey;
  final String agentId;
  final Map<String, dynamic> raw;
}

class OpenClawChatClient {
  OpenClawChatClient({
    required this.baseUrl,
    required this.apiKey,
    required this.defaultAgentId,
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  final String baseUrl;
  final String apiKey;
  final String defaultAgentId;
  final http.Client _httpClient;

  Uri get _messageUri =>
      Uri.parse('${baseUrl.replaceAll(RegExp(r'/+$'), '')}/message');

  Future<ChatReply> sendMessage({
    required String message,
    String? sessionId,
  }) async {
    final requestBody = <String, dynamic>{
      'message': message,
      'agentId': defaultAgentId,
      if (sessionId != null && sessionId.trim().isNotEmpty)
        'sessionId': sessionId.trim(),
    };

    final response = await _httpClient.post(
      _messageUri,
      headers: <String, String>{
        'content-type': 'application/json',
        if (apiKey.isNotEmpty) 'authorization': 'Bearer $apiKey',
        if (apiKey.isNotEmpty) 'x-openclaw-plugin-key': apiKey,
      },
      body: jsonEncode(requestBody),
    );

    final Map<String, dynamic> decodedBody = _decodeMap(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final Object? error = decodedBody['error'];
      throw Exception(error?.toString() ?? 'OpenClaw 请求失败: ${response.statusCode}');
    }

    final String reply = decodedBody['reply']?.toString() ?? '';
    final String nextSessionId = decodedBody['sessionId']?.toString() ?? sessionId ?? '';
    if (reply.trim().isEmpty) {
      throw Exception('OpenClaw 未返回可显示回复');
    }

    return ChatReply(
      reply: reply,
      sessionId: nextSessionId,
      raw: decodedBody,
    );
  }

  static Future<PairingResult> claimWithQrPayload(
    String payload, {
    http.Client? httpClient,
  }) async {
    final PairingRequest request = PairingRequest.parse(payload);
    final http.Client client = httpClient ?? http.Client();

    try {
      final response = await client.post(
        Uri.parse(request.claimUrl),
        headers: const <String, String>{
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{'token': request.token}),
      );

      final Map<String, dynamic> decodedBody = _decodeMap(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final Object? error = decodedBody['error'];
        throw Exception(error?.toString() ?? '扫码配对失败: ${response.statusCode}');
      }

      final String baseUrl = decodedBody['baseUrl']?.toString() ?? '';
      final String apiKey = decodedBody['apiKey']?.toString() ?? '';
      final String agentId = decodedBody['agentId']?.toString() ?? 'main';

      if (baseUrl.trim().isEmpty || apiKey.trim().isEmpty) {
        throw Exception('配对响应缺少 baseUrl 或 apiKey');
      }

      return PairingResult(
        baseUrl: baseUrl.trim(),
        apiKey: apiKey.trim(),
        agentId: agentId.trim().isEmpty ? 'main' : agentId.trim(),
        raw: decodedBody,
      );
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }

  static Map<String, dynamic> _decodeMap(String body) {
    if (body.isEmpty) {
      return <String, dynamic>{};
    }
    final dynamic decoded = jsonDecode(body);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    return <String, dynamic>{};
  }

  void dispose() {
    _httpClient.close();
  }
}

class PairingRequest {
  const PairingRequest({
    required this.claimUrl,
    required this.token,
  });

  final String claimUrl;
  final String token;

  static PairingRequest parse(String raw) {
    final String value = raw.trim();
    if (value.isEmpty) {
      throw Exception('二维码内容为空');
    }

    try {
      final Uri uri = Uri.parse(value);
      if (uri.scheme == 'openclaw-chat' && uri.host == 'pair') {
        final String token = uri.queryParameters['token']?.trim() ?? '';
        final String claimUrl = uri.queryParameters['claim']?.trim() ?? '';
        if (token.isEmpty || claimUrl.isEmpty) {
          throw Exception('二维码缺少 token 或 claim');
        }
        return PairingRequest(claimUrl: claimUrl, token: token);
      }
    } catch (_) {}

    try {
      final dynamic parsed = jsonDecode(value);
      if (parsed is Map<String, dynamic>) {
        final String token = parsed['token']?.toString().trim() ?? '';
        final String claimUrl = parsed['claimUrl']?.toString().trim() ??
            parsed['claim']?.toString().trim() ??
            '';
        if (token.isNotEmpty && claimUrl.isNotEmpty) {
          return PairingRequest(claimUrl: claimUrl, token: token);
        }
      }
    } catch (_) {}

    throw Exception('无法识别二维码内容，请确认来自 OpenClaw 配对页');
  }
}
