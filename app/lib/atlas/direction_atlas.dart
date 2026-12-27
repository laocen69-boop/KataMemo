library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 方向与空间方位图解（绑定 `topc_方向方位`）。
///
/// 纯几何矢量绘制（零图片体积、亮暗双模式自适应、任意缩放无锯齿）：
/// - 视角 1「八方位罗盘」：标准印尼语罗盘 *Mata Angin*（`U/T/S/B` 与四斜方位 + `Tengah`）；
/// - 视角 2「空间介词图」：教科书式 3×3 九宫格球箱示意图（一对一精准区分 `Atas/Bawah/Depan/Belakang/Kiri/Kanan/Dalam/Luar/Samping`）。
final SceneAtlas kDirectionAtlas = SceneAtlas(
  id: 'id_direction_compass',
  bookId: 'topc_方向方位',
  title: '方向与空间方位',
  subtitle: '八方位罗盘 · 九宫格空间介词图',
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
      label: '空间介词图',
      aspectRatio: 1.06,
      painterBuilder: (ctx) => _SpatialGridPainter(
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      // 3×3 九宫格：前两列严格成对（Atas/Bawah、Depan/Belakang、Kiri/Kanan），第三列为 Dalam/Luar/Samping
      pins: const [
        AtlasPin(id: 's_atas', x: 0.18, y: 0.285, wordId: 'atas', shortLabel: '上方（di atas 在……上面）', kind: AtlasPinKind.label, displayName: 'Atas', badgeLabel: '核心方位'),
        AtlasPin(id: 's_bawah', x: 0.50, y: 0.285, wordId: 'bawah', shortLabel: '下方（di bawah 在……下面）', kind: AtlasPinKind.label, displayName: 'Bawah', badgeLabel: '核心方位'),
        AtlasPin(id: 's_dalam', x: 0.82, y: 0.285, wordId: 'dalam', shortLabel: '内部（di dalam 在……里面）', kind: AtlasPinKind.label, displayName: 'Dalam', badgeLabel: '内外位置', isMinor: true),
        AtlasPin(id: 's_depan', x: 0.18, y: 0.595, wordId: 'depan', shortLabel: '前方（di depan 在……前面）', kind: AtlasPinKind.label, displayName: 'Depan', badgeLabel: '核心方位'),
        AtlasPin(id: 's_belakang', x: 0.50, y: 0.595, wordId: 'belakang', shortLabel: '后方（di belakang 在……后面）', kind: AtlasPinKind.label, displayName: 'Belakang', badgeLabel: '核心方位'),
        AtlasPin(id: 's_luar', x: 0.82, y: 0.595, wordId: 'luar', shortLabel: '外部（di luar 在……外面）', kind: AtlasPinKind.label, displayName: 'Luar', badgeLabel: '内外位置', isMinor: true),
        AtlasPin(id: 's_kiri', x: 0.18, y: 0.905, wordId: 'kiri', shortLabel: '左侧（di kiri 在左边）', kind: AtlasPinKind.label, displayName: 'Kiri', badgeLabel: '核心方位'),
        AtlasPin(id: 's_kanan', x: 0.50, y: 0.905, wordId: 'kanan', shortLabel: '右侧（di kanan 在右边）', kind: AtlasPinKind.label, displayName: 'Kanan', badgeLabel: '核心方位'),
        AtlasPin(id: 's_samping', x: 0.82, y: 0.905, wordId: 'samping', shortLabel: '旁边（di samping 在……旁）', kind: AtlasPinKind.label, displayName: 'Samping', badgeLabel: '旁侧关系', isMinor: true),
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

class _SpatialGridPainter extends CustomPainter {
  const _SpatialGridPainter({
    required this.k,
    required this.isLight,
  });

  final KColors k;
  final bool isLight;

  static const List<String> _order = [
    'atas', 'bawah', 'dalam',
    'depan', 'belakang', 'luar',
    'kiri', 'kanan', 'samping',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()
      ..color = isLight ? const Color(0xFFF3F8F9) : const Color(0xFF142026);
    canvas.drawRect(Offset.zero & size, bg);

    const padX = 10.0;
    const padY = 9.0;
    const gap = 8.0;
    final tileW = (size.width - padX * 2 - gap * 2) / 3;
    final tileH = (size.height - padY * 2 - gap * 2) / 3;

    final cardFill = Paint()..color = k.surface;
    final cardStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..color = k.line.withValues(alpha: isLight ? 0.72 : 0.85);

    for (var idx = 0; idx < _order.length; idx++) {
      final row = idx ~/ 3;
      final col = idx % 3;
      final rect = Rect.fromLTWH(
        padX + col * (tileW + gap),
        padY + row * (tileH + gap),
        tileW,
        tileH,
      );
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(11));
      canvas.drawRRect(rrect, cardFill);
      canvas.drawRRect(rrect, cardStroke);

      // 每格上部 70% 为球箱示意图区（下部 30% 留给印尼语标签胶囊）
      final sceneCenter = Offset(rect.center.dx, rect.top + tileH * 0.37);
      _drawMiniScene(canvas, _order[idx], sceneCenter, math.min(tileW, tileH * 0.70));
    }
  }

  void _drawMiniScene(Canvas canvas, String kind, Offset c, double unit) {
    final boxFill = Paint()
      ..color = isLight
          ? k.tint.withValues(alpha: 0.92)
          : k.brand.withValues(alpha: 0.25);
    final boxSide = Paint()
      ..color = isLight
          ? k.brand.withValues(alpha: 0.22)
          : k.brand.withValues(alpha: 0.14);
    final boxStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeJoin = StrokeJoin.round
      ..color = isLight
          ? k.brand.withValues(alpha: 0.80)
          : k.brand.withValues(alpha: 0.90);

    final ballColor = isLight ? const Color(0xFFE05D4F) : const Color(0xFFEB7B70);
    final ballHi = isLight ? const Color(0xFFF39C92) : const Color(0xFFF6A8A0);
    final ballR = unit * 0.145;
    final groundColor = k.nFaint2.withValues(alpha: isLight ? 0.30 : 0.36);

    void drawGround(double y, double halfW) {
      canvas.drawLine(
        Offset(c.dx - halfW, y),
        Offset(c.dx + halfW, y),
        Paint()
          ..color = groundColor
          ..strokeWidth = 0.9
          ..strokeCap = StrokeCap.round,
      );
    }

    void drawBall(Offset center, {double? r}) {
      final radius = r ?? ballR;
      canvas.drawCircle(center, radius, Paint()..color = ballColor);
      canvas.drawCircle(
        Offset(center.dx - radius * 0.28, center.dy - radius * 0.28),
        radius * 0.28,
        Paint()..color = ballHi.withValues(alpha: 0.72),
      );
    }

    void drawBox(Rect r, {bool openTop = false}) {
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(3.5));
      if (openTop) {
        // 敞口纸箱：先画后壁与箱口，后画前壁遮住小球下半部
        final back = Rect.fromLTWH(r.left, r.top - r.height * 0.12, r.width, r.height * 0.36);
        canvas.drawRRect(
          RRect.fromRectAndRadius(back, const Radius.circular(2.5)),
          boxSide,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(back, const Radius.circular(2.5)),
          boxStroke,
        );
      } else {
        canvas.drawRRect(rr, Paint()..color = k.surface);
        canvas.drawRRect(rr, boxFill);
        canvas.drawRRect(rr, boxStroke);
      }
    }

    void drawFrontLip(Rect r) {
      final front = Rect.fromLTWH(r.left, r.top + r.height * 0.22, r.width, r.height * 0.78);
      final frr = RRect.fromRectAndRadius(front, const Radius.circular(3.5));
      canvas.drawRRect(frr, Paint()..color = k.surface);
      canvas.drawRRect(
        frr,
        Paint()
          ..color = isLight
              ? k.tint.withValues(alpha: 0.92)
              : k.brand.withValues(alpha: 0.28),
      );
      canvas.drawRRect(frr, boxStroke);
    }

    void drawArrow(Offset from, Offset to) {
      final p = Paint()
        ..color = k.brand.withValues(alpha: isLight ? 0.65 : 0.82)
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(from, to, p);
      final a = math.atan2(to.dy - from.dy, to.dx - from.dx);
      const hl = 4.0;
      canvas.drawLine(
        to,
        Offset(to.dx - hl * math.cos(a - 0.55), to.dy - hl * math.sin(a - 0.55)),
        p,
      );
      canvas.drawLine(
        to,
        Offset(to.dx - hl * math.cos(a + 0.55), to.dy - hl * math.sin(a + 0.55)),
        p,
      );
    }

    final bw = unit * 0.56;
    final bh = unit * 0.42;

    switch (kind) {
      case 'atas':
        final groundY = c.dy + unit * 0.34;
        drawGround(groundY, unit * 0.44);
        final r = Rect.fromCenter(center: Offset(c.dx, groundY - bh / 2), width: bw, height: bh);
        drawBox(r);
        drawBall(Offset(c.dx, r.top - ballR - 1.5));
      case 'bawah':
        final groundY = c.dy + unit * 0.36;
        drawGround(groundY, unit * 0.44);
        // 桌子/架高方盒，清晰突出球在下方
        final tableTop = Rect.fromLTWH(c.dx - bw * 0.58, c.dy - bh * 0.62, bw * 1.16, bh * 0.36);
        canvas.drawRRect(RRect.fromRectAndRadius(tableTop, const Radius.circular(2.5)), boxFill);
        canvas.drawRRect(RRect.fromRectAndRadius(tableTop, const Radius.circular(2.5)), boxStroke);
        final legPaint = Paint()
          ..color = boxStroke.color
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(tableTop.left + 3, tableTop.bottom), Offset(tableTop.left + 3, groundY), legPaint);
        canvas.drawLine(Offset(tableTop.right - 3, tableTop.bottom), Offset(tableTop.right - 3, groundY), legPaint);
        drawBall(Offset(c.dx, groundY - ballR - 1.5));
      case 'dalam':
        final groundY = c.dy + unit * 0.34;
        drawGround(groundY, unit * 0.44);
        final r = Rect.fromCenter(center: Offset(c.dx, groundY - bh * 0.48), width: bw * 1.05, height: bh * 0.96);
        drawBox(r, openTop: true);
        drawBall(Offset(c.dx, r.top + r.height * 0.20), r: ballR * 1.02);
        drawFrontLip(r);
      case 'depan':
        final groundY = c.dy + unit * 0.34;
        drawGround(groundY, unit * 0.46);
        final r = Rect.fromLTWH(c.dx - bw * 0.42, groundY - bh * 1.16, bw * 0.98, bh * 1.06);
        drawBox(r);
        // 小球遮挡箱体前下角，呈现强前后纵深
        canvas.drawCircle(
          Offset(c.dx - unit * 0.08, groundY - ballR + 1.5),
          ballR * 1.12,
          Paint()..color = k.surface,
        );
        drawBall(Offset(c.dx - unit * 0.08, groundY - ballR + 1.5), r: ballR * 1.0);
      case 'belakang':
        final groundY = c.dy + unit * 0.34;
        drawGround(groundY, unit * 0.46);
        final r = Rect.fromLTWH(c.dx - bw * 0.50, groundY - bh * 1.06, bw * 0.98, bh * 1.04);
        // 先画球（躲在箱体后右上侧），再画箱体遮住下半球
        drawBall(Offset(r.right - ballR * 0.35, r.top + ballR * 0.25), r: ballR * 0.96);
        drawBox(r);
      case 'luar':
        final groundY = c.dy + unit * 0.34;
        drawGround(groundY, unit * 0.52);
        final r = Rect.fromCenter(center: Offset(c.dx - unit * 0.14, groundY - bh / 2), width: bw * 0.78, height: bh * 0.95);
        // 虚线框表示边界，球明确落在框外
        _drawDashedRoundRect(
          canvas,
          RRect.fromRectAndRadius(r.inflate(4.5), const Radius.circular(6)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.95
            ..color = k.nFaint2.withValues(alpha: isLight ? 0.55 : 0.65),
        );
        drawBox(r);
        drawBall(Offset(c.dx + unit * 0.36, groundY - ballR - 1.0), r: ballR * 0.96);
      case 'kiri':
        final groundY = c.dy + unit * 0.32;
        drawGround(groundY, unit * 0.52);
        final r = Rect.fromCenter(center: Offset(c.dx + unit * 0.22, groundY - bh / 2), width: bw * 0.68, height: bh * 0.92);
        drawBox(r);
        final bCenter = Offset(c.dx - unit * 0.32, groundY - ballR - 1.0);
        drawBall(bCenter, r: ballR * 0.96);
        drawArrow(Offset(r.left - 3, r.center.dy), Offset(bCenter.dx + ballR + 2, r.center.dy));
      case 'kanan':
        final groundY = c.dy + unit * 0.32;
        drawGround(groundY, unit * 0.52);
        final r = Rect.fromCenter(center: Offset(c.dx - unit * 0.22, groundY - bh / 2), width: bw * 0.68, height: bh * 0.92);
        drawBox(r);
        final bCenter = Offset(c.dx + unit * 0.32, groundY - ballR - 1.0);
        drawBall(bCenter, r: ballR * 0.96);
        drawArrow(Offset(r.right + 3, r.center.dy), Offset(bCenter.dx - ballR - 2, r.center.dy));
      case 'samping':
        final groundY = c.dy + unit * 0.32;
        drawGround(groundY, unit * 0.48);
        final r = Rect.fromCenter(center: Offset(c.dx - unit * 0.14, groundY - bh / 2), width: bw * 0.72, height: bh * 0.95);
        drawBox(r);
        // 紧贴箱体侧面（与较远指向的 Kanan 形成清晰区分）
        drawBall(Offset(r.right + ballR + 1.5, groundY - ballR - 1.0), r: ballR * 0.96);
    }
  }

  void _drawDashedRoundRect(Canvas canvas, RRect rrect, Paint paint) {
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      const dash = 3.5;
      const gap = 2.8;
      for (var d = 0.0; d < metric.length; d += dash + gap) {
        final end = math.min(d + dash, metric.length);
        canvas.drawPath(metric.extractPath(d, end), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SpatialGridPainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}
