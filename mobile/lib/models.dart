import 'dart:convert';

class AsrSession {
  const AsrSession({
    required this.id,
    required this.webSocketUrl,
    required this.appId,
    required this.providerMode,
  });
  final String id;
  final String webSocketUrl;
  final String appId;
  final String providerMode;

  factory AsrSession.fromJson(Map<String, dynamic> json) => AsrSession(
    id: json['session_id'] as String,
    webSocketUrl: json['websocket_url'] as String,
    appId: json['app_id'] as String,
    providerMode: json['provider_mode'] as String? ?? 'xfyun',
  );
}

class TranslationResult {
  const TranslationResult({
    required this.mandarinText,
    required this.uncertain,
    required this.uncertaintyReason,
  });
  final String mandarinText;
  final bool uncertain;
  final String? uncertaintyReason;

  factory TranslationResult.fromJson(Map<String, dynamic> json) =>
      TranslationResult(
        mandarinText: json['mandarin_text'] as String,
        uncertain: json['uncertain'] as bool? ?? false,
        uncertaintyReason: json['uncertainty_reason'] as String?,
      );
}

class TranslationRecord {
  const TranslationRecord({
    required this.id,
    required this.createdAt,
    required this.originalAudioPath,
    required this.asrText,
    required this.mandarinText,
    required this.ttsAudioPath,
    required this.durationMs,
    required this.wasEdited,
    this.contributionId,
  });
  final String id;
  final DateTime createdAt;
  final String originalAudioPath;
  final String asrText;
  final String mandarinText;
  final String ttsAudioPath;
  final int durationMs;
  final bool wasEdited;
  final String? contributionId;

  TranslationRecord copyWith({
    String? mandarinText,
    String? ttsAudioPath,
    bool? wasEdited,
    String? contributionId,
  }) => TranslationRecord(
    id: id,
    createdAt: createdAt,
    originalAudioPath: originalAudioPath,
    asrText: asrText,
    mandarinText: mandarinText ?? this.mandarinText,
    ttsAudioPath: ttsAudioPath ?? this.ttsAudioPath,
    durationMs: durationMs,
    wasEdited: wasEdited ?? this.wasEdited,
    contributionId: contributionId ?? this.contributionId,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'created_at': createdAt.toIso8601String(),
    'original_audio_path': originalAudioPath,
    'asr_text': asrText,
    'mandarin_text': mandarinText,
    'tts_audio_path': ttsAudioPath,
    'duration_ms': durationMs,
    'was_edited': wasEdited,
    'contribution_id': contributionId,
  };

  factory TranslationRecord.fromJson(Map<String, dynamic> json) =>
      TranslationRecord(
        id: json['id'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
        originalAudioPath: json['original_audio_path'] as String,
        asrText: json['asr_text'] as String,
        mandarinText: json['mandarin_text'] as String,
        ttsAudioPath: json['tts_audio_path'] as String,
        durationMs: json['duration_ms'] as int,
        wasEdited: json['was_edited'] as bool? ?? false,
        contributionId: json['contribution_id'] as String?,
      );

  static String encodeList(List<TranslationRecord> records) =>
      jsonEncode(records.map((item) => item.toJson()).toList());

  static List<TranslationRecord> decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((item) => TranslationRecord.fromJson(item as Map<String, dynamic>))
        .toList();
  }
}

class ApiException implements Exception {
  ApiException(this.code, this.message, {this.statusCode});
  final String code;
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}
