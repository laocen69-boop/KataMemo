import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
// ⚠️ 不引 `package:sqflite`：`sqflite_common_ffi` 已再导出 `ConflictAlgorithm`，
//    两个都引会被 lint 判 unnecessary_import（analyze 必须维持 0 issue）。
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:katamemo/db.dart';
import 'package:katamemo/app_state.dart';
import 'package:katamemo/ocr_scan.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('数据库读写 + AppState 初始化', () async {
    final db = AppDb(dbPath: inMemoryDatabasePath);
    await db.upsertWords([
      {
        'id': 'makan',
        'word': 'makan',
        'tier': 'core',
        'rank': 10,
        'frequency': 100,
        'word_class': 'v',
        'zh': '吃',
        'senses': 'def=test',
        'enabled': 1,
        'favorite': 0,
      },
    ]);
    final cnt = await db.wordCount();
    expect(cnt, 1);
    final due = await db.dueCards();
    expect(due, isEmpty);
    // 「可学」不等于「在记忆里」：没加入记忆的词不进队列（v3.0 的加入判据）
    expect(await db.newWords(limit: 5), isEmpty, reason: 'makan 还没加入记忆，不该被派发');
    await db.planWord(['makan']);
    final fresh = await db.newWords(limit: 5);
    expect(fresh.length, 1);
    expect(fresh.first.word, 'makan');

    // 标记数据版本，让 ensureImported() 跳过导入（否则会清空上面种的词）
    await db.setDataVersion(kDataVersion);

    final app = AppState(db);
    await app.init();
    expect(app.ready, true);
    await db.close();
  });

  test('粘贴文本抓词：词库命中 + 同行中文配对', () async {
    final db = AppDb(dbPath: inMemoryDatabasePath);
    Map<String, Object?> row(String id, String word, String tier) => {
          'id': id,
          'word': word,
          'tier': tier,
          'rank': 10,
          'frequency': 100,
          'word_class': 'n',
          'zh': '释义',
          'senses': '',
          'enabled': 1,
          'favorite': 0,
        };
    await db.upsertWords([
      row('makan', 'makan', 't2'),
      row('toko buku', 'toko buku', 'phrase'),
    ]);
    final outcome = await matchPastedText(db, 'makan 吃\ntoko buku 书店');
    expect(outcome.matched.map((m) => m.card.id).toList(),
        containsAll(['makan', 'toko buku']));
    expect(outcome.missed, isEmpty);
    expect(outcome.rowcount, 2);
    await db.close();
  });

  test('词单 ids_json 坏一行只当空词单，不炸整页（第四十四轮全量检测补）', () async {
    final db = AppDb(dbPath: inMemoryDatabasePath);
    final d = await db.db;
    // 直接插三行词单：一行好、一行坏 JSON、一行空——
    // 原先裸 jsonDecode，坏一行 = listWordLists 抛异常 ⇒ 词库首页永远转圈。
    Future<void> insert(String name, String ids) => d.insert(
        'word_list',
        {
          'name': name,
          'ids_json': ids,
          'created_at': DateTime.now().millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace);
    await insert('好的词单', jsonEncode(['makan', 'minum']));
    await insert('坏的词单', '{不是 JSON');
    await insert('空词单', jsonEncode([]));

    final lists = await db.listWordLists();
    expect(lists.length, 3, reason: '三行都在——坏行不删，只是词数按 0 报');
    final byName = {for (final l in lists) l.$2: l};
    expect(byName['好的词单']!.$3, 2);
    expect(byName['坏的词单']!.$3, 0, reason: '坏 JSON 当 0 词，不抛异常');
    expect(byName['空词单']!.$3, 0);
    expect(await db.wordListIds(byName['坏的词单']!.$1), isEmpty,
        reason: '坏词单详情页显示空态，而不是整页崩掉');
    await db.close();
  });

  // 2026-10-18：额度被调得比「今日已学」还小时，进度条的绿色段要按
  // **先学的那几张**上色（用户口径）。这条钉「取前 n 张 + 复习/新学分类」。
  test('今日前 n 张的构成：按首次作答时间取，复习/新学分桶', () async {
    final db = AppDb(dbPath: inMemoryDatabasePath);
    final d = await db.db;
    final now = DateTime.now();
    final start = AppDb.dayStartMs(now);
    // 两张老卡（昨天首见）今天复习；两张新卡（今天首见）今天首学。
    // 作答顺序：old1 → old2 → new1 → new2。
    final rows = [
      ('old1', start - 86400000, start + 3600000),
      ('old2', start - 86400000, start + 3900000),
      ('new1', start + 600000, start + 4200000),
      ('new2', start + 600000, start + 4500000),
    ];
    for (final (id, firstSeen, ts) in rows) {
      await d.insert('srs', {
        'card_id': id,
        'first_seen': firstSeen,
        'last_review': ts,
        'due': ts + 86400000,
        'reps': 1,
      });
      await d.insert('study_log', {'card_id': id, 'rating': 3, 'ts': ts});
    }

    // 前 3 张 = old1 / old2 / new1 → 2 复习 + 1 新学
    expect(await db.todayFirstComposition(3), (review: 2, newCount: 1));
    // 前 2 张全是复习
    expect(await db.todayFirstComposition(2), (review: 2, newCount: 0));
    // 额度 0：什么都不算（进度条按灰条画）
    expect(await db.todayFirstComposition(0), (review: 0, newCount: 0));
    // 要的比今天学的还多：有多少给多少
    expect(await db.todayFirstComposition(99), (review: 2, newCount: 2));

    await db.close();
  });

  // 2026-11-01：短语词频子轴（A99）。60,830 条短语按 wordfreq Zipf 分 p1/p2/p3，
  // p0 = 两套词频都没有。这里只钉「筛选轴真的能筛到」——分档数量由 A99 与 60_books 负责。
  test('短语词频筛选轴：phraseTier 只命中对应档，单字不受影响', () async {
    Map<String, Object?> row(String id, String word, String tier,
            {String? pt}) =>
        {
          'id': id,
          'word': word,
          'tier': tier,
          'rank': null,
          'frequency': 0,
          'zh': '测试',
          'enabled': 1,
          'favorite': 0,
          'phrase_tier': pt,
        };

    final db = AppDb(dbPath: inMemoryDatabasePath);
    await db.upsertWords([
      row('p_akan_tetapi', 'akan tetapi', 'phrase', pt: 'p1'),
      row('p_makan_siang', 'makan siang', 'phrase', pt: 'p2'),
      row('p_entah_apa', 'entah apa', 'phrase', pt: 'p3'),
      row('p_kosong', 'tanpa freq', 'phrase'), // 无 pt：哪一档都不该命中
      row('w_makan', 'makan', 't2'), // 单字：不该被 phraseTier 命中
    ]);

    expect(await db.countByFilter({'phraseTier': ['p1']}), 1);
    expect(await db.countByFilter({'phraseTier': ['p2']}), 1);
    expect(await db.countByFilter({'phraseTier': ['p1', 'p3']}), 2);
    expect(await db.countByFilter({'phraseTier': ['p0']}), 0,
        reason: 'p0 没有单独节点，靠「词频未知」走 noFreq');

    final hits = await db.wordsByFilter({'phraseTier': ['p1', 'p2']});
    expect(hits.map((w) => w.id).toSet(), {'p_akan_tetapi', 'p_makan_siang'});

    await db.close();
  });

  test('词组与短语细类筛选轴：phraseKind 只命中对应语言学子类，单字不受影响', () async {
    Map<String, Object?> row(String id, String word, String tier,
            {String? phk}) =>
        {
          'id': id,
          'word': word,
          'tier': tier,
          'rank': null,
          'frequency': 0,
          'zh': '测试',
          'enabled': 1,
          'favorite': 0,
          'phrase_kind': phk,
        };

    final db = AppDb(dbPath: inMemoryDatabasePath);
    await db.upsertWords([
      row('p_idiom', 'kambing hitam', 'phrase', phk: 'idiom'),
      row('p_func', 'akan tetapi', 'phrase', phk: 'func'),
      row('p_term', 'asam sulfat', 'phrase', phk: 'term'),
      row('p_nom', 'rumah sakit', 'phrase', phk: 'nominal'),
      row('w_single', 'makan', 't2'),
    ]);

    expect(await db.countByFilter({'phraseKind': ['idiom']}), 1);
    expect(await db.countByFilter({'phraseKind': ['func', 'term']}), 2);
    final hits = await db.wordsByFilter({'phraseKind': ['idiom', 'nominal']});
    expect(hits.map((w) => w.id).toSet(), {'p_idiom', 'p_nom'});
    expect(hits.firstWhere((w) => w.id == 'p_idiom').phraseKindLabel, '习语比喻');
    expect(hits.firstWhere((w) => w.id == 'p_nom').phraseKindLabel, '通用名词词组');

    await db.close();
  });
}
