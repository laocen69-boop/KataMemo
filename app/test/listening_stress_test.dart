import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/listening_studio.dart';
import 'package:katamemo/translation_studio.dart';

void main() {
  group('Listening Studio Stress Tests', () {
    late List<ListeningItem> bank;

    setUpAll(() {
      final raw = File('assets/data/listening_bank.json').readAsStringSync();
      bank = parseListeningBankJson(raw);
    });

    test('1. Corpus & MP3 header integrity, EYD audit, and stage stats', () {
      expect(bank.length, 108);
      final existingTranslationTexts = <String>{
        for (final t in kCuratedTranslations) ...[
          t.idFormal.trim().toLowerCase(),
          if (t.idCasual.isNotEmpty) t.idCasual.trim().toLowerCase(),
        ],
      };

      var totalAudioBytes = 0;
      var eydFlagCount = 0;

      for (var stage = 1; stage <= 6; stage++) {
        final items = bank.where((e) => e.stage == stage).toList();
        expect(items.length, greaterThanOrEqualTo(15),
            reason: 'Stage $stage must have >= 15 items');

        var minWc = 999;
        var maxWc = 0;
        var sumWc = 0;
        var male = 0;
        var female = 0;
        var unknown = 0;

        for (final item in items) {
          expect(
            existingTranslationTexts.contains(item.idText.trim().toLowerCase()),
            isFalse,
            reason: '${item.id} overlaps translation bank',
          );
          expect(
            RegExp(r'[ÅÄÃâ]').hasMatch(item.idText),
            isFalse,
            reason: '${item.id} has mojibake: ${item.idText}',
          );

          final f = File('assets/${item.audioAsset}');
          expect(f.existsSync(), isTrue, reason: 'Missing ${item.audioAsset}');
          final bytes = f.readAsBytesSync();
          expect(bytes.length, greaterThan(512), reason: '${item.id} too small');
          totalAudioBytes += bytes.length;

          // Verify valid MP3 header: ID3 tag ('ID3') or MPEG frame sync (0xFF 0xE0)
          final isId3 = bytes.length >= 3 &&
              bytes[0] == 0x49 &&
              bytes[1] == 0x44 &&
              bytes[2] == 0x33;
          final isSync =
              bytes.length >= 2 && bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0;
          expect(isId3 || isSync, isTrue,
              reason: '${item.id} invalid MP3 header');

          final wc = item.idText
              .trim()
              .split(RegExp(r'\s+'))
              .where((w) => w.isNotEmpty)
              .length;
          minWc = math.min(minWc, wc);
          maxWc = math.max(maxWc, wc);
          sumWc += wc;

          if (item.speakerGender == 'male') {
            male++;
          } else if (item.speakerGender == 'female') {
            female++;
          } else {
            unknown++;
          }

          final eyd = runEydVDiagnostics(item.idText);
          if (eyd.isNotEmpty) {
            eydFlagCount++;
            // ignore: avoid_print
            print(
              'LISTEN_CORPUS_EYD|${item.id}|${eyd.map((e) => "${e.rule}:${e.matched}").join(",")}',
            );
          }
        }

        final avgWc = (sumWc / items.length).toStringAsFixed(1);
        // ignore: avoid_print
        print(
          'LISTEN_STAGE_STATS|stage=$stage|minWc=$minWc|maxWc=$maxWc|avgWc=$avgWc|male=$male|female=$female|unknown=$unknown',
        );
        if (stage >= 2) {
          expect(male, greaterThanOrEqualTo(6),
              reason: 'Stage $stage must have >= 6 male voices');
          expect(female, greaterThanOrEqualTo(6),
              reason: 'Stage $stage must have >= 6 female voices');
        }
      }

      // ignore: avoid_print
      print(
        'LISTEN_AUDIO_TOTAL|bytes=$totalAudioBytes|mb=${(totalAudioBytes / (1024 * 1024)).toStringAsFixed(2)}|corpusEydFlags=$eydFlagCount',
      );
      expect(totalAudioBytes, lessThan(4 * 1024 * 1024));
    });

    test('2. 270-eval latency benchmark (< 15 ms/eval) & exact-match floor', () {
      final sw = Stopwatch()..start();
      var evalCount = 0;
      final exactDrops = <String>[];

      for (final item in bank) {
        final dict = evaluateListeningDictation(item, item.idText);
        evalCount++;
        if (dict.chrfScore < 95.0) {
          exactDrops.add(
            '${item.id}|score=${dict.chrfScore.toStringAsFixed(1)}|eyd=${dict.eydIssues.map((e) => e.rule).join(",")}',
          );
        }
        expect(dict.chrfScore, greaterThanOrEqualTo(75.0), reason: item.id);

        final cloze = evaluateListeningCloze(item, item.clozeWord);
        evalCount++;
        expect(cloze.correct, isTrue, reason: '${item.id} exact cloze');

        final mcq = shuffledListeningOptions(item);
        evalCount++;
        expect(mcq.options.length, 4);
      }

      sw.stop();
      final totalMs = sw.elapsedMicroseconds / 1000.0;
      final avgMs = totalMs / evalCount;
      // ignore: avoid_print
      print(
        'LISTEN_BENCH|evals=$evalCount|totalMs=${totalMs.toStringAsFixed(2)}|avgMs=${avgMs.toStringAsFixed(3)}|exactDrops=${exactDrops.length}',
      );
      for (final d in exactDrops) {
        // ignore: avoid_print
        print('LISTEN_EXACT_DROP|$d');
      }
      expect(evalCount, bank.length * 3);
      expect(avgMs, lessThan(15.0));
    });

    test('3. 8 pathological fuzz inputs never crash or produce NaN', () {
      final sample = bank.first;
      final longItem = bank.last;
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
        for (final item in [sample, longItem]) {
          final dict = evaluateListeningDictation(item, input);
          expect(dict.chrfScore.isNaN, isFalse);
          expect(dict.chrfScore, inInclusiveRange(0.0, 100.0));

          final cloze = evaluateListeningCloze(item, input);
          expect(cloze.userAnswer, input.trim());
        }
        final freeParsed =
            parseFreeListeningResponse(input, bipaStage: 1, topic: 'test');
        expect(freeParsed, isNull);
      }
    });

    test('4. 10 real-student listening/dictation adversarial attacks', () {
      final b1Neg = bank.firstWhere(
        (e) => RegExp(r'\btidak\b', caseSensitive: false).hasMatch(e.idText),
      );
      final b1Ku = bank.firstWhere((e) => e.id == 'ls-b1-09'); // Mengapa kamu memegang tanganku?
      final b1Di = bank.firstWhere((e) => e.id == 'ls-b1-07');
      final b1Safe = bank.firstWhere((e) => e.id == 'ls-b1-07'); // Air ini aman diminum.
      final b2Fire = bank.firstWhere(
        (e) => e.idText.contains('memadamkan'),
        orElse: () => bank[20],
      );
      final b4Cap = bank.firstWhere((e) => e.stage == 4);
      final b5Traffic = bank.firstWhere((e) => e.stage == 5);
      final b6Long = bank.firstWhere((e) => e.stage == 6);

      final attacks = <({
        String label,
        ListeningItem item,
        String userText,
        bool expectEyd,
      })>[
        (
          label: 'BIPA1_missing_negation',
          item: b1Neg,
          userText: b1Neg.idText
              .replaceAll(RegExp(r'\btidak\b\s*', caseSensitive: false), ''),
          expectEyd: false,
        ),
        (
          label: 'BIPA1_detached_clitic_ku',
          item: b1Ku,
          userText: 'Mengapa kamu memegang tangan ku?',
          expectEyd: true,
        ),
        (
          label: 'BIPA1_merged_di_preposition',
          item: b1Di,
          userText: 'Selamat datang diaustralia! disana bagus.',
          expectEyd: true,
        ),
        (
          label: 'BIPA2_tidak_baku_spelling',
          item: b1Safe,
          userText: 'Air ini aman diminum untuk aktifitas dan kwalitas hidup.',
          expectEyd: true,
        ),
        (
          label: 'BIPA2_split_passive_di',
          item: b1Safe,
          userText: 'Air ini aman di minum.',
          expectEyd: true,
        ),
        (
          label: 'BIPA3_stem_voice_mismatch',
          item: b2Fire,
          userText: 'Kru pemadam kebakaran akhirnya berhasil padam api pada pukul 23.35.',
          expectEyd: false,
        ),
        (
          label: 'BIPA4_lowercase_no_punct',
          item: b4Cap,
          userText: b4Cap.idText.toLowerCase().replaceAll(RegExp(r'[,.]'), ''),
          expectEyd: false,
        ),
        (
          label: 'BIPA5_concessive_redundancy',
          item: b5Traffic,
          userText: 'Meskipun dingin, tetapi lalu lintas terus berlanjut.',
          expectEyd: true,
        ),
        (
          label: 'BIPA6_truncated_40pct',
          item: b6Long,
          userText: b6Long.idText.split(' ').take(10).join(' '),
          expectEyd: false,
        ),
      ];

      for (final a in attacks) {
        final rep = evaluateListeningDictation(a.item, a.userText);
        // ignore: avoid_print
        print(
          'LISTEN_STRESS_ROW|${a.item.id}|${a.label}|score=${rep.chrfScore.toStringAsFixed(1)}|pol=${rep.polarityMismatch}|fmt=${rep.formatHints.length}|eyd=${rep.eydIssues.map((e) => e.rule).join(",")}|stem=${rep.stemVoiceHints.length}',
        );
        if (a.expectEyd) {
          expect(rep.eydIssues, isNotEmpty, reason: '${a.label} expected EYD');
        }
        if (a.label == 'BIPA1_missing_negation') {
          expect(rep.polarityMismatch, isTrue);
          expect(rep.chrfScore, lessThanOrEqualTo(45.0));
        }
        if (a.label == 'BIPA4_lowercase_no_punct') {
          expect(rep.formatHints, isNotEmpty);
          expect(rep.chrfScore, lessThan(100.0));
          expect(rep.chrfScore, greaterThanOrEqualTo(94.0));
        }
      }

      // Attack 10: Cloze edge cases
      final b1First = bank.first; // clozeWord: pulang
      final clozePunct = evaluateListeningCloze(b1First, '  Pulang. ');
      final clozeWrongForm = evaluateListeningCloze(b1First, 'dipulang');
      final clozeBlank = evaluateListeningCloze(b1First, '   ');
      // ignore: avoid_print
      print(
        'LISTEN_STRESS_ROW|${b1First.id}|CLOZE_edge_cases|punct=${clozePunct.correct}|wrongForm=${clozeWrongForm.correct}|blank=${clozeBlank.correct}',
      );
      expect(clozePunct.correct, isTrue);
      expect(clozeWrongForm.correct, isFalse);
      expect(clozeBlank.correct, isFalse);
    });

    test('5. 500-cycle FSRS ListeningProgress stress & serialization', () {
      var prog = const ListeningProgress();
      const baseMs = 1700000000000;
      const dayMs = 86400000;

      for (var i = 0; i < 500; i++) {
        final item = bank[i % bank.length];
        final mastered = i % 3 != 0;
        prog = prog.recordResult(
          item.id,
          mastered: mastered,
          nowMs: baseMs + i * dayMs,
        );
      }

      final restored = ListeningProgress.fromJsonString(prog.toJsonString());
      expect(restored.doneIds, prog.doneIds);
      expect(restored.wrongIds, prog.wrongIds);
      expect(restored.nextReviewMs, prog.nextReviewMs);
      expect(restored.masteryReps, prog.masteryReps);

      final ids = bank.map((e) => e.id).toList();
      const farFutureMs = baseMs + 600 * dayMs;
      expect(
        restored.dueReviewCount(ids, farFutureMs),
        prog.dueReviewCount(ids, farFutureMs),
      );
    });

    test('6. 90-item MCQ shuffle 5x determinism & length-giveaway audit', () {
      var skewCount = 0;
      for (final item in bank) {
        final first = shuffledListeningOptions(item);
        for (var r = 0; r < 4; r++) {
          final again = shuffledListeningOptions(item);
          expect(again.options, first.options, reason: item.id);
          expect(again.correctIndex, first.correctIndex, reason: item.id);
        }

        final zhLen = item.zh.length;
        final avgDistLen = item.distractorsZh
                .map((d) => d.length)
                .reduce((a, b) => a + b) /
            item.distractorsZh.length;
        if (zhLen > avgDistLen * 2.2 || zhLen < avgDistLen * 0.45) {
          skewCount++;
          // ignore: avoid_print
          print(
            'LISTEN_MCQ_SKEW|${item.id}|zhLen=$zhLen|avgDistLen=${avgDistLen.toStringAsFixed(1)}',
          );
        }
      }
      // ignore: avoid_print
      print('LISTEN_MCQ_SUMMARY|total=${bank.length}|skewCount=$skewCount');
    });
  });
}
