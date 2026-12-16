import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/fsrs_queue_tools.dart';
import 'package:katamemo/micro_story.dart';
import 'package:katamemo/models.dart';
import 'package:katamemo/text_reader.dart';
import 'package:katamemo/vocab_recycle.dart';

void main() {
  group('FSRS 同根防干扰打散', () {
    test('cardStemBucket 归并同词根派生词', () {
      expect(cardStemBucket('mengambil'), 'ambil');
      expect(cardStemBucket('mengambilkan'), 'ambil');
      expect(cardStemBucket('pengambilan'), 'ambil');
      expect(cardStemBucket('diambil'), 'ambil');
    });

    test('disperseSimilarCardIds 隔开相邻同根词且保持全集不变', () {
      final input = [
        'mengambil',
        'mengambilkan',
        'pengambilan',
        'makan',
        'tidur',
        'minum',
        'jalan',
        'buku',
        'rumah',
      ];
      final out = disperseSimilarCardIds(input, minGap: 4);
      expect(out.length, input.length);
      expect(out.toSet(), input.toSet());
      final idxA = out.indexOf('mengambil');
      final idxB = out.indexOf('mengambilkan');
      expect((idxA - idxB).abs(), greaterThanOrEqualTo(4));
    });
  });

  group('MicroStory 微情景串烧', () {
    test('buildMicroStoryPrompt 包含目标词与薄弱点', () {
      final p = buildMicroStoryPrompt(
        targetWords: const [(word: 'mengunjungi', zh: '拜访')],
        learnerWeakSpots: '- [规范/×2] 易把非标准拼写写入正式句',
      );
      expect(p, contains('mengunjungi'));
      expect(p, contains('拜访'));
      expect(p, contains('易把非标准拼写写入正式句'));
    });

    test('parseMicroStoryJson 解析带围栏 JSON 与离线示例', () {
      final raw = '''```json
${jsonEncode({
        'title': 'Judul Uji',
        'idText': 'Saya berangkat ke Bandung.',
        'zhText': '我出发去万隆。',
        'grammarFocus': '介词 ke 分写',
        'clozeBlanks': [
          {'sentence': 'Saya ____ ke Bandung.', 'answer': 'berangkat', 'hint': '出发'},
        ],
      })}
```''';
      final parsed = parseMicroStoryJson(raw, const ['berangkat']);
      expect(parsed, isNotNull);
      expect(parsed!.title, 'Judul Uji');
      expect(parsed.clozeBlanks.length, 1);
      expect(parsed.clozeBlanks.first.answer, 'berangkat');

      final demo = buildOfflineDemoMicroStory();
      expect(demo.idText, contains('mengunjungi'));
      expect(demo.clozeBlanks.length, 3);

      final recentPrompt = buildMicroStoryPrompt(
        targetWords: const [(word: 'rencana', zh: '计划')],
        sourceLabel: '近期刚刚新学与复习',
      );
      expect(recentPrompt, contains('近期刚刚新学与复习'));
    });
  });

  group('跨模块词汇复现（RecentVocabMatcher）', () {
    test('支持原形、词缀形态还原与停用词过滤', () {
      final cards = [
        WordCard(id: 'mengirim', word: 'mengirim', baseWord: 'kirim', zh: '寄'),
        WordCard(id: 'rencana', word: 'rencana', zh: '计划'),
        WordCard(id: 'yang', word: 'yang', zh: '的'),
        WordCard(id: 'tidak', word: 'tidak', zh: '不'),
      ];
      final m = RecentVocabMatcher.fromCards(cards);
      expect(m.isNotEmpty, isTrue);
      // 停用词不误触发
      expect(m.matchedWords('Saya tidak tahu orang yang datang.'), isEmpty);
      // 原形与派生词均能跨形态命中
      expect(
        m.matchedWords('Paket itu sudah dikirim sesuai rencana kami.'),
        containsAll(['mengirim', 'rencana']),
      );
      // maxHits 上限控制
      expect(
        m.matchedWords('Paket itu sudah dikirim sesuai rencana kami.',
            maxHits: 1).length,
        1,
      );
    });
  });

  group('阅读器 i+1 降维改写', () {
    test('buildReaderIPlusOnePrompt & parseReaderIPlusOneJson', () {
      final prompt = buildReaderIPlusOnePrompt(
        articleText: 'Perekonomian mengalami akselerasi.',
        unknownWords: const ['akselerasi', 'perekonomian'],
      );
      expect(prompt, contains('akselerasi'));
      final parsed = parseReaderIPlusOneJson(jsonEncode({
        'simplifiedId': 'Ekonomi mulai tumbuh lebih cepat.',
        'keptTargets': ['ekonomi'],
        'summaryZh': '已将高难词替换为高频日常词。',
      }));
      expect(parsed, isNotNull);
      expect(parsed!.simplifiedId, contains('Ekonomi'));
      expect(parsed.keptTargets, ['ekonomi']);
    });
  });
}
