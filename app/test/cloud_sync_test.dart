import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/cloud_sync.dart';

String _hex(Uint8List b) =>
    [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();

void main() {
  group('SHA-256 & HMAC-SHA256', () {
    test('FIPS 180-4 已知向量 abc', () {
      final digest = sha256Bytes(utf8.encode('abc'));
      expect(
        _hex(digest),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('RFC 4231 HMAC-SHA256 测试向量 #1', () {
      final key = List<int>.filled(20, 0x0b);
      final data = utf8.encode('Hi There');
      final mac = hmacSha256(key, data);
      expect(
        _hex(mac),
        'b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7',
      );
    });

    test('RFC 6070 PBKDF2-HMAC-SHA256 测试向量 (c=2)', () {
      final dk = pbkdf2HmacSha256(
        utf8.encode('password'),
        utf8.encode('salt'),
        2,
        32,
      );
      expect(
        _hex(dk),
        'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43',
      );
    });
  });

  group('同步码与端到端加密往返', () {
    test('generateSyncCode / normalizeSyncCode / formatSyncCode / lowEntropy', () {
      final code = generateSyncCode();
      expect(code, matches(RegExp(r'^KM-[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$')));
      expect(isLowEntropySyncCode(code), isFalse);
      expect(isLowEntropySyncCode('KM-AAAA-AAAA-AAAA'), isTrue);
      final norm = normalizeSyncCode('  ${code.toLowerCase()}  ');
      expect(norm.length, 12);
      expect(formatSyncCode(norm), code);
      expect(deriveBucketId(code), deriveBucketId(norm));
      expect(deriveBucketId(code).length, 64);
    });

    test('中文 + 印尼语 JSON 加密解密往返 (KMENC2)', () {
      final code = generateSyncCode();
      final sample = jsonEncode({
        'format': 'katamemo-pack',
        'notes': 'Saya sedang belajar bahasa Indonesia · 正在学习印尼语',
        'count': 1234,
      });
      final plain = Uint8List.fromList(utf8.encode(sample));
      final blob = encryptSyncPayload(plain, code);
      expect(utf8.decode(blob.sublist(0, 6)), 'KMENC2');
      expect(blob.length, 6 + 16 + plain.length + 32);
      final decoded = decryptSyncPayload(blob, code);
      expect(utf8.decode(decoded), sample);
    });

    test('错误同步码或密文被篡改均拒绝解密', () {
      final codeA = generateSyncCode();
      final codeB = generateSyncCode();
      final plain = Uint8List.fromList(utf8.encode('secret-katamemo-progress'));
      final blob = encryptSyncPayload(plain, codeA);

      expect(
        () => decryptSyncPayload(blob, codeB),
        throwsA(isA<CloudSyncException>()),
      );

      final tampered = Uint8List.fromList(blob);
      tampered[25] ^= 0x01;
      expect(
        () => decryptSyncPayload(tampered, codeA),
        throwsA(isA<CloudSyncException>()),
      );
    });
  });
}
