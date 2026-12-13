/// AI 助手印尼语朗读模块（仅走用户自配的 OpenAI 兼容 `/audio/speech` + `audioplayers`，
/// 严禁接入系统 TTS 兜底，与 `pubspec.yaml` 纪律一致）。
library;

import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'ai_chat.dart' show AiSpeechConfig, redactKey;
import 'platform/io_shim.dart';

/// 内置免费印尼语 TTS 接口地址（Piper + 磁盘缓存；传入 `--dart-define=KM_TTS_URL=off` 可禁用）。
const String kDefaultTtsEndpoint = String.fromEnvironment(
  'KM_TTS_URL',
  defaultValue: 'https://katamemo.com/api/tts',
);

final RegExp _reFencedCode = RegExp(r'```[\s\S]*?```');
final RegExp _reQuizBlock = RegExp(r'^:::quiz\b[\s\S]*?^:::\s*$', multiLine: true);
final RegExp _reMdLink = RegExp(r'\[([^\]]+)\]\([^)]+\)');
final RegExp _reUrl = RegExp(r'https?://\S+');
final RegExp _reMdTableSep = RegExp(r'^\|?[\s:|-]+\|[\s:|-]*$');
final RegExp _reCjkParen = RegExp(r'[（(][^）)]*[\u4e00-\u9fff][^）)]*[）)]');
final RegExp _reCjk = RegExp(r'[\u4e00-\u9fff]');
final RegExp _reCjkOrFullwidth = RegExp(r'[\u4e00-\u9fff\u3000-\u303f\uff00-\uffef]+');
final RegExp _reLatinWord = RegExp(r'[A-Za-zÀ-ÖØ-öø-ÿ]{2,}');
final RegExp _reLatinChar = RegExp(r'[A-Za-zÀ-ÖØ-öø-ÿ]');
final RegExp _reMdBold = RegExp(r'\*\*([^*]+)\*\*');
final RegExp _reMdItalic = RegExp(r'(?<!\*)\*([^*\s][^*\n]*?)(?<!\s)\*(?![*A-Za-zÀ-ÖØ-öø-ÿ])');
final RegExp _reStarUngrammatical = RegExp(r'(?:^|(?<=[\s（(「『，、：:]))\*[A-Za-zÀ-ÖØ-öø-ÿ][A-Za-zÀ-ÖØ-öø-ÿ-]*');
// 仅按冒号、破折号或「两侧带空格的连字符」切分「印尼语 — 中文释义」，绝不切开 Anak-anak / hati-hati 等词内连字符！
final RegExp _rePrefixGloss = RegExp(
    r'^([A-Za-zÀ-ÖØ-öø-ÿ][^\n：:—–]*?)\s*(?:[：:—–]+|\s+-\s+)\s*[^\n]*[\u4e00-\u9fff].*$');

