import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:katamemo/models.dart' show kEmptyBands;
import 'package:katamemo/theme/k_colors.dart';
import 'package:katamemo/widgets/topic_stats_view.dart';

void main() {
  List<TopicProgressItem> sampleTopics() => const [
        (
          topic: '餐饮食物',
          total: 42,
          started: 35,
          bands: (mastered: 12, familiar: 10, fair: 8, weak: 5, newSel: 7),
        ),
        (
          topic: '交通出行',
          total: 36,
          started: 30,
          bands: (mastered: 4, familiar: 4, fair: 10, weak: 12, newSel: 6),
        ),
        (
          topic: '工作职场',
          total: 29,
          started: 25,
          bands: (mastered: 10, familiar: 9, fair: 4, weak: 2, newSel: 4),
        ),
        (
          topic: '医疗就医',
          total: 24,
          started: 18,
          bands: (mastered: 3, familiar: 5, fair: 4, weak: 6, newSel: 6),
        ),
        (
          topic: '政法军事',
          total: 21,
          started: 14,
          bands: (mastered: 2, familiar: 2, fair: 5, weak: 5, newSel: 7),
        ),
        (
          topic: '学习教育',
          total: 18,
          started: 15,
          bands: (mastered: 6, familiar: 6, fair: 2, weak: 1, newSel: 3),
        ),
        (
          topic: '金融银行',
          total: 15,
          started: 10,
          bands: (mastered: 1, familiar: 2, fair: 3, weak: 4, newSel: 5),
        ),
        (
          topic: '口语与俚语（Bahasa Gaul）',
          total: 12,
          started: 9,
          bands: (mastered: 1, familiar: 1, fair: 3, weak: 4, newSel: 3),
        ),
        (
          topic: '自然万物',
          total: 9,
          started: 6,
          bands: (mastered: 2, familiar: 2, fair: 1, weak: 1, newSel: 3),
        ),
        (
          topic: '天气气候',
          total: 7,
          started: 5,
          bands: (mastered: 3, familiar: 2, fair: 0, weak: 0, newSel: 2),
        ),
      ];

  const overall = (mastered: 28, familiar: 25, fair: 22, weak: 18, newSel: 20);

  Widget wrap(Widget child, {Brightness brightness = Brightness.light}) =>
      MaterialApp(
        theme: ThemeData(
          brightness: brightness,
          extensions: [
            brightness == Brightness.dark ? KColors.dark : KColors.light,
          ],
          splashFactory: InkRipple.splashFactory,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: child,
          ),
        ),
      );

  testWidgets('空态显示主题地图引导，不报错', (tester) async {
    await tester.pumpWidget(
      wrap(
        const TopicStatsView(
          topics: [],
          overallBands: kEmptyBands,
          overallTotal: 0,
        ),
      ),
    );
    expect(find.text('主题地图'), findsOneWidget);
    expect(find.textContaining('还没有加入记忆的词'), findsOneWidget);
  });

  testWidgets('窄屏 320px / 常规 390px / 宽屏 412px 亮暗双模式零溢出', (tester) async {
    for (final width in [320.0, 390.0, 412.0]) {
      for (final b in [Brightness.light, Brightness.dark]) {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          wrap(
            TopicStatsView(
              topics: sampleTopics(),
              overallBands: overall,
              overallTotal: 113,
              onOpenTopic: (_) {},
            ),
            brightness: b,
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull,
            reason: 'width=$width brightness=$b 不得出现布局溢出或渲染异常');
        expect(find.text('主题地图'), findsOneWidget);
        expect(find.textContaining('一个词可以同时属于多个主题'), findsOneWidget);

        // 切到「主题占比」环形图也不得溢出
        await tester.tap(find.text('主题占比'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull,
            reason: 'width=$width brightness=$b 主题占比视图不得溢出');
      }
    }
  });

  testWidgets('交互：点选联动环形图 + 展开收起 + 跳转词库回调', (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    String? opened;
    await tester.pumpWidget(
      wrap(
        TopicStatsView(
          topics: sampleTopics(),
          overallBands: overall,
          overallTotal: 113,
          onOpenTopic: (item) => opened = item.topic,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 默认折叠前 8 个，第 9 个「自然万物」暂不可见
    expect(find.text('自然万物'), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('topic-expand-toggle')));
    await tester.tap(find.byKey(const ValueKey('topic-expand-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('自然万物'), findsOneWidget);
    expect(find.text('收起前 8 个'), findsOneWidget);

    // 点击主题行「医疗就医」→ 顶部出现清除胶囊与单独统计提示
    await tester.ensureVisible(find.text('医疗就医').first);
    await tester.tap(find.text('医疗就医').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('topic-clear-selection')), findsOneWidget);
    expect(find.textContaining('当前仅统计「医疗就医」'), findsOneWidget);

    // 点击清除胶囊 → 恢复全库
    await tester.ensureVisible(find.byKey(const ValueKey('topic-clear-selection')));
    await tester.tap(find.byKey(const ValueKey('topic-clear-selection')));
    await tester.pumpAndSettle();
    expect(find.textContaining('当前展示全库已加入记忆的词'), findsOneWidget);

    // 点击箭头跳转词库回调
    final chevrons = find.byIcon(Icons.chevron_right);
    expect(chevrons, findsWidgets);
    await tester.ensureVisible(chevrons.first);
    await tester.tap(chevrons.first);
    await tester.pumpAndSettle();
    expect(opened, isNotNull);
  });
}
