import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:katamemo/db.dart';
import 'package:katamemo/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('WordCard.canEnroll allows lookup and blocks affix', () {
    final lookupCard = WordCard(
      id: 'cicak',
      word: 'cicak',
      tier: 'lookup',
      zh: '壁虎（非标准写法；标准写法：cecak）',
      enabled: false,
    );
    final affixCard = WordCard(
      id: 'me-',
      word: 'me-',
      tier: 'affix',
      zh: '主动动词前缀',
      enabled: false,
    );
    final coreCard = WordCard(
      id: 'makan',
      word: 'makan',
      tier: 't1',
      zh: '吃',
      enabled: true,
    );

    expect(lookupCard.canEnroll, isTrue);
    expect(coreCard.canEnroll, isTrue);
    expect(affixCard.canEnroll, isFalse);
  });

  test('planWords enables lookup card and replayPlannedDerived preserves it',
      () async {
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    final db = AppDb(dbPath: inMemoryDatabasePath);
    final raw = await db.db;

    await raw.insert('words', {
      'id': 'cicak',
      'word': 'cicak',
      'tier': 'lookup',
      'zh': '壁虎（非标准写法；标准写法：cecak）',
      'enabled': 0,
    });
    await raw.insert('words', {
      'id': 'unplanned_lk',
      'word': 'unplanned_lk',
      'tier': 'lookup',
      'zh': '未加入查词卡',
      'enabled': 0,
    });
    await raw.insert('words', {
      'id': 'me-',
      'word': 'me-',
      'tier': 'affix',
      'zh': '主动动词前缀',
      'enabled': 0,
    });

    expect(await db.newWords(limit: 10), isEmpty);

    await db.planWord(['cicak']);
    final enrolledCard = await db.getWord('cicak');
    expect(enrolledCard?.enabled, isTrue);
    final queued = await db.newWords(limit: 10);
    expect(queued.map((c) => c.id), ['cicak']);

    await raw.update('words', {'enabled': 0});
    await db.replayPlannedDerived();

    expect((await db.getWord('cicak'))?.enabled, isTrue);
    expect((await db.getWord('unplanned_lk'))?.enabled, isFalse);
    expect((await db.getWord('me-'))?.enabled, isFalse);

    await db.close();
  });
}
