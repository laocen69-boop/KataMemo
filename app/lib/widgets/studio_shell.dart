library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';

/// Reads keyboard visibility reliably even inside Scaffold.body (where Scaffold
/// consumes MediaQuery.viewInsets.bottom). Works on real devices via View insets
/// and in widget tests when wrapped in [StudioKeyboardScope].
class StudioKeyboardScope extends InheritedWidget {
  final bool keyboardOpen;

  const StudioKeyboardScope({
    super.key,
    required this.keyboardOpen,
    required super.child,
  });

  static bool of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<StudioKeyboardScope>();
    if (scope != null) return scope.keyboardOpen;
    if (MediaQuery.viewInsetsOf(context).bottom > 80) return true;
    final view = View.maybeOf(context);
    if (view != null && view.devicePixelRatio > 0) {
      return (view.viewInsets.bottom / view.devicePixelRatio) > 80;
    }
    return false;
  }

  @override
  bool updateShouldNotify(StudioKeyboardScope oldWidget) =>
      keyboardOpen != oldWidget.keyboardOpen;
}

/// 克制的「测试」轻角标，用于实战工坊卡片角落与子页面标题旁，
/// 客观提示功能仍在持续打磨，不抢主体视觉焦点。
class StudioBetaTag extends StatelessWidget {
  final String label;
  final bool compact;

  const StudioBetaTag({
    super.key,
    this.label = '测试',
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 6,
        vertical: compact ? 1 : 1.5,
      ),
      decoration: BoxDecoration(
        color: k.alt.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: k.line.withValues(alpha: 0.85),
          width: 0.6,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: compact ? 9.5 : 10,
          fontWeight: FontWeight.w600,
          height: 1.15,
          color: k.t3,
        ),
      ),
    );
  }
}

/// 实战工坊 AppBar 标题：标题文本 + 角落克制的「测试」轻角标。
class StudioAppBarTitle extends StatelessWidget {
  final String title;

  const StudioAppBarTitle(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: 6),
        const StudioBetaTag(compact: true),
      ],
    );
  }
}

/// Unified mastery progress pill for studio AppBar.actions.
class StudioMasteryBadge extends StatelessWidget {
  final int done;
  final int total;
  final Key? badgeKey;

