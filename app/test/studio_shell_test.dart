import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/theme/k_colors.dart';
import 'package:katamemo/widgets/studio_shell.dart';

void main() {
  testWidgets('StudioFilterBar enforces >=44dp touch targets and collapses on keyboard',
      (tester) async {
    var filterTapped = false;
    var prevTapped = false;
    var nextTapped = false;
    var jumpTapped = false;

    Widget buildApp({double keyboardHeight = 0}) => MaterialApp(
          theme: ThemeData(extensions: const [KColors.light]),
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(390, 844),
              viewInsets: EdgeInsets.only(bottom: keyboardHeight),
            ),
            child: StudioKeyboardScope(
              keyboardOpen: keyboardHeight > 80,
              child: Scaffold(
              body: Column(
                children: [
                  StudioFilterBar(
                    filterKey: const ValueKey('sf-filter'),
                    prevKey: const ValueKey('sf-prev'),
                    jumpKey: const ValueKey('sf-jump'),
                    nextKey: const ValueKey('sf-next'),
                    filterLabel: 'BIPA 1 · 全部',
                    isFiltered: true,
                    currentIndex: 1,
                    totalCount: 10,
                    onOpenFilter: () => filterTapped = true,
                    onPrev: () => prevTapped = true,
                    onNext: () => nextTapped = true,
                    onJump: () => jumpTapped = true,
                  ),
                  StudioTapPill(
                    tapKey: const ValueKey('sf-pill'),
                    label: '要点与提纲',
                    onTap: () {},
                  ),
                ],
              ),
              bottomNavigationBar: StudioBottomActionBar(
                secondary: OutlinedButton(
                  onPressed: () {},
                  child: const Text('加入错题'),
                ),
                primary: FilledButton(
                  onPressed: () {},
                  child: const Text('已掌握 · 下一题'),
                ),
              ),
            ),
            ),
          ),
        );

    await tester.pumpWidget(buildApp());

    for (final key in const [
      ValueKey('sf-filter'),
      ValueKey('sf-prev'),
      ValueKey('sf-jump'),
      ValueKey('sf-next'),
      ValueKey('sf-pill'),
    ]) {
      final sz = tester.getSize(find.byKey(key));
      expect(sz.height, greaterThanOrEqualTo(44.0), reason: '$key height < 44');
    }

    await tester.tap(find.byKey(const ValueKey('sf-filter')));
    await tester.tap(find.byKey(const ValueKey('sf-prev')));
    await tester.tap(find.byKey(const ValueKey('sf-jump')));
    await tester.tap(find.byKey(const ValueKey('sf-next')));
    expect(filterTapped && prevTapped && jumpTapped && nextTapped, isTrue);
    expect(find.text('已掌握 · 下一题'), findsOneWidget);

    // When soft keyboard opens (>80px), StudioFilterBar collapses cleanly
    await tester.pumpWidget(buildApp(keyboardHeight: 300));
    expect(find.byKey(const ValueKey('sf-filter')), findsNothing);
    // Bottom thumb action bar stays visible above keyboard
    expect(find.text('已掌握 · 下一题'), findsOneWidget);
  });
}
