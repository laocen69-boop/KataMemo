import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/widgets/tappable_text.dart';

void main() {
  group('groupTappableSegments', () {
    test('attaches trailing sentence punctuation to preceding word', () {
      final groups = groupTappableSegments(
        'Aku tidak tahu harus berkata apa kepadamu.',
      );
      final last = groups.last;
      expect(last.map((e) => e.text).toList(), ['kepadamu', '.']);
      expect(last.map((e) => e.isWord).toList(), [true, false]);
    });

    test('splits comma from following space and keeps opening/closing quotes with word', () {
      final groups = groupTappableSegments(
        'Dia berkata, "Halo!" kepada saya.',
      );
      final joined = groups
          .map((g) => g.map((e) => e.text).join())
          .toList();
      expect(joined, [
        'Dia',
        ' ',
        'berkata,',
        ' ',
        '"Halo!"',
        ' ',
        'kepada',
        ' ',
        'saya.',
      ]);
    });

    test('does not glue long Chinese explanations to preceding Indonesian word', () {
      final groups = groupTappableSegments(
        'kata kerja（动词说明很长一段中文）',
      );
      final joined = groups
          .map((g) => g.map((e) => e.text).join())
          .toList();
      expect(joined, ['kata', ' ', 'kerja', '（动词说明很长一段中文）']);
    });
  });

  testWidgets('TappableIdText never wraps trailing period onto an orphan line',
      (tester) async {
    const sentence = 'Aku tidak tahu harus berkata apa kepadamu.';
    for (final width in [240.0, 260.0, 280.0, 290.0, 300.0, 310.0, 320.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: width,
              child: const TappableIdText(
                text: sentence,
                style: TextStyle(fontSize: 15, height: 1.4),
              ),
            ),
          ),
        ),
      );

      final wordFinder = find.text('kepadamu');
      final dotFinder = find.text('.');
      expect(wordFinder, findsOneWidget);
      expect(dotFinder, findsOneWidget);

      final wordBox = tester.getRect(wordFinder);
      final dotBox = tester.getRect(dotFinder);
      expect(
        (wordBox.top - dotBox.top).abs(),
        lessThan(2.0),
        reason: 'width=$width: period must stay on the same line as kepadamu',
      );
      expect(dotBox.left, greaterThanOrEqualTo(wordBox.right - 1.0));
    }
  });
}
