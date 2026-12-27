/// 免账号端到端加密云同步（纯 Dart 实现 SHA-256 + HMAC-SHA256 + SHA-256-CTR）。
///
/// 服务端仅保存 `bucketId`（同步码哈希）与密文 `blob`，不存账号、手机号、邮箱或明文学习数据。
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'backup_pack.dart';
import 'db.dart';
import 'platform/io_shim.dart';

/// 云同步接口基址（传入 `--dart-define=KM_SYNC_URL=off` 可禁用）。
const String kCloudSyncEndpoint = String.fromEnvironment(
  'KM_SYNC_URL',
  defaultValue: 'https://katamemo.com/api/sync',
);

const String kCloudSyncCodeMetaKey = 'cloud_sync_code_v1';
const String kCloudSyncTsMetaKey = 'cloud_sync_ts_v1';

class CloudSyncException implements Exception {
  final String message;
  const CloudSyncException(this.message);
  @override
  String toString() => message;
}

class CloudSyncConflictException extends CloudSyncException {
  final int serverUpdatedAtMs;
  const CloudSyncConflictException(super.message, this.serverUpdatedAtMs);
}

class CloudSyncTwoWayResult {
  final PackImportReport? pullReport;
  final CloudSyncPushResult pushResult;
  const CloudSyncTwoWayResult({
    required this.pullReport,
    required this.pushResult,
  });
}

class CloudSyncPushResult {
  final int sizeBytes;
  final int updatedAtMs;
  const CloudSyncPushResult({
    required this.sizeBytes,
    required this.updatedAtMs,
  });
}

class CloudSyncPullResult {
  final PackImportReport report;
  final int updatedAtMs;
  const CloudSyncPullResult({
    required this.report,
    required this.updatedAtMs,
  });
}

const String _kCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const int kSyncPbkdf2Iterations = 10000;
final List<int> _kHeaderMagicV1 = utf8.encode('KMENC1');
final List<int> _kHeaderMagicV2 = utf8.encode('KMENC2');

/// 生成 12 位随机同步码（格式：`KM-XXXX-XXXX-XXXX`，避开 0/O/1/I）。
String generateSyncCode([Random? rng]) {
  final r = rng ?? Random.secure();
  final chars = List<String>.generate(
    12,
    (_) => _kCodeAlphabet[r.nextInt(_kCodeAlphabet.length)],
  );
  return 'KM-${chars.sublist(0, 4).join()}-${chars.sublist(4, 8).join()}-${chars.sublist(8, 12).join()}';
}

/// 标准化用户输入同步码；非法格式抛 [CloudSyncException]。
String normalizeSyncCode(String raw) {
  var clean = raw.toUpperCase().replaceAll(RegExp(r'[\s\-_]+'), '');
  if (clean.startsWith('KM') && clean.length == 14) {
    clean = clean.substring(2);
  }
  if (clean.length < 12 || !RegExp(r'^[A-Z0-9]+$').hasMatch(clean)) {
    throw const CloudSyncException('同步码格式不正确（应为 12 位字母数字，如 KM-XXXX-XXXX-XXXX）');
  }
  return clean;
}

/// 格式化展示同步码（12 位自动转为 `KM-XXXX-XXXX-XXXX`）。
String formatSyncCode(String raw) {
  final norm = normalizeSyncCode(raw);
  if (norm.length == 12) {
    return 'KM-${norm.substring(0, 4)}-${norm.substring(4, 8)}-${norm.substring(8, 12)}';
  }
  return norm;
}

/// 判断用户手填同步码是否熵过低（如全重复字符）。
bool isLowEntropySyncCode(String raw) {
  final norm = normalizeSyncCode(raw);
  return norm.split('').toSet().length < 5;
}

