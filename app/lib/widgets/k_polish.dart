import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import '../theme/k_colors.dart';

class KPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final bool haptic;

  const KPressable({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.97,
    this.haptic = false,
  });

  @override
  State<KPressable> createState() => _KPressableState();
}

class _KPressableState extends State<KPressable> {
  bool _pressed = false;

  void _setPressed(bool v) {
    if (_pressed == v) return;
    setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final effectiveScale =
        (enabled && _pressed && !disableAnim) ? widget.scale : 1.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _setPressed(true) : null,
      onTapUp: enabled ? (_) => _setPressed(false) : null,
      onTapCancel: enabled ? () => _setPressed(false) : null,
      onTap: enabled
          ? () {
              if (widget.haptic) {
                unawaited(HapticFeedback.selectionClick());
              }
              widget.onTap?.call();
            }
          : null,
      child: AnimatedScale(
        scale: effectiveScale,
        duration: disableAnim ? Duration.zero : const Duration(milliseconds: 90),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

class KSkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;

  const KSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 12,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: k.line.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class KSkeletonPage extends StatelessWidget {
  const KSkeletonPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      physics: const NeverScrollableScrollPhysics(),
      children: const [
        KSkeletonBox(height: 88, radius: 16),
        SizedBox(height: 14),
        KSkeletonBox(width: 110, height: 14, radius: 7),
        SizedBox(height: 10),
        KSkeletonBox(height: 132, radius: 16),
        SizedBox(height: 14),
        KSkeletonBox(height: 104, radius: 16),
      ],
    );
  }
}