/// 从 AI 混合中印回复中抽取可朗读的印尼语正文，自动剥离中文解释、错误示例（*merubah）、Markdown 标记、链接与题卡块。
String extractIndonesianForTts(String raw, {int maxChars = 1200}) {
  if (raw.trim().isEmpty) return '';
  var s = raw
      .replaceAll(_reQuizBlock, '\n')
      .replaceAll(_reFencedCode, '\n')
      .replaceAllMapped(_reMdLink, (m) => m.group(1)!)
      .replaceAll(_reUrl, ' ');

  final out = <String>[];
  for (final rawLine in s.split('\n')) {
    var line = rawLine.trim();
    if (line.isEmpty || _reMdTableSep.hasMatch(line)) continue;
    line = line
        .replaceFirst(RegExp(r'^#{1,6}\s+'), '')
        .replaceFirst(RegExp(r'^[-*+•]\s+'), '')
        .replaceFirst(RegExp(r'^\d+[.)]\s+'), '')
        .replaceAllMapped(_reMdBold, (m) => m.group(1)!)
        .replaceAllMapped(_reMdItalic, (m) => m.group(1)!)
        .replaceAll(_reStarUngrammatical, ' ')
        .replaceAll(RegExp(r'[*_`~>|]'), ' ')
        .replaceAll(_reCjkParen, ' ')
        .trim();
    if (line.isEmpty) continue;

    final glossMatch = _rePrefixGloss.firstMatch(line);
    if (glossMatch != null) {
      line = glossMatch.group(1)!.trim();
    }

    // 按句号/问号/感叹号或中文句读拆句后再过滤，保留混合段落里的完整印尼语句（含复叠词连字符）
    for (final segRaw in line.split(RegExp(r'(?<=[.!?])\s+|(?<=[。！？；])\s*'))) {
      final seg = segRaw.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (seg.isEmpty) continue;
      if (!_reLatinWord.hasMatch(seg)) continue;
      final latinCount = _reLatinChar.allMatches(seg).length;
      final cjkCount = _reCjk.allMatches(seg).length;
      if (cjkCount == 0 || latinCount >= cjkCount * 2) {
        final cleaned = seg
            .replaceAll(_reCjkOrFullwidth, ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        if (_reLatinWord.hasMatch(cleaned)) {
          out.add(cleaned);
        }
      }
    }
  }

  final joined = out.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (joined.length <= maxChars) return joined;
  final cut = joined.substring(0, maxChars);
  final lastSpace = cut.lastIndexOf(' ');
  return (lastSpace > maxChars ~/ 2 ? cut.substring(0, lastSpace) : cut).trim();
}

/// 按句界（其次词界）把长文本拆成不超过 [maxChunkChars] 的片段，避免后端 350 字截断。
List<String> splitTtsChunks(String text, {int maxChunkChars = 300}) {
  final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (clean.isEmpty) return const [];
  if (clean.length <= maxChunkChars) return [clean];

  final chunks = <String>[];
  final sentences = clean.split(RegExp(r'(?<=[.!?])\s+'));
  var buf = '';

  void flushBuf() {
    final s = buf.trim();
    if (s.isNotEmpty) chunks.add(s);
    buf = '';
  }

  for (final sentRaw in sentences) {
    final sent = sentRaw.trim();
    if (sent.isEmpty) continue;
    if (sent.length > maxChunkChars) {
      flushBuf();
      var rem = sent;
      while (rem.length > maxChunkChars) {
        final slice = rem.substring(0, maxChunkChars);
        final sp = slice.lastIndexOf(' ');
        final cutAt = sp > maxChunkChars ~/ 3 ? sp : maxChunkChars;
        chunks.add(rem.substring(0, cutAt).trim());
        rem = rem.substring(cutAt).trim();
      }
      if (rem.isNotEmpty) buf = rem;
      continue;
    }
    final cand = buf.isEmpty ? sent : '$buf $sent';
    if (cand.length <= maxChunkChars) {
      buf = cand;
    } else {
      flushBuf();
      buf = sent;
    }
  }
  flushBuf();
  return chunks;
}

/// 校验并补全 `/audio/speech` 接口地址。仅允许 HTTPS（或本地 localhost/127.0.0.1）。
Uri? resolveAiTtsUri(String endpoint) {
  final raw = endpoint.trim();
  if (raw.isEmpty) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null || !uri.hasAuthority) return null;
  final isLocal = uri.host == 'localhost' || uri.host == '127.0.0.1';
  if (uri.scheme != 'https' && !(uri.scheme == 'http' && isLocal)) {
    return null;
  }
  final path = uri.path.replaceAll(RegExp(r'/+$'), '');
  if (path.endsWith('/audio/speech') || path.endsWith('/tts')) {
    return uri.replace(path: path);
  }
  return uri.replace(path: '$path/audio/speech');
}

/// 判断是否为 DeepSeek 官方 TTS 接口（`/v1/tools/tts`）。
bool isDeepSeekTtsUri(Uri uri) =>
    uri.host.contains('deepseek.com') || uri.path.endsWith('/tools/tts');

/// 判断是否为内置免费 Piper TTS 接口（`/api/tts`）。
bool isBuiltInPiperTtsUri(Uri uri) => uri.path.endsWith('/api/tts');

/// 根据音频文件头魔数识别 MIME 类型，兼容 MP3 / WAV / Ogg-Opus。
String detectAudioMime(Uint8List bytes, {required bool defaultWav}) {
  if (bytes.length >= 4) {
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46) {
      return 'audio/wav';
    }
    if (bytes[0] == 0x4F &&
        bytes[1] == 0x67 &&
        bytes[2] == 0x67 &&
        bytes[3] == 0x53) {
      return 'audio/ogg';
    }
  }
  return defaultWav ? 'audio/wav' : 'audio/mpeg';
}

