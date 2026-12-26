import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/speaking_studio.dart';

String _flipSpeakNeg(String text) {
  const negs = {
    'tidak',
    'bukan',
    'belum',
    'jangan',
    'tanpa',
    'tak',
    'nggak',
    'gak',
    'enggak',
  };
  final words = text.split(RegExp(r'\s+'));
  final hasNeg = words.any(
    (w) => negs.contains(w.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '')),
  );
  if (hasNeg) {
    final kept = words
        .where(
          (w) =>
              !negs.contains(w.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '')),
        )
        .toList();
    return kept.isEmpty ? 'Saya datang.' : kept.join(' ');
  }
  return 'Saya tidak $text';
}

String _mutateSpeak(String text, math.Random rng) {
  final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return text;
  final mode = rng.nextInt(3);
  if (mode == 0 && words.length > 2) {
    return words.where((_) => rng.nextInt(3) != 0).join(' ');
  } else if (mode == 1 && words.length > 1) {
    final idx = rng.nextInt(words.length - 1);
    final copy = [...words];
    final tmp = copy[idx];
    copy[idx] = copy[idx + 1];
    copy[idx + 1] = tmp;
    return copy.join(' ');
  }
  final idx = rng.nextInt(words.length);
  final w = words[idx];
  if (w.length > 2) {
    final pos = rng.nextInt(w.length);
    words[idx] = '${w.substring(0, pos)}z${w.substring(pos + 1)}';
  }
  return words.join(' ');
}

void main() {
  group('Speaking Studio Stress Tests (600+ evals)', () {
    test('1. 600+ perturbation evals across all 35 BIPA 1-7 drills', () {
      expect(kSpeakingDrills.length, 43);
      final rng = math.Random(20261211);
      final sw = Stopwatch()..start();
      var evalCount = 0;
      var negBypass = 0;
      var eydBypass = 0;

      final fuzz = <String>[
        '',
        '   \n\t  ',
        '😀🔥💯🇮🇩🇨🇳',
        r'''.,!?;:'"()[]{}-_/\@#$%^&*+=~`<>|''',
        'a' * 3000,
        '${'di ' * 200}rumah',
        '<script>alert(1)</script>',
        'tidak\u200B ada\u00A0 masalah',
      ];

      for (final d in kSpeakingDrills) {
        final words = d.idModel.split(RegExp(r'\s+'));
        final cases = <({String tag, String text})>[
          (tag: 'exact', text: d.idModel),
          (tag: 'alt', text: d.idAlt.isNotEmpty ? d.idAlt : d.idModel),
          (tag: 'empty', text: ''),
          (
            tag: 'drop30',
            text: words.take(math.max(1, (words.length * 0.7).floor())).join(' ')
          ),
          (
            tag: 'drop60',
            text: words.take(math.max(1, (words.length * 0.4).floor())).join(' ')
          ),
          (tag: 'reverse', text: words.reversed.join(' ')),
          (tag: 'neg_flip', text: _flipSpeakNeg(d.idModel)),
          (tag: 'eyd_di', text: '${d.idModel} dirumah disini'),
          (tag: 'fuzz', text: fuzz[evalCount % fuzz.length]),
          (tag: 'fuzz2', text: fuzz[(evalCount + 3) % fuzz.length]),
          for (var k = 0; k < 10; k++)
            (tag: 'rand_$k', text: _mutateSpeak(d.idModel, rng)),
        ];

        for (final c in cases) {
          final rep = evaluateSpeakingTranscript(d, c.text);
          evalCount++;
          expect(rep.score.isNaN, isFalse);
          expect(rep.score, inInclusiveRange(0.0, 100.0));

          if (c.tag == 'neg_flip' &&
              (!rep.polarityMismatch || rep.score > 45.0)) {
            negBypass++;
          }
          if (c.tag == 'eyd_di' && rep.eydIssues.isEmpty) {
            eydBypass++;
          }
        }
      }

      sw.stop();
      final totalMs = sw.elapsedMicroseconds / 1000.0;
      final avgMs = totalMs / evalCount;
      // ignore: avoid_print
      print(
        'SPEAK_STRESS|evals=$evalCount|totalMs=${totalMs.toStringAsFixed(2)}|avgMs=${avgMs.toStringAsFixed(3)}|negBypass=$negBypass|eydBypass=$eydBypass',
      );
      expect(evalCount, greaterThanOrEqualTo(600));
      expect(avgMs, lessThan(15.0));
      expect(negBypass, 0);
      expect(eydBypass, 0);
    });

    test('2. 500-cycle FSRS SpeakingProgress stress & corrupted JSON recovery',
        () {
      var prog = const SpeakingProgress();
      const baseMs = 1700000000000;
      const dayMs = 86400000;

      for (var i = 0; i < 500; i++) {
        final d = kSpeakingDrills[i % kSpeakingDrills.length];
        prog = prog.recordResult(
          d.id,
          mastered: i % 3 != 0,
          nowMs: baseMs + i * dayMs,
        );
      }

      final jsonStr = prog.toJsonString();
      final bytes = utf8.encode(jsonStr).length;
      // ignore: avoid_print
      print('SPEAK_FSRS|cycles=500|bytes=$bytes|done=${prog.doneIds.length}');
      expect(bytes, lessThan(50 * 1024));

      final restored = SpeakingProgress.fromJsonString(jsonStr);
      expect(restored.doneIds, prog.doneIds);
      expect(restored.wrongIds, prog.wrongIds);
      expect(restored.nextReviewMs, prog.nextReviewMs);
      expect(restored.masteryReps, prog.masteryReps);

      for (final bad in [null, '', '{bad', '[]', '{"done":[null,123]}']) {
        expect(SpeakingProgress.fromJsonString(bad), isA<SpeakingProgress>());
      }
    });
  });
}
