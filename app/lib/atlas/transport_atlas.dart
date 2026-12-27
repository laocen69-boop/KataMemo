library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 海陆空交通场景图解（绑定 `topc_交通工具`）。
///
/// 2 视角教学陈列图（全图面纯印尼语标签与图例，亮暗双模式自适应）：
/// - 视角 1「陆路」（`Darat`）：`sepeda`/`motor`/`mobil`/`bus`/`kereta api` + 印尼特色 `becak`/`bajaj`/`delman`（8 词）；
/// - 视角 2「海空」（`Laut & Udara`）：`perahu`/`sampan`/`kapal`/`kapal feri`/`kapal selam`/`pesawat`/`helikopter`/`balon udara`（8 词）。
final SceneAtlas kTransportAtlas = SceneAtlas(
  id: 'id_transport',
  bookId: 'topc_交通工具',
  title: '海陆空交通',
  subtitle: '陆路车辆 · 海空载具（纯印尼语图面）',
  sourceNote: '无文字教学插画（融入印尼特色 becak、bajaj、delman、sampan，按 KBBI 规范词形标注）',
  views: [
    AtlasViewSpec(
      id: 'land',
      label: '陆路',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/transport_land.png',
      primaryLegendLabel: 'Umum',
      minorLegendLabel: 'Khas ID',
      painterBuilder: (ctx) => _TransportCalloutPainter(
        anchors: _kLandAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kLandPins,
    ),
    AtlasViewSpec(
      id: 'sea_air',
      label: '海空',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/transport_sea_air.png',
      primaryLegendLabel: 'Laut',
      minorLegendLabel: 'Udara',
      painterBuilder: (ctx) => _TransportCalloutPainter(
        anchors: _kSeaAirAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kSeaAirPins,
    ),
  ],
);

typedef _TrLeader = ({double px, double py, double ax, double ay, bool top, bool minor});

// ── 视角 1：陆路交通（8 词，4 上 + 4 下，含印尼三宝 becak/bajaj/delman）──
const List<AtlasPin> _kLandPins = [
  AtlasPin(id: 'tl_sepeda', x: 0.15, y: 0.08, wordId: 'sepeda', shortLabel: '自行车', kind: AtlasPinKind.label, displayName: 'Sepeda', badgeLabel: '陆路'),
  AtlasPin(id: 'tl_mobil', x: 0.57, y: 0.08, wordId: 'mobil', shortLabel: '汽车；轿车', kind: AtlasPinKind.label, displayName: 'Mobil', badgeLabel: '陆路'),
  AtlasPin(id: 'tl_motor', x: 0.36, y: 0.18, wordId: 'motor', shortLabel: '摩托车', kind: AtlasPinKind.label, displayName: 'Motor', badgeLabel: '陆路'),
  AtlasPin(id: 'tl_bus', x: 0.82, y: 0.18, wordId: 'bus', shortLabel: '公交车；巴士', kind: AtlasPinKind.label, displayName: 'Bus', badgeLabel: '陆路'),
  AtlasPin(id: 'tl_kereta', x: 0.18, y: 0.81, wordId: 'kereta api', shortLabel: '火车', kind: AtlasPinKind.label, displayName: 'Kereta Api', badgeLabel: '轨道'),
  AtlasPin(id: 'tl_bajaj', x: 0.61, y: 0.81, wordId: 'bajaj', shortLabel: '巴贾伊（印尼三轮机动嘟嘟车）', kind: AtlasPinKind.label, displayName: 'Bajaj', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'tl_becak', x: 0.41, y: 0.91, wordId: 'becak', shortLabel: '人力三轮车', kind: AtlasPinKind.label, displayName: 'Becak', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'tl_delman', x: 0.82, y: 0.91, wordId: 'delman', shortLabel: '马车（印尼传统两轮马车）', kind: AtlasPinKind.label, displayName: 'Delman', badgeLabel: '印尼特色', isMinor: true),
];

const List<_TrLeader> _kLandAnchors = [
  (px: 0.15, py: 0.08, ax: 0.150, ay: 0.390, top: true, minor: false), // sepeda
  (px: 0.57, py: 0.08, ax: 0.575, ay: 0.395, top: true, minor: false), // mobil
  (px: 0.36, py: 0.18, ax: 0.365, ay: 0.395, top: true, minor: false), // motor
  (px: 0.82, py: 0.18, ax: 0.825, ay: 0.395, top: true, minor: false), // bus
  (px: 0.18, py: 0.81, ax: 0.175, ay: 0.615, top: false, minor: false), // kereta api
  (px: 0.61, py: 0.81, ax: 0.610, ay: 0.610, top: false, minor: true), // bajaj
  (px: 0.41, py: 0.91, ax: 0.410, ay: 0.615, top: false, minor: true), // becak
  (px: 0.82, py: 0.91, ax: 0.825, ay: 0.615, top: false, minor: true), // delman
];

// ── 视角 2：海空交通（8 词，4 上 + 4 下）──
const List<AtlasPin> _kSeaAirPins = [
  AtlasPin(id: 'ts_perahu', x: 0.15, y: 0.08, wordId: 'perahu', shortLabel: '小船；舟', kind: AtlasPinKind.label, displayName: 'Perahu', badgeLabel: '水路'),
  AtlasPin(id: 'ts_kapal', x: 0.615, y: 0.08, wordId: 'kapal', shortLabel: '船；轮船', kind: AtlasPinKind.label, displayName: 'Kapal', badgeLabel: '水路'),
  AtlasPin(id: 'ts_sampan', x: 0.38, y: 0.18, wordId: 'sampan', shortLabel: '舢板；独木舟', kind: AtlasPinKind.label, displayName: 'Sampan', badgeLabel: '水路'),
  AtlasPin(id: 'ts_feri', x: 0.84, y: 0.18, wordId: 'kapal feri', shortLabel: '渡轮', kind: AtlasPinKind.label, displayName: 'Kapal Feri', badgeLabel: '水路'),
  AtlasPin(id: 'ts_selam', x: 0.16, y: 0.81, wordId: 'kapal selam', shortLabel: '潜水艇', kind: AtlasPinKind.label, displayName: 'Kapal Selam', badgeLabel: '水路'),
  AtlasPin(id: 'ts_heli', x: 0.615, y: 0.81, wordId: 'helikopter', shortLabel: '直升机', kind: AtlasPinKind.label, displayName: 'Helikopter', badgeLabel: '航空', isMinor: true),
  AtlasPin(id: 'ts_pesawat', x: 0.385, y: 0.91, wordId: 'pesawat', shortLabel: '飞机', kind: AtlasPinKind.label, displayName: 'Pesawat', badgeLabel: '航空', isMinor: true),
  AtlasPin(id: 'ts_balon', x: 0.84, y: 0.91, wordId: 'balon udara', shortLabel: '热气球', kind: AtlasPinKind.label, displayName: 'Balon Udara', badgeLabel: '航空', isMinor: true),
];

const List<_TrLeader> _kSeaAirAnchors = [
  (px: 0.15, py: 0.08, ax: 0.148, ay: 0.390, top: true, minor: false), // perahu
  (px: 0.615, py: 0.08, ax: 0.618, ay: 0.365, top: true, minor: false), // kapal
  (px: 0.38, py: 0.18, ax: 0.380, ay: 0.395, top: true, minor: false), // sampan
  (px: 0.84, py: 0.18, ax: 0.850, ay: 0.365, top: true, minor: false), // kapal feri
  (px: 0.16, py: 0.81, ax: 0.148, ay: 0.625, top: false, minor: false), // kapal selam
  (px: 0.615, py: 0.81, ax: 0.618, ay: 0.620, top: false, minor: true), // helikopter
  (px: 0.385, py: 0.91, ax: 0.385, ay: 0.625, top: false, minor: true), // pesawat
  (px: 0.84, py: 0.91, ax: 0.852, ay: 0.600, top: false, minor: true), // balon udara
];

class _TransportCalloutPainter extends CustomPainter {
  const _TransportCalloutPainter({
    required this.anchors,
    required this.k,
    required this.isLight,
  });

  final List<_TrLeader> anchors;
  final KColors k;
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    for (final a in anchors) {
      final pStart = Offset(a.px * w, a.py * h);
      final pEnd = Offset(a.ax * w, a.ay * h);
      final elbowY = a.top ? h * 0.25 : h * 0.74;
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
  bool shouldRepaint(covariant _TransportCalloutPainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}
