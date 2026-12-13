import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/translation_studio.dart';

void main() {
  group('Translation Studio Stress Tests', () {
    test('1. 480-eval latency benchmark (< 15 ms/eval) & exact-match floor', () {
      expect(kCuratedTranslations.length, 240);
      final sw = Stopwatch()..start();
      var evalCount = 0;

      final exactDrops = <String>[];
      for (final item in kCuratedTranslations) {
        final rId = evaluateOfflineTranslation(
          item,
          item.idFormal,
          TranslateDirection.zh2id,
        );
        evalCount++;
        if (rId.chrfScore < 95.0) {
          exactDrops.add(
            '${item.id}|zh2id|score=${rId.chrfScore.toStringAsFixed(1)}|reg=${rId.registerWarning != null}|eyd=${rId.eydIssues.map((e) => e.rule).join(",")}',
          );
        }
        expect(
          rId.chrfScore,
          greaterThanOrEqualTo(95.0),
          reason: '${item.id} zh2id exact match dropped to ${rId.chrfScore}',
        );
        expect(rId.registerWarning, isNull, reason: '${item.id} zh2id register');
        expect(rId.polarityMismatch, isFalse, reason: '${item.id} zh2id polarity');

        final rZh = evaluateOfflineTranslation(
          item,
          item.zh,
          TranslateDirection.id2zh,
        );
        evalCount++;
        if (rZh.chrfScore < 95.0) {
          exactDrops.add(
            '${item.id}|id2zh|score=${rZh.chrfScore.toStringAsFixed(1)}|reg=${rZh.registerWarning != null}',
          );
        }
        expect(
          rZh.chrfScore,
          greaterThanOrEqualTo(95.0),
          reason: '${item.id} id2zh exact match dropped to ${rZh.chrfScore}',
        );
        expect(rZh.polarityMismatch, isFalse, reason: '${item.id} id2zh polarity');
      }

      sw.stop();
      final totalMs = sw.elapsedMicroseconds / 1000.0;
      final avgMs = totalMs / evalCount;
      // ignore: avoid_print
      print(
        'STRESS_BENCH|evals=$evalCount|totalMs=${totalMs.toStringAsFixed(2)}|avgMs=${avgMs.toStringAsFixed(3)}|exactDrops=${exactDrops.length}',
      );
      for (final d in exactDrops) {
        // ignore: avoid_print
        print('STRESS_EXACT_DROP|$d');
      }
      expect(evalCount, 480);
      expect(avgMs, lessThan(15.0));
      expect(exactDrops, isEmpty);
    });

    test('2. 8 pathological fuzz inputs never crash or produce NaN', () {
      final begItem = kCuratedTranslations.first;
      final advItem = kCuratedTranslations.last;
      final fuzzInputs = <String>[
        '',
        '   \n\t  ',
        '😀🔥💯🇮🇩🇨🇳',
        r'''.,!?;:'"()[]{}-_/\@#$%^&*+=~`<>|''',
        'a' * 5000,
        '${'di ' * 400}rumah',
        '<script>alert(1)</script> OR 1=1; -- DROP TABLE words;',
        'tidak\u200B ada\u00A0 masalah\r\n',
      ];

      expect(fuzzInputs.length, 8);
      for (final input in fuzzInputs) {
        for (final item in [begItem, advItem]) {
          for (final dir in TranslateDirection.values) {
            final report = evaluateOfflineTranslation(item, input, dir);
            expect(report.chrfScore.isNaN, isFalse);
            expect(report.chrfScore, inInclusiveRange(0.0, 100.0));
            final eyd = runEydVDiagnostics(input);
            expect(eyd, isA<List<EydIssue>>());
            final stem = detectStemVoiceHints(input, item.idFormal);
            expect(stem, isA<List<String>>());
            final diff = wordLevelLcsDiff(
              input,
              dir == TranslateDirection.zh2id ? item.idFormal : item.zh,
              isChinese: dir == TranslateDirection.id2zh,
            );
            expect(diff, isA<List<TranslationDiffSeg>>());
          }
        }
      }
    });

    test('3. 10 BIPA 1-6 adversarial linguistic attacks', () {
      final attacks = <({
        String label,
        TranslationItem item,
        String userText,
        bool expectEyd,
        bool expectPolarity,
        bool expectRegister,
      })>[
        (
          label: 'BIPA1_clitic_nya',
          item: const TranslationItem(
            id: 'adv-1',
            level: TranslateLevel.beginner,
            topic: 'stress',
            zh: '他的房子很大。',
            idFormal: 'Rumahnya besar.',
            keyTokensId: ['rumah', 'besar'],
          ),
          userText: 'Rumah nya besar.',
          expectEyd: true,
          expectPolarity: false,
          expectRegister: false,
        ),
        (
          label: 'BIPA1_di_merged',
          item: const TranslationItem(
            id: 'adv-2',
            level: TranslateLevel.beginner,
            topic: 'stress',
            zh: '我住在家里。',
            idFormal: 'Saya tinggal di rumah.',
            keyTokensId: ['tinggal', 'rumah'],
          ),
          userText: 'Saya tinggal dirumah.',
          expectEyd: true,
          expectPolarity: false,
          expectRegister: false,
        ),
        (
          label: 'BIPA2_negation_flip',
          item: const TranslationItem(
            id: 'adv-3',
            level: TranslateLevel.beginner,
            topic: 'stress',
            zh: '我今天不来。',
            idFormal: 'Saya tidak datang hari ini.',
            keyTokensId: ['tidak', 'datang'],
          ),
          userText: 'Saya datang hari ini.',
          expectEyd: false,
          expectPolarity: true,
          expectRegister: false,
        ),
        (
          label: 'BIPA2_casual_jakarta',
          item: const TranslationItem(
            id: 'adv-4',
            level: TranslateLevel.beginner,
            topic: 'stress',
            targetRegister: 'formal',
            zh: '我已经吃米饭了。',
            idFormal: 'Saya sudah makan nasi.',
            keyTokensId: ['sudah', 'makan', 'nasi'],
          ),
          userText: 'Gue udah makan nasi.',
          expectEyd: false,
          expectPolarity: false,
          expectRegister: true,
        ),
        (
          label: 'BIPA3_berapa_uang',
          item: const TranslationItem(
            id: 'adv-5',
            level: TranslateLevel.intermediate,
            topic: 'stress',
            zh: '这本书多少钱？',
            idFormal: 'Berapa harga buku ini?',
            keyTokensId: ['berapa', 'harga', 'buku'],
          ),
          userText: 'Berapa uang buku ini?',
          expectEyd: true,
          expectPolarity: false,
          expectRegister: false,
        ),
        (
          label: 'BIPA3_dekat_dari',
          item: const TranslationItem(
            id: 'adv-6',
            level: TranslateLevel.intermediate,
            topic: 'stress',
            zh: '学校离家很近。',
            idFormal: 'Sekolah dekat dengan rumah.',
            keyTokensId: ['sekolah', 'dekat', 'rumah'],
          ),
          userText: 'Sekolah dekat dari rumah.',
          expectEyd: true,
          expectPolarity: false,
          expectRegister: false,
        ),
        (
          label: 'BIPA4_meskipun_tetapi',
          item: const TranslationItem(
            id: 'adv-7',
            level: TranslateLevel.intermediate,
            topic: 'stress',
            zh: '虽然下雨，我还是去。',
            idFormal: 'Meskipun hujan, saya tetap pergi.',
            keyTokensId: ['meskipun', 'hujan', 'pergi'],
          ),
          userText: 'Meskipun hujan, tetapi saya pergi.',
          expectEyd: true,
          expectPolarity: false,
          expectRegister: false,
        ),
        (
          label: 'BIPA4_karena_maka',
          item: const TranslationItem(
            id: 'adv-8',
            level: TranslateLevel.intermediate,
            topic: 'stress',
            zh: '因为生病，所以我休息。',
            idFormal: 'Karena sakit, saya beristirahat.',
            keyTokensId: ['karena', 'sakit', 'istirahat'],
          ),
          userText: 'Karena sakit, maka saya beristirahat.',
          expectEyd: true,
          expectPolarity: false,
          expectRegister: false,
        ),
        (
          label: 'BIPA5_tergantung_tidak_baku',
          item: const TranslationItem(
            id: 'adv-9',
            level: TranslateLevel.advanced,
            topic: 'stress',
            zh: '结果取决于团队活动。',
            idFormal: 'Hasilnya bergantung pada aktivitas tim.',
            keyTokensId: ['hasil', 'bergantung', 'aktivitas'],
          ),
          userText: 'Hasilnya tergantung dari aktifitas tim.',
          expectEyd: true,
          expectPolarity: false,
          expectRegister: false,
        ),
        (
          label: 'BIPA6_passive_word_order',
          item: const TranslationItem(
            id: 'adv-10',
            level: TranslateLevel.passage,
            topic: 'stress',
            zh: '那封信我昨天已经寄出了。',
            idFormal: 'Surat itu sudah saya kirim kemarin.',
            keyTokensId: ['surat', 'sudah', 'kirim'],
          ),
          userText: 'Surat itu saya sudah kirim kemarin.',
          expectEyd: true,
          expectPolarity: false,
          expectRegister: false,
        ),
      ];

      expect(attacks.length, 10);
      for (final a in attacks) {
        final report = evaluateOfflineTranslation(
          a.item,
          a.userText,
          TranslateDirection.zh2id,
        );
        // ignore: avoid_print
        print(
          'STRESS_ROW|${a.item.id}|${a.label}|score=${report.chrfScore.toStringAsFixed(1)}|pol=${report.polarityMismatch}|reg=${report.registerWarning}|eyd=${report.eydIssues.map((e) => e.rule).join(",")}',
        );
        if (a.expectEyd) {
          expect(report.eydIssues, isNotEmpty, reason: '${a.label} expected EYD');
        }
        if (a.expectPolarity) {
          expect(report.polarityMismatch, isTrue, reason: '${a.label} expected polarity');
          expect(report.chrfScore, lessThanOrEqualTo(45.0));
        }
        if (a.expectRegister) {
          expect(report.registerWarning, isNotNull, reason: '${a.label} expected register');
        }
      }
    });

    test('4. 500-cycle FSRS TranslationProgress serialization & cap check', () {
      var progress = const TranslationProgress();
      const baseMs = 1700000000000;
      const dayMs = 86400000;

      for (var i = 0; i < 500; i++) {
        final item = kCuratedTranslations[i % 50];
        final dir = i.isEven ? TranslateDirection.zh2id : TranslateDirection.id2zh;
        final mastered = i % 3 != 0;
        progress = progress.recordResult(
          dir,
          item.id,
          mastered: mastered,
          userText: 'attempt-$i',
          score: mastered ? 88 : 42,
          isAi: i % 5 == 0,
          nowMs: baseMs + i * dayMs,
        );
      }

      for (final item in kCuratedTranslations.take(50)) {
        for (final dir in TranslateDirection.values) {
          final attempts = progress.attemptsFor(dir, item.id);
          expect(attempts.length, lessThanOrEqualTo(3));
        }
      }

      final jsonStr = progress.toJsonString();
      final restored = TranslationProgress.fromJsonString(jsonStr);
      expect(restored.doneFor(TranslateDirection.zh2id),
          progress.doneFor(TranslateDirection.zh2id));
      expect(restored.doneFor(TranslateDirection.id2zh),
          progress.doneFor(TranslateDirection.id2zh));
      expect(restored.wrongFor(TranslateDirection.zh2id),
          progress.wrongFor(TranslateDirection.zh2id));
      expect(restored.wrongFor(TranslateDirection.id2zh),
          progress.wrongFor(TranslateDirection.id2zh));

      final ids = kCuratedTranslations.map((e) => e.id).toList();
      const farFutureMs = baseMs + 600 * dayMs;
      expect(
        restored.dueReviewCount(TranslateDirection.zh2id, ids, farFutureMs),
        progress.dueReviewCount(TranslateDirection.zh2id, ids, farFutureMs),
      );
    });

    test('5. 140+ item shuffledChunksFor 5x determinism & multiset preservation', () {
      final chunked =
          kCuratedTranslations.where((e) => e.chunks.length >= 2).toList();
      expect(chunked.length, greaterThanOrEqualTo(140));

      for (final item in chunked) {
        final expectedSorted = [...item.chunks]..sort();
        final first = shuffledChunksFor(item);
        expect([...first]..sort(), expectedSorted,
            reason: '${item.id} chunk multiset mismatch');

        for (var run = 0; run < 4; run++) {
          final again = shuffledChunksFor(item);
          expect(again, first, reason: '${item.id} non-deterministic shuffle');
        }
      }
    });
  });
}
