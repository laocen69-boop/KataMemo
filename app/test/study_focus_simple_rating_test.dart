import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:katamemo/app_state.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/screens/home_shell.dart';
import 'package:katamemo/screens/study_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global'),
      (call) async => null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers'),
      (call) async => null,
    );
  });

  Future<AppState> seed() async {
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    final db = AppDb(dbPath: inMemoryDatabasePath);
    await db.upsertWords([
      {
        'id': 'makan',
        'word': 'makan',
        'tier': 't1',
        'rank': 10,
        'frequency': 100,
        'word_class': 'v',
        'zh': '吃',
        'enabled': 1,
        'favorite': 0,
      },
      {
        'id': 'minum',
        'word': 'minum',
        'tier': 't1',
        'rank': 20,
        'frequency': 90,
        'word_class': 'v',
        'zh': '喝',
        'enabled': 1,
        'favorite': 0,
      },
    ]);
    await db.setDataVersion(kDataVersion);
    await db.planWord(['makan', 'minum']);
    final app = AppState(db);
    await app.init();
    await app.setAutoSpeak(false);
    await app.markNoticeSeen();
    return app;
  }

  testWidgets('极简二档评分：只显示认识/记得与忘了两档，且可持久化开关', (tester) async {
    final app = await tester.runAsync(seed);
    expect(app!.simpleRating, isFalse);

    await tester.runAsync(() => app.setSimpleRating(true));
    expect(app.simpleRating, isTrue);
    final saved = await tester.runAsync(() => app.db.metaGet('simple_rating'));
    expect(saved, '1');

    await tester.runAsync(() async {
      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: app,
        child: const MaterialApp(home: StudyScreen()),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();

    expect(find.byKey(const Key('study.word')), findsOneWidget);
    await tester.tap(find.text('点一下，看答案'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('study.simpleRateRow')), findsOneWidget);
    expect(find.byKey(const Key('study.againHint')), findsOneWidget);
    expect(find.textContaining('必按「不认识」'), findsOneWidget);
    expect(find.text('认识'), findsOneWidget);
    expect(find.text('不认识'), findsOneWidget);
    expect(find.text('已掌握'), findsNothing);
    expect(find.text('勉强'), findsNothing);

    await tester.runAsync(() async {
      await tester.tap(find.text('认识'));
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();

    expect(find.text('minum'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await app.db.close();
    });
  });

  testWidgets('专注模式：隐藏底部导航与顶部计数，可一键退出专注', (tester) async {
    final app = (await tester.runAsync(seed))!;

    await tester.runAsync(() async {
      await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: app,
        child: const MaterialApp(home: HomeShell()),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 450));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('study.newProgressRow')), findsOneWidget);
    expect(find.text('知识库'), findsOneWidget);

    app.setStudyFocusMode(true);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('study.newProgressRow')), findsNothing);
    expect(find.byKey(const Key('study.exitFocus')), findsOneWidget);
    expect(find.text('知识库'), findsNothing);

    await tester.tap(find.byKey(const Key('study.exitFocus')));
    await tester.pumpAndSettle();

    expect(app.studyFocusMode, isFalse);
    expect(find.byKey(const Key('study.newProgressRow')), findsOneWidget);
    expect(find.text('知识库'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
  });
}
