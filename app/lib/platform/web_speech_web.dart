library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('SpeechRecognition')
external JSFunction? get _speechRecognitionCtor;

@JS('webkitSpeechRecognition')
external JSFunction? get _webkitSpeechRecognitionCtor;

JSFunction? get _ctor => _speechRecognitionCtor ?? _webkitSpeechRecognitionCtor;

bool get isWebSpeechSupported => _ctor != null;

/// 调用浏览器原生 Web Speech API（`id-ID`）进行免费语音转写。
Future<({String? text, String? error})> recognizeIndonesianWebSpeech() async {
  final ctor = _ctor;
  if (ctor == null) {
    return (
      text: null,
      error: '当前浏览器不支持内置语音识别，建议使用桌面/安卓 Chrome 或 Edge，或手动输入句型核对',
    );
  }

  final rec = ctor.callAsConstructor<JSObject>();
  rec['lang'] = 'id-ID'.toJS;
  rec['interimResults'] = false.toJS;
  rec['maxAlternatives'] = 1.toJS;
  rec['continuous'] = false.toJS;

  final completer = Completer<({String? text, String? error})>();

  void finish(({String? text, String? error}) res) {
    if (!completer.isCompleted) completer.complete(res);
  }

  rec['onresult'] = ((JSObject event) {
    try {
      final results = event['results'] as JSObject?;
      final first = results?.getProperty<JSObject?>(0.toJS);
      final alt = first?.getProperty<JSObject?>(0.toJS);
      final transcript =
          (alt?['transcript'] as JSString?)?.toDart.trim() ?? '';
      if (transcript.isNotEmpty) {
        finish((text: transcript, error: null));
      } else {
        finish((text: null, error: '未识别到清晰印尼语，请再试一次'));
      }
    } catch (e) {
      finish((text: null, error: '语音识别解析失败：$e'));
    }
  }).toJS;

  rec['onerror'] = ((JSObject event) {
    final code = (event['error'] as JSString?)?.toDart ?? 'unknown';
    final msg = switch (code) {
      'not-allowed' || 'service-not-allowed' => '请先允许浏览器使用麦克风权限',
      'no-speech' => '没有检测到说话声，请靠近麦克风再试',
      'network' => '浏览器语音识别服务连接失败（部分浏览器需联网或切换 Chrome/Edge）',
      'aborted' => '已取消语音识别',
      _ => '语音识别出错（$code）',
    };
    finish((text: null, error: msg));
  }).toJS;

  rec['onend'] = (() {
    finish((text: null, error: '未检测到有效语音，请重试'));
  }).toJS;

  try {
    rec.callMethod('start'.toJS);
  } catch (e) {
    return (text: null, error: '无法启动麦克风：$e');
  }

  return completer.future.timeout(
    const Duration(seconds: 15),
    onTimeout: () {
      try {
        rec.callMethod('stop'.toJS);
      } catch (_) {}
      return (text: null, error: '聆听超时，请重试');
    },
  );
}