/// 构造语音合成请求体：内置 Piper `/api/tts`、DeepSeek `/v1/tools/tts` 与 OpenAI `/audio/speech` 三协议兼容。
Map<String, Object?> buildAiTtsPayload(
  AiSpeechConfig cfg,
  String text, {
  double speed = 1.0,
  Uri? uri,
}) {
  if (uri != null && isBuiltInPiperTtsUri(uri)) {
    return {
      'text': text,
      'speed': double.parse(speed.clamp(0.7, 1.4).toStringAsFixed(2)),
    };
  }
  final raw = cfg.model.trim();
  if (uri != null && isDeepSeekTtsUri(uri)) {
    final lower = raw.toLowerCase();
    final voiceId = lower.contains('tide') ? 'tide' : 'stella';
    return {
      'text': text,
      'voice_id': voiceId,
      'format': 'wav',
    };
  }
  var model = 'tts-1';
  var voice = 'alloy';
  if (raw.contains('|')) {
    final parts = raw.split('|');
    if (parts[0].trim().isNotEmpty) model = parts[0].trim();
    if (parts.length > 1 && parts[1].trim().isNotEmpty) {
      voice = parts[1].trim();
    }
  } else if (raw.isNotEmpty) {
    final lower = raw.toLowerCase();
    if (lower.startsWith('tts') ||
        lower.contains('speech') ||
        lower.contains('-')) {
      model = raw;
    } else {
      voice = raw;
    }
  }
  return {
    'model': model,
    'input': text,
    'voice': voice,
    'response_format': 'mp3',
    'speed': speed.clamp(0.5, 2.0),
  };
}

/// AI 回复印尼语朗读播放器（支持 1.0× / 0.75× 语速、长文分段预取连播、单活停止与内存缓存）。
class AiTtsPlayer extends ChangeNotifier {
  static const int _maxCacheEntries = 24;

  AudioPlayer? _player;
  StreamSubscription<void>? _completeSub;
  bool _disposed = false;
  bool _loading = false;
  bool _playing = false;
  String? _activeKey;
  double _speed = 1.0;
  final Map<String, Uint8List> _audioCache = {};

  int _playEpoch = 0;
  List<String> _queue = const [];
  int _queueIdx = 0;
  Uri? _activeUri;
  AiSpeechConfig? _activeConfig;
  String? _activeFallbackKey;
  bool _activeIsPiper = false;
  bool _activeIsDs = false;

  bool get loading => _loading;
  bool get playing => _playing;
  String? get activeKey => _activeKey;
  double get speed => _speed;

  bool isActive(String key) => _activeKey == key && (_loading || _playing);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void toggleSpeed() {
    _speed = (_speed - 0.75).abs() < 0.05 ? 1.0 : 0.75;
    if (_player != null && _playing) {
      unawaited(_player!.setPlaybackRate(_speed).catchError((_) {}));
    }
    _notify();
  }

  AudioPlayer _ensurePlayer() {
    if (_player != null) return _player!;
    final p = AudioPlayer();
    _completeSub = p.onPlayerComplete.listen((_) {
      if (_disposed) return;
      if (_activeKey != null && _queueIdx + 1 < _queue.length) {
        _queueIdx++;
        unawaited(_playQueueIndex(_playEpoch));
        return;
      }
      _playing = false;
      _activeKey = null;
      _queue = const [];
      _queueIdx = 0;
      _notify();
    });
    _player = p;
    return p;
  }

  Future<void> stop() async {
    _playEpoch++;
    _loading = false;
    _playing = false;
    _activeKey = null;
    _queue = const [];
    _queueIdx = 0;
    _activeUri = null;
    _activeConfig = null;
    _activeFallbackKey = null;
    try {
      await _player?.stop();
    } catch (_) {}
    _notify();
  }

  String _chunkCacheKey(Uri uri, AiSpeechConfig cfg, bool isPiper, String chunk) =>
      '${uri.toString()}|${isPiper ? 'piper' : cfg.model.trim()}|1.0|$chunk';

