import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';

import 'config.dart';
import 'models.dart';
import 'services/api_client.dart';
import 'services/asr_stream.dart';
import 'services/local_store.dart';

enum AppPhase { idle, recording, processing, result, error }

class AppController extends ChangeNotifier {
  AppController({required this.api, required this.store});

  final ApiClient api;
  final LocalStore store;
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();
  final List<int> _pcm = [];
  StreamSubscription<Uint8List>? _audioSubscription;
  Timer? _timer;
  AsrStreamClient? _asr;
  DateTime? _recordingStartedAt;
  bool _stopping = false;
  String? _pendingAudioPath;
  Uint8List? _pendingPcm;
  int _pendingDurationMs = 0;

  bool initialized = false;
  bool activated = false;
  bool activating = false;
  bool contributing = false;
  String? deviceId;
  String? errorMessage;
  String processingMessage = '';
  String providerMode = 'mock';
  int elapsedMilliseconds = 0;
  AppPhase phase = AppPhase.idle;
  TranslationRecord? current;
  String? currentSessionId;
  List<TranslationRecord> history = [];

  Future<void> initialize() async {
    await store.initialize();
    history = store.loadHistory();
    final credentials = await store.validDeviceToken();
    if (credentials != null) {
      api.deviceToken = credentials.token;
      deviceId = credentials.deviceId;
      activated = true;
    }
    initialized = true;
    notifyListeners();
  }

  Future<void> activate(String inviteCode) async {
    if (inviteCode.trim().length < 6) {
      errorMessage = '请输入有效的邀请码';
      notifyListeners();
      return;
    }
    activating = true;
    errorMessage = null;
    notifyListeners();
    try {
      final credentials = await api.redeemInvite(
        inviteCode: inviteCode.trim(),
        installationId: await store.installationId(),
        appVersion: AppConfig.appVersion,
      );
      await store.saveDeviceToken(
        credentials.token,
        credentials.deviceId,
        credentials.expiresAt,
      );
      api.deviceToken = credentials.token;
      deviceId = credentials.deviceId;
      activated = true;
    } catch (error) {
      errorMessage = _message(error);
    } finally {
      activating = false;
      notifyListeners();
    }
  }

