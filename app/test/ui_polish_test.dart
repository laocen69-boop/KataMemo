import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/main.dart' show KataMemoApp;
import 'package:katamemo/theme/k_colors.dart';
import 'package:katamemo/widgets/k_polish.dart';

void main() {
  testWidgets('KPressable triggers onTap and respects disableAnimations',
      (tester) async {
    var taps = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: const [KColors.light]),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: Center(
              child: KPressable(
                haptic: true,
                onTap: () => taps++,
                child: const Text('按压测试'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('按压测试'));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('KSkeletonPage settles cleanly under pumpAndSettle',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: const [KColors.light]),
        home: const Scaffold(
          body: KSkeletonPage(),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.byType(KSkeletonBox), findsNWidgets(4));
  });

  test('KataMemoApp.buildTheme configures floating SnackBar, BottomSheet, Dialog',
      () {
    for (final dark in [false, true]) {
      final theme = KataMemoApp.buildTheme(dark);

      expect(theme.snackBarTheme.behavior, SnackBarBehavior.floating);
      final snackShape = theme.snackBarTheme.shape as RoundedRectangleBorder;
      expect(snackShape.borderRadius, BorderRadius.circular(12));

      final sheetShape =
          theme.bottomSheetTheme.shape as RoundedRectangleBorder;
      expect(
        sheetShape.borderRadius,
        const BorderRadius.vertical(top: Radius.circular(20)),
      );

      final dialogShape = theme.dialogTheme.shape as RoundedRectangleBorder;
      expect(dialogShape.borderRadius, BorderRadius.circular(18));
    }
  });
}
