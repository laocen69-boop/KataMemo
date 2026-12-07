import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/app_state.dart';
import 'package:katamemo/audio.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/models.dart';
import 'package:katamemo/screens/typing_studio_screen.dart';
import 'package:katamemo/typing_studio.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

WordCard _card(String word, String zh) => WordCard.fromDb({
      'id': word.toLowerCase(),
      'word': word,
      'tier': 't1',
      'rank': 1,
      'frequency': 100,
      'word_class': 'n',
      'zh': zh,
      'enabled': 1,
      'favorite': 0,
      'senses': '[]',
      'examples': '[]',
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('TypingSession', () {
    test('typingCharMatches 支持大小写、重音折叠与连字符互通', () {
      expect(typingCharMatches('é', 'e'), isTrue);
      expect(typingCharMatches('A', 'a'), isTrue);
      expect(typingCharMatches('-', ' '), isTrue);
      expect(typingCharMatches(' ', '-'), isTrue);
      expect(typingCharMatches('k', 'g'), isFalse);
    });

    test('逐键输入统计 Combo、错误清零、WPM 与准确率', () {
      final session = TypingSession([_card('aku', '我'), _card('dia', '他')]);
      final t0 = DateTime(2026, 12, 1, 10, 0, 0);

      expect(session.feedChar('a', now: t0), TypingKeyResult.correct);
      expect(session.feedChar('x', now: t0), TypingKeyResult.wrong);
      expect(session.combo, 0);
      expect(session.feedChar('k', now: t0), TypingKeyResult.correct);
      expect(session.feedChar('u', now: t0), TypingKeyResult.wordCompleted);

      expect(session.combo, 1);
      expect(session.maxCombo, 1);
      expect(session.completedWords, 1);
      expect(session.correctChars, 3);
      expect(session.errorChars, 1);
      expect(session.accuracyPct, 75.0);
      expect(
        session.wpm(now: t0.add(const Duration(seconds: 30))),
        greaterThan(0),
      );

      session.nextWord();
      expect(session.current?.word, 'dia');
      session.skipWord();
      expect(session.combo, 0);
      expect(session.finished, isTrue);
    });
  });

  testWidgets('TypingStudioScreen 纯听写隐藏中文、拼完揭晓释义并进入结算页',
      (tester) async {
    AudioService.instance.debugBuiltInAssets = const {};
    final app = (await tester.runAsync(() async {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      final db = AppDb(dbPath: inMemoryDatabasePath);
      return AppState(db);
    }))!;
    final cards = [_card('api', '火')];

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          home: TypingStudioScreen(initialCards: cards),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Qwerty 听音盲打'), findsOneWidget);
    expect(find.text('听音拼写 · 拼完自动揭晓释义'), findsOneWidget);
    expect(find.text('火'), findsNothing);
    expect(find.text('Combo 0x'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('typing-peek-zh')));
    await tester.pumpAndSettle();
    expect(find.text('火'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('typing-input')), 'api');
    await tester.pump();
    expect(find.text('Combo 1x'), findsOneWidget);
    expect(find.text('火'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1250));
    expect(find.text('本轮盲打完成'), findsOneWidget);
    expect(find.text('1/1'), findsOneWidget);
    expect(find.text('1x'), findsOneWidget);
  });

  testWidgets('TypingStudioScreen 不传 initialCards 时从真实 AppDb 加载 T1 词源',
      (tester) async {
    AudioService.instance.debugBuiltInAssets = const {};
    final app = (await tester.runAsync(() async {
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
      ]);
      return AppState(db);
    }))!;

    await tester.runAsync(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: const MaterialApp(
            home: TypingStudioScreen(),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();

    expect(find.text('听音拼写 · 拼完自动揭晓释义'), findsOneWidget);
    expect(find.text('1/1'), findsOneWidget);
  });
}
