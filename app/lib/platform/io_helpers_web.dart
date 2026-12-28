library;

import 'dart:async' show Completer;
import 'dart:convert' show utf8;
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:sqflite/sqflite.dart' show databaseFactoryOrNull, databaseFactory;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'io_shim_web.dart';

@JS('Headers')
extension type _RangeHeaders._(JSObject _) implements JSObject {
  external factory _RangeHeaders();
  external void set(String name, String value);
}

@JS()
@anonymous
extension type _RangeReqInit._(JSObject _) implements JSObject {
  external factory _RangeReqInit({String method, _RangeHeaders headers, String cache});
}

@JS('DecompressionStream')
extension type _JSDecompressionStream._(JSObject _) implements JSObject {
  external factory _JSDecompressionStream(String format);
}

@JS('ReadableStream')
extension type _JSReadableStream._(JSObject _) implements JSObject {
  external _JSReadableStream pipeThrough(JSObject transform);
}

@JS('Response')
extension type _RangeResp._(JSObject _) implements JSObject {
  external factory _RangeResp(_JSReadableStream stream);
  external int get status;
  external bool get ok;
  external _JSReadableStream? get body;
  external _RangeResp clone();
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

@JS('Response')
extension type _SliceResp._(JSObject _) implements JSObject {
  external factory _SliceResp(JSArrayBuffer body);
}

@JS('caches')
external _JSCacheStorage? get _caches;

extension type _JSCacheStorage._(JSObject _) implements JSObject {
  external JSPromise<_JSCache> open(JSString cacheName);
  @JS('delete')
  external JSPromise<JSBoolean> remove(JSString cacheName);
}

extension type _JSCacheKey._(JSObject _) implements JSObject {
  external String get url;
}

extension type _JSCache._(JSObject _) implements JSObject {
  external JSPromise<_RangeResp?> match(JSString request);
  external JSPromise<JSAny?> put(JSString request, _RangeResp response);
  external JSPromise<JSArray<_JSCacheKey>> keys();
}

const String _kAudioCacheName = 'katamemo-audio-v5';
const String _kAudioSliceCacheName = 'katamemo-audio-slices-v5';
const String _kAudioPackRev = '5';

Future<_JSCache?> _openAudioCache() async {
  try {
    final c = _caches;
    if (c == null) return null;
    return await c.open(_kAudioCacheName.toJS).toDart;
  } catch (_) {
    return null;
  }
}

Future<_JSCache?> _openSliceCache() async {
  try {
    final c = _caches;
    if (c == null) return null;
    return await c.open(_kAudioSliceCacheName.toJS).toDart;
  } catch (_) {
    return null;
  }
}

@JS('fetch')
external JSPromise<_RangeResp> _webFetch(JSString url, [_RangeReqInit? init]);

@JS('window.open')
external JSObject? _windowOpen(
    JSString url, JSString target, JSString features);

bool openWebExternalUrl(String url, {bool popup = false}) {
  try {
    if (popup) {
      _windowOpen(
        url.toJS,
        'katamemo_tr'.toJS,
        'popup=yes,width=560,height=680,noopener,noreferrer'.toJS,
      );
    } else {
      _windowOpen(url.toJS, '_blank'.toJS, 'noopener,noreferrer'.toJS);
    }
    return true;
  } catch (_) {
    return false;
  }
}

@JS('document.createElement')
external _JSInputElement _createInputElement(JSString tagName);

extension type _JSInputElement._(JSObject _) implements JSObject {
  external set type(String value);
  external set accept(String value);
  external _JSFileList? get files;
  external set onchange(JSFunction? handler);
  external set oncancel(JSFunction? handler);
  external void click();
}

extension type _JSFileList._(JSObject _) implements JSObject {
  external int get length;
  external _JSWebFile? item(int index);
}

extension type _JSWebFile._(JSObject _) implements JSObject {
  external String get name;
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

Future<String?> pickWebFileToMemory({String accept = ''}) async {
  final input = _createInputElement('input'.toJS);
  input.type = 'file';
  if (accept.isNotEmpty) input.accept = accept;

  final c = Completer<String?>();
  void finish(String? path) {
    input.onchange = null;
    input.oncancel = null;
    if (!c.isCompleted) c.complete(path);
  }

  input.onchange = ((JSAny? _) {
    final files = input.files;
    if (files == null || files.length == 0) {
      finish(null);
      return;
    }
    final f = files.item(0);
    if (f == null) {
      finish(null);
      return;
    }
    f.arrayBuffer().toDart.then((ab) {
      final bytes = ab.toDart.asUint8List();
      final memPath = '/web_pick/${f.name}';
      File.registerMemoryFile(memPath, bytes);
      finish(memPath);
    }, onError: (Object _) => finish(null));
  }).toJS;

  input.oncancel = ((JSAny? _) => finish(null)).toJS;
  input.click();
  return c.future;
}

bool _webDbInited = false;

void ensureWebDatabaseFactory() {
  if (_webDbInited) return;
  _webDbInited = true;
  if (databaseFactoryOrNull == null) {
    databaseFactory = databaseFactoryFfiWeb;
  }
}

Future<bool> seedWebDatabaseFromAsset(
  String assetRelPath, {
  String? cacheBust,
  void Function(double progress)? onProgress,
}) async {
  ensureWebDatabaseFactory();
  final effectiveBust = (cacheBust != null && cacheBust.isNotEmpty)
      ? cacheBust
      : (assetRelPath.startsWith('assets/audio_pack/') ? _kAudioPackRev : null);
  final url = (effectiveBust == null || effectiveBust.isEmpty)
      ? 'assets/$assetRelPath'
      : 'assets/$assetRelPath?v=$effectiveBust';
  for (var attempt = 0; attempt < 3; attempt++) {
    try {
      onProgress?.call(0.1);
      final resp = (cacheBust != null && cacheBust.isNotEmpty)
          ? await _webFetch(url.toJS).toDart
          : await _webFetch(url.toJS, _RangeReqInit(cache: 'no-cache')).toDart;
      if (!resp.ok || resp.body == null) {
        if (attempt < 2) {
          await Future<void>.delayed(const Duration(seconds: 1));
          continue;
        }
        return false;
      }
      onProgress?.call(0.45);
      final decompressed =
          resp.body!.pipeThrough(_JSDecompressionStream('gzip'));
      final ab = await _RangeResp(decompressed).arrayBuffer().toDart;
      final dbBytes = ab.toDart.asUint8List();
      if (dbBytes.length < 1024) return false;
      onProgress?.call(0.75);
      await databaseFactory.writeDatabaseBytes('katamemo.db', dbBytes);
      onProgress?.call(1.0);
      return true;
    } catch (_) {
      if (attempt < 2) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
  }
  return false;
}

Future<String?> loadWebTextAsset(
  String assetRelPath, {
  String? cacheBust,
}) async {
  final hasBust = cacheBust != null && cacheBust.isNotEmpty;
  final effectiveBust = hasBust
      ? cacheBust
      : (assetRelPath.startsWith('assets/audio_pack/') ? _kAudioPackRev : null);
  final url = (effectiveBust == null || effectiveBust.isEmpty)
      ? 'assets/$assetRelPath'
      : 'assets/$assetRelPath?v=$effectiveBust';
  for (var attempt = 0; attempt < 2; attempt++) {
    try {
      final resp = (hasBust && attempt == 0)
          ? await _webFetch(url.toJS).toDart
          : await _webFetch(url.toJS, _RangeReqInit(cache: 'no-cache')).toDart;
      if (!resp.ok) {
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          continue;
        }
        return null;
      }
      final ab = await resp.arrayBuffer().toDart;
      return utf8.decode(ab.toDart.asUint8List());
    } catch (_) {
      if (attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
  }
  return null;
}

Future<String?> loadWebGzipTextAsset(
  String assetRelPath, {
  String? cacheBust,
  bool persist = false,
}) async {
  final hasBust = cacheBust != null && cacheBust.isNotEmpty;
  final effectiveBust = hasBust
      ? cacheBust
      : (assetRelPath.startsWith('assets/audio_pack/') ? _kAudioPackRev : null);
  final url = (effectiveBust == null || effectiveBust.isEmpty)
      ? 'assets/$assetRelPath'
      : 'assets/$assetRelPath?v=$effectiveBust';
  final maxAttempts = persist ? 1 : 2;
  for (var attempt = 0; attempt < maxAttempts; attempt++) {
    try {
      _RangeResp? resp;
      _JSCache? cache;
      if (persist) {
        cache = await _openAudioCache();
        if (cache != null) {
          resp = await cache.match(url.toJS).toDart;
        }
      }
      if (resp == null) {
        final fetched = (persist || (hasBust && attempt == 0))
            ? await _webFetch(url.toJS).toDart
            : await _webFetch(url.toJS, _RangeReqInit(cache: 'no-cache')).toDart;
        if (!fetched.ok || fetched.body == null) {
          if (attempt + 1 < maxAttempts) {
            await Future<void>.delayed(const Duration(milliseconds: 500));
            continue;
          }
          return null;
        }
        if (persist && cache != null) {
          try {
            await cache.put(url.toJS, fetched.clone()).toDart;
          } catch (_) {}
        }
        resp = fetched;
      }
      if (resp.body == null) return null;
      final decompressed =
          resp.body!.pipeThrough(_JSDecompressionStream('gzip'));
      final ab = await _RangeResp(decompressed).arrayBuffer().toDart;
      return utf8.decode(ab.toDart.asUint8List());
    } catch (_) {
      if (attempt + 1 < maxAttempts) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
  }
  return null;
}

const int _kMaxFullShardsInRam = 3;
const int _kMaxSlicesInRam = 500;
final Map<String, Uint8List> _fullShardCache = {};
final Map<String, Uint8List> _sliceCache = {};
final Map<String, Future<Uint8List?>> _inFlightSlices = {};

void _putFullShardCache(String packAsset, Uint8List full) {
  _fullShardCache.remove(packAsset);
  _fullShardCache[packAsset] = full;
  while (_fullShardCache.length > _kMaxFullShardsInRam) {
    _fullShardCache.remove(_fullShardCache.keys.first);
  }
}

void _putSliceCache(String key, Uint8List bytes) {
  _sliceCache.remove(key);
  _sliceCache[key] = bytes;
  while (_sliceCache.length > _kMaxSlicesInRam) {
    _sliceCache.remove(_sliceCache.keys.first);
  }
}

Future<Uint8List?> fetchWebPackSlice(
  String packAsset,
  int offset,
  int length,
) async {
  final key = '$packAsset#$offset#$length';
  final hotSlice = _sliceCache.remove(key);
  if (hotSlice != null) {
    _sliceCache[key] = hotSlice;
    return hotSlice;
  }

  final cached = _fullShardCache.remove(packAsset);
  if (cached != null) {
    _fullShardCache[packAsset] = cached;
    if (offset >= 0 && offset + length <= cached.length) {
      final slice = cached.sublist(offset, offset + length);
      _putSliceCache(key, slice);
      return slice;
    }
    return null;
  }

  final pending = _inFlightSlices[key];
  if (pending != null) return pending;

  final future = _fetchWebPackSliceOnce(packAsset, offset, length, key);
  _inFlightSlices[key] = future;
  try {
    return await future;
  } finally {
    // ignore: unawaited_futures
    _inFlightSlices.remove(key);
  }
}

Future<Uint8List?> _fetchWebPackSliceOnce(
  String packAsset,
  int offset,
  int length,
  String key,
) async {
  final url = 'assets/$packAsset?v=$_kAudioPackRev';
  final sliceUrl = 'assets/slice/$packAsset?o=$offset&l=$length&v=$_kAudioPackRev';
  try {
    // ① 先查独立单字切片缓存（刷新页面后重听/预取同样秒播）
    final sliceCache = await _openSliceCache();
    if (sliceCache != null) {
      final hit = await sliceCache.match(sliceUrl.toJS).toDart;
      if (hit != null) {
        final ab = await hit.arrayBuffer().toDart;
        final bytes = ab.toDart.asUint8List();
        if (bytes.length == length) {
          _putSliceCache(key, bytes);
          return bytes;
        }
      }
    }

    // ② 再查离线整片缓存
    final cache = await _openAudioCache();
    if (cache != null) {
      final cachedResp = await cache.match(url.toJS).toDart;
      if (cachedResp != null) {
        final ab = await cachedResp.arrayBuffer().toDart;
        final full = ab.toDart.asUint8List();
        _putFullShardCache(packAsset, full);
        if (offset >= 0 && offset + length <= full.length) {
          final slice = full.sublist(offset, offset + length);
          _putSliceCache(key, slice);
          return slice;
        }
      }
    }

    // ③ 未命中缓存才发 Range 206 请求，并把 206 字节写回内存 LRU + 独立 CacheStorage
    final hdr = _RangeHeaders();
    hdr.set('Range', 'bytes=$offset-${offset + length - 1}');
    final resp =
        await _webFetch(url.toJS, _RangeReqInit(method: 'GET', headers: hdr))
            .toDart;
    if (resp.status == 206) {
      final ab = await resp.arrayBuffer().toDart;
      final bytes = ab.toDart.asUint8List();
      if (bytes.length == length) {
        _putSliceCache(key, bytes);
        if (sliceCache != null) {
          try {
            // Cache.put 规范禁止 status=206，用 fresh 200 Response 包装切片字节
            final synth = _SliceResp(ab) as _RangeResp;
            await sliceCache.put(sliceUrl.toJS, synth).toDart;
          } catch (_) {}
        }
        return bytes;
      }
    } else if (resp.status == 200) {
      if (cache != null) {
        try {
          await cache.put(url.toJS, resp.clone()).toDart;
        } catch (_) {}
      }
      final ab = await resp.arrayBuffer().toDart;
      final full = ab.toDart.asUint8List();
      _putFullShardCache(packAsset, full);
      if (offset >= 0 && offset + length <= full.length) {
        final slice = full.sublist(offset, offset + length);
        _putSliceCache(key, slice);
        return slice;
      }
    }
  } catch (_) {}
  return null;
}

Future<int> webAudioCachedShardCount() async {
  final cache = await _openAudioCache();
  if (cache == null) return 0;
  try {
    final keys = await cache.keys().toDart;
    var count = 0;
    for (final k in keys.toDart) {
      final u = k.url;
      final path = Uri.tryParse(u)?.path ?? u;
      if (u.contains('ardi_') && path.endsWith('.pak')) count++;
    }
    return count;
  } catch (_) {
    return 0;
  }
}

Future<void> clearWebAudioCache() async {
  _fullShardCache.clear();
  _sliceCache.clear();
  try {
    await _caches?.remove(_kAudioCacheName.toJS).toDart;
    await _caches?.remove(_kAudioSliceCacheName.toJS).toDart;
  } catch (_) {}
}

Future<void> downloadWebAudioShards(
  int fromBucket,
  int toBucket, {
  int concurrency = 4,
  void Function(int done, int total)? onProgress,
  bool Function()? isCancelled,
}) async {
  final cache = await _openAudioCache();
  if (cache == null) return;
  final total = toBucket - fromBucket + 1;
  var done = 0;
  final batch = concurrency < 1 ? 1 : concurrency;
  for (var start = fromBucket; start <= toBucket; start += batch) {
    if (isCancelled?.call() ?? false) break;
    final end = (start + batch - 1) > toBucket ? toBucket : (start + batch - 1);
    await Future.wait([
      for (var b = start; b <= end; b++)
        () async {
          if (isCancelled?.call() ?? false) return;
          final tag = b.toString().padLeft(2, '0');
          final url = 'assets/assets/audio_pack/ardi_$tag.pak?v=$_kAudioPackRev';
          try {
            final hit = await cache.match(url.toJS).toDart;
            if (hit == null) {
              final resp = await _webFetch(url.toJS).toDart;
              if (resp.ok) {
                await cache.put(url.toJS, resp).toDart;
              }
            }
          } catch (_) {}
          done++;
          onProgress?.call(done, total);
        }(),
    ]);
  }
}

Future<Directory> getApplicationDocumentsDirectory() async =>
    const Directory('/web_docs');

Future<Directory?> getExternalStorageDirectory() async =>
    const Directory('/web_ext');

Future<R> runCompute<R>(R Function() fn) async => fn();

Widget buildFileImage(
  File file, {
  double? width,
  double? height,
  BoxFit? fit,
  int? cacheWidth,
  bool gaplessPlayback = false,
  ImageErrorWidgetBuilder? errorBuilder,
}) =>
    Image.memory(
      file.readAsBytesSync(),
      width: width,
      height: height,
      fit: fit,
      cacheWidth: cacheWidth,
      gaplessPlayback: gaplessPlayback,
      errorBuilder: errorBuilder,
    );
