import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models.dart';

class LocalStore {
  static const _historyKey = 'translation_history_v1';
  static const _installationKey = 'installation_id';
  static const _tokenKey = 'device_token';
  static const _deviceIdKey = 'device_id';
  static const _tokenExpiryKey = 'device_token_expiry';
  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  late final SharedPreferences _preferences;
  late final Directory _audioDirectory;

  Future<void> initialize() async {
    _preferences = await SharedPreferences.getInstance();
    final root = await getApplicationSupportDirectory();
    _audioDirectory = Directory('${root.path}${Platform.pathSeparator}audio');
    if (!await _audioDirectory.exists()) {
      await _audioDirectory.create(recursive: true);
    }
    await cleanup();
  }

  Future<String> installationId() async {
    final existing = await _secure.read(key: _installationKey);
    if (existing != null) return existing;
    final created = const Uuid().v4();
    await _secure.write(key: _installationKey, value: created);
    return created;
  }

  Future<({String token, String deviceId})?> validDeviceToken() async {
    final token = await _secure.read(key: _tokenKey);
    final deviceId = await _secure.read(key: _deviceIdKey);
    final expiryText = await _secure.read(key: _tokenExpiryKey);
    if (token == null || deviceId == null || expiryText == null) return null;
    final expiry = DateTime.tryParse(expiryText);
    if (expiry == null || expiry.isBefore(DateTime.now())) {
      await clearDeviceToken();
      return null;
    }
    return (token: token, deviceId: deviceId);
  }

  Future<void> saveDeviceToken(
    String token,
    String deviceId,
    DateTime expiresAt,
  ) async {
    await _secure.write(key: _tokenKey, value: token);
    await _secure.write(key: _deviceIdKey, value: deviceId);
    await _secure.write(
      key: _tokenExpiryKey,
      value: expiresAt.toIso8601String(),
    );
  }

  Future<void> clearDeviceToken() async {
    await _secure.delete(key: _tokenKey);
    await _secure.delete(key: _deviceIdKey);
    await _secure.delete(key: _tokenExpiryKey);
  }

  List<TranslationRecord> loadHistory() =>
      TranslationRecord.decodeList(_preferences.getString(_historyKey));
  Future<void> saveHistory(List<TranslationRecord> records) => _preferences
      .setString(_historyKey, TranslationRecord.encodeList(records));

  Future<String> writeWav(String id, Uint8List pcm) async {
    final path =
        '${_audioDirectory.path}${Platform.pathSeparator}$id-original.wav';
    await File(path).writeAsBytes(_wavBytes(pcm), flush: true);
    return path;
  }

  Future<String> writeTts(String id, Uint8List bytes) async {
    final isWav =
        bytes.length >= 4 && String.fromCharCodes(bytes.take(4)) == 'RIFF';
    final path =
        '${_audioDirectory.path}${Platform.pathSeparator}$id-tts.${isWav ? 'wav' : 'mp3'}';
    await File(path).writeAsBytes(bytes, flush: true);
    return path;
  }

  Future<void> deleteRecordFiles(TranslationRecord record) async {
    for (final path in [record.originalAudioPath, record.ttsAudioPath]) {
      if (path.isEmpty) continue;
      final file = File(path);
      if (await file.exists()) await file.delete();
    }
  }

  Future<void> cleanup() async {
    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    final records = loadHistory();
    final kept = <TranslationRecord>[];
    for (final record in records) {
      if (record.createdAt.isBefore(cutoff) || kept.length >= 50) {
        await deleteRecordFiles(record);
      } else {
        kept.add(record);
      }
    }
    if (kept.length != records.length) await saveHistory(kept);
  }

  Uint8List _wavBytes(Uint8List pcm) {
    final dataLength = pcm.length;
    final header = ByteData(44);
    void text(int offset, String value) {
      for (var index = 0; index < value.length; index += 1) {
        header.setUint8(offset + index, value.codeUnitAt(index));
      }
    }

    text(0, 'RIFF');
    header.setUint32(4, 36 + dataLength, Endian.little);
    text(8, 'WAVEfmt ');
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, 1, Endian.little);
    header.setUint32(24, 16000, Endian.little);
    header.setUint32(28, 32000, Endian.little);
    header.setUint16(32, 2, Endian.little);
    header.setUint16(34, 16, Endian.little);
    text(36, 'data');
    header.setUint32(40, dataLength, Endian.little);
    return Uint8List.fromList([...header.buffer.asUint8List(), ...pcm]);
  }
}
