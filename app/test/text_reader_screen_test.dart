import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/app_state.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/screens/text_reader_screen.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<AppState> makeApp() async {
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    final db = AppDb(dbPath: inMemoryDatabasePath);
    await db.upsertWords([
      {
        'id': 'pagi',
        'word': 'pagi',
        'tier': 't1',
        'rank': 1,
        'frequency': 100,
        'word_class': 'n',
        'zh': '早晨',
        'enabled': 1,
        'favorite': 0,
        'senses': '[]',
        'examples': '[]',
      },
      {
        'id': 'cuaca',
        'word': 'cuaca',
        'tier': 't2',
        'rank': 2,
        'frequency': 80,
        'word_class': 'n',
        'zh': '天气',
        'enabled': 1,
        'favorite': 0,
        'senses': '[]',
        'examples': '[]',
      },
    ]);
    return AppState(db);
  }

  testWidgets('三栏精读 Tab、分级精读库、新闻来源、内置中印对照译文与阅读历史', (tester) async {
    final app = (await tester.runAsync(() => makeApp()))!;
    await tester.runAsync(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: const MaterialApp(home: TextReaderScreen()),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();

    expect(find.text('精读库'), findsOneWidget);
    expect(find.text('自由粘贴'), findsOneWidget);
    expect(find.text('最近阅读'), findsOneWidget);
    expect(find.text('Malin Kundang yang Durhaka'), findsOneWidget);

    await tester.tap(find.text('自由粘贴'));
    await tester.pumpAndSettle();
    expect(find.text('印尼语新闻精读来源'), findsOneWidget);
    expect(find.text('Kompas.com'), findsOneWidget);

    await tester.tap(find.text('精读库'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('实用场景 12'));
    await tester.pumpAndSettle();
    expect(find.text('Pagi di Pasar Tradisional'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Pagi di Pasar Tradisional'));
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();

    expect(find.textContaining('词汇覆盖率'), findsOneWidget);
    expect(find.text('全标'), findsOneWidget);
    expect(find.text('生词'), findsOneWidget);
    expect(find.text('纯净'), findsOneWidget);
    expect(find.text('译文'), findsOneWidget);
    expect(find.byTooltip('AI 精讲本段'), findsWidgets);

    await tester.tap(find.text('译文'));
    await tester.pump();
    expect(find.textContaining('今天早上雅加达天气非常晴朗'), findsOneWidget);

    await tester.tap(find.text('生词'));
    await tester.pump();
    await tester.tap(find.text('纯净'));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('A+'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();

    final fontSize = await tester.runAsync(
      () => app.db.metaGet('reader_font_size_v1'),
    );
    expect(fontSize, '16.2');
    final histJson = await tester.runAsync(
      () => app.db.metaGet('reader_history_v1'),
    );
    expect(histJson, isNotNull);
    expect(histJson, contains('Pagi di Pasar Tradisional'));

    expect(find.text('A+'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('reader-header-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('A+'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('reader-header-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('A+'), findsOneWidget);

    await tester.tap(find.byTooltip('返回阅读列表'));
    await tester.pumpAndSettle();
    expect(find.text('精读库'), findsOneWidget);

    await tester.tap(find.text('最近阅读'));
    await tester.pumpAndSettle();
    expect(find.text('最近阅读（1）'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('删除记录'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    expect(find.text('还没有阅读记录'), findsOneWidget);

    await tester.runAsync(() => app.db.close());
  });

  testWidgets('文末快速收生词：勾选前 N 高频词并跳转到清单待确认', (tester) async {
    final app = (await tester.runAsync(() => makeApp()))!;

    await tester.runAsync(() async {
      await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: app,
        child: const MaterialApp(
          home: TextReaderScreen(
            initialText: 'Pagi ini cuaca cerah.',
          ),
        ),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('reader.quickCollectCard')), findsOneWidget);
    expect(find.byKey(const ValueKey('reader.quickCollectTop5')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reader.quickCollectTop5')));
    await tester.pumpAndSettle();

    expect(find.textContaining('加入记忆（已选 2 个）'), findsOneWidget);

    await tester.runAsync(() => app.db.close());
  });
}
