/// 21 天实验数据端到端公钥加密（纯 Dart 实现 RFC 8017 RSA-2048-OAEP-SHA256
/// + SHA-256-CTR + HMAC-SHA256 Encrypt-then-MAC，零外部依赖）。
///
/// 架构原则：
/// - 客户端仅内置研究者 **公钥**（`n`, `e=65537`, `keyId`），**私钥永远只保存在研究者本地电脑**。
/// - 每次提交生成一次性随机 32 字节会话密钥与 16 字节 nonce，服务器只接收并落盘密文信封，
///   即便服务器磁盘泄露也无法解密实验记录。
/// - 与 `scripts/exp_crypto_tool.py`（`pycryptodomex`）逐字节兼容互通。
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'cloud_sync.dart' show hmacSha256, sha256Bytes;

const String kExpEncFormat = 'katamemo-exp-enc-v1';
const String kExpEncAlg = 'RSA-OAEP-2048-SHA256+SHA256CTR-HMACSHA256';

/// 研究者公开加密公钥（非敏感信息，私钥保存在研究者本地，永不入仓、永不上服务器）。
const String kExpDefaultPubKeyId = 'f42ddce6';
const int kExpDefaultPubExponent = 65537;
const String kExpDefaultPubModulusHex =
    '8a165c341add24d5876c1fe41be8466cb1e428d81026ba91fd54295ae3f5a08e'
    '308019da7ba70b38e7e474830212c1b72e520b0a2777f4409c69db0798877717'
    'df4bb6b3b93a9d5d9e77c47adf92f26c34d31d9b6d47f6c5577fb1b8c657376d'
    '93a028fec3dc6e54187a1b27216223cb8d05f9d0819ba7e83824d07fa4ebc809'
    '3340b38314c61605518d497721af7903dcae56f119b95aa81e804a46443a745f'
    '544d82259fd94cd1f79521f4240581ed1ae41d3f0632361dbab38905dbff048b'
    '07289080778bbe9515632f8c4e708e1306a1b3051aa28382cafbc27751deee86'
    'dbe44665c5ac7b4a0c7d7c0bf5b8e5f2621f3857352b42d8d2c713e148f1cd75';

