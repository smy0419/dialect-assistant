import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../models.dart';

class AsrResultAssembler {
  final Map<int, String> _segments = {};

  String applyDecodedResult(Map<String, dynamic> result) {
    final sn = result['sn'] as int? ?? _segments.length + 1;
    final range = result['rg'] as List<dynamic>?;
    if (result['pgs'] == 'rpl' && range != null && range.length == 2) {
      for (
        var index = range[0] as int;
        index <= (range[1] as int);
        index += 1
      ) {
        _segments.remove(index);
      }
    }
    final words = <String>[];
    for (final slot in result['ws'] as List<dynamic>? ?? const []) {
      final candidates = (slot as Map<String, dynamic>)['cw'] as List<dynamic>?;
      if (candidates != null && candidates.isNotEmpty) {
        words.add(
          (candidates.first as Map<String, dynamic>)['w'] as String? ?? '',
        );
      }
    }
    _segments[sn] = words.join();
    return text;
  }

  String get text {
    final keys = _segments.keys.toList()..sort();
    return keys.map((key) => _segments[key]).join();
  }
}

class AsrStreamClient {
  AsrStreamClient(this.session);
  final AsrSession session;
  final AsrResultAssembler _assembler = AsrResultAssembler();
  final Completer<String> _finalText = Completer<String>();
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  final List<int> _pending = [];
  int _sequence = 0;
  bool _started = false;
  bool _finished = false;

  Future<void> connect() async {
    if (session.providerMode == 'mock') return;
    try {
      _channel = WebSocketChannel.connect(Uri.parse(session.webSocketUrl));
      await _channel!.ready.timeout(const Duration(seconds: 5));
      _subscription = _channel!.stream.listen(
        _onMessage,
        onError: (Object _) {
          if (!_finalText.isCompleted) {
            _finalText.completeError(
              ApiException('ASR_CONNECTION', '方言识别连接中断'),
            );
          }
        },
        onDone: () {
          if (_finalText.isCompleted) return;
          final value = _assembler.text.trim();
          if (value.isNotEmpty) {
            _finalText.complete(value);
          } else {
            _finalText.completeError(ApiException('NO_SPEECH', '没有识别到有效语音'));
          }
        },
      );
    } catch (_) {
      throw ApiException('ASR_CONNECTION', '无法连接方言识别服务');
    }
  }

  void addAudio(Uint8List bytes) {
    if (session.providerMode == 'mock' || _finished) return;
    _pending.addAll(bytes);
    while (_pending.length >= 1280) {
      final frame = Uint8List.fromList(_pending.sublist(0, 1280));
      _pending.removeRange(0, 1280);
      _sendFrame(frame, isFinal: false);
    }
  }

  void _sendFrame(Uint8List audio, {required bool isFinal}) {
    final first = !_started;
    _started = true;
    final status = isFinal ? 2 : (first ? 0 : 1);
    _channel?.sink.add(
      jsonEncode({
        'header': {'app_id': session.appId, 'status': status},
        if (first)
          'parameter': {
            'iat': {
              'language': 'zh_cn',
              'accent': 'mulacc',
              'domain': 'slm',
              'eos': 1800,
              'dwa': 'wpgs',
              'ptt': 1,
              'nunum': 1,
              'ltc': 2,
              'result': {
                'encoding': 'utf8',
                'compress': 'raw',
                'format': 'json',
              },
            },
          },
        'payload': {
          'audio': {
            'encoding': 'raw',
            'sample_rate': 16000,
            'channels': 1,
            'bit_depth': 16,
            'status': status,
            'seq': _sequence++,
            'audio': base64Encode(audio),
          },
        },
      }),
    );
  }

  void _onMessage(dynamic message) {
    try {
      final outer = jsonDecode(message as String) as Map<String, dynamic>;
      final header = outer['header'] as Map<String, dynamic>? ?? const {};
      final code = header['code'] as int? ?? 0;
      if (code != 0) {
        throw ApiException(
          'ASR_$code',
          header['message'] as String? ?? '方言识别失败',
        );
      }
      final payload = outer['payload'] as Map<String, dynamic>?;
      final result = payload?['result'] as Map<String, dynamic>?;
      final encodedText = result?['text'] as String?;
      if (encodedText != null && encodedText.isNotEmpty) {
        _assembler.applyDecodedResult(
          jsonDecode(utf8.decode(base64Decode(encodedText)))
              as Map<String, dynamic>,
        );
      }
      if (header['status'] == 2 && !_finalText.isCompleted) {
        final value = _assembler.text.trim();
        if (value.isEmpty) throw ApiException('NO_SPEECH', '没有识别到有效语音');
        _finalText.complete(value);
      }
    } catch (error) {
      if (!_finalText.isCompleted) _finalText.completeError(error);
    }
  }

  Future<String> finish() async {
    if (session.providerMode == 'mock') return '你弄啥嘞';
    if (_finished) return _finalText.future;
    _finished = true;
    _sendFrame(Uint8List.fromList(_pending), isFinal: true);
    _pending.clear();
    return _finalText.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        final value = _assembler.text.trim();
        if (value.isNotEmpty) return value;
        throw ApiException('ASR_TIMEOUT', '方言识别等待超时');
      },
    );
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    await _channel?.sink.close(1000);
  }
}