  const StudioMasteryBadge({
    super.key,
    required this.done,
    required this.total,
    this.badgeKey,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Container(
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: k.tint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '已掌握 $done/$total',
        key: badgeKey,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: k.deep,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Unified single-row 44dp filter + prev/jump/next navigation bar.
/// Replaces stacked horizontal filter chip strips and undersized 21-28px controls.
class StudioFilterBar extends StatelessWidget {
  final String filterLabel;
  final bool isFiltered;
  final VoidCallback onOpenFilter;
  final Key? filterKey;

  final int? currentIndex;
  final int? totalCount;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback? onJump;
  final Key? prevKey;
  final Key? jumpKey;
  final Key? nextKey;
  final bool collapseOnKeyboard;

  const StudioFilterBar({
    super.key,
    required this.filterLabel,
    required this.onOpenFilter,
    this.isFiltered = false,
    this.filterKey,
    this.currentIndex,
    this.totalCount,
    this.onPrev,
    this.onNext,
    this.onJump,
    this.prevKey,
    this.jumpKey,
    this.nextKey,
    this.collapseOnKeyboard = true,
  });

  @override
  Widget build(BuildContext context) {
    if (collapseOnKeyboard && StudioKeyboardScope.of(context)) {
      return const SizedBox.shrink();
    }
    final k = context.k;
    final hasNav = currentIndex != null && totalCount != null && totalCount! > 0;
    final idx = currentIndex ?? 0;
    final total = totalCount ?? 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 10, 2),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                key: filterKey,
                onTap: onOpenFilter,
                borderRadius: BorderRadius.circular(999),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Center(
                    widthFactor: 1.0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: isFiltered ? k.tint : k.surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: isFiltered ? k.brand : k.line,
                          width: isFiltered ? 1.0 : 0.75,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.tune_rounded,
                            size: 14,
                            color: isFiltered ? k.deep : k.t2,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              filterLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: isFiltered
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: isFiltered ? k.deep : k.text,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 16,
                            color: isFiltered ? k.deep : k.t3,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (hasNav) ...[
            const SizedBox(width: 4),
            SizedBox(
              width: 44,
              height: 44,
              child: IconButton(
                key: prevKey,
                padding: EdgeInsets.zero,
                iconSize: 20,
                tooltip: '上一题',
                onPressed: idx > 0 ? onPrev : null,
                icon: const Icon(Icons.chevron_left),
              ),
            ),
            InkWell(
              key: jumpKey,
              onTap: onJump,
              borderRadius: BorderRadius.circular(999),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                child: Center(
                  widthFactor: 1.0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: k.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: k.line.withValues(alpha: 0.85),
                        width: 0.7,
                      ),
                    ),
                    child: Text(
                      '${idx + 1}/$total',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: k.t2,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 44,
              height: 44,
              child: IconButton(
                key: nextKey,
                padding: EdgeInsets.zero,
                iconSize: 20,
                tooltip: '下一题',
                onPressed: idx + 1 < total ? onNext : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Standard studio surface card (radius 16, 0.7px hairline border).
class StudioCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;

  const StudioCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.color,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: borderColor ?? k.line.withValues(alpha: 0.75),
          width: 0.7,
        ),
      ),
      child: child,
    );
  }
}

/// Compact visual pill guaranteed to have a >= 44dp vertical touch target.
class StudioTapPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool active;
  final VoidCallback? onTap;
  final Key? tapKey;

  const StudioTapPill({
    super.key,
    required this.label,
    this.icon,
    this.active = false,
    this.onTap,
    this.tapKey,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return InkWell(
      key: tapKey,
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Center(
          widthFactor: 1.0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: active ? k.tint : k.bg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: active ? k.brand : k.border,
                width: active ? 1.0 : 0.7,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 14,
                    color: active ? k.deep : k.t2,
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    color: active ? k.deep : k.t2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Sticky bottom thumb-zone action bar for Scaffold.bottomNavigationBar.
class StudioBottomActionBar extends StatelessWidget {
  final Widget? leading;
  final Widget? secondary;
  final Widget primary;
  final int secondaryFlex;
  final int primaryFlex;

  const StudioBottomActionBar({
    super.key,
    this.leading,
    this.secondary,
    required this.primary,
    this.secondaryFlex = 1,
    this.primaryFlex = 1,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Container(
      decoration: BoxDecoration(
        color: k.surface,
        border: Border(
          top: BorderSide(color: k.line.withValues(alpha: 0.85), width: 0.7),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          child: Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: 8),
              ],
              if (secondary != null) ...[
                Expanded(
                  flex: secondaryFlex,
                  child: SizedBox(height: 46, child: secondary),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                flex: primaryFlex,
                child: SizedBox(height: 46, child: primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Unified styled EYD V diagnostic card used across studios.
class StudioEydNotice extends StatelessWidget {
  final String title;
  final List<({String rule, String matched, String suggestion, String explanation})>
      issues;
  final Key? listKey;

  const StudioEydNotice({
    super.key,
    this.title = 'EYD V 规范提醒',
    required this.issues,
    this.listKey,
  });

  @override
  Widget build(BuildContext context) {
    if (issues.isEmpty) return const SizedBox.shrink();
    final k = context.k;
    return Container(
      key: listKey,
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: k.gWarnBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: k.gWarn.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 15, color: k.gWarn),
              const SizedBox(width: 5),
              Text(
                '$title（${issues.length}）',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: k.gWarn,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final iss in issues)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• [${iss.rule}] 「${iss.matched}」→ ${iss.suggestion}（${iss.explanation}）',
                style: TextStyle(fontSize: 12, height: 1.4, color: k.text),
              ),
            ),
        ],
      ),
    );
  }
}

bool _studioSheetOpen = false;

/// Unified modal bottom sheet with drag handle, header, and scrollable body.
Future<T?> showStudioBottomSheet<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  required WidgetBuilder builder,
}) async {
  if (_studioSheetOpen) return null;
  _studioSheetOpen = true;
  try {
    final k = context.k;
    return await showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: k.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
      final maxH = MediaQuery.sizeOf(ctx).height * 0.78;
      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(top: 10, bottom: 8),
                  decoration: BoxDecoration(
                    color: k.line,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: k.text,
                            ),
                          ),
                          if (subtitle != null && subtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: TextStyle(fontSize: 12, color: k.t3),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: k.line),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                  child: builder(ctx),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
  } finally {
    _studioSheetOpen = false;
  }
}
