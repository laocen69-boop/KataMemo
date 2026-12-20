library;

import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;

import 'data_repo.dart' show kDataVersionEffective;
import 'platform/io_shim.dart' show loadWebTextAsset;

class ZhToIdEntry {
  final String id;
  final String note;
  const ZhToIdEntry(this.id, this.note);
}

class ZhToIdIndex {
  ZhToIdIndex._();

  static final ZhToIdIndex instance = ZhToIdIndex._();

  static const String kAssetPath = 'assets/data/zh_to_id_common.json';
  static final RegExp _cjkRe = RegExp(r'[\u4e00-\u9fff]');

  Map<String, List<ZhToIdEntry>>? _map;
  Future<void>? _loading;

  bool get ready => _map != null;

  Future<void> ensureLoaded() {
    if (_map != null) return Future<void>.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final raw = (kIsWeb
              ? await loadWebTextAsset(
                  kAssetPath,
                  cacheBust: '$kDataVersionEffective',
                )
              : null) ??
          await rootBundle.loadString(kAssetPath, cache: false);
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final out = <String, List<ZhToIdEntry>>{};
        for (final e in decoded.entries) {
          final k = e.key.toString().trim();
          final v = e.value;
          if (k.isEmpty || v is! List) continue;
          final list = <ZhToIdEntry>[];
          for (final item in v) {
            if (item is List && item.isNotEmpty) {
              final id = item[0].toString().trim();
              final note = item.length > 1 ? item[1].toString().trim() : '';
              if (id.isNotEmpty) list.add(ZhToIdEntry(id, note));
            }
          }
          if (list.isNotEmpty) out[k] = list;
        }
        _map = out;
      } else {
        _map = const {};
      }
    } catch (_) {
      _map = const {};
    }
  }

  @visibleForTesting
  void loadFromMap(Map<String, List<ZhToIdEntry>> m) {
    _map = m;
    _loading = null;
  }

  @visibleForTesting
  void resetForTest() {
    _map = null;
    _loading = null;
  }

  List<ZhToIdEntry> lookup(String query) {
    final m = _map;
    if (m == null || m.isEmpty) return const [];
    final q = query.trim();
    if (q.isEmpty || !_cjkRe.hasMatch(q)) return const [];

    final direct = m[q];
    if (direct != null && direct.isNotEmpty) return direct;

    var stripped = q;
    while (stripped.length > 1 &&
        (stripped.endsWith('的') ||
            stripped.endsWith('地') ||
            stripped.endsWith('得'))) {
      stripped = stripped.substring(0, stripped.length - 1);
    }
    if (stripped != q) {
      final hit = m[stripped];
      if (hit != null && hit.isNotEmpty) return hit;
    }

    if (stripped.length >= 2) {
      String? bestKey;
      for (final k in m.keys) {
        if (k.length >= 2 && (k.startsWith(stripped) || stripped.contains(k))) {
          if (bestKey == null ||
              (k.startsWith(stripped) && !bestKey.startsWith(stripped)) ||
              k.length > bestKey.length) {
            bestKey = k;
          }
        }
      }
      if (bestKey != null) return m[bestKey]!;
    }
    return const [];
  }
}
