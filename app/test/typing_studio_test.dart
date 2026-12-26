import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/app_state.dart';
import 'package:katamemo/audio.dart';
import 'package:katamemo/cloze.dart' show maskTargetWordInGloss;
import 'package:katamemo/db.dart';
import 'package:katamemo/listening_studio.dart'
    show ListeningItem, buildClozeSentence;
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
    // 默认开启真盲听遮罩：不得在格子中直接泄漏答案字母
    expect(find.text('•'), findsNWidgets(3));
    expect(find.text('a'), findsNothing);
    expect(find.text('p'), findsNothing);
    expect(find.text('i'), findsNothing);
    expect(find.text('Combo 0x'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('typing-peek-zh')));
    await tester.pumpAndSettle();
    expect(find.text('火'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('typing-input')), 'api');
    await tester.pump();
    expect(find.text('Combo 1x'), findsOneWidget);
    expect(find.text('火'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('本轮盲打完成'), findsOneWidget);
    expect(find.text('1/1'), findsOneWidget);
    expect(find.text('1x'), findsOneWidget);
  });

  group('全模式防答案泄漏回归校验', () {
    test('maskTargetWordInGloss 剥离写作标注并遮蔽释义括号内露出的原词', () {
      expect(
        maskTargetWordInGloss(
          '关系代词：「……的」（orang yang datang 来的人）',
          cardId: 'yang',
          cardWord: 'yang',
        ),
        '关系代词：「……的」（orang ___ datang 来的人）',
      );
      expect(
        maskTargetWordInGloss(
          '零钱；小额（写作：receh）（如 uang receh）',
          cardId: 'receh',
          cardWord: 'récéh',
        ),
        '零钱；小额（如 uang ___）',
      );
      expect(
        maskTargetWordInGloss(
          '需要（常接动词，如 perlu belajar）',
          cardId: 'perlu',
          cardWord: 'perlu',
        ),
        '需要（常接动词，如 ___ belajar）',
      );
    });

    test('buildClozeSentence 对句中重复出现的目标词全部挖空不泄题', () {
      const item = ListeningItem(
        id: 'ls-dup-test',
        stage: 2,
        topic: 'test',
        audioAsset: 'audio_listen/dummy.mp3',
        speakerGender: 'female',
        durationSec: 2.0,
        idText: 'Saya baru datang dan baru makan.',
        zh: '我刚来而且刚吃完饭。',
        clozeWord: 'baru',
        distractorsZh: ['我刚出门还没吃饭。', '我昨天来过这里。', '他刚吃完晚饭。'],
        grammarNote: '',
        source: 'test',
        attribution: 'test',
      );
      expect(
        buildClozeSentence(item),
        'Saya _____ datang dan _____ makan.',
      );
    });

    testWidgets('TypingStudioScreen 提示1字母仅揭晓光标位，看释义不泄原词',
        (tester) async {
      AudioService.instance.debugBuiltInAssets = const {};
      final app = (await tester.runAsync(() async {
        await databaseFactory.deleteDatabase(inMemoryDatabasePath);
        final db = AppDb(dbPath: inMemoryDatabasePath);
        return AppState(db);
      }))!;
      final cards = [
        _card('perlu', '需要（如 perlu belajar）（写作：perlu）'),
      ];

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            home: TypingStudioScreen(initialCards: cards),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('•'), findsNWidgets(5));
      await tester.tap(find.byKey(const ValueKey('typing-peek-zh')));
      await tester.pumpAndSettle();
      expect(find.text('需要（如 ___ belajar）'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('typing-hint-letter')));
      await tester.pump();
      expect(find.text('p'), findsOneWidget);
      expect(find.text('•'), findsNWidgets(4));
    });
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