  Future<({Uint8List? bytes, String? error})> _fetchChunkBytes({
    required Uri uri,
    required AiSpeechConfig config,
    required String? fallbackApiKey,
    required bool isPiper,
    required String chunk,
  }) async {
    final cacheKey = _chunkCacheKey(uri, config, isPiper, chunk);
    final cached = _audioCache.remove(cacheKey);
    if (cached != null) {
      _audioCache[cacheKey] = cached;
      return (bytes: cached, error: null);
    }

    final apiKey = isPiper
        ? ''
        : (config.apiKey.trim().isNotEmpty
            ? config.apiKey.trim()
            : (fallbackApiKey ?? '').trim());

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.postUrl(uri);
      req.followRedirects = false;
      req.headers.contentType = ContentType.json;
      if (apiKey.isNotEmpty) {
        req.headers.set('Authorization', 'Bearer $apiKey');
      }
      // 始终按 1.0× 合成并缓存，语速切换由播放器 setPlaybackRate 控制，避免双重减速
      req.write(jsonEncode(
          buildAiTtsPayload(config, chunk, speed: 1.0, uri: uri)));
      final resp = await req.close().timeout(const Duration(seconds: 25));
      final bytes = await resp
          .fold<List<int>>(<int>[], (a, b) => a..addAll(b))
          .timeout(const Duration(seconds: 25));
      if (resp.statusCode != 200) {
        final msg = redactKey(utf8.decode(bytes, allowMalformed: true), apiKey);
        return (
          bytes: null,
          error:
              '语音合成失败（HTTP ${resp.statusCode}）${msg.isEmpty ? '' : '：${msg.length > 80 ? msg.substring(0, 80) : msg}'}',
        );
      }
      if (bytes.isEmpty) {
        return (bytes: null, error: '语音接口返回了空音频');
      }
      final data = Uint8List.fromList(bytes);
      _audioCache[cacheKey] = data;
      while (_audioCache.length > _maxCacheEntries) {
        _audioCache.remove(_audioCache.keys.first);
      }
      return (bytes: data, error: null);
    } catch (e) {
      final clean = redactKey('$e', apiKey);
      return (bytes: null, error: '朗读出错：$clean');
    } finally {
      client.close(force: true);
    }
  }

  void _prefetchNext(int epoch) {
    final nextIdx = _queueIdx + 1;
    final uri = _activeUri;
    final cfg = _activeConfig;
    if (epoch != _playEpoch || uri == null || cfg == null || nextIdx >= _queue.length) {
      return;
    }
    unawaited(_fetchChunkBytes(
      uri: uri,
      config: cfg,
      fallbackApiKey: _activeFallbackKey,
      isPiper: _activeIsPiper,
      chunk: _queue[nextIdx],
    ));
  }

  Future<String?> _playQueueIndex(int epoch) async {
    final uri = _activeUri;
    final cfg = _activeConfig;
    if (epoch != _playEpoch || uri == null || cfg == null || _queueIdx >= _queue.length) {
      return null;
    }
    final chunk = _queue[_queueIdx];
    final cacheKey = _chunkCacheKey(uri, cfg, _activeIsPiper, chunk);
    if (!_audioCache.containsKey(cacheKey)) {
      _loading = true;
      _playing = false;
      _notify();
    }

    final res = await _fetchChunkBytes(
      uri: uri,
      config: cfg,
      fallbackApiKey: _activeFallbackKey,
      isPiper: _activeIsPiper,
      chunk: chunk,
    );
    if (epoch != _playEpoch || _disposed) return null;
    if (res.bytes == null) {
      await stop();
      return res.error ?? '音频加载失败';
    }

    _loading = false;
    _playing = true;
    _notify();

    try {
      final player = _ensurePlayer();
      await player.play(
        BytesSource(res.bytes!, mimeType: detectAudioMime(res.bytes!, defaultWav: _activeIsDs)),
      );
      await player.setPlaybackRate(_speed).catchError((_) {});
      _prefetchNext(epoch);
      return null;
    } catch (e) {
      await stop();
      return '音频播放失败：$e';
    }
  }

  /// 播放或停止指定气泡的印尼语正文；返回错误提示（成功为 null）。
  Future<String?> toggleSpeak({
    required String key,
    required String rawText,
    required AiSpeechConfig config,
    String? fallbackApiKey,
    double? speed,
  }) async {
    final targetSpeed = speed ?? _speed;
    if (isActive(key) && (speed == null || (speed - _speed).abs() < 0.01)) {
      await stop();
      return null;
    }

    Uri? uri = resolveAiTtsUri(config.endpoint);
    if (uri == null) {
      final def = kDefaultTtsEndpoint.trim();
      if (def.isNotEmpty && def.toLowerCase() != 'off') {
        uri = Uri.tryParse(def);
      }
    }
    if (uri == null) {
      return '请先在 AI 设置里填写有效的 HTTPS 语音接口地址';
    }

    final isPiper = isBuiltInPiperTtsUri(uri);
    final isDs = !isPiper && isDeepSeekTtsUri(uri);
    final text = extractIndonesianForTts(rawText, maxChars: 4000);
    final chunks = splitTtsChunks(text, maxChunkChars: isPiper ? 300 : 1000);
    if (chunks.isEmpty) {
      return '这条回复里没有可朗读的印尼语内容';
    }

    await stop();
    final epoch = ++_playEpoch;
    _activeKey = key;
    _speed = targetSpeed;
    _queue = chunks;
    _queueIdx = 0;
    _activeUri = uri;
    _activeConfig = config;
    _activeFallbackKey = fallbackApiKey;
    _activeIsPiper = isPiper;
    _activeIsDs = isDs;

    return _playQueueIndex(epoch);
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_completeSub?.cancel());
    _completeSub = null;
    _player?.dispose();
    _player = null;
    super.dispose();
  }
}
