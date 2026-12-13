import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/learner_memory.dart';

void main() {
  group('LearnerMemory', () {
    test('recordFact 去重累计次数、限制例证上限与总条数上限', () {
      var mem = const LearnerMemory();
      for (var i = 0; i < 4; i++) {
        mem = mem.recordFact(
          id: 'eyd_tidak_baku',
          category: 'eyd',
          summary: '非标准拼写',
          example: 'ex-$i',
          nowMs: 1000 + i,
        );
      }
      expect(mem.facts.length, 1);
      expect(mem.facts.first.count, 4);
      expect(mem.facts.first.examples, ['ex-1', 'ex-2', 'ex-3']);

      for (var i = 0; i < 25; i++) {
        mem = mem.recordFact(
          id: 'fact_$i',
          category: 'grammar',
          summary: '语法点 $i',
          nowMs: 2000 + i,
        );
      }
      expect(mem.facts.length, LearnerMemory.maxFacts);
      expect(mem.facts.first.id, 'eyd_tidak_baku');
    });

    test('recordFromIssues 自动归类 EYD / 否定 / 介词 / 语域', () {
      var mem = const LearnerMemory();
      mem = mem.recordFromIssues(
        [
          '非标准词 tidak baku: aktifitas → aktivitas',
          '否定极性偏差',
          '介词 di 与被动前缀 di- 混淆',
          '正式书面语下混入口语词',
        ],
        source: 'writing',
        nowMs: 5000,
      );
      final ids = {for (final f in mem.facts) f.id};
      expect(ids, containsAll(['eyd_tidak_baku', 'negation_polarity', 'di_preposition', 'colloquial_register']));
      final block = mem.toPromptBlock();
      expect(block, contains('[规范/×1]'));
      expect(block, contains('[否定/×1]'));
    });

    test('JSON 序列化往返、单条删除与清空', () {
      var mem = const LearnerMemory().recordFact(
        id: 'negation_polarity',
        category: 'negation',
        summary: '否定词漏译',
        example: 'tidak',
        nowMs: 999,
      );
      final restored = LearnerMemory.fromJsonString(mem.toJsonString());
      expect(restored.facts.length, 1);
      expect(restored.facts.first.id, 'negation_polarity');
      expect(restored.facts.first.examples, ['tidak']);

      expect(restored.removeFact('negation_polarity').isEmpty, isTrue);
      expect(restored.clear().isEmpty, isTrue);
    });
  });
}