String _hex(Uint8List bytes) {
  final sb = StringBuffer();
  for (final b in bytes) {
    sb.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return sb.toString();
}

Uint8List _hexToBytes(String hex) {
  final clean = hex.trim().toLowerCase();
  final out = Uint8List(clean.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

BigInt _bytesToBigInt(Uint8List bytes) {
  var result = BigInt.zero;
  for (final b in bytes) {
    result = (result << 8) | BigInt.from(b);
  }
  return result;
}

Uint8List _bigIntToBytes(BigInt value, int length) {
  final out = Uint8List(length);
  var v = value;
  for (var i = length - 1; i >= 0; i--) {
    out[i] = (v & BigInt.from(0xff)).toInt();
    v = v >> 8;
  }
  return out;
}

/// RFC 8017 MGF1 with SHA-256.
Uint8List _mgf1Sha256(Uint8List seed, int maskLen) {
  final out = BytesBuilder(copy: false);
  var counter = 0;
  while (out.length < maskLen) {
    final c = Uint8List(4)
      ..[0] = (counter >> 24) & 0xff
      ..[1] = (counter >> 16) & 0xff
      ..[2] = (counter >> 8) & 0xff
      ..[3] = counter & 0xff;
    final input = Uint8List(seed.length + 4)
      ..setAll(0, seed)
      ..setAll(seed.length, c);
    out.add(sha256Bytes(input));
    counter++;
  }
  return Uint8List.fromList(out.toBytes().sublist(0, maskLen));
}

/// RFC 8017 §7.1.1 RSAES-OAEP-ENCRYPT (SHA-256, empty label).
Uint8List rsaOaepEncrypt({
  required Uint8List message,
  required String modulusHex,
  int exponent = kExpDefaultPubExponent,
  Random? rng,
}) {
  final nBytes = _hexToBytes(modulusHex);
  final k = nBytes.length; // 256 for RSA-2048
  const hLen = 32; // SHA-256
  if (message.length > k - 2 * hLen - 2) {
    throw ArgumentError('OAEP message too long: ${message.length}');
  }
  final r = rng ?? Random.secure();
  final lHash = sha256Bytes(const <int>[]);
  final psLen = k - message.length - 2 * hLen - 2;
  final dbLen = k - hLen - 1;
  final db = Uint8List(dbLen);
  db.setAll(0, lHash);
  // ps bytes stay 0x00
  db[hLen + psLen] = 0x01;
  db.setAll(hLen + psLen + 1, message);

  final seed = Uint8List.fromList(List<int>.generate(hLen, (_) => r.nextInt(256)));
  final dbMask = _mgf1Sha256(seed, dbLen);
  final maskedDb = Uint8List(dbLen);
  for (var i = 0; i < dbLen; i++) {
    maskedDb[i] = db[i] ^ dbMask[i];
  }
  final seedMask = _mgf1Sha256(maskedDb, hLen);
  final maskedSeed = Uint8List(hLen);
  for (var i = 0; i < hLen; i++) {
    maskedSeed[i] = seed[i] ^ seedMask[i];
  }
  final em = Uint8List(k);
  em[0] = 0x00;
  em.setAll(1, maskedSeed);
  em.setAll(1 + hLen, maskedDb);

  final n = _bytesToBigInt(nBytes);
  final e = BigInt.from(exponent);
  final m = _bytesToBigInt(em);
  final c = m.modPow(e, n);
  return _bigIntToBytes(c, k);
}

Uint8List _sha256CtrXor(Uint8List encKey, Uint8List nonce, Uint8List data) {
  final out = Uint8List(data.length);
  var blockIdx = 0;
  var pos = 0;
  final buf = Uint8List(encKey.length + nonce.length + 4)
    ..setAll(0, encKey)
    ..setAll(encKey.length, nonce);
  while (pos < data.length) {
    final cOff = encKey.length + nonce.length;
    buf[cOff] = (blockIdx >> 24) & 0xff;
    buf[cOff + 1] = (blockIdx >> 16) & 0xff;
    buf[cOff + 2] = (blockIdx >> 8) & 0xff;
    buf[cOff + 3] = blockIdx & 0xff;
    final stream = sha256Bytes(buf);
    final take = (data.length - pos) < stream.length
        ? (data.length - pos)
        : stream.length;
    for (var i = 0; i < take; i++) {
      out[pos + i] = data[pos + i] ^ stream[i];
    }
    pos += take;
    blockIdx++;
  }
  return out;
}

/// 将匿名实验数据封装为端到端加密信封（`katamemo-exp-enc-v1`）。
Map<String, Object?> encryptExpPayload(
  Map<String, Object?> payload, {
  String modulusHex = kExpDefaultPubModulusHex,
  int exponent = kExpDefaultPubExponent,
  String? keyId,
  Random? rng,
}) {
  final r = rng ?? Random.secure();
  final raw = Uint8List.fromList(utf8.encode(jsonEncode(payload)));
  final masterKey =
      Uint8List.fromList(List<int>.generate(32, (_) => r.nextInt(256)));
  final nonce =
      Uint8List.fromList(List<int>.generate(16, (_) => r.nextInt(256)));
  final encKey = sha256Bytes(<int>[
    ...utf8.encode('katamemo-exp-enc-v1:'),
    ...masterKey,
  ]);
  final macKey = sha256Bytes(<int>[
    ...utf8.encode('katamemo-exp-mac-v1:'),
    ...masterKey,
  ]);
  final ct = _sha256CtrXor(encKey, nonce, raw);
  final ek = rsaOaepEncrypt(
    message: masterKey,
    modulusHex: modulusHex,
    exponent: exponent,
    rng: r,
  );
  final effectiveKeyId = keyId ??
      _hex(sha256Bytes(_hexToBytes(modulusHex))).substring(0, 8);
  final meta = payload['meta'];
  final pid = meta is Map ? (meta['participantId']?.toString().trim() ?? '') : '';

  final header = '$kExpEncFormat|$kExpEncAlg|$effectiveKeyId|$pid\n';
  final macInput = Uint8List.fromList(<int>[
    ...utf8.encode(header),
    ...nonce,
    ...ct,
  ]);
  final mac = _hex(hmacSha256(macKey, macInput));

  return <String, Object?>{
    'format': kExpEncFormat,
    'alg': kExpEncAlg,
    'keyId': effectiveKeyId,
    'participantId': pid,
    'ek': base64Encode(ek),
    'nonce': base64Encode(nonce),
    'ct': base64Encode(ct),
    'mac': mac,
  };
}
