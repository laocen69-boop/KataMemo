library;

import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'db.dart';
import 'platform/io_shim.dart';
import 'version.dart' show kAppVersion, kBuildNumber;

/// 可选的匿名聚合统计上报地址（默认留空 = 完全离线不发网）。
const String kTelemetryEndpoint = String.fromEnvironment(
  'KM_TELEMETRY_URL',
  defaultValue: '',
);

/// 可选的自建页内翻译接口地址（默认留空 = 未启用，不发网）。
const String kTranslateEndpoint = String.fromEnvironment(
  'KM_TRANSLATE_URL',
  defaultValue: '',
);

class TelemetryService {
  TelemetryService._();

  static const String _kUidKey = 'anon_uid';
  static const String _kOnKey = 'telemetry_on';
  static const String _kQueueKey = 'telemetry_queue';
  static const int _kMaxQueue = 7;

  static Future<bool> isEnabled(AppDb db) async =>
      (await db.metaGet(_kOnKey)) != '0';

  static Future<void> setEnabled(AppDb db, bool on) =>
      db.metaSet(_kOnKey, on ? '1' : '0');

  static Future<String> ensureAnonId(AppDb db) async {
    final existing = await db.metaGet(_kUidKey);
    if (existing != null && existing.length >= 16) return existing;
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final uid = [
      for (final b in bytes) b.toRadixString(16).padLeft(2, '0'),
    ].join();
    await db.metaSet(_kUidKey, uid);
    return uid;
  }

  static String _dayKey([DateTime? now]) {
    final d = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 8));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static Future<bool> hasSentToday(AppDb db, String event) async =>
      (await db.metaGet('telemetry_day_$event')) == _dayKey();

  /// 当天完成有效背词时触发：按自然日去重，同一天最多上报一次 `study_active`。
  static Future<void> recordStudyActive(AppDb db) async {
    if (kTelemetryEndpoint.isEmpty) return;
    if (!await isEnabled(db)) return;
    if (await hasSentToday(db, 'study_active')) return;
    try {
      final today = await db.todayStats();
      final streak = await db.streakDays();
      final progress = await db.bookProgress(null, includeAll: false);
      final b = progress.bands;
      final learned = b.mastered + b.familiar + b.fair + b.weak;
      await ping(
        db,
        event: 'study_active',
        todayCount: (today['new'] ?? 0) + (today['review'] ?? 0),
        streak: streak,
        learned: learned,
      );
    } catch (_) {}
  }

  static Future<void> ping(
    AppDb db, {
    required String event,
    int? learned,
    int? streak,
    int? todayCount,
    bool dedupDaily = true,
  }) async {
    if (kTelemetryEndpoint.isEmpty) return;
    try {
      if (!await isEnabled(db)) return;
      final today = _dayKey();
      if (dedupDaily && await db.metaGet('telemetry_day_$event') == today) {
        return;
      }
      final uri = Uri.tryParse(kTelemetryEndpoint);
      if (uri == null || !uri.hasScheme) return;
      final uid = await ensureAnonId(db);
      final payload = <String, Object?>{
        'event': event,
        'uid': uid,
        'ver': kAppVersion,
        'build': kBuildNumber,
        'platform': kIsWeb ? 'web' : (Platform.isAndroid ? 'android' : 'other'),
        if (learned != null) 'learned': learned,
        if (streak != null) 'streak': streak,
        if (todayCount != null) 'today': todayCount,
        'ts': DateTime.now().toUtc().millisecondsSinceEpoch,
        '_day': today,
      };

      await _flushQueue(db, uri);
      final ok = await _postJson(uri, payload);
      if (ok) {
        if (dedupDaily) {
          await db.metaSet('telemetry_day_$event', today);
        }
      } else {
        await _enqueue(db, payload);
      }
    } catch (_) {
      // 匿名统计永不阻断正常离线使用
    }
  }

  static Future<void> _flushQueue(AppDb db, Uri uri) async {
    final raw = await db.metaGet(_kQueueKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        await db.metaSet(_kQueueKey, '');
        return;
      }
      final remaining = <Map<String, Object?>>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final map = Map<String, Object?>.from(item);
        final ok = await _postJson(uri, map);
        if (!ok) remaining.add(map);
      }
      await db.metaSet(
        _kQueueKey,
        remaining.isEmpty ? '' : jsonEncode(remaining),
      );
    } catch (_) {}
  }

  static Future<void> _enqueue(AppDb db, Map<String, Object?> payload) async {
    final list = <Map<String, Object?>>[];
    final raw = await db.metaGet(_kQueueKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) list.add(Map<String, Object?>.from(item));
          }
        }
      } catch (_) {}
    }
    list.removeWhere(
      (e) => e['event'] == payload['event'] && e['_day'] == payload['_day'],
    );
    list.add(payload);
    if (list.length > _kMaxQueue) {
      list.removeRange(0, list.length - _kMaxQueue);
    }
    await db.metaSet(_kQueueKey, jsonEncode(list));
  }

  static Future<bool> _postJson(Uri uri, Map<String, Object?> payload) async {
    HttpClient? http;
    try {
      final wire = Map<String, Object?>.from(payload)..remove('_day');
      http = HttpClient()..connectionTimeout = const Duration(seconds: 4);
      final req = await http.postUrl(uri);
      req.headers.set('Content-Type', 'application/json; charset=utf-8');
      req.add(utf8.encode(jsonEncode(wire)));
      final resp = await req.close().timeout(const Duration(seconds: 4));
      await resp.drain<void>();
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    } finally {
      try {
        http?.close(force: true);
      } catch (_) {}
    }
  }

  /// 调用自建翻译接口，返回自然中文译文；未配置或失败时返回 null。
  static Future<String?> translateViaServer(String text) async {
    if (kTranslateEndpoint.isEmpty) return null;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(kTranslateEndpoint);
    if (uri == null || !uri.hasScheme) return null;
    HttpClient? http;
    try {
      http = HttpClient()..connectionTimeout = const Duration(seconds: 6);
      final req = await http.postUrl(uri);
      req.headers.set('Content-Type', 'application/json; charset=utf-8');
      req.add(utf8.encode(jsonEncode({
        'text': trimmed.length > 1200 ? trimmed.substring(0, 1200) : trimmed,
        'from': 'id',
        'to': 'zh',
      })));
      final resp = await req.close().timeout(const Duration(seconds: 10));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode < 200 || resp.statusCode >= 300) return null;
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['ok'] == true) {
        final zh = (decoded['zh'] as String? ?? '').trim();
        return zh.isEmpty ? null : zh;
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      try {
        http?.close(force: true);
      } catch (_) {}
    }
  }
}
