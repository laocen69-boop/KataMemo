import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/ai_polish_rag.dart' show kMicroStorySystemPrompt;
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

    test('系统提示词继承教学规则，支持口语语域自适应、命中校验与缓存往返', () {
      expect(kMicroStorySystemPrompt, contains('对象语态'));
      expect(kMicroStorySystemPrompt, contains('禁提任何参考书名'));

      final slangPrompt = buildMicroStoryPrompt(
        targetWords: const [
          (word: 'mager', zh: '（口）懒得动'),
          (word: 'rencana', zh: '计划'),
        ],
        wordMeta: const {'mager': 'a.；口语词，请置于引号对话中'},
        referenceContext: '【语法规范 · 介词】di 分写',
        bipaLevel: 2,
      );
      expect(slangPrompt, contains('BIPA 2'));
      expect(slangPrompt, contains('60–100 词'));
      expect(slangPrompt, contains('引号内的朋友日常对话'));
      expect(slangPrompt, contains('【参考语法规范】'));

      // 命中校验（含词形变化与漏词检测）+ 剔除不含 ____ 的坏完形题
      final raw = jsonEncode({
        'title': 'Judul',
        'idText': 'Kemarin kami mengunjungi Bandung dan membuat rencana.',
        'zhText': '昨天我们拜访了万隆并制定了计划。',
        'grammarFocus': 'meN-…-i',
        'clozeBlanks': [
          {'sentence': 'Kami ____ Bandung.', 'answer': 'mengunjungi', 'hint': '拜访'},
          {'sentence': '这句话漏了空格占位符。', 'answer': 'rencana', 'hint': '计划'},
        ],
      });
      final parsed = parseMicroStoryJson(
        raw,
        const ['kunjung', 'rencana', 'berangkat'],
        targetBases: const {'kunjung': 'kunjung'},
      );
      expect(parsed, isNotNull);
      expect(parsed!.hitCount, 2);
      expect(parsed.missingWords, ['berangkat']);
      expect(parsed.highlightTokens, containsAll(['mengunjungi', 'rencana']));
      expect(parsed.clozeBlanks.length, 1);

      // 完形容错（标点、大小写、重音）
      expect(isClozeCorrect('  Mengunjungi. ', 'mengunjungi'), isTrue);
      expect(isClozeCorrect('santai', 'santai!'), isTrue);
      expect(isClozeCorrect('berbeda', 'berangkat'), isFalse);

      // 缓存 JSON 往返
      final restored =
          MicroStoryResult.fromJsonString(jsonEncode(parsed.toJson()));
      expect(restored, isNotNull);
      expect(restored!.title, parsed.title);
      expect(restored.hitCount, 2);
      expect(restored.missingWords, ['berangkat']);
      expect(restored.clozeBlanks.length, 1);

      // 离线示例自带高亮与 6/6 命中
      final demo = buildOfflineDemoMicroStory();
      expect(demo.hitCount, 6);
      expect(demo.missingWords, isEmpty);
      expect(demo.highlightTokens, containsAll(demo.targetWords));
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
