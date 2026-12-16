import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/backup_pack.dart';
import 'package:katamemo/skill_overview.dart';
import 'package:katamemo/theme/k_colors.dart';
import 'package:katamemo/widgets/skill_overview_card.dart';

void main() {
  group('SkillOverview.fromRaw', () {
    test('聚合听说读写译进度、到期复习数并按 due > wrong 推荐', () {
      const now = 1700000000000;
      final listeningRaw = jsonEncode({
        'done': ['ls-b1-01', 'ls-b1-02'],
        'wrong': ['ls-b1-03'],
        'nextReviewMs': {'ls-b1-01': now - 1000, 'ls-b1-02': now + 99999},
      });
      final speakingRaw = jsonEncode({
        'done': ['sp-b1-01'],
        'wrong': ['sp-b1-02', 'sp-b1-03'],
        'nextReviewMs': {
          'sp-b1-01': now - 500,
          'sp-b1-02': now - 100,
        },
      });
      final readerRaw = jsonEncode([
        {'title': 'A'},
        {'title': 'B'},
        {'title': 'C'},
      ]);

      final ov = SkillOverview.fromRaw(
        listeningRaw: listeningRaw,
        speakingRaw: speakingRaw,
        readerHistoryRaw: readerRaw,
        nowMs: now,
      );

      expect(ov.of(SkillKind.listening).mastered, 2);
      expect(ov.of(SkillKind.listening).due, 1);
      expect(ov.of(SkillKind.speaking).due, 2);
      expect(ov.of(SkillKind.speaking).wrong, 2);
      expect(ov.readerArticlesRead, 3);
      expect(ov.totalDue, 3);
      expect(ov.totalWrong, 3);
      expect(ov.recommended?.kind, SkillKind.speaking);
    });

    test('kPackSettingKeys 包含 reader_history_v1 与 writing_drafts_v1', () {
      expect(kPackSettingKeys, contains('reader_history_v1'));
      expect(kPackSettingKeys, contains('writing_drafts_v1'));
    });
  });

  group('SkillOverviewCard', () {
    testWidgets('渲染五维进度并支持点击跳转回调', (tester) async {
      SkillKind? tapped;
      final ov = SkillOverview.fromRaw(
        listeningRaw: jsonEncode({
          'done': ['ls-b1-01'],
          'wrong': [],
          'nextReviewMs': {'ls-b1-01': 100},
        }),
        nowMs: 1000,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [KColors.light]),
          home: Scaffold(
            body: SkillOverviewCard(
              overview: ov,
              onTapSkill: (k) => tapped = k,
            ),
          ),
        ),
      );

      expect(find.text('听说读写译 · 能力全景'), findsOneWidget);
      expect(find.text('听力'), findsOneWidget);
      expect(find.text('口语'), findsOneWidget);
      expect(find.text('阅读'), findsOneWidget);
      expect(find.text('写作'), findsOneWidget);
      expect(find.text('翻译'), findsOneWidget);
      expect(find.text('待复习 1 题'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('stats.skill.listening')));
      expect(tapped, SkillKind.listening);
    });
  });
}
