import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/app_state.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/screens/sentence_lab_screen.dart';
import 'package:katamemo/theme/k_colors.dart';
import 'package:katamemo/translation_studio.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('Curated 252-item translation bank & EYD V compliance', () {
    test('has 252 items (70 beginner / 70 intermediate / 78 advanced / 34 passage)',
        () {
      expect(kCuratedTranslations.length, 252);
      expect(
          kCuratedTranslations
              .where((e) => e.level == TranslateLevel.beginner)
              .length,
          70);
      expect(
          kCuratedTranslations
              .where((e) => e.level == TranslateLevel.intermediate)
              .length,
          70);
      expect(
          kCuratedTranslations
              .where((e) => e.level == TranslateLevel.advanced)
              .length,
          78);
      expect(
          kCuratedTranslations
              .where((e) => e.level == TranslateLevel.passage)
              .length,
          34);

      final ids = <String>{};
      for (final item in kCuratedTranslations) {
        expect(ids.add(item.id), isTrue, reason: 'Duplicate id ${item.id}');
        expect(item.zh.trim().isNotEmpty, isTrue);
        expect(item.idFormal.trim().isNotEmpty, isTrue);
        expect(item.keyTokensId.isNotEmpty, isTrue,
            reason: '${item.id} missing keyTokensId');
        expect(item.keyTokensZh.isNotEmpty, isTrue,
            reason: '${item.id} missing keyTokensZh');
        final eyd = runEydVDiagnostics(item.idFormal);
        expect(eyd, isEmpty,
            reason: '${item.id} failed EYD V check: ${eyd.map((x) => x.matched)}');

        // 100% self-consistency: canonical zh & idFormal MUST hit all own keywords
        final selfId2Zh = evaluateOfflineTranslation(
            item, item.zh, TranslateDirection.id2zh);
        expect(selfId2Zh.missedTokens, isEmpty,
            reason: '${item.id} self id2zh missed ${selfId2Zh.missedTokens}');
        final selfZh2Id = evaluateOfflineTranslation(
            item, item.idFormal, TranslateDirection.zh2id);
        expect(selfZh2Id.missedTokens, isEmpty,
            reason: '${item.id} self zh2id missed ${selfZh2Id.missedTokens}');

        // 100% shuffled chunks: never leave chunks in exact answer order
        if (item.chunks.length >= 2) {
          final shuffled = shuffledChunksFor(item);
          expect(shuffled.length, item.chunks.length);
          expect(shuffled, isNot(equals(item.chunks)),
              reason: '${item.id} chunks were not shuffled');
        }
      }

      // SKL BIPA 1-6 coverage equals 252
      expect(kBipaStages.length, 6);
      final stageSum = [
        for (final st in kBipaStages) itemsInBipaStage(st.number).length,
      ].reduce((a, b) => a + b);
      expect(stageSum, 252);
    });
  });

  group('EYD V diagnostics & stem/voice hints', () {
    test('detects detached clitics, di/ke errors, tidak baku, and L1 traps', () {
      final issues = runEydVDiagnostics(
          'Rumah nya disini, antrian sangat panjang, meskipun hujan tetapi saya *mentulis.');
      final rules = issues.map((e) => e.rule).toSet();
      expect(rules.contains('附着词连写'), isTrue);
      expect(rules.contains('介词 di/ke 分写'), isTrue);
      expect(rules.contains('KBBI / EYD V 规范词形'), isTrue);
      expect(rules.contains('让步连词冗余'), isTrue);

      final passiveIssues = runEydVDiagnostics('Buku ini sudah di baca.');
      expect(passiveIssues.any((e) => e.rule == '被动前缀 di- 连写'), isTrue);
    });

    test('does not mis-stem lexicalized words like dingin and kepala', () {
      final hints = detectStemVoiceHints(
          'Air dingin di kepala saya.', 'Udara sejuk di kantor.');
      expect(hints, isEmpty);
    });
  });

  group('Offline chrF++, synonym tolerance, and id2zh keywords', () {
    test('id2zh matches Chinese keyTokensZh accurately', () {
      final report = evaluateOfflineTranslation(
        kCuratedTranslations.first,
        '请问这盘炒饭多少钱？我要一份不放辣的。',
        TranslateDirection.id2zh,
      );
      expect(report.chrfScore, greaterThan(90.0));
      expect(report.hitTokens, containsAll(['炒饭', '多少钱', '辣']));
      expect(report.missedTokens, isEmpty);
    });

    test('zh2id synonym equivalence boosts valid paraphrases', () {
      final report = evaluateOfflineTranslation(
        kCuratedTranslations.first,
        'Permisi, berapa harga nasi goreng ini? Saya mau satu yang nggak pedas.',
        TranslateDirection.zh2id,
      );
      expect(report.chrfScore, greaterThan(65.0));
    });
  });

  group('TranslationProgress direction separation & spaced mistakes', () {
    test('keeps zh2id and id2zh progress separate and migrates legacy JSON', () {
      final p0 = TranslationProgress.fromJsonString(
          '{"done":["tr-beg-01"],"wrong":["tr-beg-02"],"stats":{"zh2id":1,"id2zh":0}}');
      expect(p0.doneFor(TranslateDirection.zh2id), contains('tr-beg-01'));
      expect(p0.doneFor(TranslateDirection.id2zh), isEmpty);

      final p1 = p0.recordResult(
        TranslateDirection.id2zh,
        'tr-beg-03',
        mastered: true,
        userText: '请问',
        score: 92,
        nowMs: 100000,
      );
      expect(p1.doneFor(TranslateDirection.id2zh), contains('tr-beg-03'));
      expect(p1.doneFor(TranslateDirection.zh2id).contains('tr-beg-03'), isFalse);

      final p2 = p1.recordResult(
        TranslateDirection.zh2id,
        'tr-beg-04',
        mastered: false,
        userText: 'Saya ke Jakarta',
        score: 45,
        nowMs: 100000,
      );
      expect(p2.isDueWrong(TranslateDirection.zh2id, 'tr-beg-04', 100000 + 86400001),
          isTrue);
      expect(p2.attemptsFor(TranslateDirection.zh2id, 'tr-beg-04').length, 1);

      final roundTrip = TranslationProgress.fromJsonString(p2.toJsonString());
      expect(roundTrip.doneFor(TranslateDirection.id2zh), contains('tr-beg-03'));
      expect(roundTrip.wrongFor(TranslateDirection.zh2id), contains('tr-beg-04'));
      expect(roundTrip.attemptsFor(TranslateDirection.zh2id, 'tr-beg-04').first.score,
          45);

      // FSRS-style spaced review for mastered items: 3d -> 7d
      expect(
          p1.isDueReview(TranslateDirection.id2zh, 'tr-beg-03', 100000 + 86400000),
          isFalse);
      expect(
          p1.isDueReview(
              TranslateDirection.id2zh, 'tr-beg-03', 100000 + 3 * 86400000 + 1),
          isTrue);
      final p3 = p1.recordResult(
        TranslateDirection.id2zh,
        'tr-beg-03',
        mastered: true,
        nowMs: 100000 + 3 * 86400000 + 1,
      );
      expect(
          p3.isDueReview(
              TranslateDirection.id2zh, 'tr-beg-03', 100000 + 8 * 86400000),
          isFalse);
      expect(
          p3.isDueReview(
              TranslateDirection.id2zh, 'tr-beg-03', 100000 + 10 * 86400000 + 10),
          isTrue);
    });
  });

  group('Translation Studio Widget E2E', () {
    testWidgets('navigates, inserts chunk scaffold, runs EYD & keyword check',
        (tester) async {
      final app = (await tester.runAsync(() async {
        await databaseFactory.deleteDatabase(inMemoryDatabasePath);
        final db = AppDb(dbPath: inMemoryDatabasePath);
        await db.db;
        return AppState(db);
      }))!;

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            theme: ThemeData.light().copyWith(extensions: const [KColors.light]),
            home: const SentenceLabScreen(initialTab: 1),
          ),
        ),
      );
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        if (find.byKey(const ValueKey('tr-mastered-count')).evaluate().isNotEmpty) {
          break;
        }
      }

      // Exact per-direction progress count 0/252
      expect(find.text('已掌握 0/252'), findsOneWidget);
      expect(find.text('1/252'), findsOneWidget);

      // Prev / Next navigation
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('tr-next')));
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pump();
      expect(find.text('2/252'), findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('tr-prev')));
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pump();
      expect(find.text('1/252'), findsOneWidget);

      // Chunk scaffold insertion
      await tester.tap(find.byKey(const ValueKey('tr-toggle-chunks')));
      await tester.pump();
      await tester.tap(find.text('Permisi,'));
      await tester.pump();

      // Type text with EYD V error and check offline
      await tester.enterText(
          find.byKey(const ValueKey('tr-input')), 'Harga nya disini berapa?');
      await tester.drag(find.byType(ListView), const Offset(0, -180));
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('tr-check-offline')));
        await Future<void>.delayed(const Duration(milliseconds: 120));
      });
      await tester.pump();
      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await tester.pump();

      expect(find.byKey(const ValueKey('tr-offline-report')), findsOneWidget);
      expect(find.byKey(const ValueKey('tr-eyd-issues')), findsOneWidget);
      expect(find.byKey(const ValueKey('tr-keyword-chips')), findsOneWidget);

      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await Future<void>.delayed(const Duration(milliseconds: 120));
        await app.db.close();
      });
    });

    test('5. Negation compound stripping, passiveOrder temporal fix & source-copy guard',
        () {
      // tr-beg-22: '十分感谢…' vs '非常感谢…' must not false-trigger '非'
      final beg22 = kCuratedTranslations.firstWhere((e) => e.id == 'tr-beg-22');
      final r22 = evaluateOfflineTranslation(
        beg22,
        '非常感谢您的热情款待。',
        TranslateDirection.id2zh,
      );
      expect(r22.polarityMismatch, isFalse);

      // Temporal phrase + active verb must not trigger 人称被动语序
      final eyd = runEydVDiagnostics('Sore ini saya akan belajar bahasa Indonesia.');
      expect(
        eyd.map((e) => e.rule),
        isNot(contains('人称被动语序')),
      );

      // recordResult(mastered: false) removes from done
      var prog = const TranslationProgress();
      prog = prog.recordResult(TranslateDirection.zh2id, 'tr-beg-01', mastered: true);
      expect(prog.doneZh2Id, contains('tr-beg-01'));
      prog = prog.recordResult(TranslateDirection.zh2id, 'tr-beg-01', mastered: false);
      expect(prog.doneZh2Id, isNot(contains('tr-beg-01')));
      expect(prog.wrongZh2Id, contains('tr-beg-01'));

      // Source copy is capped <= 15
      final copyR = evaluateOfflineTranslation(
        beg22,
        beg22.idFormal,
        TranslateDirection.id2zh,
      );
      expect(copyR.chrfScore, lessThanOrEqualTo(15.0));
    });

    test('6. Voice & focus 12-item track & passive/yang EYD diagnostics', () {
      expect(kVoiceFocusDrills.length, 12);
      final curatedIds = kCuratedTranslations.map((e) => e.id).toSet();
      final vfIds = <String>{};
      for (final item in kVoiceFocusDrills) {
        expect(vfIds.add(item.id), isTrue, reason: 'Duplicate ${item.id}');
        expect(curatedIds.contains(item.id), isFalse);
        expect(
          runEydVDiagnostics(item.idFormal),
          isEmpty,
          reason: '${item.id} failed EYD V',
        );
        final sId2Zh = evaluateOfflineTranslation(
            item, item.zh, TranslateDirection.id2zh);
        expect(sId2Zh.missedTokens, isEmpty,
            reason: '${item.id} self id2zh missed ${sId2Zh.missedTokens}');
        final sZh2Id = evaluateOfflineTranslation(
            item, item.idFormal, TranslateDirection.zh2id);
        expect(sZh2Id.missedTokens, isEmpty,
            reason: '${item.id} self zh2id missed ${sZh2Id.missedTokens}');
        if (item.chunks.length >= 2) {
          expect(shuffledChunksFor(item), isNot(equals(item.chunks)));
        }
      }

      // Catch *sudah saya membaca (1st/2nd person passive retaining meN-)
      final pMeN = runEydVDiagnostics('Buku itu sudah saya membaca.');
      expect(pMeN.map((e) => e.rule), contains('一/二人称被动禁留 meN-'));

      // Catch *yang saya menemui (yang relativizing patient without passive)
      final yangAct = runEydVDiagnostics('Dokter yang saya menemui kemarin ramah.');
      expect(yangAct.map((e) => e.rule), contains('yang 关系化须被动化'));

      // Zero false positives on valid passive & valid active-subject yang
      expect(runEydVDiagnostics('Buku itu sudah saya baca.'), isEmpty);
      expect(runEydVDiagnostics('Dokter yang saya temui kemarin sangat ramah.'), isEmpty);
      expect(runEydVDiagnostics('Orang yang menjadi dokter itu sangat ramah.'), isEmpty);
    });

    test('7. Expanded EYD V di/ke/pun/tidak-baku rules & zero false positives', () {
      // Joined di/ke question adverbs
      final qDiKe = runEydVDiagnostics('Dimana dia pergi kemana dan darimana?');
      expect(qDiKe.map((e) => e.suggestion),
          containsAll(<String>['di mana', 'ke mana', 'dari mana']));

      // Joined pun particle
      final punBad = runEydVDiagnostics('Apapun dan siapapun dari manapun kapanpun.');
      expect(punBad.map((e) => e.rule), contains('助词 pun 分写'));
      expect(punBad.map((e) => e.suggestion),
          containsAll(<String>['apa pun', 'siapa pun', 'mana pun', 'kapan pun']));

      // KBBI-VI-verified tidak baku additions
      final bakuBad = runEydVDiagnostics(
          'Obyek dan subyek efektifitas standarisasi pondasi prosentase mengkonsumsi menterjemahkan apotik.');
      expect(bakuBad.map((e) => e.suggestion), containsAll(<String>[
        'objek', 'subjek', 'efektivitas', 'standardisasi',
        'fondasi', 'persentase', 'mengonsumsi', 'menerjemahkan', 'apotek',
      ]));

      // Legitimate words & frozen pun-conjunctions must NOT trigger
      expect(
        runEydVDiagnostics(
          'Walaupun hujan, dia tetap mengkaji warna mencolok di mana pun berada.',
        ),
        isEmpty,
      );
      expect(
        runEydVDiagnostics('Meskipun sibuk maupun lelah, kita siap bekerja.'),
        isEmpty,
      );
    });
  });
}
