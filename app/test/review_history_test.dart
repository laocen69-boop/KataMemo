import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/theme/k_colors.dart';
import 'package:katamemo/widgets/review_history.dart';

typedef _Day = ({DateTime day, int dayNo, int rating});

Widget _wrap(Widget child) => MaterialApp(
      theme: ThemeData.light().copyWith(extensions: const [KColors.light]),
      home: Scaffold(body: child),
    );

void main() {
  final now = DateTime(2026, 12, 20, 10, 0);

  test('formatReviewHistoryLine handles empty list', () {
    expect(
      formatReviewHistoryLine(days: const [], logs: 0, now: now),
      isEmpty,
    );
  });

  test('formatReviewHistoryLine formats today, yesterday, and multi-day gaps', () {
    final todayDays = <_Day>[
      (day: DateTime(2026, 12, 20), dayNo: 1, rating: 2),
    ];
    expect(
      formatReviewHistoryLine(days: todayDays, logs: 1, now: now),
      '已学 1 次 · 上次 今天（记得）',
    );

    final yestDays = <_Day>[
      (day: DateTime(2026, 12, 19), dayNo: 1, rating: 0),
    ];
    expect(
      formatReviewHistoryLine(days: yestDays, logs: 2, now: now),
      '已学 2 次 · 上次 昨天（再记）',
    );

    final gapDays = <_Day>[
      (day: DateTime(2026, 12, 10), dayNo: 1, rating: 2),
      (day: DateTime(2026, 12, 17), dayNo: 8, rating: 3),
    ];
    expect(
      formatReviewHistoryLine(days: gapDays, logs: 5, now: now),
      '已学 5 次 · 上次 3 天前（轻松）',
    );
  });

  test('formatReviewHistoryLine uses latest rating from todayExtra when present', () {
    final days = <_Day>[
      (day: DateTime(2026, 12, 18), dayNo: 1, rating: 2),
      (day: DateTime(2026, 12, 20), dayNo: 3, rating: 1),
    ];
    expect(
      formatReviewHistoryLine(
        days: days,
        logs: 4,
        today: const [0, 2],
        now: now,
      ),
      '已学 4 次 · 上次 今天（记得）',
    );
  });

  test('formatReviewHistoryLine falls back to days.length and handles future date', () {
    final days = <_Day>[
      (day: DateTime(2026, 12, 25), dayNo: 1, rating: 1),
    ];
    expect(
      formatReviewHistoryLine(days: days, logs: 0, now: now),
      '已学 1 次 · 上次 12月25日（吃力）',
    );
  });

  testWidgets('ReviewHistory renders nothing when empty', (tester) async {
    await tester.pumpWidget(
      _wrap(const ReviewHistory(days: [], logs: 0)),
    );
    expect(find.byKey(const ValueKey('review-history-line')), findsNothing);
    expect(find.text('复习轨迹'), findsNothing);
  });

  testWidgets('ReviewHistory renders single subtle line with no interactive controls', (tester) async {
    final days = <_Day>[
      (day: DateTime(2026, 12, 10), dayNo: 1, rating: 0),
      (day: DateTime(2026, 12, 17), dayNo: 8, rating: 2),
    ];
    await tester.pumpWidget(
      _wrap(ReviewHistory(days: days, logs: 5, now: now)),
    );
    expect(find.text('已学 5 次 · 上次 3 天前（记得）'), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
    expect(find.byType(InkWell), findsNothing);
    expect(find.text('复习轨迹'), findsNothing);
  });
}
