import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:katamemo/app_state.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/screens/search_screen.dart';
import 'package:katamemo/theme/k_colors.dart';
import 'package:katamemo/zh_to_id.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  tearDown(() {
    ZhToIdIndex.instance.resetForTest();
  });

  test('ZhToIdIndex loads real asset and resolves 随和 / 随和的 / 靠谱 / 划算', () async {
    await ZhToIdIndex.instance.ensureLoaded();
    expect(ZhToIdIndex.instance.ready, isTrue);

    final suhe = ZhToIdIndex.instance.lookup('随和');
    expect(suhe, isNotEmpty);
    expect(suhe.map((e) => e.id), containsAll(['ramah', 'santai']));

    final suheDe = ZhToIdIndex.instance.lookup('随和的');
    expect(suheDe.map((e) => e.id), contains('ramah'));

    expect(ZhToIdIndex.instance.lookup('makan'), isEmpty);
  });

  testWidgets('SearchScreen shows 印尼人常用表达 on top and collapses 例句中提到',
      (tester) async {
    ZhToIdIndex.instance.loadFromMap({
      '随和': const [
        ZhToIdEntry('ramah', '待人亲切随和'),
        ZhToIdEntry('santai', '性格放松不拘束'),
      ],
    });

    final db = (await tester.runAsync(() async {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      final d = AppDb(dbPath: inMemoryDatabasePath);
      final raw = await d.db;
      await raw.insert('words', {
        'id': 'ramah',
        'word': 'ramah',
        'tier': 't3',
        'rank': 800,
        'zh': '友善；和蔼',
        'enabled': 1,
      });
      await raw.insert('words', {
        'id': 'santai',
        'word': 'santai',
        'tier': 't3',
        'rank': 900,
        'zh': '悠闲的；放松的',
        'enabled': 1,
      });
      await raw.insert('words', {
        'id': 'cincai',
        'word': 'cincai',
        'tier': 't6',
        'rank': 9999,
        'zh': '随和的；好商量的',
        'enabled': 1,
      });
      await raw.insert('words', {
        'id': 'leher lembut',
        'word': 'leher lembut',
        'tier': 'phrase',
        'zh': '善于交际',
        'examples': '[{"i":"Dia leher lembut","z":"他很随和"}]',
        'enabled': 1,
      });
      return d;
    }))!;

    final app = AppState(db);
    await tester.runAsync(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            theme: ThemeData(splashFactory: NoSplash.splashFactory)
                .copyWith(extensions: [KColors.light]),
            home: const SearchScreen(),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));
    });
    await tester.pump();
    await tester.enterText(find.byType(TextField), '随和');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump();
    }

    expect(find.byKey(const ValueKey('search.commonPicksHeader')), findsOneWidget);
    expect(find.text('ramah'), findsOneWidget);
    expect(find.text('santai'), findsOneWidget);
    expect(find.text('cincai'), findsOneWidget);

    // 例句命中默认折叠，不污染首屏
    expect(find.byKey(const ValueKey('search.examplesToggle')), findsOneWidget);
    expect(find.text('leher lembut'), findsNothing);

    // 点击展开后可见
    await tester.tap(find.byKey(const ValueKey('search.examplesToggle')));
    await tester.pump();
    expect(find.text('leher lembut'), findsOneWidget);

    await tester.runAsync(() => db.close());
  });
}
