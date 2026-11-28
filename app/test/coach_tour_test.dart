import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:katamemo/app_state.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/widgets/kata_coach_tour.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<AppState> seedApp() async {
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    final db = AppDb(dbPath: inMemoryDatabasePath);
    await db.upsertWords([
      {
        'id': 'w1',
        'word': 'makan',
        'tier': 't1',
        'rank': 1,
        'frequency': 100,
        'word_class': 'v',
        'zh': '吃',
        'enabled': 1,
        'favorite': 0,
      },
    ]);
    await db.setDataVersion(kDataVersion);
    final app = AppState(db);
    await app.init();
    return app;
  }

  testWidgets('自适应跳过未挂载锚点，并完整走完聚光灯导览且持久化已读', (tester) async {
    final app = (await tester.runAsync(seedApp))!;

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const SizedBox(height: 60),
                const CoachAnchor(
                  id: 'core.today',
                  child: SizedBox(width: 200, height: 60, child: Text('今日卡片')),
                ),
                const SizedBox(height: 40),
                const CoachAnchor(
                  id: 'core.search',
                  child: SizedBox(width: 200, height: 48, child: Text('搜索栏')),
                ),
                Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () {
                      CoachTourController.startNow(ctx, 'core');
                    },
                    child: const Text('启动引导'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    // core 有 4 步，但本测试页只挂载了 core.today 和 core.search 2 个锚点，
    // 应自适应跳过 core.books 与 core.tools_tab，显示「第 1 / 2 步」。
    await tester.tap(find.text('启动引导'));
    await settle();

    expect(find.byKey(const ValueKey('kata_coach_card')), findsOneWidget);
    expect(find.text('第 1 / 2 步'), findsOneWidget);
    expect(find.text('今日任务与每日卡量'), findsOneWidget);

    await tester.tap(find.text('下一步'));
    await settle();
    expect(find.text('第 2 / 2 步'), findsOneWidget);

    await tester.tap(find.text('上一步'));
    await settle();
    expect(find.text('第 1 / 2 步'), findsOneWidget);

    await tester.tap(find.text('下一步'));
    await settle();
    await tester.tap(find.text('知道了'));
    await settle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));

    expect(find.byKey(const ValueKey('kata_coach_card')), findsNothing);

    final st = await tester.runAsync(() => CoachTourController.loadState(app.db));
    expect(st!.seen, contains('core'));

    await tester.runAsync(() => CoachTourController.resetOne(app.db, 'core'));
    final stAfterReset =
        await tester.runAsync(() => CoachTourController.loadState(app.db));
    expect(stAfterReset!.seen, isNot(contains('core')));

    await tester.runAsync(() => CoachTourController.setAutoEnabled(app.db, false));
    final stAutoOff =
        await tester.runAsync(() => CoachTourController.loadState(app.db));
    expect(stAutoOff!.auto, isFalse);

    await tester.runAsync(() => app.db.close());
  });

  testWidgets('关闭自动指引后，手动 requestReplay 仍可通过 maybeStart 强触发，且无悬空锚点',
      (tester) async {
    final ids = [
      for (final t in kCoachTours)
        for (final s in t.steps) s.anchorId,
    ];
    expect(ids, everyElement(isNotEmpty));
    expect(ids, isNot(contains('study.actions')));
    expect(ids, isNot(contains('reader.toolbar')));

    final app = (await tester.runAsync(seedApp))!;
    await tester.runAsync(() => CoachTourController.markSeen(app.db, 'core'));
    await tester.runAsync(() => CoachTourController.setAutoEnabled(app.db, false));

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const CoachAnchor(
                  id: 'core.today',
                  child: SizedBox(width: 200, height: 60, child: Text('今日卡片')),
                ),
                Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () {
                      CoachTourController.requestReplay('core');
                      CoachTourController.maybeStart(
                        ctx,
                        'core',
                        delay: Duration.zero,
                      );
                    },
                    child: const Text('手动重看'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('手动重看'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('kata_coach_card')), findsOneWidget);

    await tester.tap(find.text('知道了'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    expect(find.byKey(const ValueKey('kata_coach_card')), findsNothing);

    await tester.runAsync(() => app.db.close());
  });
}
