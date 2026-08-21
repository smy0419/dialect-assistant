import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models.dart';

class ApiClient {
  ApiClient({required this.baseUrl, http.Client? client})
    : _client = client ?? http.Client();
  final String baseUrl;
  final http.Client _client;
  String? deviceToken;

  Map<String, String> get _headers => {
    'content-type': 'application/json',
    'x-request-id': DateTime.now().microsecondsSinceEpoch.toString(),
    if (deviceToken != null) 'authorization': 'Bearer $deviceToken',
  };

  Future<Map<String, dynamic>> _jsonRequest(
    String method,
    String path, {
    Object? body,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    late http.Response response;
    try {
      if (method == 'POST') {
        response = await _client
            .post(uri, headers: _headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 15));
      } else if (method == 'DELETE') {
        response = await _client
            .delete(uri, headers: _headers)
            .timeout(const Duration(seconds: 15));
      } else {
        response = await _client
            .get(uri, headers: _headers)
            .timeout(const Duration(seconds: 15));
      }
    } on SocketException {
      throw ApiException('NETWORK_ERROR', '网络不可用，请检查连接后重试');
    } on HttpException {
      throw ApiException('NETWORK_ERROR', '无法连接翻译服务');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _errorFrom(response);
    }
    if (response.bodyBytes.isEmpty) return {};
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  ApiException _errorFrom(http.Response response) {
    try {
      final data =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final error = data['error'] as Map<String, dynamic>?;
      return ApiException(
        error?['code'] as String? ?? 'HTTP_${response.statusCode}',
        error?['message'] as String? ?? '服务请求失败',
        statusCode: response.statusCode,
      );
    } catch (_) {
      return ApiException(
        'HTTP_${response.statusCode}',
        '服务请求失败（${response.statusCode}）',
        statusCode: response.statusCode,
      );
    }
  }

  Future<({String token, String deviceId, DateTime expiresAt})> redeemInvite({
    required String inviteCode,
    required String installationId,
    required String appVersion,
  }) async {
    final json = await _jsonRequest(
      'POST',
      '/v1/beta/redeem',
      body: {
        'invite_code': inviteCode,
        'installation_id': installationId,
        'app_version': appVersion,
      },
    );
    return (
      token: json['device_token'] as String,
      deviceId: json['device_id'] as String,
      expiresAt: DateTime.parse(json['expires_at'] as String),
    );
  }

  Future<AsrSession> createAsrSession() async =>
      AsrSession.fromJson(await _jsonRequest('POST', '/v1/asr/sessions'));

  Future<TranslationResult> translate({
    required String sessionId,
    required String asrText,
  }) async => TranslationResult.fromJson(
    await _jsonRequest(
      'POST',
      '/v1/translations',
      body: {
        'session_id': sessionId,
        'asr_text': asrText,
        'glossary_version': 'v1',
      },
    ),
  );

  Future<Uint8List> synthesize(String text) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/v1/tts'),
          headers: _headers,
          body: jsonEncode({'text': text}),
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _errorFrom(response);
    }
    return response.bodyBytes;
  }

  Future<String> contribute({
    required String audioPath,
    required String sessionId,
    required String asrText,
    required String mandarinText,
    required String consentVersion,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/v1/contributions'),
    );
    request.headers.addAll({
      'x-request-id': DateTime.now().microsecondsSinceEpoch.toString(),
      if (deviceToken != null) 'authorization': 'Bearer $deviceToken',
    });
    request.fields.addAll({
      'session_id': sessionId,
      'asr_text': asrText,
      'mandarin_text': mandarinText,
      'consent_version': consentVersion,
    });
    request.files.add(await http.MultipartFile.fromPath('audio', audioPath));
    final response = await http.Response.fromStream(
      await _client.send(request).timeout(const Duration(seconds: 30)),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _errorFrom(response);
    }
    return (jsonDecode(response.body)
            as Map<String, dynamic>)['contribution_id']
        as String;
  }

  Future<void> deleteContribution(String id) =>
      _jsonRequest('DELETE', '/v1/contributions/$id');
}
