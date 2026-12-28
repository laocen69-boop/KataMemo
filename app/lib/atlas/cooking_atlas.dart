library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 印尼常见烹饪技法场景图解（绑定 `top_烹饪厨艺`）。
///
/// 2 视角易混动作对比图（全图面纯印尼语标签与图例，亮暗双模式自适应）：
/// - 视角 1「热烹对比」（`Memasak (Panas)`）：`goreng`/`tumis`/`sangrai`/`rebus`/`kukus`/`bakar`/`panggang`/`asap`（8 词）；
/// - 视角 2「备菜切配」（`Menyiapkan`）：`iris`/`potong`/`cincang`/`parut`/`kupas`/`aduk`/`kocok`/`saring`（8 词）。
final SceneAtlas kCookingAtlas = SceneAtlas(
  id: 'id_cooking',
  bookId: 'top_烹饪厨艺',
  title: '烹饪技法',
  subtitle: '易混热烹动作 · 备菜切配（纯印尼语图面）',
  sourceNote: '无文字教学插画（按 KBBI 词根标注；meN- 动词派生形通过别名直连）',
  views: [
    AtlasViewSpec(
      id: 'heat',
      label: '热烹对比',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/cooking_heat.png',
      primaryLegendLabel: 'Wajan & Panci',
      minorLegendLabel: 'Uap & Api',
      painterBuilder: (ctx) => _CookCalloutPainter(
        anchors: _kHeatAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kHeatPins,
    ),
    AtlasViewSpec(
      id: 'prep',
      label: '备菜切配',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/cooking_prep.png',
      primaryLegendLabel: 'Potong',
      minorLegendLabel: 'Olah',
      painterBuilder: (ctx) => _CookCalloutPainter(
        anchors: _kPrepAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kPrepPins,
    ),
  ],
);

typedef _CkLeader = ({double px, double py, double ax, double ay, bool top, bool minor});

// ── 视角 1：热烹对比（8 词）──
const List<AtlasPin> _kHeatPins = [
  AtlasPin(id: 'ch_goreng', x: 0.144, y: 0.080, wordId: 'goreng', shortLabel: '油炸（多油）', kind: AtlasPinKind.label, displayName: 'Goreng', badgeLabel: '热烹'),
  AtlasPin(id: 'ch_sangrai', x: 0.637, y: 0.080, wordId: 'sangrai', shortLabel: '干炒（无油焙）', kind: AtlasPinKind.label, displayName: 'Sangrai', badgeLabel: '热烹'),
  AtlasPin(id: 'ch_tumis', x: 0.396, y: 0.178, wordId: 'tumis', shortLabel: '翻炒；炝炒（少油）', kind: AtlasPinKind.label, displayName: 'Tumis', badgeLabel: '热烹'),
  AtlasPin(id: 'ch_rebus', x: 0.870, y: 0.178, wordId: 'rebus', shortLabel: '水煮', kind: AtlasPinKind.label, displayName: 'Rebus', badgeLabel: '热烹'),
  AtlasPin(id: 'ch_kukus', x: 0.145, y: 0.822, wordId: 'kukus', shortLabel: '蒸', kind: AtlasPinKind.label, displayName: 'Kukus', badgeLabel: '蒸汽', isMinor: true),
  AtlasPin(id: 'ch_panggang', x: 0.633, y: 0.822, wordId: 'panggang', shortLabel: '烘烤（烤箱）', kind: AtlasPinKind.label, displayName: 'Panggang', badgeLabel: '烘烤', isMinor: true),
  AtlasPin(id: 'ch_bakar', x: 0.383, y: 0.918, wordId: 'bakar', shortLabel: '明火烧烤（炭火）', kind: AtlasPinKind.label, displayName: 'Bakar', badgeLabel: '炭烤', isMinor: true),
  AtlasPin(id: 'ch_asap', x: 0.870, y: 0.918, wordId: 'asap', shortLabel: '烟熏', kind: AtlasPinKind.label, displayName: 'Asap', badgeLabel: '烟熏', isMinor: true),
];

const List<_CkLeader> _kHeatAnchors = [
  (px: 0.144, py: 0.080, ax: 0.144, ay: 0.279, top: true, minor: false), // goreng
  (px: 0.637, py: 0.080, ax: 0.637, ay: 0.296, top: true, minor: false), // sangrai
  (px: 0.396, py: 0.178, ax: 0.396, ay: 0.281, top: true, minor: false), // tumis
  (px: 0.870, py: 0.178, ax: 0.870, ay: 0.282, top: true, minor: false), // rebus
  (px: 0.145, py: 0.822, ax: 0.145, ay: 0.719, top: false, minor: true), // kukus
  (px: 0.633, py: 0.822, ax: 0.633, ay: 0.706, top: false, minor: true), // panggang
  (px: 0.383, py: 0.918, ax: 0.383, ay: 0.718, top: false, minor: true), // bakar
  (px: 0.870, py: 0.918, ax: 0.870, ay: 0.712, top: false, minor: true), // asap
];

// ── 视角 2：备菜切配（8 词）──
const List<AtlasPin> _kPrepPins = [
  AtlasPin(id: 'cp_iris', x: 0.138, y: 0.085, wordId: 'iris', shortLabel: '切片（薄片）', kind: AtlasPinKind.label, displayName: 'Iris', badgeLabel: '刀工'),
  AtlasPin(id: 'cp_cincang', x: 0.621, y: 0.085, wordId: 'cincang', shortLabel: '剁碎（极细）', kind: AtlasPinKind.label, displayName: 'Cincang', badgeLabel: '刀工'),
  AtlasPin(id: 'cp_potong', x: 0.379, y: 0.184, wordId: 'potong', shortLabel: '切块；切断', kind: AtlasPinKind.label, displayName: 'Potong', badgeLabel: '刀工'),
  AtlasPin(id: 'cp_parut', x: 0.864, y: 0.184, wordId: 'parut', shortLabel: '刨丝；擦末', kind: AtlasPinKind.label, displayName: 'Parut', badgeLabel: '刀工'),
  AtlasPin(id: 'cp_kupas', x: 0.143, y: 0.818, wordId: 'kupas', shortLabel: '削皮；剥皮', kind: AtlasPinKind.label, displayName: 'Kupas', badgeLabel: '备菜', isMinor: true),
  AtlasPin(id: 'cp_kocok', x: 0.623, y: 0.818, wordId: 'kocok', shortLabel: '打发；搅匀', kind: AtlasPinKind.label, displayName: 'Kocok', badgeLabel: '备菜', isMinor: true),
  AtlasPin(id: 'cp_aduk', x: 0.378, y: 0.916, wordId: 'aduk', shortLabel: '搅拌；拌匀', kind: AtlasPinKind.label, displayName: 'Aduk', badgeLabel: '备菜', isMinor: true),
  AtlasPin(id: 'cp_saring', x: 0.879, y: 0.916, wordId: 'saring', shortLabel: '过滤；过筛', kind: AtlasPinKind.label, displayName: 'Saring', badgeLabel: '备菜', isMinor: true),
];

const List<_CkLeader> _kPrepAnchors = [
  (px: 0.138, py: 0.085, ax: 0.138, ay: 0.320, top: true, minor: false), // iris
  (px: 0.621, py: 0.085, ax: 0.621, ay: 0.297, top: true, minor: false), // cincang
  (px: 0.379, py: 0.184, ax: 0.379, ay: 0.323, top: true, minor: false), // potong
  (px: 0.864, py: 0.184, ax: 0.864, ay: 0.288, top: true, minor: false), // parut
  (px: 0.143, py: 0.818, ax: 0.143, ay: 0.710, top: false, minor: true), // kupas
  (px: 0.623, py: 0.818, ax: 0.623, ay: 0.706, top: false, minor: true), // kocok
  (px: 0.378, py: 0.916, ax: 0.378, ay: 0.704, top: false, minor: true), // aduk
  (px: 0.879, py: 0.916, ax: 0.879, ay: 0.710, top: false, minor: true), // saring
];

class _CookCalloutPainter extends CustomPainter {
  const _CookCalloutPainter({
    required this.anchors,
    required this.k,
    required this.isLight,
  });

  final List<_CkLeader> anchors;
  final KColors k;
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    for (final a in anchors) {
      final pStart = Offset(a.px * w, a.py * h);
      final pEnd = Offset(a.ax * w, a.ay * h);
      final lineColor = a.minor
          ? k.nFaint2.withValues(alpha: isLight ? 0.50 : 0.60)
          : k.brand.withValues(alpha: isLight ? 0.58 : 0.72);
      canvas.drawLine(
        pStart,
        pEnd,
        Paint()
          ..color = lineColor
          ..strokeWidth = 0.95
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
      final dotColor = a.minor ? k.nFaint2 : k.brand;
      canvas.drawCircle(pEnd, 3.8, Paint()..color = k.surface);
      canvas.drawCircle(pEnd, 2.5, Paint()..color = dotColor);
    }
  }

  @override
  bool shouldRepaint(covariant _CookCalloutPainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}
