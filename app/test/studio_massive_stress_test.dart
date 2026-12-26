import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/listening_studio.dart';
import 'package:katamemo/translation_studio.dart';

String _flipIdNegation(String text) {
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

String _flipZhNegation(String text) {
  const zhNegs = ['不', '没', '别', '无', '非', '未', '勿'];
  final hasNeg = zhNegs.any(text.contains);
  if (hasNeg) {
    var out = text;
    for (final n in zhNegs) {
      out = out.replaceAll(n, '');
    }
    return out.trim().isEmpty ? '是的。' : out;
  }
  return '并不$text';
}

String _mutateSeeded(String text, math.Random rng) {
  if (text.isEmpty) return '';
  final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return text;
  final mode = rng.nextInt(4);
  if (mode == 0 && words.length > 2) {
    // Drop random words
    final out = <String>[];
    for (final w in words) {
      if (rng.nextInt(3) != 0) out.add(w);
    }
    return out.isEmpty ? words.first : out.join(' ');
  } else if (mode == 1 && words.length > 1) {
    // Swap two adjacent words
    final idx = rng.nextInt(words.length - 1);
    final copy = [...words];
    final tmp = copy[idx];
    copy[idx] = copy[idx + 1];
    copy[idx + 1] = tmp;
    return copy.join(' ');
  } else if (mode == 2) {
    // Char perturbation on one word
    final idx = rng.nextInt(words.length);
    final w = words[idx];
    if (w.length > 2) {
      final pos = rng.nextInt(w.length);
      words[idx] = '${w.substring(0, pos)}x${w.substring(pos + 1)}';
    }
    return words.join(' ');
  } else {
    // Repeat a word
    final idx = rng.nextInt(words.length);
    words.insert(idx, words[idx]);
    return words.join(' ');
  }
}

void main() {
  group('Studio Massive Stress Tests (5000+ evals)', () {
    late List<ListeningItem> listenBank;

    setUpAll(() {
      final raw = File('assets/data/listening_bank.json').readAsStringSync();
      listenBank = parseListeningBankJson(raw);
    });

    test('1. Listening Dictation 1,800+ perturbation stress', () {
      expect(listenBank.length, 108);
      final rng = math.Random(20261211);
      final sw = Stopwatch()..start();
      var evalCount = 0;
      var maxUs = 0;
      var negBypassCount = 0;
      var fmtBypassCount = 0;
      final anomalies = <String>[];

      for (final item in listenBank) {
        final words = item.idText.split(RegExp(r'\s+'));
        final half = math.max(1, (words.length * 0.4).floor());
        final seventy = math.max(1, (words.length * 0.7).floor());

        final mutations = <({String tag, String text})>[
          (tag: 'exact', text: item.idText),
          (tag: 'empty', text: ''),
          (
            tag: 'typo1',
            text: item.idText.length > 3
                ? '${item.idText.substring(0, 2)}z${item.idText.substring(3)}'
                : 'z'
          ),
          (tag: 'drop30', text: words.take(seventy).join(' ')),
          (tag: 'drop60', text: words.take(half).join(' ')),
          (tag: 'reverse', text: words.reversed.join(' ')),
          (
            tag: 'lower_nopunct',
            text: item.idText.toLowerCase().replaceAll(RegExp(r'[.,!?]'), '')
          ),
          (
            tag: 'clitic_split',
            text: item.idText.replaceAllMapped(
              RegExp(r'([A-Za-zÀ-ÿ]{3,})(nya|ku|mu)\b', caseSensitive: false),
              (m) => '${m.group(1)} ${m.group(2)}',
            )
          ),
          (tag: 'neg_flip', text: _flipIdNegation(item.idText)),
          (tag: 'slang', text: 'Gue udah ${item.idText}'),
          for (var k = 0; k < 10; k++)
            (tag: 'rand_$k', text: _mutateSeeded(item.idText, rng)),
        ];

        for (final m in mutations) {
          final t0 = sw.elapsedMicroseconds;
          final rep = evaluateListeningDictation(item, m.text);
          final dt = sw.elapsedMicroseconds - t0;
          if (dt > maxUs) maxUs = dt;
          evalCount++;

          expect(rep.chrfScore.isNaN, isFalse);
          expect(rep.chrfScore, inInclusiveRange(0.0, 100.0));

          if (m.tag == 'neg_flip' &&
              (!rep.polarityMismatch || rep.chrfScore > 45.0)) {
            negBypassCount++;
            if (anomalies.length < 15) {
              anomalies.add(
                'LISTEN|${item.id}|neg_flip|pol=${rep.polarityMismatch}|score=${rep.chrfScore.toStringAsFixed(1)}|input=${m.text}',
              );
            }
          }
          if (m.tag == 'lower_nopunct' && rep.formatHints.isEmpty) {
            fmtBypassCount++;
            if (anomalies.length < 15) {
              anomalies.add(
                'LISTEN|${item.id}|lower_nopunct|fmt=0|input=${m.text}',
              );
            }
          }
        }
      }

      sw.stop();
      final totalMs = sw.elapsedMicroseconds / 1000.0;
      final avgMs = totalMs / evalCount;
      // ignore: avoid_print
      print(
        'MASSIVE_LISTEN|evals=$evalCount|totalMs=${totalMs.toStringAsFixed(2)}|avgMs=${avgMs.toStringAsFixed(3)}|maxMs=${(maxUs / 1000.0).toStringAsFixed(3)}|negBypass=$negBypassCount|fmtBypass=$fmtBypassCount',
      );
      for (final a in anomalies) {
        // ignore: avoid_print
        print('MASSIVE_ANOMALY|$a');
      }
      expect(evalCount, greaterThanOrEqualTo(1800));
      expect(avgMs, lessThan(15.0));
    });

    test('2. Translation Studio 2,400+ perturbation stress', () {
      expect(kCuratedTranslations.length, 252);
      final rng = math.Random(20261212);
      final sw = Stopwatch()..start();
      var evalCount = 0;
      var maxUs = 0;
      var regBypassCount = 0;
      var negIdBypassCount = 0;
      var negZhBypassCount = 0;
      final anomalies = <String>[];

      for (final item in kCuratedTranslations) {
        final words = item.idFormal.split(RegExp(r'\s+'));
        final half = math.max(1, (words.length * 0.4).floor());
        final seventy = math.max(1, (words.length * 0.7).floor());

        final idCases = <({String tag, String text})>[
          (tag: 'exact_id', text: item.idFormal),
          (tag: 'drop30', text: words.take(seventy).join(' ')),
          (tag: 'drop60', text: words.take(half).join(' ')),
          (tag: 'casual_slang', text: 'Gue udah ${item.idFormal}'),
          (tag: 'neg_flip_id', text: _flipIdNegation(item.idFormal)),
          (tag: 'eyd_di', text: '${item.idFormal} dirumah disini'),
          (tag: 'rand_id_1', text: _mutateSeeded(item.idFormal, rng)),
          (tag: 'rand_id_2', text: _mutateSeeded(item.idFormal, rng)),
        ];

        for (final c in idCases) {
          final t0 = sw.elapsedMicroseconds;
          final rep = evaluateOfflineTranslation(
            item,
            c.text,
            TranslateDirection.zh2id,
          );
          final dt = sw.elapsedMicroseconds - t0;
          if (dt > maxUs) maxUs = dt;
          evalCount++;

          expect(rep.chrfScore.isNaN, isFalse);
          expect(rep.chrfScore, inInclusiveRange(0.0, 100.0));

          if (c.tag == 'casual_slang' &&
              item.targetRegister == 'formal' &&
              rep.registerWarning == null) {
            regBypassCount++;
            if (anomalies.length < 15) {
              anomalies.add('TRANS|${item.id}|casual_slang_bypass');
            }
          }
          if (c.tag == 'neg_flip_id' &&
              (!rep.polarityMismatch || rep.chrfScore > 45.0)) {
            negIdBypassCount++;
            if (anomalies.length < 15) {
              anomalies.add(
                'TRANS|${item.id}|neg_flip_id|pol=${rep.polarityMismatch}|score=${rep.chrfScore.toStringAsFixed(1)}',
              );
            }
          }
        }

        final zhCases = <({String tag, String text})>[
          (tag: 'exact_zh', text: item.zh),
          (tag: 'neg_flip_zh', text: _flipZhNegation(item.zh)),
        ];
        for (final c in zhCases) {
          final t0 = sw.elapsedMicroseconds;
          final rep = evaluateOfflineTranslation(
            item,
            c.text,
            TranslateDirection.id2zh,
          );
          final dt = sw.elapsedMicroseconds - t0;
          if (dt > maxUs) maxUs = dt;
          evalCount++;

          expect(rep.chrfScore.isNaN, isFalse);
          expect(rep.chrfScore, inInclusiveRange(0.0, 100.0));

          if (c.tag == 'neg_flip_zh' &&
              (!rep.polarityMismatch || rep.chrfScore > 45.0)) {
            negZhBypassCount++;
            if (anomalies.length < 15) {
              anomalies.add(
                'TRANS|${item.id}|neg_flip_zh|pol=${rep.polarityMismatch}|score=${rep.chrfScore.toStringAsFixed(1)}|zh=${item.zh}|flipped=${c.text}',
              );
            }
          }
        }
      }

      sw.stop();
      final totalMs = sw.elapsedMicroseconds / 1000.0;
      final avgMs = totalMs / evalCount;
      // ignore: avoid_print
      print(
        'MASSIVE_TRANS|evals=$evalCount|totalMs=${totalMs.toStringAsFixed(2)}|avgMs=${avgMs.toStringAsFixed(3)}|maxMs=${(maxUs / 1000.0).toStringAsFixed(3)}|regBypass=$regBypassCount|negIdBypass=$negIdBypassCount|negZhBypass=$negZhBypassCount',
      );
      for (final a in anomalies) {
        // ignore: avoid_print
        print('MASSIVE_ANOMALY|$a');
      }
      expect(evalCount, greaterThanOrEqualTo(2400));
      expect(avgMs, lessThan(15.0));
    });

    test('3. 500-case adversarial LLM JSON parser fuzzing', () {
      final rng = math.Random(99991);
      final payloads = <String>[
        '',
        '{}',
        '[]',
        'null',
        '```json\n{"idPassage": "Halo", "correctIndex": -99}\n```',
        '```json\n{"idPassage": "Halo", "questions": [{"promptZh": "Q", "optionsZh": ["A", "B"], "correctIndex": 999}]}\n```',
        '{"idPassage": "Halo", "questions": [{"promptZh": null, "optionsZh": [null, 123, "A", "B"], "correctIndex": -5}]}',
        '{"idPassage": "${'Kata ' * 5000}", "zhTranslation": "词"}',
      ];
      while (payloads.length < 500) {
        final len = rng.nextInt(180);
        final chars = List.generate(
          len,
          (_) => String.fromCharCode(32 + rng.nextInt(95)),
        ).join();
        payloads.add(
          rng.nextBool() ? '{"idPassage": "$chars", "questions": $chars}' : chars,
        );
      }

      var validParsed = 0;
      for (final p in payloads) {
        final res = parseFreeListeningResponse(p, bipaStage: 3, topic: 'fuzz');
        if (res != null) {
          validParsed++;
          for (final q in res.questions) {
            expect(q.optionsZh.length, greaterThanOrEqualTo(2));
            expect(q.correctIndex, inInclusiveRange(0, q.optionsZh.length - 1));
          }
        }
      }
      // ignore: avoid_print
      print('MASSIVE_FUZZ_JSON|cases=${payloads.length}|parsed=$validParsed');
      expect(payloads.length, 500);
    });

    test('4. 2,000-cycle FSRS progress & corrupted-JSON recovery stress', () {
      var lp = const ListeningProgress();
      var tp = const TranslationProgress();
      const baseMs = 1700000000000;
      const dayMs = 86400000;

      for (var i = 0; i < 2000; i++) {
        final lItem = listenBank[i % listenBank.length];
        final tItem = kCuratedTranslations[i % kCuratedTranslations.length];
        final mastered = i % 4 != 0;
        final now = baseMs + i * dayMs;
        lp = lp.recordResult(lItem.id, mastered: mastered, nowMs: now);
        tp = tp.recordResult(
          i.isEven ? TranslateDirection.zh2id : TranslateDirection.id2zh,
          tItem.id,
          mastered: mastered,
          userText: 'cycle-$i',
          score: mastered ? 91 : 40,
          isAi: i % 7 == 0,
          nowMs: now,
        );
      }

      final lJson = lp.toJsonString();
      final tJson = tp.toJsonString();
      final lBytes = utf8.encode(lJson).length;
      final tBytes = utf8.encode(tJson).length;
      // ignore: avoid_print
      print(
        'MASSIVE_FSRS|cycles=2000|listenBytes=$lBytes|transBytes=$tBytes|listenDone=${lp.doneIds.length}|transDone=${tp.doneFor(TranslateDirection.zh2id).length}',
      );
      expect(lBytes, lessThan(150 * 1024));
      expect(tBytes, lessThan(150 * 1024));

      final lpRestored = ListeningProgress.fromJsonString(lJson);
      final tpRestored = TranslationProgress.fromJsonString(tJson);
      expect(lpRestored.doneIds, lp.doneIds);
      expect(tpRestored.doneFor(TranslateDirection.zh2id),
          tp.doneFor(TranslateDirection.zh2id));

      final corruptInputs = <String?>[
        null,
        '',
        '{bad',
        '[]',
        'null',
        '12345',
        '{"done": "not-a-list"}',
        '{"done": [null, 123, ""], "nextReviewMs": {"a": "bad"}}',
        '{"doneZh2Id": null, "history": "oops"}',
        '{"wrongZh2Id": [1, 2, null], "stats": []}',
      ];
      for (final c in corruptInputs) {
        final r1 = ListeningProgress.fromJsonString(c);
        final r2 = TranslationProgress.fromJsonString(c);
        expect(r1, isA<ListeningProgress>());
        expect(r2, isA<TranslationProgress>());
      }
    });
  });
}
