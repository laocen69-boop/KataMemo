library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 日常穿搭与印尼服饰场景图解（绑定 `top_服饰穿着`）。
///
/// 当前已上线视角 1「日常」（8 件核心衣物，透明底量化插画，亮暗双模式自适应）；
/// 视角 2「鞋配」与视角 3「印尼服饰」（`peci`/`belangkon`/`jilbab`/`batik`/`kebaya`/`sarung` 等）待后续补充。
final SceneAtlas kClothesAtlas = SceneAtlas(
  id: 'id_clothing',
  bookId: 'top_服饰穿着',
  title: '日常穿搭与服饰',
  subtitle: '日常衣物（纯印尼语图面）',
  sourceNote: '无文字服装教学插画（按 KBBI 规范词形标注；鞋配与印尼传统服饰视角待补）',
  views: [
    AtlasViewSpec(
      id: 'everyday',
      label: '日常',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/clothes_everyday.png',
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Detail',
      painterBuilder: (ctx) => _ClothesCalloutPainter(
        anchors: _kEverydayAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kEverydayPins,
    ),
  ],
);

typedef _CloLeader = ({double px, double py, double ax, double ay, bool top, bool minor});

// ── 视角 1：日常衣物（8 词，4 上 + 4 下，垂直一一对应）──
const List<AtlasPin> _kEverydayPins = [
  // 上排
  AtlasPin(id: 'cl_kaus', x: 0.19, y: 0.065, wordId: 'kaus', shortLabel: 'T恤；汗衫', kind: AtlasPinKind.label, displayName: 'Kaus', badgeLabel: '上装'),
  AtlasPin(id: 'cl_jaket', x: 0.60, y: 0.065, wordId: 'jaket', shortLabel: '夹克；外套', kind: AtlasPinKind.label, displayName: 'Jaket', badgeLabel: '外套'),
  AtlasPin(id: 'cl_kemeja', x: 0.39, y: 0.155, wordId: 'kemeja', shortLabel: '衬衫', kind: AtlasPinKind.label, displayName: 'Kemeja', badgeLabel: '上装'),
  AtlasPin(id: 'cl_sweter', x: 0.81, y: 0.155, wordId: 'sweter', shortLabel: '毛衣', kind: AtlasPinKind.label, displayName: 'Sweter', badgeLabel: '外套', isMinor: true),
  // 下排
  AtlasPin(id: 'cl_cpnj', x: 0.195, y: 0.845, wordId: 'celana panjang', shortLabel: '长裤', kind: AtlasPinKind.label, displayName: 'Celana Panjang', badgeLabel: '下装'),
  AtlasPin(id: 'cl_rok', x: 0.60, y: 0.845, wordId: 'rok', shortLabel: '裙子；半身裙', kind: AtlasPinKind.label, displayName: 'Rok', badgeLabel: '下装'),
  AtlasPin(id: 'cl_cpdk', x: 0.41, y: 0.935, wordId: 'celana pendek', shortLabel: '短裤', kind: AtlasPinKind.label, displayName: 'Celana Pendek', badgeLabel: '下装', isMinor: true),
  AtlasPin(id: 'cl_gaun', x: 0.82, y: 0.935, wordId: 'gaun', shortLabel: '连衣裙；礼服', kind: AtlasPinKind.label, displayName: 'Gaun', badgeLabel: '裙装'),
];

const List<_CloLeader> _kEverydayAnchors = [
  (px: 0.19, py: 0.065, ax: 0.190, ay: 0.330, top: true, minor: false), // kaus
  (px: 0.60, py: 0.065, ax: 0.605, ay: 0.330, top: true, minor: false), // jaket
  (px: 0.39, py: 0.155, ax: 0.395, ay: 0.330, top: true, minor: false), // kemeja
  (px: 0.81, py: 0.155, ax: 0.815, ay: 0.330, top: true, minor: true), // sweter
  (px: 0.195, py: 0.845, ax: 0.185, ay: 0.620, top: false, minor: false), // celana panjang
  (px: 0.60, py: 0.845, ax: 0.605, ay: 0.590, top: false, minor: false), // rok
  (px: 0.41, py: 0.935, ax: 0.395, ay: 0.580, top: false, minor: true), // celana pendek
  (px: 0.82, py: 0.935, ax: 0.815, ay: 0.620, top: false, minor: false), // gaun
];

class _ClothesCalloutPainter extends CustomPainter {
  const _ClothesCalloutPainter({
    required this.anchors,
    required this.k,
    required this.isLight,
  });

  final List<_CloLeader> anchors;
  final KColors k;
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    for (final a in anchors) {
      final pStart = Offset(a.px * w, a.py * h);
      final pEnd = Offset(a.ax * w, a.ay * h);
      final elbowY = a.top ? h * 0.215 : h * 0.785;
      final elbow = Offset(pStart.dx, elbowY);

      final lineColor = a.minor
          ? k.nFaint2.withValues(alpha: isLight ? 0.50 : 0.60)
          : k.brand.withValues(alpha: isLight ? 0.58 : 0.72);
      final lp = Paint()
        ..color = lineColor
        ..strokeWidth = 0.95
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      final path = Path()
        ..moveTo(pStart.dx, pStart.dy)
        ..lineTo(elbow.dx, elbow.dy)
        ..lineTo(pEnd.dx, pEnd.dy);
      canvas.drawPath(path, lp);

      final dotColor = a.minor ? k.nFaint2 : k.brand;
      canvas.drawCircle(pEnd, 4.0, Paint()..color = k.surface);
      canvas.drawCircle(pEnd, 2.7, Paint()..color = dotColor);
    }
  }

  @override
  bool shouldRepaint(covariant _ClothesCalloutPainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}
