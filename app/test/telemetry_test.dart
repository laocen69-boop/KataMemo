import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:katamemo/db.dart';
import 'package:katamemo/telemetry.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<AppDb> openTestDb() async {
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    return AppDb(dbPath: inMemoryDatabasePath);
  }

  test('默认端点为空且 ping 静默返回不抛错', () async {
    expect(kTelemetryEndpoint, isEmpty);
    expect(kTranslateEndpoint, isEmpty);
    final db = await openTestDb();
    try {
      await TelemetryService.ping(db, event: 'app_open');
      await TelemetryService.recordStudyActive(db);
      expect(await TelemetryService.hasSentToday(db, 'app_open'), isFalse);
    } finally {
      await db.close();
    }
  });

  test('统计开关默认开启且可关闭持久化', () async {
    final db = await openTestDb();
    try {
      expect(await TelemetryService.isEnabled(db), isTrue);
      await TelemetryService.setEnabled(db, false);
      expect(await TelemetryService.isEnabled(db), isFalse);
      await TelemetryService.setEnabled(db, true);
      expect(await TelemetryService.isEnabled(db), isTrue);
    } finally {
      await db.close();
    }
  });

  test('ensureAnonId 生成 32 位小写十六进制且幂等', () async {
    final db = await openTestDb();
    try {
      final id1 = await TelemetryService.ensureAnonId(db);
      final id2 = await TelemetryService.ensureAnonId(db);
      expect(id1, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(id2, equals(id1));
    } finally {
      await db.close();
    }
  });
}
