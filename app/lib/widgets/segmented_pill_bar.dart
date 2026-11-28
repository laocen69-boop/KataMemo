library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';

class SegmentedPillBar extends StatelessWidget {
  final int activeIndex;
  final List<String> labels;
  final ValueChanged<int> onChanged;
  final List<int?>? badges;
  final List<Key?>? itemKeys;
  final EdgeInsetsGeometry padding;
  final double fontSize;
  final double verticalPadding;

  const SegmentedPillBar({
    super.key,
    required this.activeIndex,
    required this.labels,
    required this.onChanged,
    this.badges,
    this.itemKeys,
    this.padding = const EdgeInsets.fromLTRB(14, 2, 14, 8),
    this.fontSize = 13,
    this.verticalPadding = 7,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Padding(
      padding: padding,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: context.k.nFaint2.withValues(alpha: 0.11),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: GestureDetector(
                  key: itemKeys != null && i < itemKeys!.length
                      ? itemKeys![i]
                      : null,
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOut,
                    padding: EdgeInsets.symmetric(vertical: verticalPadding),
                    decoration: BoxDecoration(
                      color: i == activeIndex
                          ? context.k.surface
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: i == activeIndex && isLight
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.05),
                                blurRadius: 6,
                                offset: const Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            labels[i],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: fontSize,
                              fontWeight: i == activeIndex
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: i == activeIndex
                                  ? context.k.deep
                                  : context.k.nT2,
                            ),
                          ),
                        ),
                        if (badges != null &&
                            i < badges!.length &&
                            badges![i] != null) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 0.5),
                            decoration: BoxDecoration(
                              color: context.k.catTint,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${badges![i]}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: context.k.catDeep,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class SegmentedTabPillBar extends StatelessWidget {
  final TabController controller;
  final List<String> labels;
  final List<int?>? badges;
  final List<Key?>? itemKeys;
  final EdgeInsetsGeometry padding;
  final double fontSize;
  final double verticalPadding;

  const SegmentedTabPillBar({
    super.key,
    required this.controller,
    required this.labels,
    this.badges,
    this.itemKeys,
    this.padding = const EdgeInsets.fromLTRB(14, 2, 14, 8),
    this.fontSize = 13,
    this.verticalPadding = 7,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => SegmentedPillBar(
        activeIndex: controller.index,
        labels: labels,
        onChanged: controller.animateTo,
        badges: badges,
        itemKeys: itemKeys,
        padding: padding,
        fontSize: fontSize,
        verticalPadding: verticalPadding,
      ),
    );
  }
}
