import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
// ⚠️ 不引 `package:sqflite`：`sqflite_common_ffi` 已再导出 `ConflictAlgorithm`，
//    避免 unnecessary_import（analyze 必须维持 0 issue）。
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:katamemo/db.dart';

/// 静态 + 实跑 SQL 与高频弹窗防爆门禁。
///
/// 收录历次真机实锤踩过的坑（详见 `docs/20-工作流.md` §8）：
/// 1. `w.ex` 等错列名导致 `no such column`（vivo S19 Pro 313 `logcat` 实锤）；
/// 2. `IN (SELECT id FROM words)` 慢查询（改为 `EXISTS`）；
/// 3. 原生端丢失 `WAL` + `synchronous=NORMAL` 引发 `database has been locked`；
/// 4. 高频复用底部弹窗丢失防重入锁 + `finally` 复位，卡顿连点叠出多层弹窗；
/// 5. 核心统计查询未实跑，改 SQL 后静默崩溃。
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('静态扫描：SQL 铁律与弹窗防重入', () {
    List<File> dbFiles() => Directory('lib')
        .listSync()
        .whereType<File>()
        .where((f) {
          final name = f.uri.pathSegments.last;
          return name.startsWith('db') && name.endsWith('.dart');
        })
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    test('lib/db*.dart 不含已知错误列名与 IN (SELECT id FROM words)', () {
      final files = dbFiles();
      expect(files, isNotEmpty, reason: '应在 app/ 目录下运行 flutter test');

      final rules = <(String, RegExp)>[
        ('错列名 w.ex（应为 w.examples）', RegExp(r'\bw\.ex\b(?!amples)', caseSensitive: false)),
        ('错列名 w.s（应为 w.senses）', RegExp(r'\bw\.s\b', caseSensitive: false)),
        ('错列名 w.dv', RegExp(r'\bw\.dv\b', caseSensitive: false)),
        ('错列名 w.gk', RegExp(r'\bw\.gk\b', caseSensitive: false)),
        ('错列名 w.tp（应为 w.topics）', RegExp(r'\bw\.tp\b', caseSensitive: false)),
        (
          'IN (SELECT id FROM words)（应改为 EXISTS）',
          RegExp(r'\bIN\s*\(\s*SELECT\s+id\s+FROM\s+words\b', caseSensitive: false),
        ),
      ];

      final hits = <String>[];
      for (final file in files) {
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final trimmed = lines[i].trimLeft();
          if (trimmed.startsWith('//') || trimmed.startsWith('///')) continue;
          // 去掉行尾注释，避免说明文字误触发
          final code = lines[i].split('//').first;
          for (final (label, re) in rules) {
            if (re.hasMatch(code)) {
              hits.add('${file.path}:${i + 1} [$label] -> $trimmed');
            }
          }
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('lib/db.dart 保留 WAL 与 synchronous=NORMAL 设置', () {
      final text = File('lib/db.dart').readAsStringSync();
      expect(text, contains('PRAGMA journal_mode=WAL'));
      expect(text, contains('PRAGMA synchronous=NORMAL'));
    });

    test('topicProgress 与 bookProgressBatch 保持 srs ∪ plan 驱动', () {
      final text = File('lib/db_stats.dart').readAsStringSync();
      final topicIdx = text.indexOf('topicProgress(');
      expect(topicIdx, greaterThanOrEqualTo(0));
      final topicEnd = text.indexOf('Future<', topicIdx + 1);
      final topicSlice = text.substring(topicIdx, topicEnd > topicIdx ? topicEnd : text.length);
      expect(topicSlice, contains('UNION'),
          reason: 'topicProgress 必须由 srs ∪ plan 驱动，不能退回全表扫描');

      final batchIdx = text.indexOf('bookProgressBatch(');
      expect(batchIdx, greaterThanOrEqualTo(0));
      final batchEnd = text.indexOf('wordsByBand(', batchIdx + 1);
      final batchSlice = text.substring(batchIdx, batchEnd > batchIdx ? batchEnd : text.length);
      expect(batchSlice, contains('SELECT card_id FROM srs UNION SELECT card_id FROM plan'),
          reason: 'bookProgressBatch 必须保持两段透视，不能退回 10 万行 LEFT JOIN');
    });

    test('高频复用底部弹窗均保留防重入锁与 finally 复位', () {
      const guarded = <(String, String)>[
        ('lib/widgets/day_stats_sheet.dart', '_daySheetOpen'),
        ('lib/widgets/word_sheet.dart', '_wordSheetOpen'),
        ('lib/widgets/study_report_sheet.dart', '_reportSheetOpen'),
        ('lib/widgets/studio_shell.dart', '_studioSheetOpen'),
      ];
      for (final (path, flag) in guarded) {
        final text = File(path).readAsStringSync();
        expect(text, contains('bool $flag = false;'), reason: '$path 缺少防重入标志 $flag');
        expect(text, contains('} finally {'), reason: '$path 必须用 try/finally 复位 $flag');
        expect(text, contains('$flag = false;'), reason: '$path 必须在 finally 中复位 $flag');
      }
    });
  });

  group('实跑冒烟：核心统计与学习查询不抛异常', () {
    test('内存库全量跑通核心查询（含 learnedCardsWithExamples）', () async {
      final db = AppDb(dbPath: inMemoryDatabasePath);
      final now = DateTime.now();
      final startMs = AppDb.dayStartMs(now);

      await db.upsertWords([
        {
          'id': 'makan',
          'word': 'makan',
          'tier': 't1',
          'rank': 10,
          'frequency': 1000,
          'word_class': 'v',
          'zh': '吃',
          'senses': 'v. 吃',
          'examples': '[{"id":"Saya makan nasi.","zh":"我吃饭。"}]',
          'topics': '日常',
          'enabled': 1,
          'favorite': 0,
        },
        {
          'id': 'minum',
          'word': 'minum',
          'tier': 't1',
          'rank': 20,
          'frequency': 900,
          'word_class': 'v',
          'zh': '喝',
          'senses': 'v. 喝',
          'examples': '[{"id":"Dia minum air.","zh":"他喝水。"}]',
          'topics': '日常',
          'enabled': 1,
          'favorite': 0,
        },
        {
          'id': 'tidur',
          'word': 'tidur',
          'tier': 't2',
          'rank': 30,
          'frequency': 800,
          'word_class': 'v',
          'zh': '睡觉',
          'senses': 'v. 睡觉',
          'examples': '[]',
          'topics': '生活',
          'enabled': 1,
          'favorite': 0,
        },
      ]);

      await db.planWord(['makan', 'minum', 'tidur']);
      final d = await db.db;
      await d.insert('srs', {
        'card_id': 'makan',
        'due': startMs - 3600000,
        'stability': 12.0,
        'difficulty': 5.0,
        'reps': 2,
        'lapses': 0,
        'state': 2,
        'step': 0,
        'last_review': startMs - 86400000,
        'first_seen': startMs - 86400000 * 2,
      });
      await d.insert('srs', {
        'card_id': 'minum',
        'due': startMs + 3600000,
        'stability': 1.5,
        'difficulty': 6.0,
        'reps': 1,
        'lapses': 0,
        'state': 2,
        'step': 0,
        'last_review': startMs + 600000,
        'first_seen': startMs + 600000,
      });
      await d.insert('study_log', {
        'card_id': 'makan',
        'ts': startMs - 86400000 * 2,
        'rating': 2,
      });
      await d.insert('study_log', {
        'card_id': 'makan',
        'ts': startMs + 300000,
        'rating': 2,
      });

      final exCards = await db.learnedCardsWithExamples(limit: 10);
      expect(exCards.map((c) => c.id), contains('makan'));
      expect(exCards.map((c) => c.id), isNot(contains('tidur')));

      final topics = await db.topicProgress(top: 5, now: now);
      expect(topics, isNotEmpty);

      final allProg = await db.bookProgress(null, now: now, includeAll: false);
      expect(allProg.all, 0, reason: 'includeAll: false 应跳过全表 COUNT(*)');
      expect(allProg.total, 3);
      expect(allProg.started, 2);

      final batch = await db.bookProgressBatch([
        (id: 't1', filter: {'tier': ['t1']}),
        (id: 't2', filter: {'tier': ['t2']}),
      ], now: now);
      expect(batch['t1']!.all, 2);
      expect(batch['t1']!.started, 2);
      expect(batch['t2']!.all, 1);
      expect(batch['t2']!.started, 0);

      final fc = await db.forgetCurveAndRecall();
      expect(fc.bins, isNotEmpty);
      expect(fc.recallRate, isNotNull);

      expect(await db.learnedStabilities(), hasLength(2));
      expect(await db.learnedWordCount(), 2);
      expect(await db.planCount(), 3);
      expect(await db.todayNewCount(), greaterThanOrEqualTo(0));
      expect(await db.todayNewIds(), isA<Set<String>>());

      await db.close();
    });
  });
}
