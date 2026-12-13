/// AI 语音识别（ASR · 语音转文字）模块（纯 Dart，支持 DeepSeek `/v1/tools/asr` 与 OpenAI 兼容接口）。
library;

import 'dart:convert';
import 'dart:typed_data';

import 'ai_chat.dart' show AiSpeechConfig, redactKey;
import 'platform/io_shim.dart';

/// DeepSeek 官方 ASR 单文件大小上限（8 MiB）。
const int kMaxAsrBytes = 8 * 1024 * 1024;

/// 校验并补全 ASR 接口地址（HTTPS 或 localhost）。
Uri? resolveAiAsrUri(String endpoint) {
  final raw = endpoint.trim();
  if (raw.isEmpty) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null || !uri.hasAuthority) return null;
  final isLocal = uri.host == 'localhost' || uri.host == '127.0.0.1';
  if (uri.scheme != 'https' && !(uri.scheme == 'http' && isLocal)) {
    return null;
  }
  final path = uri.path.replaceAll(RegExp(r'/+$'), '');
  if (path.endsWith('/tools/asr') || path.endsWith('/audio/transcriptions')) {
    return uri.replace(path: path);
  }
  return uri.replace(path: '$path/audio/transcriptions');
}

/// 判断是否为 DeepSeek 官方 ASR 接口（`/v1/tools/asr`）。
bool isDeepSeekAsrUri(Uri uri) =>
    uri.host.contains('deepseek.com') || uri.path.endsWith('/tools/asr');

/// 上传音频字节到 ASR 接口并返回识别文字。
Future<({String? text, String? error})> transcribeAudioBytes({
  required Uint8List bytes,
  required String filename,
  required AiSpeechConfig config,
  String? fallbackApiKey,
}) async {
  if (bytes.isEmpty) {
    return (text: null, error: '音频文件为空');
  }
  if (bytes.length > kMaxAsrBytes) {
    return (text: null, error: '音频文件超过 8 MiB 上限');
  }
  final uri = resolveAiAsrUri(config.endpoint);
  if (uri == null) {
    return (text: null, error: '请先在 AI 设置里填写有效的 HTTPS 语音识别地址');
  }

  final apiKey = config.apiKey.trim().isNotEmpty
      ? config.apiKey.trim()
      : (fallbackApiKey ?? '').trim();
  final safeName = filename.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  final boundary =
      '----KataMemoAsrBoundary${DateTime.now().microsecondsSinceEpoch}';
  final body = BytesBuilder(copy: false);

  void addField(String name, String value) {
    body.add(utf8.encode(
        '--$boundary\r\nContent-Disposition: form-data; name="$name"\r\n\r\n$value\r\n'));
  }

  if (!isDeepSeekAsrUri(uri) && config.model.trim().isNotEmpty) {
    addField('model', config.model.trim());
  }

  final ext = safeName.toLowerCase();
  final mime = ext.endsWith('.wav')
      ? 'audio/wav'
      : (ext.endsWith('.ogg') || ext.endsWith('.opus')
          ? 'audio/ogg'
          : 'application/octet-stream');
  body.add(utf8.encode(
      '--$boundary\r\nContent-Disposition: form-data; name="file"; filename="$safeName"\r\nContent-Type: $mime\r\n\r\n'));
  body.add(bytes);
  body.add(utf8.encode('\r\n--$boundary--\r\n'));

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 25);
  try {
    final req = await client.postUrl(uri);
    req.followRedirects = false;
    req.headers.set(
      HttpHeaders.contentTypeHeader,
      'multipart/form-data; boundary=$boundary',
    );
    if (apiKey.isNotEmpty) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $apiKey');
    }
    final payload = body.takeBytes();
    req.add(payload);

    final resp = await req.close();
    final rawResp = await resp.fold<List<int>>(<int>[], (a, b) => a..addAll(b));
    final textResp = utf8.decode(rawResp, allowMalformed: true);

    if (resp.statusCode != 200) {
      final clean = redactKey(textResp, apiKey);
      return (
        text: null,
        error:
            '语音识别失败（HTTP ${resp.statusCode}）${clean.isEmpty ? '' : '：${clean.length > 80 ? clean.substring(0, 80) : clean}'}',
      );
    }

    final decoded = jsonDecode(textResp);
    final recognized = decoded is Map
        ? (decoded['text'] as String? ?? '').trim()
        : '';
    if (recognized.isEmpty) {
      return (text: null, error: '未能识别出有效语音文字');
    }
    return (text: recognized, error: null);
  } catch (e) {
    return (text: null, error: '语音识别出错：${redactKey('$e', apiKey)}');
  } finally {
    client.close(force: true);
  }
}
