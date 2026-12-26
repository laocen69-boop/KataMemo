import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/models.dart';
import 'package:katamemo/spell_suggest.dart';
import 'package:katamemo/theme/k_colors.dart';
import 'package:katamemo/typing_studio.dart';
import 'package:katamemo/widgets/review_heatmap.dart';

WordCard _card(String word, String zh) => WordCard.fromDb({
      'id': word.toLowerCase(),
      'word': word,
      'tier': 't1',
      'rank': 1,
      'frequency': 100,
      'word_class': 'n',
      'zh': zh,
      'enabled': 1,
      'favorite': 0,
      'senses': '[]',
      'examples': '[]',
    });

void main() {
  group('SymSpellIndex.confusables', () {
    final index = SymSpellIndex([
      'bisa',
      'biasa',
      'bila',
      'sisa',
      'bisu',
      'membaca',
      'baca',
      'waktu',
      'aku',
      'bisa-bisa',
    ]);

    test('仅返回编辑距离为 1 的单字词并支持排除同族词', () {
      final hits = index.confusables('bisa');
      expect(hits, containsAll(['biasa', 'bila', 'sisa', 'bisu']));
      expect(hits, isNot(contains('bisa')));
      expect(hits, isNot(contains('waktu')));

      final filtered = index.confusables(
        'bisa',
        exclude: (c) => c == 'biasa',
      );
      expect(filtered, isNot(contains('biasa')));
      expect(filtered, contains('bila'));
    });

    test('短词 (<4) 与含空格/连字符词返回空', () {
      expect(index.confusables('aku'), isEmpty);
      expect(index.confusables('bisa-bisa'), isEmpty);
      expect(index.confusables('bisa jadi'), isEmpty);
    });
  });

  group('ReviewHeatmapCard & buildHeatmapGrid', () {
    test('单日 1 词次即点亮 level 1，且 12 周共 12 列并按阈值分级', () {
      final today = DateTime(2026, 12, 13, 12); // Sunday (after 04:00 rollover)
      final daily = {
        '2026-12-13': (easy: 0, know: 1, fuzzy: 0, forget: 0), // 1 -> lv 1
        '2026-12-12': (easy: 5, know: 5, fuzzy: 0, forget: 0), // 10 -> lv 2
        '2026-12-11': (easy: 10, know: 15, fuzzy: 0, forget: 0), // 25 -> lv 3
        '2026-12-10': (easy: 20, know: 30, fuzzy: 0, forget: 0), // 50 -> lv 4
      };

      final grid = buildHeatmapGrid(daily, weeks: 12, today: today);
      expect(grid.columns.length, 12);
      expect(grid.activeDays, 4);
      expect(grid.totalReviews, 86);

      final lastCol = grid.columns.last;
      expect(lastCol[3]?.level, 4); // Thu 12-10
      expect(lastCol[4]?.level, 3); // Fri 12-11
      expect(lastCol[5]?.level, 2); // Sat 12-12
      expect(lastCol[6]?.level, 1); // Sun 12-13
    });

    testWidgets('ReviewHeatmapCard 渲染标题与活跃统计', (tester) async {
      final today = DateTime(2026, 12, 13, 12);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [KColors.light]),
          home: Scaffold(
            body: ReviewHeatmapCard(
              today: today,
              daily: const {
                '2026-12-13': (easy: 1, know: 2, fuzzy: 0, forget: 0),
              },
            ),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('stats.reviewHeatmap')), findsOneWidget);
      expect(find.text('近 12 周学习热力图'), findsOneWidget);
      expect(find.text('活跃 1 天 · 共 3 词次'), findsOneWidget);
    });
  });

  group('TypingSession 字母混淆追踪', () {
    test('记录 charMistakes / charConfusions 并按阈值筛选 topConfusions', () {
      final session = TypingSession([_card('sepeda', '自行车')]);
      // s-e-p-e-d-a
      expect(session.feedChar('s'), TypingKeyResult.correct);
      // expected 'e', typed 'i' x3
      expect(session.feedChar('i'), TypingKeyResult.wrong);
      expect(session.feedChar('i'), TypingKeyResult.wrong);
      expect(session.feedChar('i'), TypingKeyResult.wrong);
      expect(session.feedChar('e'), TypingKeyResult.correct);
      expect(session.feedChar('p'), TypingKeyResult.correct);
      // expected 'e', typed 'a' x1 (below minCount=2)
      expect(session.feedChar('a'), TypingKeyResult.wrong);

      expect(session.charMistakes['e'], 4);
      expect(session.charConfusions['e->i'], 3);
      expect(session.charConfusions['e->a'], 1);

      final top = session.topConfusions(minCount: 2);
      expect(top.length, 1);
      expect(top.first.expected, 'e');
      expect(top.first.typed, 'i');
      expect(top.first.count, 3);

      final missed = session.topMissedChars(minCount: 2);
      expect(missed.length, 1);
      expect(missed.first.char, 'e');
      expect(missed.first.count, 4);
    });
  });
}
