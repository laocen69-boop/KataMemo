library;

import 'package:sqflite/sqflite.dart';

const String kPackFormat = 'katamemo-pack';
const int kPackFormatVersion = 1;

const List<String> kPackSettingKeys = [
  'new_quota', 'auto_speak', 'retention', 'dark_mode', 'theme_mode',
  'fsrs_load_balance', 'study_mode',
  'show_intervals', 'library_sort', 'study_ui_style', 'lib_ui_style',
  'reminder_on', 'current_book',
  'fsrs_w', 'fsrs_w_ts',
  'translation_progress_v1',
  'listening_progress_v1',
  'speaking_progress_v1',
  'writing_progress_v1',
  'reader_font_size_v1',
  'reader_paper_tint_v1',
  'reader_ignored_words_v1',
  'reader_history_v1',
  'writing_drafts_v1',
  'learner_memory_v1',
  'ai_learning_memory',
  'ai_memory_enabled',
];

class PackImportReport {
  int srsNew = 0, srsUpdated = 0, srsKept = 0;
  int logAdded = 0, logSkipped = 0;
  int planAdded = 0, editApplied = 0, listAdded = 0, customAdded = 0;
  int grammarEditApplied = 0;
  int unmatched = 0;
  List<String> unmatchedSample = [];
}

class PackException implements Exception {
  final String message;
  PackException(this.message);
  @override
  String toString() => message;
}

class BackupPack {
  BackupPack._();

  static Future<Map<String, Object?>> export(
    DatabaseExecutor db, {
    required int schemaVersion,
    required int dataVersion,
    required String appVersion,
  }) async {
    final logs = await db
        .rawQuery('SELECT card_id, rating, ts FROM study_log ORDER BY ts');
    final meta = await db.query('meta');
    return {
      'format': kPackFormat,
      'formatVersion': kPackFormatVersion,
      'schemaVersion': schemaVersion,
      'dataVersion': dataVersion,
      'appVersion': appVersion,
      'exportedAt': DateTime.now().millisecondsSinceEpoch,
      'srs': await db.query('srs'),

      'studyLog': [
        for (final r in logs) [r['card_id'], r['rating'], r['ts']]
      ],
      'plan': await db.query('plan'),
      'userEdit': await db.query('user_edit'),
      'wordList':
          await db.rawQuery('SELECT name, ids_json, created_at FROM word_list'),

      'grammarProgress': await db.query('grammar_progress'),

      'grammarEdit': await db.query('grammar_edit'),

      'customWords': await db
          .rawQuery('SELECT * FROM words WHERE COALESCE(user_word,0)=1'),

      'wordFlags': await db.rawQuery(
          'SELECT id, favorite, enabled FROM words WHERE COALESCE(user_word,0)=0 '
          "AND (COALESCE(favorite,0)=1 OR (COALESCE(enabled,1)=0 AND COALESCE(tier,'') NOT IN ('lookup','derived','redup')))"),
      'meta': [
        for (final m in meta)
          if (kPackSettingKeys.contains(m['k']) ||
              (m['k'] as String).startsWith('checkin:'))
            {'k': m['k'], 'v': m['v']}
      ],
    };
  }

