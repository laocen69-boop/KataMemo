library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 印尼餐饮饮食场景图解（绑定 `top_餐饮食物`）。
///
/// 3 视角教学陈列图（全图面纯印尼语标签与图例，亮暗双模式自适应）：
/// - 视角 1「印尼主食」（`Hidangan Utama`）：`nasi goreng`/`mie goreng`/`sate`/`rendang`/`bakso`/`soto`/`tempe`/`ikan bakar`（8 词）；
/// - 视角 2「日常小吃」（`Makanan & Camilan`）：`roti`/`telur`/`bubur ayam`/`sup`/`kerupuk`/`sambal`/`martabak`/`pisang goreng`（8 词）；
/// - 视角 3「饮品甜冰」（`Minuman & Es`）：`air mineral`/`teh`/`es teh`/`kopi`/`susu`/`jus alpukat`/`es kelapa muda`/`es cendol`（8 词）。
final SceneAtlas kFoodAtlas = SceneAtlas(
  id: 'id_food',
  bookId: 'top_餐饮食物',
  title: '餐饮饮食',
  subtitle: '印尼主食 · 日常小吃 · 饮品甜冰（纯印尼语图面）',
  sourceNote: '无文字教学插画（按 KBBI 规范词形标注；其余高频菜品饮品通过别名直连）',
  views: [
    AtlasViewSpec(
      id: 'main',
      label: '印尼主食',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/food_main.png',
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Lauk',
      painterBuilder: (ctx) => _FoodCalloutPainter(
        anchors: _kMainAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kMainPins,
    ),
    AtlasViewSpec(
      id: 'daily',
      label: '日常小吃',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/food_daily.png',
      primaryLegendLabel: 'Harian',
      minorLegendLabel: 'Camilan',
      painterBuilder: (ctx) => _FoodCalloutPainter(
        anchors: _kDailyAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kDailyPins,
    ),
    AtlasViewSpec(
      id: 'drinks',
      label: '饮品甜冰',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/food_drinks.png',
      primaryLegendLabel: 'Dingin',
      minorLegendLabel: 'Hangat',
      painterBuilder: (ctx) => _FoodCalloutPainter(
        anchors: _kDrinksAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kDrinksPins,
    ),
  ],
);

typedef _FdLeader = ({double px, double py, double ax, double ay, bool top, bool minor});

// ── 视角 1：印尼主食（8 词，4 上 + 4 下）──
const List<AtlasPin> _kMainPins = [
  AtlasPin(id: 'fm_nasgor', x: 0.145, y: 0.085, wordId: 'nasi goreng', shortLabel: '炒饭', kind: AtlasPinKind.label, displayName: 'Nasi Goreng', badgeLabel: '主食'),
  AtlasPin(id: 'fm_sate', x: 0.618, y: 0.085, wordId: 'sate', shortLabel: '沙爹肉串', kind: AtlasPinKind.label, displayName: 'Sate', badgeLabel: '烤物'),
  AtlasPin(id: 'fm_migor', x: 0.377, y: 0.185, wordId: 'mie goreng', shortLabel: '炒面', kind: AtlasPinKind.label, displayName: 'Mie Goreng', badgeLabel: '主食'),
  AtlasPin(id: 'fm_rendang', x: 0.857, y: 0.185, wordId: 'rendang', shortLabel: '仁当牛肉', kind: AtlasPinKind.label, displayName: 'Rendang', badgeLabel: '硬菜', isMinor: true),
  AtlasPin(id: 'fm_bakso', x: 0.135, y: 0.815, wordId: 'bakso', shortLabel: '肉丸汤', kind: AtlasPinKind.label, displayName: 'Bakso', badgeLabel: '汤粉'),
  AtlasPin(id: 'fm_tempe', x: 0.633, y: 0.815, wordId: 'tempe', shortLabel: '天贝（发酵豆饼）', kind: AtlasPinKind.label, displayName: 'Tempe', badgeLabel: '配菜', isMinor: true),
  AtlasPin(id: 'fm_soto', x: 0.377, y: 0.915, wordId: 'soto', shortLabel: '印尼肉汤', kind: AtlasPinKind.label, displayName: 'Soto', badgeLabel: '汤粉'),
  AtlasPin(id: 'fm_ikan', x: 0.855, y: 0.915, wordId: 'ikan bakar', shortLabel: '烤鱼', kind: AtlasPinKind.label, displayName: 'Ikan Bakar', badgeLabel: '硬菜', isMinor: true),
];

const List<_FdLeader> _kMainAnchors = [
  (px: 0.145, py: 0.085, ax: 0.135, ay: 0.305, top: true, minor: false), // nasi goreng
  (px: 0.618, py: 0.085, ax: 0.618, ay: 0.296, top: true, minor: false), // sate
  (px: 0.377, py: 0.185, ax: 0.377, ay: 0.314, top: true, minor: false), // mie goreng
  (px: 0.857, py: 0.185, ax: 0.857, ay: 0.306, top: true, minor: true), // rendang
  (px: 0.135, py: 0.815, ax: 0.135, ay: 0.703, top: false, minor: false), // bakso
  (px: 0.633, py: 0.815, ax: 0.633, ay: 0.699, top: false, minor: true), // tempe
  (px: 0.377, py: 0.915, ax: 0.377, ay: 0.703, top: false, minor: false), // soto
  (px: 0.855, py: 0.915, ax: 0.859, ay: 0.700, top: false, minor: true), // ikan bakar
];

// ── 视角 2：日常小吃（8 词，4 上 + 4 下）──
const List<AtlasPin> _kDailyPins = [
  AtlasPin(id: 'fd_roti', x: 0.132, y: 0.085, wordId: 'roti', shortLabel: '面包', kind: AtlasPinKind.label, displayName: 'Roti', badgeLabel: '主食'),
  AtlasPin(id: 'fd_bubur', x: 0.620, y: 0.085, wordId: 'bubur ayam', shortLabel: '鸡肉粥', kind: AtlasPinKind.label, displayName: 'Bubur Ayam', badgeLabel: '早餐'),
  AtlasPin(id: 'fd_telur', x: 0.377, y: 0.185, wordId: 'telur', shortLabel: '蛋；鸡蛋', kind: AtlasPinKind.label, displayName: 'Telur', badgeLabel: '食材'),
  AtlasPin(id: 'fd_sup', x: 0.868, y: 0.185, wordId: 'sup', shortLabel: '汤', kind: AtlasPinKind.label, displayName: 'Sup', badgeLabel: '汤品', isMinor: true),
  AtlasPin(id: 'fd_kerupuk', x: 0.135, y: 0.815, wordId: 'kerupuk', shortLabel: '虾片；脆饼', kind: AtlasPinKind.label, displayName: 'Kerupuk', badgeLabel: '小吃', isMinor: true),
  AtlasPin(id: 'fd_martabak', x: 0.621, y: 0.815, wordId: 'martabak', shortLabel: '印尼煎饼', kind: AtlasPinKind.label, displayName: 'Martabak', badgeLabel: '小吃', isMinor: true),
  AtlasPin(id: 'fd_sambal', x: 0.377, y: 0.915, wordId: 'sambal', shortLabel: '辣椒酱', kind: AtlasPinKind.label, displayName: 'Sambal', badgeLabel: '蘸料'),
  AtlasPin(id: 'fd_pisgor', x: 0.840, y: 0.915, wordId: 'pisang goreng', shortLabel: '炸香蕉', kind: AtlasPinKind.label, displayName: 'Pisang Goreng', badgeLabel: '小吃', isMinor: true),
];

const List<_FdLeader> _kDailyAnchors = [
  (px: 0.132, py: 0.085, ax: 0.132, ay: 0.292, top: true, minor: false), // roti
  (px: 0.620, py: 0.085, ax: 0.620, ay: 0.292, top: true, minor: false), // bubur ayam
  (px: 0.377, py: 0.185, ax: 0.377, ay: 0.298, top: true, minor: false), // telur
  (px: 0.868, py: 0.185, ax: 0.868, ay: 0.294, top: true, minor: true), // sup
  (px: 0.135, py: 0.815, ax: 0.131, ay: 0.706, top: false, minor: true), // kerupuk
  (px: 0.621, py: 0.815, ax: 0.621, ay: 0.705, top: false, minor: true), // martabak
  (px: 0.377, py: 0.915, ax: 0.377, ay: 0.705, top: false, minor: false), // sambal
  (px: 0.840, py: 0.915, ax: 0.865, ay: 0.702, top: false, minor: true), // pisang goreng
];

// ── 视角 3：饮品甜冰（8 词，4 上 + 4 下）──
const List<AtlasPin> _kDrinksPins = [
  AtlasPin(id: 'fdr_air', x: 0.145, y: 0.062, wordId: 'air mineral', shortLabel: '矿泉水', kind: AtlasPinKind.label, displayName: 'Air Mineral', badgeLabel: '饮品'),
  AtlasPin(id: 'fdr_esteh', x: 0.624, y: 0.062, wordId: 'es teh', shortLabel: '冰茶', kind: AtlasPinKind.label, displayName: 'Es Teh', badgeLabel: '冷饮'),
  AtlasPin(id: 'fdr_teh', x: 0.380, y: 0.150, wordId: 'teh', shortLabel: '茶；热茶', kind: AtlasPinKind.label, displayName: 'Teh', badgeLabel: '热饮', isMinor: true),
  AtlasPin(id: 'fdr_kopi', x: 0.837, y: 0.150, wordId: 'kopi', shortLabel: '咖啡', kind: AtlasPinKind.label, displayName: 'Kopi', badgeLabel: '热饮', isMinor: true),
  AtlasPin(id: 'fdr_susu', x: 0.145, y: 0.855, wordId: 'susu', shortLabel: '牛奶', kind: AtlasPinKind.label, displayName: 'Susu', badgeLabel: '饮品', isMinor: true),
  AtlasPin(id: 'fdr_kelapa', x: 0.593, y: 0.855, wordId: 'es kelapa muda', shortLabel: '嫩椰冰饮', kind: AtlasPinKind.label, displayName: 'Es Kelapa Muda', badgeLabel: '冷饮'),
  AtlasPin(id: 'fdr_jus', x: 0.363, y: 0.938, wordId: 'jus alpukat', shortLabel: '牛油果奶昔', kind: AtlasPinKind.label, displayName: 'Jus Alpukat', badgeLabel: '冷饮'),
  AtlasPin(id: 'fdr_cendol', x: 0.821, y: 0.938, wordId: 'es cendol', shortLabel: '煎蕊冰', kind: AtlasPinKind.label, displayName: 'Es Cendol', badgeLabel: '甜冰'),
];

const List<_FdLeader> _kDrinksAnchors = [
  (px: 0.145, py: 0.062, ax: 0.145, ay: 0.209, top: true, minor: false), // air mineral
  (px: 0.624, py: 0.062, ax: 0.624, ay: 0.246, top: true, minor: false), // es teh
  (px: 0.380, py: 0.150, ax: 0.380, ay: 0.312, top: true, minor: true), // teh
  (px: 0.837, py: 0.150, ax: 0.837, ay: 0.306, top: true, minor: true), // kopi
  (px: 0.145, py: 0.855, ax: 0.145, ay: 0.788, top: false, minor: true), // susu
  (px: 0.593, py: 0.855, ax: 0.593, ay: 0.788, top: false, minor: false), // es kelapa muda
  (px: 0.363, py: 0.938, ax: 0.363, ay: 0.788, top: false, minor: false), // jus alpukat
  (px: 0.821, py: 0.938, ax: 0.821, ay: 0.788, top: false, minor: false), // es cendol
];

class _FoodCalloutPainter extends CustomPainter {
  const _FoodCalloutPainter({
    required this.anchors,
    required this.k,
    required this.isLight,
  });

  final List<_FdLeader> anchors;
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
      final lp = Paint()
        ..color = lineColor
        ..strokeWidth = 0.95
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      canvas.drawLine(pStart, pEnd, lp);

      final dotColor = a.minor ? k.nFaint2 : k.brand;
      canvas.drawCircle(pEnd, 3.8, Paint()..color = k.surface);
      canvas.drawCircle(pEnd, 2.5, Paint()..color = dotColor);
    }
  }

  @override
  bool shouldRepaint(covariant _FoodCalloutPainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}
