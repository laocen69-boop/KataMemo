import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/listening_studio.dart';
import 'package:katamemo/translation_studio.dart';

void main() {
  group('Listening Studio Corpus & Engine', () {
    late List<ListeningItem> bank;

    setUpAll(() {
      final raw = File('assets/data/listening_bank.json').readAsStringSync();
      bank = parseListeningBankJson(raw);
    });

    test('1. 108 items (BIPA 1-6, +18 FLEURS), valid audio files < 4.0 MB, 0% overlap',
        () {
      expect(bank.length, 108);
      final stageCounts = <int, int>{};
      final existingTranslationTexts = <String>{
        for (final t in kCuratedTranslations) ...[
          t.idFormal.trim().toLowerCase(),
          if (t.idCasual.isNotEmpty) t.idCasual.trim().toLowerCase(),
        ],
      };

      var totalAudioBytes = 0;
      for (final item in bank) {
        stageCounts[item.stage] = (stageCounts[item.stage] ?? 0) + 1;
        expect(item.idText.trim(), isNotEmpty);
        expect(item.zh.trim(), isNotEmpty);
        expect(item.distractorsZh.length, 3, reason: item.id);
        expect(item.distractorsZh.toSet().length, 3, reason: item.id);
        expect(item.distractorsZh, isNot(contains(item.zh)), reason: item.id);

        final f = File('assets/${item.audioAsset}');
        expect(f.existsSync(), isTrue, reason: 'Missing ${item.audioAsset}');
        totalAudioBytes += f.lengthSync();

        expect(
          existingTranslationTexts.contains(item.idText.trim().toLowerCase()),
          isFalse,
          reason: '${item.id} overlaps translation bank',
        );
        expect(item.clozeWord.trim(), isNotEmpty, reason: item.id);
        expect(buildClozeSentence(item), contains('_____'), reason: item.id);
      }

      const expectedByStage = {1: 15, 2: 18, 3: 18, 4: 19, 5: 19, 6: 19};
      for (var s = 1; s <= 6; s++) {
        expect(stageCounts[s], expectedByStage[s], reason: 'Stage $s count');
      }
      expect(totalAudioBytes, lessThan(4 * 1024 * 1024));
    });

    test('2. Deterministic MCQ shuffle & cloze/dictation evaluation', () {
      final sample = bank.first;
      final a = shuffledListeningOptions(sample);
      final b = shuffledListeningOptions(sample);
      expect(a.options, b.options);
      expect(a.correctIndex, b.correctIndex);
      expect(a.options[a.correctIndex], sample.zh);

      final clozeOk = evaluateListeningCloze(sample, sample.clozeWord);
      expect(clozeOk.correct, isTrue);

      final exactDict = evaluateListeningDictation(sample, sample.idText);
      expect(exactDict.chrfScore, greaterThanOrEqualTo(98.0));
      expect(exactDict.eydIssues, isEmpty);

      const eydItem = ListeningItem(
        id: 'test-eyd',
        stage: 1,
        topic: 'test',
        idText: 'Rumahnya ada di sini.',
        zh: '他的房子在这里。',
        distractorsZh: ['A', 'B', 'C'],
        clozeWord: 'Rumahnya',
        audioAsset: 'audio_listen/ls-b1-01.mp3',
        durationSec: 2.5,
      );
      final badDict = evaluateListeningDictation(eydItem, 'Rumah nya ada disini.');
      expect(badDict.eydIssues.length, greaterThanOrEqualTo(2));
      expect(badDict.chrfScore, lessThan(88.0));
    });

    test('3. ListeningProgress FSRS intervals & serialization round-trip', () {
      const baseMs = 1700000000000;
      const dayMs = 86400000;
      var prog = const ListeningProgress();

      prog = prog.recordResult('ls-b1-01', mastered: true, nowMs: baseMs);
      expect(prog.doneIds, contains('ls-b1-01'));
      expect(prog.nextReviewMs['ls-b1-01'], baseMs + 3 * dayMs);

      prog = prog.recordResult('ls-b1-01', mastered: true, nowMs: baseMs + 3 * dayMs);
      expect(prog.nextReviewMs['ls-b1-01'], baseMs + 10 * dayMs);

      prog = prog.recordResult('ls-b1-02', mastered: false, nowMs: baseMs);
      expect(prog.wrongIds, contains('ls-b1-02'));

      final restored = ListeningProgress.fromJsonString(prog.toJsonString());
      expect(restored.doneIds, prog.doneIds);
      expect(restored.wrongIds, prog.wrongIds);
      expect(restored.nextReviewMs, prog.nextReviewMs);
      expect(
        restored.dueReviewCount(['ls-b1-01', 'ls-b1-02'], baseMs + 2 * dayMs),
        1,
      );
    });

    test('4. parseFreeListeningResponse handles fenced JSON', () {
      const raw = '''```json
{
  "title": "在雅加达点咖啡",
  "idPassage": "Selamat pagi, saya mau pesan kopi susu satu tanpa gula.",
  "zhTranslation": "早上好，我想点一杯不加糖的牛奶咖啡。",
  "vocabNotes": ["tanpa gula：不加糖"],
  "questions": [
    {
      "promptZh": "说话人点了什么？",
      "optionsZh": ["牛奶咖啡", "红茶", "果汁", "矿泉水"],
      "correctIndex": 0,
      "explanationZh": "原文提到 pesan kopi susu。"
    }
  ]
}
```''';
      final parsed = parseFreeListeningResponse(raw, bipaStage: 1, topic: '点餐购物');
      expect(parsed, isNotNull);
      expect(parsed!.title, '在雅加达点咖啡');
      expect(parsed.questions.length, 1);
      expect(parsed.questions.first.correctIndex, 0);
    });
  });
}