  static Future<PackImportReport> import(
    DatabaseExecutor txn,
    Map<String, Object?> pack, {
    required int localSchemaVersion,
    bool restoreSettings = true,
  }) async {
    if (pack['format'] != kPackFormat) {
      throw PackException('这不是 KataMemo 的学习数据包。');
    }
    final fv = (pack['formatVersion'] as num?)?.toInt() ?? 0;
    final sv = (pack['schemaVersion'] as num?)?.toInt() ?? 0;
    if (fv > kPackFormatVersion || sv > localSchemaVersion) {
      throw PackException('这个数据包来自更新版本的 App，请先把 App 升级到最新版再导入。');
    }
    final rep = PackImportReport();
    final orphan = <String>{};
    List<Map<String, Object?>> list(String k) => _listOfMaps(pack, k);

    for (final w in list('customWords')) {
      final id = _reqStr(w, 'id', 'customWords');
      _reqStr(w, 'word', 'customWords');
      final has = await txn.rawQuery('SELECT 1 FROM words WHERE id=?', [id]);
      if (has.isEmpty) {
        final filtered = _pickCols(w, _kWordCols)..['user_word'] = 1;
        await txn.insert('words', filtered);
        rep.customAdded++;
      }
    }
    final known = {
      for (final r in await txn.rawQuery('SELECT id FROM words'))
        r['id'] as String
    };
    bool ok(String id) {
      if (known.contains(id)) return true;
      orphan.add(id);
      return false;
    }

    final keptLocalNewer = <String>{};
    final incomingSrsIds = <String>{};
    final local = {
      for (final r in await txn.query('srs')) r['card_id'] as String: r
    };
    for (final r in list('srs')) {
      final id = _reqStr(r, 'card_id', 'srs');
      final st = _optNum(r, 'stability', 'srs');
      final diff = _optNum(r, 'difficulty', 'srs');
      final due = _optInt(r, 'due', 'srs');
      final rLrRaw = _optInt(r, 'last_review', 'srs');
      final reps = _optInt(r, 'reps', 'srs');
      final lapses = _optInt(r, 'lapses', 'srs');
      final state = _optInt(r, 'state', 'srs');
      final step = _optInt(r, 'step', 'srs');
      final fsB = _optInt(r, 'first_seen', 'srs');
      if (!ok(id)) continue;
      incomingSrsIds.add(id);
      final cur = local[id];
      final cleanRow = <String, Object?>{
        'card_id': id,
        'stability': st ?? 0,
        'difficulty': diff ?? 5,
        'due': due,
        'last_review': rLrRaw,
        'reps': reps ?? 0,
        'lapses': lapses ?? 0,
        'state': state ?? 0,
        'step': step ?? 0,
        'first_seen': fsB,
      };
      if (cur == null) {
        await txn.insert('srs', cleanRow);
        rep.srsNew++;
        continue;
      }
      final fsA = (cur['first_seen'] as num?)?.toInt();
      final fs =
          fsA == null ? fsB : (fsB == null ? fsA : (fsA < fsB ? fsA : fsB));
      final curLr = (cur['last_review'] as num?)?.toInt() ?? 0;
      final rLr = rLrRaw ?? 0;
      final newer = rLr > curLr;
      if (newer) {
        await txn.update(
            'srs',
            {
              'stability': cleanRow['stability'],
              'difficulty': cleanRow['difficulty'],
              'due': cleanRow['due'],
              'last_review': cleanRow['last_review'],
              'reps': cleanRow['reps'],
              'lapses': cleanRow['lapses'],
              'state': cleanRow['state'],
              'step': cleanRow['step'],
              'first_seen': fs,
            },
            where: 'card_id=?',
            whereArgs: [id]);
        rep.srsUpdated++;
      } else {
        if (curLr > rLr) keptLocalNewer.add(id);
        await txn.update('srs', {'first_seen': fs},
            where: 'card_id=?', whereArgs: [id]);
        rep.srsKept++;
      }
    }
    for (final id in local.keys) {
      if (!incomingSrsIds.contains(id)) keptLocalNewer.add(id);
    }

    final have = {
      for (final r
          in await txn.rawQuery('SELECT card_id, ts, rating FROM study_log'))
        '${r['card_id']}|${r['ts']}|${r['rating']}'
    };
    final rawLogs = pack['studyLog'];
    if (rawLogs != null && rawLogs is! List) {
      throw PackException('数据包格式无效（studyLog 应为数组）。');
    }
    final batch = txn.batch();
    for (final item in (rawLogs as List?) ?? const []) {
      if (item is! List || item.length < 3 || item[0] is! String) {
        throw PackException('数据包格式无效（studyLog 条目格式错误）。');
      }
      final id = item[0] as String;
      final rating = _numToInt(item[1], 'studyLog.rating');
      final ts = _numToInt(item[2], 'studyLog.ts');
      if (!ok(id)) continue;
      final key = '$id|$ts|$rating';
      if (have.contains(key)) {
        rep.logSkipped++;
        continue;
      }
      have.add(key);
      batch.insert('study_log', {'card_id': id, 'rating': rating, 'ts': ts});
      rep.logAdded++;
    }
    await batch.commit(noResult: true);

    final incomingPlanIds = <String>{};
    for (final r in list('plan')) {
      final id = _reqStr(r, 'card_id', 'plan');
      final ts = _optInt(r, 'ts', 'plan');
      if (ts == null) {
        throw PackException('数据包格式无效（plan.ts 缺失或类型错误）。');
      }
      if (!ok(id)) continue;
      incomingPlanIds.add(id);
      final cur =
          await txn.rawQuery('SELECT ts FROM plan WHERE card_id=?', [id]);
      if (cur.isEmpty) {
        await txn.insert('plan', {'card_id': id, 'ts': ts});
        rep.planAdded++;
        await txn.update('words', {'enabled': 1},
            where: 'id=? AND enabled=0', whereArgs: [id]);
      } else if (ts < ((cur.first['ts'] as num?)?.toInt() ?? ts)) {
        await txn.update('plan', {'ts': ts},
            where: 'card_id=?', whereArgs: [id]);
      }
    }
    final localOnlyPlanned = {
      for (final r in await txn.rawQuery('SELECT card_id FROM plan'))
        if (!incomingPlanIds.contains(r['card_id'] as String))
          r['card_id'] as String
    };

    for (final r in list('userEdit')) {
      final id = _reqStr(r, 'card_id', 'userEdit');
      final field = _reqStr(r, 'field', 'userEdit');
      final val = r['value'];
      if (val != null && val is! String) {
        throw PackException('数据包格式无效（userEdit.value 类型错误）。');
      }
      final inTs = _optInt(r, 'ts', 'userEdit') ?? 0;
      if (!ok(id)) continue;
      final cur = await txn.rawQuery(
          'SELECT ts FROM user_edit WHERE card_id=? AND field=?', [id, field]);
      if (cur.isEmpty || inTs > ((cur.first['ts'] as num?)?.toInt() ?? 0)) {
        await txn.insert(
            'user_edit',
            {'card_id': id, 'field': field, 'value': val, 'ts': inTs},
            conflictAlgorithm: ConflictAlgorithm.replace);
        rep.editApplied++;
      }
    }

    final localLists = [
      for (final r
          in await txn.rawQuery('SELECT name, ids_json FROM word_list'))
        {'name': r['name'] as String, 'ids': r['ids_json'] as String}
    ];
    final names = {for (final l in localLists) l['name']!};
    for (final r in list('wordList')) {
      final name = _reqStr(r, 'name', 'wordList');
      final ids = _reqStr(r, 'ids_json', 'wordList');
      final createdAt = _optInt(r, 'created_at', 'wordList');
      final same = localLists.any((l) =>
          l['ids'] == ids &&
          (l['name'] == name || l['name']!.startsWith('$name（导入')));
      if (same) continue;
      var n = name;
      if (names.contains(n)) {
        n = '$name（导入）';
        var i = 2;
        while (names.contains(n)) {
          n = '$name（导入$i）';
          i++;
        }
      }
      await txn.insert(
          'word_list', {'name': n, 'ids_json': ids, 'created_at': createdAt});
      names.add(n);
      localLists.add({'name': n, 'ids': ids});
      rep.listAdded++;
    }

    for (final r in list('grammarProgress')) {
      final cid = _reqStr(r, 'card_id', 'grammarProgress');
      final inSeen = _optInt(r, 'seen_at', 'grammarProgress');
      final inStar = (_optInt(r, 'starred', 'grammarProgress') ?? 0) != 0;
      final inOk = _optInt(r, 'drill_ok', 'grammarProgress') ?? 0;
      final inTot = _optInt(r, 'drill_total', 'grammarProgress') ?? 0;
      final cur = await txn.query('grammar_progress',
          where: 'card_id = ?', whereArgs: [cid], limit: 1);
      if (cur.isEmpty) {
        await txn.insert('grammar_progress', {
          'card_id': cid,
          'seen_at': inSeen,
          'starred': inStar ? 1 : 0,
          'drill_ok': inOk,
          'drill_total': inTot,
        });
        continue;
      }
      final c = cur.first;
      await txn.update(
          'grammar_progress',
          {
            'seen_at': _maxInt((c['seen_at'] as num?)?.toInt(), inSeen),
            'starred':
                (((c['starred'] as num?)?.toInt() ?? 0) != 0 || inStar) ? 1 : 0,
            'drill_ok': _maxInt((c['drill_ok'] as num?)?.toInt(), inOk),
            'drill_total': _maxInt((c['drill_total'] as num?)?.toInt(), inTot),
          },
          where: 'card_id = ?',
          whereArgs: [cid]);
    }

    for (final r in list('grammarEdit')) {
      final scope = _reqStr(r, 'scope', 'grammarEdit');
      final pageId = _reqStr(r, 'page_id', 'grammarEdit');
      final blockKey = _reqStr(r, 'block_key', 'grammarEdit');
      final kind = _reqStr(r, 'kind', 'grammarEdit');
      final payload = _reqStr(r, 'payload', 'grammarEdit');
      final inTs = _optInt(r, 'ts', 'grammarEdit') ?? 0;
      final cur = await txn.rawQuery(
          'SELECT ts FROM grammar_edit WHERE scope=? AND page_id=? AND block_key=?',
          [scope, pageId, blockKey]);
      if (cur.isEmpty || inTs > ((cur.first['ts'] as num?)?.toInt() ?? 0)) {
        await txn.insert(
            'grammar_edit',
            {
              'scope': scope,
              'page_id': pageId,
              'block_key': blockKey,
              'kind': kind,
              'payload': payload,
              'ts': inTs,
            },
            conflictAlgorithm: ConflictAlgorithm.replace);
        rep.grammarEditApplied++;
      }
    }

    // 7) 库词的收藏 / 停用标记（安全合并：不抹掉本地已收藏，不让旧包覆盖本地更新的 SRS 词）
    for (final r in list('wordFlags')) {
      final idRaw = r['id'];
      if (idRaw == null) continue;
      if (idRaw is! String) {
        throw PackException('数据包格式无效（wordFlags.id 类型错误）。');
      }
      final id = idRaw;
      final patch = <String, Object?>{};
      if ((_optInt(r, 'favorite', 'wordFlags') ?? 0) == 1) {
        patch['favorite'] = 1;
      }
      final en = _optInt(r, 'enabled', 'wordFlags');
      if (en != null &&
          !keptLocalNewer.contains(id) &&
          !(en == 0 && localOnlyPlanned.contains(id))) {
        patch['enabled'] = en;
      }
      if (patch.isEmpty) continue;
      await txn.update('words', patch,
          where: 'id=? AND COALESCE(user_word,0)=0', whereArgs: [id]);
    }

    for (final m in list('meta')) {
      final k = _reqStr(m, 'k', 'meta');
      final v = m['v'];
      if (v != null && v is! String) {
        throw PackException('数据包格式无效（meta.v 类型错误）。');
      }
      if (k.startsWith('checkin:')) {
        await txn.insert('meta', {'k': k, 'v': v},
            conflictAlgorithm: ConflictAlgorithm.ignore);
      } else if (restoreSettings && kPackSettingKeys.contains(k)) {
        await txn.insert('meta', {'k': k, 'v': v},
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }

    rep.unmatched = orphan.length;
    rep.unmatchedSample = (orphan.toList()..sort()).take(20).toList();
    return rep;
  }
}

const Set<String> _kWordCols = {
  'id', 'word', 'tier', 'rank', 'frequency', 'phonetic', 'word_class',
  'full_name', 'affix_type', 'pos_all', 'proper_kind', 'domains', 'topics',
  'origin', 'base_word', 'non_standard', 'non_standard_forms', 'clitics',
  'variants', 'senses', 'examples', 'derivations', 'gabungan', 'root_count',
  'zh', 'search_aliases', 'affix_base', 'affixes', 'grammar_function',
  'grammar_notes', 'audio_ardi', 'audio_gadis', 'audio_human', 'audio_parts',
  'mnemonic', 'mnemonic_default', 'mnemonic_images', 'phrase_tier',
  'phrase_kind', 'zh_pos', 'quiz_zh', 'user_word', 'user_blocks', 'card_order',
  'no_freq', 'enabled', 'favorite',
};

Map<String, Object?> _pickCols(Map<String, Object?> row, Set<String> allow) => {
      for (final e in row.entries)
        if (allow.contains(e.key)) e.key: e.value,
    };

List<Map<String, Object?>> _listOfMaps(Map<String, Object?> pack, String key) {
  final raw = pack[key];
  if (raw == null) return const [];
  if (raw is! List) {
    throw PackException('数据包格式无效（$key 应为数组）。');
  }
  final out = <Map<String, Object?>>[];
  for (final item in raw) {
    if (item is! Map) {
      throw PackException('数据包格式无效（$key 元素应为对象）。');
    }
    out.add(item.cast<String, Object?>());
  }
  return out;
}

String _reqStr(Map<String, Object?> row, String field, String section) {
  final v = row[field];
  if (v is! String || v.isEmpty) {
    throw PackException('数据包格式无效（$section.$field 缺失或类型错误）。');
  }
  return v;
}

int? _optInt(Map<String, Object?> row, String field, String section) {
  final v = row[field];
  if (v == null) return null;
  if (v is num && v.isFinite) return v.toInt();
  throw PackException('数据包格式无效（$section.$field 应为整数）。');
}

num? _optNum(Map<String, Object?> row, String field, String section) {
  final v = row[field];
  if (v == null) return null;
  if (v is num && v.isFinite) return v;
  throw PackException('数据包格式无效（$section.$field 应为数字）。');
}

int _numToInt(Object? v, String label) {
  if (v is num && v.isFinite) return v.toInt();
  throw PackException('数据包格式无效（$label 应为整数）。');
}

int? _maxInt(int? a, int? b) {
  if (a == null) return b;
  if (b == null) return a;
  return a > b ? a : b;
}