  Future<void> startRecording() async {
    if (phase == AppPhase.recording || phase == AppPhase.processing) return;
    errorMessage = null;
    current = null;
    _pendingAudioPath = null;
    _pendingPcm = null;
    try {
      if (!await _recorder.hasPermission()) {
        throw ApiException('MICROPHONE_DENIED', '需要麦克风权限才能录制方言，请在系统设置中允许');
      }
      processingMessage = '正在连接方言识别服务…';
      phase = AppPhase.processing;
      notifyListeners();
      final session = await api.createAsrSession();
      providerMode = session.providerMode;
      currentSessionId = session.id;
      _asr = AsrStreamClient(session);
      await _asr!.connect();
      _pcm.clear();
      final stream = await _recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
          autoGain: false,
          echoCancel: false,
          noiseSuppress: false,
        ),
      );
      _audioSubscription = stream.listen(
        (chunk) {
          _pcm.addAll(chunk);
          _asr?.addAudio(chunk);
        },
        onError: (Object _) {
          errorMessage = '录音设备发生错误，请重新尝试';
          unawaited(cancelRecording());
        },
      );
      _recordingStartedAt = DateTime.now();
      elapsedMilliseconds = 0;
      phase = AppPhase.recording;
      _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
        elapsedMilliseconds = DateTime.now()
            .difference(_recordingStartedAt!)
            .inMilliseconds;
        if (elapsedMilliseconds >= AppConfig.maxRecordingSeconds * 1000) {
          unawaited(stopRecording());
        }
        notifyListeners();
      });
      notifyListeners();
    } catch (error) {
      await _asr?.dispose();
      phase = AppPhase.error;
      errorMessage = _message(error);
      notifyListeners();
    }
  }

  Future<void> stopRecording() async {
    if (phase != AppPhase.recording || _stopping) return;
    _stopping = true;
    _timer?.cancel();
    elapsedMilliseconds = DateTime.now()
        .difference(_recordingStartedAt!)
        .inMilliseconds;
    phase = AppPhase.processing;
    processingMessage = '正在理解这句话…';
    notifyListeners();
    try {
      await _recorder.stop();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      await _audioSubscription?.cancel();
      if (elapsedMilliseconds < AppConfig.minRecordingMilliseconds ||
          _pcm.length < 1600) {
        throw ApiException('TOO_SHORT', '录音时间太短，请说完一句话后再停止');
      }
      final recordId = const Uuid().v4();
      final pcm = Uint8List.fromList(_pcm);
      final audioPath = await store.writeWav(recordId, pcm);
      _pendingAudioPath = audioPath;
      _pendingPcm = pcm;
      _pendingDurationMs = elapsedMilliseconds;
      final asrText = await _asr!.finish();
      await _finishResult(
        recordId: recordId,
        asrText: asrText,
        audioPath: audioPath,
        durationMs: elapsedMilliseconds,
      );
    } catch (error) {
      phase = AppPhase.error;
      errorMessage = _message(error);
    } finally {
      await _asr?.dispose();
      _asr = null;
      _stopping = false;
      notifyListeners();
    }
  }

  Future<void> retryPendingAudio() async {
    final pcm = _pendingPcm;
    final audioPath = _pendingAudioPath;
    if (pcm == null || audioPath == null) {
      await startRecording();
      return;
    }
    phase = AppPhase.processing;
    processingMessage = '正在重新发送录音…';
    errorMessage = null;
    notifyListeners();
    AsrStreamClient? client;
    try {
      final session = await api.createAsrSession();
      currentSessionId = session.id;
      providerMode = session.providerMode;
      client = AsrStreamClient(session);
      await client.connect();
      for (var offset = 0; offset < pcm.length; offset += 1280) {
        final end = (offset + 1280 < pcm.length) ? offset + 1280 : pcm.length;
        client.addAudio(Uint8List.sublistView(pcm, offset, end));
        if (session.providerMode != 'mock') {
          await Future<void>.delayed(const Duration(milliseconds: 40));
        }
      }
      final asrText = await client.finish();
      final recordId = const Uuid().v4();
      await _finishResult(
        recordId: recordId,
        asrText: asrText,
        audioPath: audioPath,
        durationMs: _pendingDurationMs,
      );
    } catch (error) {
      phase = AppPhase.error;
      errorMessage = _message(error);
    } finally {
      await client?.dispose();
      notifyListeners();
    }
  }

  Future<void> _finishResult({
    required String recordId,
    required String asrText,
    required String audioPath,
    required int durationMs,
  }) async {
    processingMessage = '正在整理为普通话…';
    notifyListeners();
    final translation = await api.translate(
      sessionId: currentSessionId!,
      asrText: asrText,
    );
    processingMessage = '正在生成普通话语音…';
    notifyListeners();
    var ttsPath = '';
    String? ttsWarning;
    try {
      ttsPath = await store.writeTts(
        recordId,
        await api.synthesize(translation.mandarinText),
      );
    } catch (error) {
      ttsWarning = '文字已保留，但语音生成失败：${_message(error)}';
    }
    final record = TranslationRecord(
      id: recordId,
      createdAt: DateTime.now(),
      originalAudioPath: audioPath,
      asrText: asrText,
      mandarinText: translation.mandarinText,
      ttsAudioPath: ttsPath,
      durationMs: durationMs,
      wasEdited: false,
    );
    current = record;
    history = [
      record,
      ...history.where((item) => item.id != record.id),
    ].take(50).toList();
    await store.saveHistory(history);
    phase = AppPhase.result;
    final uncertaintyWarning = translation.uncertain
        ? (translation.uncertaintyReason ?? '这句话可能需要人工确认')
        : null;
    errorMessage = [
      uncertaintyWarning,
      ttsWarning,
    ].whereType<String>().join('\n');
    if (errorMessage!.isEmpty) errorMessage = null;
  }

  Future<void> cancelRecording() async {
    _timer?.cancel();
    if (phase == AppPhase.recording) await _recorder.cancel();
    await _audioSubscription?.cancel();
    await _asr?.dispose();
    _asr = null;
    _pcm.clear();
    phase = AppPhase.idle;
    elapsedMilliseconds = 0;
    notifyListeners();
  }

  Future<void> updateTextAndSpeech(String text) async {
    final record = current;
    final clean = text.trim();
    if (record == null || clean.isEmpty || phase == AppPhase.processing) return;
    phase = AppPhase.processing;
    processingMessage = '正在重新生成普通话语音…';
    errorMessage = null;
    notifyListeners();
    try {
      final newPath = await store.writeTts(
        record.id,
        await api.synthesize(clean),
      );
      final updated = record.copyWith(
        mandarinText: clean,
        ttsAudioPath: newPath,
        wasEdited: true,
      );
      current = updated;
      history = history
          .map((item) => item.id == updated.id ? updated : item)
          .toList();
      await store.saveHistory(history);
      phase = AppPhase.result;
    } catch (error) {
      phase = AppPhase.result;
      errorMessage = '文字已保留，但语音生成失败：${_message(error)}';
    }
    notifyListeners();
  }

  Future<void> contributeCurrent() async {
    final record = current;
    if (record == null || record.contributionId != null || contributing) return;
    contributing = true;
    errorMessage = null;
    notifyListeners();
    try {
      final id = await api.contribute(
        audioPath: record.originalAudioPath,
        sessionId: currentSessionId!,
        asrText: record.asrText,
        mandarinText: record.mandarinText,
        consentVersion: AppConfig.consentVersion,
      );
      final updated = record.copyWith(contributionId: id);
      current = updated;
      history = history
          .map((item) => item.id == updated.id ? updated : item)
          .toList();
      await store.saveHistory(history);
    } catch (error) {
      errorMessage = _message(error);
    } finally {
      contributing = false;
      notifyListeners();
    }
  }

  Future<void> deleteContribution(TranslationRecord record) async {
    if (record.contributionId == null) return;
    await api.deleteContribution(record.contributionId!);
    final updated = TranslationRecord(
      id: record.id,
      createdAt: record.createdAt,
      originalAudioPath: record.originalAudioPath,
      asrText: record.asrText,
      mandarinText: record.mandarinText,
      ttsAudioPath: record.ttsAudioPath,
      durationMs: record.durationMs,
      wasEdited: record.wasEdited,
    );
    if (current?.id == record.id) current = updated;
    history = history
        .map((item) => item.id == updated.id ? updated : item)
        .toList();
    await store.saveHistory(history);
    notifyListeners();
  }

  Future<void> playOriginal([TranslationRecord? record]) =>
      _play((record ?? current)?.originalAudioPath);
  Future<void> playSpeech([TranslationRecord? record]) =>
      _play((record ?? current)?.ttsAudioPath);
  Future<void> _play(String? path) async {
    if (path == null || path.isEmpty || !await File(path).exists()) {
      errorMessage = '本地音频文件已不存在';
      notifyListeners();
      return;
    }
    await _player.stop();
    await _player.play(DeviceFileSource(path));
  }

  Future<void> deleteHistoryItem(TranslationRecord record) async {
    if (record.contributionId != null) {
      await api.deleteContribution(record.contributionId!);
    }
    await store.deleteRecordFiles(record);
    history = history.where((item) => item.id != record.id).toList();
    if (current?.id == record.id) current = null;
    await store.saveHistory(history);
    notifyListeners();
  }

  Future<void> clearHistory() async {
    for (final record in [...history]) {
      await deleteHistoryItem(record);
    }
  }

  Future<void> deactivate() async {
    await cancelRecording();
    await store.clearDeviceToken();
    api.deviceToken = null;
    deviceId = null;
    activated = false;
    notifyListeners();
  }

  void resetResult() {
    current = null;
    errorMessage = null;
    phase = AppPhase.idle;
    notifyListeners();
  }

  String _message(Object error) =>
      error is ApiException ? error.message : '操作失败，请稍后重试';

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_audioSubscription?.cancel());
    unawaited(_asr?.dispose());
    unawaited(_recorder.dispose());
    unawaited(_player.dispose());
    super.dispose();
  }
}
