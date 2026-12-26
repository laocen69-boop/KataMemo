import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:katamemo/app_state.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/fsrs.dart';
import 'package:katamemo/fsrs_queue_tools.dart';
import 'package:katamemo/models.dart';
import 'package:katamemo/screens/study_screen.dart';
import 'package:katamemo/zh2id_timer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    for (final ch in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(ch), (call) async => null);
    }
  });
  tearDown(() {
    Fsrs.useWeights(null);
    Fsrs.requestedRetention = 0.9;
  });

  group('Anki V3 04:00 rollover & Scheme A FSRS-6 alignment', () {
    test('04:00 rollover keeps 23:55 and 00:30 in same logical day and never zeroes 03:30 -> 07:00', () {
      final late = DateTime(2026, 12, 25, 23, 55);
      final afterMid = DateTime(2026, 12, 26, 0, 30);
      final at0330 = DateTime(2026, 12, 26, 3, 30);
      final at0700 = DateTime(2026, 12, 26, 7, 0);

      expect(Fsrs.dayIndexLocal(afterMid), Fsrs.dayIndexLocal(late));
      expect(AppDb.dayStartOf(afterMid), AppDb.dayStartOf(late));
      expect(AppDb.dayStartOf(late), DateTime(2026, 12, 25, 4, 0));
      expect(Fsrs.elapsedDaysSince(late, afterMid), 0.0);

      // 03:30 (logical Dec 25) -> 07:00 (logical Dec 26) must be 1.0 full logical day
      expect(Fsrs.elapsedDaysSince(at0330, at0700), 1.0);
      expect(AppDb.dayStartOf(at0700), DateTime(2026, 12, 26, 4, 0));

      // Date-only calendar query DateTime(2026, 12, 26) maps to Dec 26 04:00
      expect(AppDb.studyDayStartFor(DateTime(2026, 12, 26)), DateTime(2026, 12, 26, 4, 0));
    });

    test('Scheme A: Hard graduates without requeue and stays strictly shorter than Good', () {
      final t0 = DateTime(2026, 12, 1, 10, 0);
      // New card rated Hard graduates directly to review with S0(2)
      final newHard = Fsrs.apply(null, Fsrs.ratingFuzzy, now: t0);
      expect(newHard.state, FsrsState.review);
      expect(newHard.stability, closeTo(Fsrs.defaultW[1], 1e-6));

      // Mature review card (S=5, D=5, elapsed=5): Hard stays in review, S(Hard) < S(Good)
      final mature = FsrsState(
        stability: 5.0,
        difficulty: 5.0,
        due: t0,
        lastReview: t0.subtract(const Duration(days: 5)),
        reps: 2,
        state: FsrsState.review,
      );
      final afterHard = Fsrs.apply(mature, Fsrs.ratingFuzzy, elapsedDays: 5, now: t0);
      final afterGood = Fsrs.apply(mature, Fsrs.ratingKnow, elapsedDays: 5, now: t0);
      expect(afterHard.state, FsrsState.review);
      expect(afterHard.stability, lessThan(afterGood.stability));
      expect(afterHard.due.isBefore(afterGood.due), isTrue);

      // Again enters relearning and graduates cleanly on a single Good
      final afterAgain = Fsrs.apply(mature, Fsrs.ratingForget, elapsedDays: 5, now: t0);
      expect(afterAgain.state, FsrsState.relearning);
      final afterRetry = Fsrs.apply(afterAgain, Fsrs.ratingKnow,
          elapsedDays: 0, now: t0.add(const Duration(minutes: 5)));
      expect(afterRetry.state, FsrsState.review);
    });

    test('ankiFuzzRange + chooseBalancedDays enforces elapsedDays + 1 floor', () {
      expect(ankiFuzzRange(7.0), (minIvl: 5, maxIvl: 9));
      expect(ankiFuzzRange(7.0, elapsedDays: 6), (minIvl: 7, maxIvl: 9));
      // Even if day 5 & 6 have 0 cards, elapsedDays=6 prevents shrinking below 7!
      final picked = chooseBalancedDays(
        7,
        {5: 0, 6: 0, 7: 30, 8: 2, 9: 20},
        elapsedDays: 6,
      );
      expect(picked, 8);
    });

    test('disperseSimilarCardIds uses true DB baseWords to separate belajar/mengajar/pelajaran', () {
      final ids = ['belajar', 'mengajar', 'pelajaran', 'rumah', 'jalan', 'makan', 'minum', 'tidur'];
      final baseWords = {
        'belajar': 'ajar',
        'mengajar': 'ajar',
        'pelajaran': 'ajar',
      };
      final out = disperseSimilarCardIds(ids, minGap: 3, baseWords: baseWords);
      final idxBelajar = out.indexOf('belajar');
      final idxMengajar = out.indexOf('mengajar');
      final idxPelajaran = out.indexOf('pelajaran');
      expect((idxMengajar - idxBelajar).abs(), greaterThanOrEqualTo(3));
      expect((idxPelajaran - idxMengajar).abs(), greaterThanOrEqualTo(3));
    });
  });

  group('zh2id objective timing & Indonesian word-length adaptive fluency', () {
    test('adaptive thresholds give longer agglutinative derivations more typing budget', () {
      final shortTh = zh2idFluencyThresholds('buku'); // 4 letters
      final longTh = zh2idFluencyThresholds('pertanggungjawaban'); // 18 letters
      expect(longTh.fastMs, greaterThan(shortTh.fastMs));
      expect(longTh.slowMs, greaterThan(shortTh.slowMs));
      expect(longTh.slowMs, lessThanOrEqualTo(20000));
    });

    test('zh2idObjectiveSpellVerdict grades fluent Good, slow/hinted/retried Hard', () {
      final fast = zh2idObjectiveSpellVerdict(
        elapsedMs: 2400,
        targetWord: 'batas',
        usedHint: false,
        retriedNearMiss: false,
      );
      expect(fast.rating, Fsrs.ratingKnow);
      expect(fast.slowDowngraded, isFalse);

      // 12 seconds for a 5-letter word -> objectively slow -> Hard
      final slow = zh2idObjectiveSpellVerdict(
        elapsedMs: 12000,
        targetWord: 'batas',
        usedHint: false,
        retriedNearMiss: false,
      );
      expect(slow.rating, Fsrs.ratingFuzzy);
      expect(slow.slowDowngraded, isTrue);

      // 12 seconds for a 16-letter agglutinative word -> still within adaptive threshold -> Good!
      final longOk = zh2idObjectiveSpellVerdict(
        elapsedMs: 12000,
        targetWord: 'mempertimbangkan',
        usedHint: false,
        retriedNearMiss: false,
      );
      expect(longOk.rating, Fsrs.ratingKnow);

      // Used hint -> Hard even if fast
      final hinted = zh2idObjectiveSpellVerdict(
        elapsedMs: 2000,
        targetWord: 'batas',
        usedHint: true,
        retriedNearMiss: false,
      );
      expect(hinted.rating, Fsrs.ratingFuzzy);

      // Retried after near-miss -> Hard
      final retried = zh2idObjectiveSpellVerdict(
        elapsedMs: 3000,
        targetWord: 'batas',
        usedHint: false,
        retriedNearMiss: true,
      );
      expect(retried.rating, Fsrs.ratingFuzzy);
    });

    test('zh2idFlipAdvice provides gentle non-punitive feedback by latency band', () {
      expect(zh2idFlipAdvice(1500, isNew: false), contains('脱口而出'));
      expect(zh2idFlipAdvice(3500, isNew: false), contains('节奏正常'));
      expect(zh2idFlipAdvice(7200, isNew: false), contains('吃力'));
      expect(zh2idFlipAdvice(7200, isNew: true), contains('勉强'));
      expect(zh2idFlipAdvice(7200, isNew: true), contains('必按「不认识」'));
    });

    testWidgets('StudyScreen zh2id mode renders objective timer badge, spelling feedback, and flip advice',
        (tester) async {
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final app = (await tester.runAsync(() async {
        await databaseFactory.deleteDatabase(inMemoryDatabasePath);
        final db = AppDb(dbPath: inMemoryDatabasePath);
        await db.upsertWords([
          {
            'id': 'tulis',
            'word': 'tulis',
            'tier': 't1',
            'rank': 10,
            'frequency': 100,
            'word_class': 'v',
            'zh': '写；书写',
            'examples': WordCard.encodeMaps([
              {'i': 'Dia menulis surat itu kemarin.', 'z': '他昨天写了那封信。', 'q': 'menulis'},
            ]),
            'enabled': 1,
            'favorite': 0,
          },
          {
            'id': 'sepertinya',
            'word': 'sepertinya',
            'tier': 't1',
            'rank': 20,
            'frequency': 90,
            'word_class': 'adv',
            'zh': '似乎',
            'examples': WordCard.encodeMaps([
              {'i': 'Diperlakukan dengan cara yang aneh.', 'z': '受到奇怪的对待。'},
            ]),
            'enabled': 1,
            'favorite': 0,
          },
        ]);
        await db.setDataVersion(kDataVersion);
        await db.planWord(['tulis', 'sepertinya']);
        final a = AppState(db);
        await a.init();
        await a.setAutoSpeak(false);
        await a.setStudyMode('zh2id');
        return a;
      }))!;

      await tester.runAsync(() async {
        await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
          value: app,
          child: const MaterialApp(home: StudyScreen()),
        ));
        for (var i = 0; i < 10; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 40));
        }
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // 1. Spelling card front shows calm objective timer badge
      expect(find.byKey(const Key('study.zh2idTimerBadge')), findsOneWidget);

      // Submit correct spelling -> advances to non-spelling card & records timing
      await tester.runAsync(() async {
        await tester.enterText(find.byKey(const Key('spell-input')), 'tulis');
        await tester.tap(find.byKey(const Key('spell-verify')));
        for (var i = 0; i < 10; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 40));
        }
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // 2. Non-spelling zh2id front shows rolling average timer badge -> flip -> shows objective advice
      expect(find.byKey(const Key('study.zh2idTimerBadge')), findsOneWidget);
      await tester.tap(find.text('点一下，看答案'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const Key('study.zh2idAdvice')), findsOneWidget);
      expect(find.text('已掌握'), findsOneWidget);
      expect(find.text('认识'), findsOneWidget);
      expect(find.text('勉强'), findsOneWidget);
      expect(find.text('不认识'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        await app.db.close();
      });
    });
  });
}
