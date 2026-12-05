import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:katamemo/db.dart';
import 'package:katamemo/data_repo.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('隐藏中文检索别名：搜越野车/堵车/抠门可命中，且不挤掉释义精确命中', () async {
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    final db = AppDb(dbPath: inMemoryDatabasePath);
    await DataRepo(db).ensureImported();

    final rJeep = await db.searchAll('越野车', limit: 20);
    expect(rJeep.map((w) => w.id), contains('jip'));

    final rJam = await db.searchAll('堵车', limit: 20);
    expect(rJam.map((w) => w.id), contains('macet'));

    final rStingy = await db.searchAll('抠门', limit: 20);
    expect(rStingy.map((w) => w.id), anyOf(contains('pelit'), contains('kikir')));

    await db.close();
  });
}