String _toHex(Uint8List bytes) {
  final sb = StringBuffer();
  for (final b in bytes) {
    sb.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return sb.toString();
}

String deriveBucketId(String rawCode) {
  final norm = normalizeSyncCode(rawCode);
  return _toHex(sha256Bytes(utf8.encode('katamemo-sync-bucket-v1:$norm')));
}

Uint8List _deriveEncKeyV1(String normCode) =>
    sha256Bytes(utf8.encode('katamemo-sync-enc-v1:$normCode'));

Uint8List _deriveMacKeyV1(String normCode) =>
    sha256Bytes(utf8.encode('katamemo-sync-mac-v1:$normCode'));

({Uint8List encKey, Uint8List macKey}) _deriveKeysV2(
  String normCode,
  Uint8List nonce,
) {
  final salt = Uint8List.fromList([
    ...utf8.encode('km-sync-v2:'),
    ...nonce,
  ]);
  final dk = pbkdf2HmacSha256(
    utf8.encode(normCode),
    salt,
    kSyncPbkdf2Iterations,
    64,
  );
  return (
    encKey: Uint8List.sublistView(dk, 0, 32),
    macKey: Uint8List.sublistView(dk, 32, 64),
  );
}

/// 使用 `KMENC2`（PBKDF2-HMAC-SHA256 10,000 次）+ 16B nonce + SHA-256-CTR 密文 + 32B HMAC-SHA256 加密。
Uint8List encryptSyncPayload(
  Uint8List plaintext,
  String rawCode, {
  Uint8List? nonceOverride,
}) {
  final norm = normalizeSyncCode(rawCode);

  final Uint8List nonce;
  if (nonceOverride != null) {
    if (nonceOverride.length != 16) {
      throw ArgumentError('nonceOverride must be 16 bytes');
    }
    nonce = nonceOverride;
  } else {
    final r = Random.secure();
    nonce = Uint8List.fromList(List<int>.generate(16, (_) => r.nextInt(256)));
  }

  final keys = _deriveKeysV2(norm, nonce);
  final encKey = keys.encKey;
  final macKey = keys.macKey;

  final cipher = Uint8List(plaintext.length);
  final blockInput = Uint8List(32 + 16 + 4);
  blockInput.setRange(0, 32, encKey);
  blockInput.setRange(32, 48, nonce);

  var offset = 0;
  var counter = 0;
  while (offset < plaintext.length) {
    blockInput[48] = (counter >> 24) & 0xff;
    blockInput[49] = (counter >> 16) & 0xff;
    blockInput[50] = (counter >> 8) & 0xff;
    blockInput[51] = counter & 0xff;
    final keystream = sha256Bytes(blockInput);
    final take = (plaintext.length - offset) < 32 ? (plaintext.length - offset) : 32;
    for (var i = 0; i < take; i++) {
      cipher[offset + i] = plaintext[offset + i] ^ keystream[i];
    }
    offset += take;
    counter++;
  }

  final body = Uint8List(6 + 16 + cipher.length);
  body.setRange(0, 6, _kHeaderMagicV2);
  body.setRange(6, 22, nonce);
  body.setRange(22, body.length, cipher);

  final mac = hmacSha256(macKey, body);
  final out = Uint8List(body.length + 32);
  out.setRange(0, body.length, body);
  out.setRange(body.length, out.length, mac);
  return out;
}

bool _matchesMagic(Uint8List blob, List<int> magic) {
  for (var i = 0; i < 6; i++) {
    if (blob[i] != magic[i]) return false;
  }
  return true;
}

/// 验签并解密云端密文（同时兼容 `KMENC2` 与旧版 `KMENC1`）；同步码错误或数据被篡改抛 [CloudSyncException]。
Uint8List decryptSyncPayload(Uint8List blob, String rawCode) {
  final norm = normalizeSyncCode(rawCode);
  if (blob.length < 6 + 16 + 32) {
    throw const CloudSyncException('云端数据包格式无效或已损坏');
  }
  final isV2 = _matchesMagic(blob, _kHeaderMagicV2);
  final isV1 = !isV2 && _matchesMagic(blob, _kHeaderMagicV1);
  if (!isV1 && !isV2) {
    throw const CloudSyncException('云端数据包版本不受支持');
  }

  final nonce = Uint8List.sublistView(blob, 6, 22);
  final Uint8List encKey;
  final Uint8List macKey;
  if (isV2) {
    final keys = _deriveKeysV2(norm, nonce);
    encKey = keys.encKey;
    macKey = keys.macKey;
  } else {
    encKey = _deriveEncKeyV1(norm);
    macKey = _deriveMacKeyV1(norm);
  }

  final bodyLen = blob.length - 32;
  final body = Uint8List.sublistView(blob, 0, bodyLen);
  final actualMac = Uint8List.sublistView(blob, bodyLen);
  final expectedMac = hmacSha256(macKey, body);

  var diff = 0;
  for (var i = 0; i < 32; i++) {
    diff |= actualMac[i] ^ expectedMac[i];
  }
  if (diff != 0) {
    throw const CloudSyncException('同步码错误或云端数据已损坏');
  }

  final cipher = Uint8List.sublistView(blob, 22, bodyLen);
  final plain = Uint8List(cipher.length);

  final blockInput = Uint8List(32 + 16 + 4);
  blockInput.setRange(0, 32, encKey);
  blockInput.setRange(32, 48, nonce);

  var offset = 0;
  var counter = 0;
  while (offset < cipher.length) {
    blockInput[48] = (counter >> 24) & 0xff;
    blockInput[49] = (counter >> 16) & 0xff;
    blockInput[50] = (counter >> 8) & 0xff;
    blockInput[51] = counter & 0xff;
    final keystream = sha256Bytes(blockInput);
    final take = (cipher.length - offset) < 32 ? (cipher.length - offset) : 32;
    for (var i = 0; i < take; i++) {
      plain[offset + i] = cipher[offset + i] ^ keystream[i];
    }
    offset += take;
    counter++;
  }
  return plain;
}

const List<int> _kSha256K = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];

