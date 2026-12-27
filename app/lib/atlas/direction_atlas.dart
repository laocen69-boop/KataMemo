library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 方向与空间方位图解（绑定 `topc_方向方位`）。
///
/// 纯几何矢量绘制（零图片体积、亮暗双模式自适应、任意缩放无锯齿）：
/// - 视角 1「八方位罗盘」：标准印尼语罗盘 *Mata Angin*（`U/T/S/B` 与四斜方位 + `tengah`）；
/// - 视角 2「空间位置箱」：等轴 3D 参照立方体，直观区分 `atas/bawah/depan/belakang/kiri/kanan/dalam/luar/samping`。
final SceneAtlas kDirectionAtlas = SceneAtlas(
  id: 'id_direction_compass',
  bookId: 'topc_方向方位',
  title: '方向与空间方位',
  subtitle: '八方位罗盘 · 立体空间参照箱',
  sourceNote: '纯矢量几何示意图（按印尼语标准方位体系 Mata Angin 与 EYD V 空间介词绘制）',
  views: [
    AtlasViewSpec(
      id: 'compass',
      label: '八方位罗盘',
      aspectRatio: 1.18,
      painterBuilder: (ctx) => _CompassRosePainter(
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: const [
        AtlasPin(
          id: 'c_utara',
          x: 0.50,
          y: 0.11,
          wordId: 'utara',
          shortLabel: '北（U = Utara）',
          kind: AtlasPinKind.label,
          displayName: 'Utara',
          badgeLabel: '主方位',
        ),
        AtlasPin(
          id: 'c_timur',
          x: 0.86,
          y: 0.50,
          wordId: 'timur',
          shortLabel: '东（T = Timur）',
          kind: AtlasPinKind.label,
          displayName: 'Timur',
          badgeLabel: '主方位',
        ),
        AtlasPin(
          id: 'c_selatan',
          x: 0.50,
          y: 0.89,
          wordId: 'selatan',
          shortLabel: '南（S = Selatan）',
          kind: AtlasPinKind.label,
          displayName: 'Selatan',
          badgeLabel: '主方位',
        ),
        AtlasPin(
          id: 'c_barat',
          x: 0.14,
          y: 0.50,
          wordId: 'barat',
          shortLabel: '西（B = Barat）',
          kind: AtlasPinKind.label,
          displayName: 'Barat',
          badgeLabel: '主方位',
        ),
        AtlasPin(
          id: 'c_tl',
          x: 0.77,
          y: 0.24,
          wordId: 'timur laut',
          shortLabel: '东北（TL = Timur Laut）',
          kind: AtlasPinKind.label,
          displayName: 'Timur Laut',
          badgeLabel: '副方位',
          isMinor: true,
        ),
        AtlasPin(
          id: 'c_tenggara',
          x: 0.76,
          y: 0.76,
          wordId: 'tenggara',
          shortLabel: '东南（TG = Tenggara）',
          kind: AtlasPinKind.label,
          displayName: 'Tenggara',
          badgeLabel: '副方位',
          isMinor: true,
        ),
        AtlasPin(
          id: 'c_bd',
          x: 0.23,
          y: 0.76,
          wordId: 'barat daya',
          shortLabel: '西南（BD = Barat Daya）',
          kind: AtlasPinKind.label,
          displayName: 'Barat Daya',
          badgeLabel: '副方位',
          isMinor: true,
        ),
        AtlasPin(
          id: 'c_bl',
          x: 0.23,
          y: 0.24,
          wordId: 'barat laut',
          shortLabel: '西北（BL = Barat Laut）',
          kind: AtlasPinKind.label,
          displayName: 'Barat Laut',
          badgeLabel: '副方位',
          isMinor: true,
        ),
        AtlasPin(
          id: 'c_tengah',
          x: 0.50,
          y: 0.50,
          wordId: 'tengah',
          shortLabel: '中间；中心（di tengah）',
          kind: AtlasPinKind.label,
          displayName: 'Tengah',
          badgeLabel: '中心',
        ),
      ],
    ),
    AtlasViewSpec(
      id: 'spatial',
      label: '空间位置箱',
      aspectRatio: 1.32,
      painterBuilder: (ctx) => _SpatialCubePainter(
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: const [
        AtlasPin(
          id: 's_atas',
          x: 0.50,
          y: 0.13,
          wordId: 'atas',
          shortLabel: '上方（di atas 在……上面）',
          kind: AtlasPinKind.label,
          displayName: 'Atas',
          badgeLabel: '核心方位',
        ),
        AtlasPin(
          id: 's_bawah',
          x: 0.50,
          y: 0.89,
          wordId: 'bawah',
          shortLabel: '下方（di bawah 在……下面）',
          kind: AtlasPinKind.label,
          displayName: 'Bawah',
          badgeLabel: '核心方位',
        ),
        AtlasPin(
          id: 's_kiri',
          x: 0.15,
          y: 0.52,
          wordId: 'kiri',
          shortLabel: '左侧（di kiri 在左边）',
          kind: AtlasPinKind.label,
          displayName: 'Kiri',
          badgeLabel: '核心方位',
        ),
        AtlasPin(
          id: 's_kanan',
          x: 0.85,
          y: 0.52,
          wordId: 'kanan',
          shortLabel: '右侧（di kanan 在右边）',
          kind: AtlasPinKind.label,
          displayName: 'Kanan',
          badgeLabel: '核心方位',
        ),
        AtlasPin(
          id: 's_belakang',
          x: 0.74,
          y: 0.22,
          wordId: 'belakang',
          shortLabel: '后方（di belakang 在……后面）',
          kind: AtlasPinKind.label,
          displayName: 'Belakang',
          badgeLabel: '核心方位',
        ),
        AtlasPin(
          id: 's_depan',
          x: 0.25,
          y: 0.80,
          wordId: 'depan',
          shortLabel: '前方（di depan 在……前面）',
          kind: AtlasPinKind.label,
          displayName: 'Depan',
          badgeLabel: '核心方位',
        ),
        AtlasPin(
          id: 's_dalam',
          x: 0.50,
          y: 0.52,
          wordId: 'dalam',
          shortLabel: '内部（di dalam 在……里面）',
          kind: AtlasPinKind.label,
          displayName: 'Dalam',
          badgeLabel: '内外位置',
          isMinor: true,
        ),
        AtlasPin(
          id: 's_luar',
          x: 0.25,
          y: 0.22,
          wordId: 'luar',
          shortLabel: '外部（di luar 在……外面）',
          kind: AtlasPinKind.label,
          displayName: 'Luar',
          badgeLabel: '内外位置',
          isMinor: true,
        ),
        AtlasPin(
          id: 's_samping',
          x: 0.76,
          y: 0.80,
          wordId: 'samping',
          shortLabel: '旁边（di samping 在……旁）',
          kind: AtlasPinKind.label,
          displayName: 'Samping',
          badgeLabel: '旁侧关系',
          isMinor: true,
        ),
      ],
    ),
  ],
);

class _CompassRosePainter extends CustomPainter {
  const _CompassRosePainter({
    required this.k,
    required this.isLight,
  });

  final KColors k;
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()
      ..color = isLight ? const Color(0xFFF3F8F9) : const Color(0xFF142026);
    canvas.drawRect(Offset.zero & size, bg);

    final cx = size.width * 0.50;
    final cy = size.height * 0.50;
    final center = Offset(cx, cy);
    final baseR = math.min(size.width, size.height) * 0.34;

    final ringColor = isLight
        ? k.brand.withValues(alpha: 0.22)
        : k.brand.withValues(alpha: 0.30);
    canvas.drawCircle(
      center,
      baseR * 0.92,
      Paint()
        ..color = isLight
            ? k.tint.withValues(alpha: 0.35)
            : k.brand.withValues(alpha: 0.08),
    );
    canvas.drawCircle(
      center,
      baseR * 0.92,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = ringColor,
    );
    canvas.drawCircle(
      center,
      baseR * 0.62,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75
        ..color = ringColor.withValues(alpha: 0.7),
    );

    // 16 条细刻度线
    final tickPaint = Paint()
      ..color = isLight
          ? k.nFaint2.withValues(alpha: 0.45)
          : k.nFaint2.withValues(alpha: 0.55)
      ..strokeWidth = 0.8;
    for (var i = 0; i < 16; i++) {
      final a = i * math.pi / 8;
      final isMajor = i % 2 == 0;
      final rIn = baseR * (isMajor ? 0.83 : 0.88);
      final rOut = baseR * 0.92;
      canvas.drawLine(
        Offset(cx + math.sin(a) * rIn, cy - math.cos(a) * rIn),
        Offset(cx + math.sin(a) * rOut, cy - math.cos(a) * rOut),
        tickPaint,
      );
    }

    // 四斜方位次星芒（东北/东南/西南/西北）
    final secLight = isLight
        ? k.nFaint2.withValues(alpha: 0.30)
        : k.nFaint2.withValues(alpha: 0.40);
    final secDark = isLight
        ? k.nFaint2.withValues(alpha: 0.58)
        : k.nFaint2.withValues(alpha: 0.68);
    for (var i = 0; i < 4; i++) {
      final angle = (math.pi / 4) + i * (math.pi / 2);
      _drawFacetedNeedle(
        canvas,
        center: center,
        angle: angle,
        tipLen: baseR * 0.68,
        shoulderLen: baseR * 0.16,
        leftColor: secLight,
        rightColor: secDark,
      );
    }

    // 四主方位主星芒（北针微红提示，其余品牌绿深浅两面）
    final northLight = isLight ? const Color(0xFFE06458) : const Color(0xFFEB7B70);
    final northDark = isLight ? const Color(0xFFB93A2E) : const Color(0xFFC24A3E);
    final mainLight = isLight ? k.brand.withValues(alpha: 0.72) : k.brand.withValues(alpha: 0.65);
    final mainDark = isLight ? k.deep.withValues(alpha: 0.92) : k.brand.withValues(alpha: 0.95);

    for (var i = 0; i < 4; i++) {
      final angle = i * (math.pi / 2);
      final isNorth = i == 0;
      _drawFacetedNeedle(
        canvas,
        center: center,
        angle: angle,
        tipLen: baseR * 0.96,
        shoulderLen: baseR * 0.22,
        leftColor: isNorth ? northLight : mainLight,
        rightColor: isNorth ? northDark : mainDark,
      );
    }

    // 中心环底托（衬托 `中` 胶囊）
    canvas.drawCircle(
      center,
      baseR * 0.16,
      Paint()..color = k.surface,
    );
  }

  void _drawFacetedNeedle(
    Canvas canvas, {
    required Offset center,
    required double angle,
    required double tipLen,
    required double shoulderLen,
    required Color leftColor,
    required Color rightColor,
  }) {
    final dx = math.sin(angle);
    final dy = -math.cos(angle);
    final lx = -math.cos(angle);
    final ly = -math.sin(angle);

    final tip = Offset(center.dx + dx * tipLen, center.dy + dy * tipLen);
    final leftShoulder = Offset(
      center.dx + lx * shoulderLen * 0.7 + dx * shoulderLen * 0.7,
      center.dy + ly * shoulderLen * 0.7 + dy * shoulderLen * 0.7,
    );
    final rightShoulder = Offset(
      center.dx - lx * shoulderLen * 0.7 + dx * shoulderLen * 0.7,
      center.dy - ly * shoulderLen * 0.7 + dy * shoulderLen * 0.7,
    );

    final leftHalf = Path()
      ..moveTo(center.dx, center.dy)
      ..lineTo(leftShoulder.dx, leftShoulder.dy)
      ..lineTo(tip.dx, tip.dy)
      ..close();
    final rightHalf = Path()
      ..moveTo(center.dx, center.dy)
      ..lineTo(rightShoulder.dx, rightShoulder.dy)
      ..lineTo(tip.dx, tip.dy)
      ..close();

    canvas.drawPath(leftHalf, Paint()..color = leftColor);
    canvas.drawPath(rightHalf, Paint()..color = rightColor);
  }

  @override
  bool shouldRepaint(covariant _CompassRosePainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}

class _SpatialCubePainter extends CustomPainter {
  const _SpatialCubePainter({
    required this.k,
    required this.isLight,
  });

  final KColors k;
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()
      ..color = isLight ? const Color(0xFFF3F8F9) : const Color(0xFF142026);
    canvas.drawRect(Offset.zero & size, bg);

    final w = size.width;
    final h = size.height;
    final cx = w * 0.50;
    final cy = h * 0.52;

    final sx = w * 0.145;
    final sy = h * 0.105;
    final depthY = h * 0.24;

    // 立体参照箱顶点（等轴投影）
    final tTop = Offset(cx, cy - depthY * 0.5 - sy);
    final tRight = Offset(cx + sx, cy - depthY * 0.5);
    final tBot = Offset(cx, cy - depthY * 0.5 + sy);
    final tLeft = Offset(cx - sx, cy - depthY * 0.5);

    final bTop = Offset(cx, cy + depthY * 0.5 - sy);
    final bRight = Offset(cx + sx, cy + depthY * 0.5);
    final bBot = Offset(cx, cy + depthY * 0.5 + sy);
    final bLeft = Offset(cx - sx, cy + depthY * 0.5);

    // 柔和落地阴影
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, cy + depthY * 0.5 + sy + h * 0.03),
        width: sx * 2.15,
        height: sy * 0.9,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: isLight ? 0.06 : 0.24)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    // 半透明三面（体现「里 / 外」层次）
    final topFace = Path()
      ..moveTo(tTop.dx, tTop.dy)
      ..lineTo(tRight.dx, tRight.dy)
      ..lineTo(tBot.dx, tBot.dy)
      ..lineTo(tLeft.dx, tLeft.dy)
      ..close();
    final leftFace = Path()
      ..moveTo(tLeft.dx, tLeft.dy)
      ..lineTo(tBot.dx, tBot.dy)
      ..lineTo(bBot.dx, bBot.dy)
      ..lineTo(bLeft.dx, bLeft.dy)
      ..close();
    final rightFace = Path()
      ..moveTo(tBot.dx, tBot.dy)
      ..lineTo(tRight.dx, tRight.dy)
      ..lineTo(bRight.dx, bRight.dy)
      ..lineTo(bBot.dx, bBot.dy)
      ..close();

    canvas.drawPath(
      topFace,
      Paint()
        ..color = isLight
            ? k.tint.withValues(alpha: 0.72)
            : k.brand.withValues(alpha: 0.26),
    );
    canvas.drawPath(
      leftFace,
      Paint()
        ..color = isLight
            ? k.tint.withValues(alpha: 0.48)
            : k.brand.withValues(alpha: 0.16),
    );
    canvas.drawPath(
      rightFace,
      Paint()
        ..color = isLight
            ? k.brand.withValues(alpha: 0.18)
            : k.brand.withValues(alpha: 0.10),
    );

    // 背面虚线棱
    final dashPaint = Paint()
      ..color = k.brand.withValues(alpha: isLight ? 0.34 : 0.42)
      ..strokeWidth = 0.9;
    _drawDashedLine(canvas, tTop, bTop, dashPaint);
    _drawDashedLine(canvas, bTop, bLeft, dashPaint);
    _drawDashedLine(canvas, bTop, bRight, dashPaint);

    // 前面实线棱
    final edgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeJoin = StrokeJoin.round
      ..color = k.brand.withValues(alpha: isLight ? 0.72 : 0.80);
    canvas.drawPath(topFace, edgePaint);
    canvas.drawPath(leftFace, edgePaint);
    canvas.drawPath(rightFace, edgePaint);

    // 外圈虚线框提示「外」
    final outerR = Rect.fromCenter(
      center: Offset(cx, cy),
      width: sx * 3.15,
      height: (depthY + sy * 2) * 1.18,
    );
    _drawDashedRoundRect(
      canvas,
      RRect.fromRectAndRadius(outerR, const Radius.circular(14)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85
        ..color = k.nFaint2.withValues(alpha: isLight ? 0.40 : 0.38),
    );

    // 指向六向的清晰引导箭头
    final arrowColor = k.brand.withValues(alpha: isLight ? 0.65 : 0.78);
    _drawArrow(canvas, Offset(cx, tTop.dy - 2), Offset(cx, h * 0.21), arrowColor); // 上
    _drawArrow(canvas, Offset(cx, bBot.dy + 2), Offset(cx, h * 0.80), arrowColor); // 下
    _drawArrow(canvas, Offset(tLeft.dx - 4, cy), Offset(w * 0.23, cy), arrowColor); // 左
    _drawArrow(canvas, Offset(tRight.dx + 4, cy), Offset(w * 0.77, cy), arrowColor); // 右
    _drawArrow(
      canvas,
      Offset((tTop.dx + tRight.dx) / 2 + 4, (tTop.dy + tRight.dy) / 2 - 2),
      Offset(w * 0.67, h * 0.26),
      arrowColor,
    ); // 后
    _drawArrow(
      canvas,
      Offset((bLeft.dx + bBot.dx) / 2 - 4, (bLeft.dy + bBot.dy) / 2 + 2),
      Offset(w * 0.31, h * 0.74),
      arrowColor,
    ); // 前
    // 旁侧虚线引线
    _drawDashedLine(
      canvas,
      Offset((bBot.dx + bRight.dx) / 2 + 6, (bBot.dy + bRight.dy) / 2 + 2),
      Offset(w * 0.71, h * 0.75),
      Paint()
        ..color = k.nFaint2.withValues(alpha: 0.65)
        ..strokeWidth = 1.0,
    );
  }

  void _drawArrow(Canvas canvas, Offset from, Offset to, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(from, to, paint);
    final angle = math.atan2(to.dy - from.dy, to.dx - from.dx);
    const headLen = 5.5;
    final p1 = Offset(
      to.dx - headLen * math.cos(angle - 0.52),
      to.dy - headLen * math.sin(angle - 0.52),
    );
    final p2 = Offset(
      to.dx - headLen * math.cos(angle + 0.52),
      to.dy - headLen * math.sin(angle + 0.52),
    );
    canvas.drawLine(to, p1, paint);
    canvas.drawLine(to, p2, paint);
  }

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    final total = (b - a).distance;
    if (total <= 0) return;
    const dash = 4.0;
    const gap = 3.0;
    final dir = (b - a) / total;
    for (var d = 0.0; d < total; d += dash + gap) {
      final end = math.min(d + dash, total);
      canvas.drawLine(a + dir * d, a + dir * end, paint);
    }
  }

  void _drawDashedRoundRect(Canvas canvas, RRect rrect, Paint paint) {
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      const dash = 5.0;
      const gap = 4.0;
      for (var d = 0.0; d < metric.length; d += dash + gap) {
        final end = math.min(d + dash, metric.length);
        canvas.drawPath(metric.extractPath(d, end), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SpatialCubePainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}