int _rotr32(int x, int n) => ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);

/// 纯 Dart FIPS 180-4 SHA-256。
Uint8List sha256Bytes(List<int> input) {
  final msgLen = input.length;
  final bitLen = msgLen * 8;
  final totalLen = ((msgLen + 9 + 63) ~/ 64) * 64;
  final padded = Uint8List(totalLen);
  padded.setRange(0, msgLen, input);
  padded[msgLen] = 0x80;
  final hiBits = (bitLen ~/ 0x100000000) & 0xffffffff;
  final loBits = bitLen & 0xffffffff;
  padded[totalLen - 8] = (hiBits >> 24) & 0xff;
  padded[totalLen - 7] = (hiBits >> 16) & 0xff;
  padded[totalLen - 6] = (hiBits >> 8) & 0xff;
  padded[totalLen - 5] = hiBits & 0xff;
  padded[totalLen - 4] = (loBits >> 24) & 0xff;
  padded[totalLen - 3] = (loBits >> 16) & 0xff;
  padded[totalLen - 2] = (loBits >> 8) & 0xff;
  padded[totalLen - 1] = loBits & 0xff;

  var h0 = 0x6a09e667;
  var h1 = 0xbb67ae85;
  var h2 = 0x3c6ef372;
  var h3 = 0xa54ff53a;
  var h4 = 0x510e527f;
  var h5 = 0x9b05688c;
  var h6 = 0x1f83d9ab;
  var h7 = 0x5be0cd19;

  final w = Uint32List(64);
  for (var offset = 0; offset < totalLen; offset += 64) {
    for (var i = 0; i < 16; i++) {
      final j = offset + i * 4;
      w[i] = (padded[j] << 24) |
          (padded[j + 1] << 16) |
          (padded[j + 2] << 8) |
          padded[j + 3];
    }
    for (var i = 16; i < 64; i++) {
      final s0 = _rotr32(w[i - 15], 7) ^ _rotr32(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      final s1 = _rotr32(w[i - 2], 17) ^ _rotr32(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }

    var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
    for (var i = 0; i < 64; i++) {
      final sum1 = _rotr32(e, 6) ^ _rotr32(e, 11) ^ _rotr32(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final temp1 = (h + sum1 + ch + _kSha256K[i] + w[i]) & 0xffffffff;
      final sum0 = _rotr32(a, 2) ^ _rotr32(a, 13) ^ _rotr32(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (sum0 + maj) & 0xffffffff;

      h = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xffffffff;
    }

    h0 = (h0 + a) & 0xffffffff;
    h1 = (h1 + b) & 0xffffffff;
    h2 = (h2 + c) & 0xffffffff;
    h3 = (h3 + d) & 0xffffffff;
    h4 = (h4 + e) & 0xffffffff;
    h5 = (h5 + f) & 0xffffffff;
    h6 = (h6 + g) & 0xffffffff;
    h7 = (h7 + h) & 0xffffffff;
  }

  final out = Uint8List(32);
  final hs = [h0, h1, h2, h3, h4, h5, h6, h7];
  for (var i = 0; i < 8; i++) {
    out[i * 4] = (hs[i] >> 24) & 0xff;
    out[i * 4 + 1] = (hs[i] >> 16) & 0xff;
    out[i * 4 + 2] = (hs[i] >> 8) & 0xff;
    out[i * 4 + 3] = hs[i] & 0xff;
  }
  return out;
}

/// 纯 Dart RFC 2104 HMAC-SHA256。
Uint8List hmacSha256(List<int> key, List<int> data) {
  final kBlock = Uint8List(64);
  if (key.length > 64) {
    final hk = sha256Bytes(key);
    kBlock.setRange(0, 32, hk);
  } else {
    kBlock.setRange(0, key.length, key);
  }
  final ipad = Uint8List(64 + data.length);
  final opad = Uint8List(64 + 32);
  for (var i = 0; i < 64; i++) {
    ipad[i] = kBlock[i] ^ 0x36;
    opad[i] = kBlock[i] ^ 0x5c;
  }
  ipad.setRange(64, ipad.length, data);
  final inner = sha256Bytes(ipad);
  opad.setRange(64, opad.length, inner);
  return sha256Bytes(opad);
}

/// 纯 Dart RFC 2898 PBKDF2-HMAC-SHA256。
Uint8List pbkdf2HmacSha256(
  List<int> password,
  List<int> salt,
  int iterations,
  int dkLen,
) {
  final out = Uint8List(dkLen);
  final blockCount = (dkLen + 31) ~/ 32;
  final saltBlock = Uint8List(salt.length + 4);
  saltBlock.setRange(0, salt.length, salt);

  var outOffset = 0;
  for (var block = 1; block <= blockCount; block++) {
    saltBlock[salt.length] = (block >> 24) & 0xff;
    saltBlock[salt.length + 1] = (block >> 16) & 0xff;
    saltBlock[salt.length + 2] = (block >> 8) & 0xff;
    saltBlock[salt.length + 3] = block & 0xff;

    var u = hmacSha256(password, saltBlock);
    final t = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = hmacSha256(password, u);
      for (var j = 0; j < 32; j++) {
        t[j] ^= u[j];
      }
    }
    final take = (dkLen - outOffset) < 32 ? (dkLen - outOffset) : 32;
    out.setRange(outOffset, outOffset + take, t);
    outOffset += take;
  }
  return out;
}

class CloudSyncService {
  CloudSyncService._();

  static bool get enabled {
    final raw = kCloudSyncEndpoint.trim();
    return raw.isNotEmpty && raw.toLowerCase() != 'off';
  }

  static Uri _endpoint(String action) {
    if (!enabled) {
      throw const CloudSyncException('当前构建未启用云端同步服务');
    }
    final base = kCloudSyncEndpoint.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse('$base/$action');
    if (uri == null || !uri.hasAuthority) {
      throw const CloudSyncException('云端同步接口地址无效');
    }
    final isLocal = uri.host == 'localhost' || uri.host == '127.0.0.1';
    if (uri.scheme != 'https' && !(uri.scheme == 'http' && isLocal)) {
      throw const CloudSyncException('云端同步仅允许 HTTPS 连接');
    }
    return uri;
  }

  static Future<CloudSyncPushResult> push(
    AppDb appDb, {
    required String code,
    required int schemaVersion,
    required int dataVersion,
    required String appVersion,
    int? expectedUpdatedAtMs,
  }) async {
    final formatted = formatSyncCode(code);
    final bucket = deriveBucketId(formatted);
    final d = await appDb.db;
    final pack = await BackupPack.export(
      d,
      schemaVersion: schemaVersion,
      dataVersion: dataVersion,
      appVersion: appVersion,
    );
    final plainBytes = Uint8List.fromList(utf8.encode(jsonEncode(pack)));
    final cipherBytes = encryptSyncPayload(plainBytes, formatted);
    final blobB64 = base64Encode(cipherBytes);

    final uri = _endpoint('push');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.postUrl(uri);
      req.followRedirects = false;
      req.headers.contentType = ContentType.json;
      final payload = <String, Object?>{'bucket': bucket, 'blob': blobB64};
      if (expectedUpdatedAtMs != null) {
        payload['expected_updated_at'] = expectedUpdatedAtMs;
      }
      req.write(jsonEncode(payload));
      final resp = await req.close().timeout(const Duration(seconds: 25));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode == 409) {
        int serverTs = 0;
        try {
          final dec = jsonDecode(body);
          if (dec is Map) {
            serverTs = (dec['updated_at'] as num?)?.toInt() ?? 0;
          }
        } catch (_) {}
        throw CloudSyncConflictException(
          '云端已有更新版本，请先使用「一键双向同步」或「从云端拉取并合并」以免覆盖较新进度。',
          serverTs,
        );
      }
      if (resp.statusCode != 200) {
        throw CloudSyncException('云端上传失败（HTTP ${resp.statusCode}）');
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map || decoded['ok'] != true) {
        throw const CloudSyncException('云端返回异常');
      }
      final ts = (decoded['updated_at'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch;
      final size = (decoded['size'] as num?)?.toInt() ?? cipherBytes.length;
      await appDb.metaSet(kCloudSyncCodeMetaKey, formatted);
      await appDb.metaSet(kCloudSyncTsMetaKey, ts.toString());
      return CloudSyncPushResult(sizeBytes: size, updatedAtMs: ts);
    } finally {
      client.close(force: true);
    }
  }

  /// 一键双向同步：先尝试拉取并合并云端备份（若云端为空则跳过），再用乐观锁上传合并后的最新进度。
  static Future<CloudSyncTwoWayResult> syncBothWays(
    AppDb appDb, {
    required String code,
    required int schemaVersion,
    required int dataVersion,
    required String appVersion,
  }) async {
    PackImportReport? pullReport;
    int expectedTs = 0;
    try {
      final pulled = await pullAndMerge(
        appDb,
        code: code,
        localSchemaVersion: schemaVersion,
      );
      pullReport = pulled.report;
      expectedTs = pulled.updatedAtMs;
    } on CloudSyncException catch (e) {
      if (!e.message.contains('还没有这个同步码的备份')) rethrow;
    }
    final pushed = await push(
      appDb,
      code: code,
      schemaVersion: schemaVersion,
      dataVersion: dataVersion,
      appVersion: appVersion,
      expectedUpdatedAtMs: expectedTs,
    );
    return CloudSyncTwoWayResult(pullReport: pullReport, pushResult: pushed);
  }

  static Future<CloudSyncPullResult> pullAndMerge(
    AppDb appDb, {
    required String code,
    required int localSchemaVersion,
  }) async {
    final formatted = formatSyncCode(code);
    final bucket = deriveBucketId(formatted);
    final uri = _endpoint('pull');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.postUrl(uri);
      req.followRedirects = false;
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({'bucket': bucket}));
      final resp = await req.close().timeout(const Duration(seconds: 25));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode == 404) {
        throw const CloudSyncException('云端还没有这个同步码的备份，请先在原设备点击「上传进度到云端」');
      }
      if (resp.statusCode != 200) {
        throw CloudSyncException('云端拉取失败（HTTP ${resp.statusCode}）');
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map || decoded['ok'] != true) {
        throw const CloudSyncException('云端返回异常');
      }
      final blobB64 = decoded['blob'] as String? ?? '';
      if (blobB64.isEmpty) {
        throw const CloudSyncException('云端备份数据为空');
      }
      final cipherBytes = Uint8List.fromList(base64Decode(blobB64));
      final plainBytes = decryptSyncPayload(cipherBytes, formatted);
      final rawJson = jsonDecode(utf8.decode(plainBytes));
      if (rawJson is! Map) {
        throw const CloudSyncException('云端数据包结构无效');
      }
      final pack = rawJson.cast<String, Object?>();
      final d = await appDb.db;
      final report = await d.transaction(
        (txn) => BackupPack.import(
          txn,
          pack,
          localSchemaVersion: localSchemaVersion,
        ),
      );
      final ts = (decoded['updated_at'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch;
      await appDb.metaSet(kCloudSyncCodeMetaKey, formatted);
      await appDb.metaSet(kCloudSyncTsMetaKey, ts.toString());
      return CloudSyncPullResult(report: report, updatedAtMs: ts);
    } finally {
      client.close(force: true);
    }
  }
}
