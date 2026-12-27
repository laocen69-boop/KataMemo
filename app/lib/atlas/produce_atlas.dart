library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 热带果蔬与香料场景图解（绑定 `topc_水果`，同时通过别名联动 `topc_蔬菜作物`）。
///
/// 4 视角植物学教学陈列图（全图面纯印尼语标签与图例，亮暗双模式自适应）：
/// - 视角 1「热带」（`Buah Tropis`）：榴莲、红毛丹、山竹、蛇皮果、菠萝蜜、杨桃、木瓜、椰子（8 词）；
/// - 视角 2「水果」（`Buah Umum`）：香蕉、芒果、西瓜、菠萝、橙子、苹果、葡萄、牛油果（8 词）；
/// - 视角 3「蔬菜」（`Sayuran`）：胡萝卜、土豆、番茄、西兰花、卷心菜、茄子、黄瓜、玉米（8 词）；
/// - 视角 4「香料」（`Sayur & Bumbu`）：菠菜、空心菜、长豆角、南瓜、辣椒、红葱、大蒜、生姜（8 词）。
final SceneAtlas kProduceAtlas = SceneAtlas(
  id: 'id_produce',
  bookId: 'topc_水果',
  title: '热带果蔬与香料',
  subtitle: '热带水果 · 常见水果 · 蔬菜 · 印尼香料（纯印尼语图面）',
  sourceNote: '无文字教学插画（融入印尼代表果蔬与 bumbu 香料，按 KBBI 规范词形标注）',
  views: [
    AtlasViewSpec(
      id: 'tropical',
      label: '热带',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/fruit_tropical.png',
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Khas ID',
      painterBuilder: (ctx) => _ProduceCalloutPainter(
        anchors: _kTropAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kTropPins,
    ),
    AtlasViewSpec(
      id: 'common_fruit',
      label: '水果',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/fruit_common.png',
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Detail',
      painterBuilder: (ctx) => _ProduceCalloutPainter(
        anchors: _kFruitAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kFruitPins,
    ),
    AtlasViewSpec(
      id: 'veg',
      label: '蔬菜',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/veg_common.png',
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Detail',
      painterBuilder: (ctx) => _ProduceCalloutPainter(
        anchors: _kVegAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kVegPins,
    ),
    AtlasViewSpec(
      id: 'herbs',
      label: '香料',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/veg_herbs.png',
      primaryLegendLabel: 'Sayur',
      minorLegendLabel: 'Bumbu',
      painterBuilder: (ctx) => _ProduceCalloutPainter(
        anchors: _kHerbsAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kHerbsPins,
    ),
  ],
);

typedef _PrLeader = ({double px, double py, double ax, double ay, bool top, bool minor});

// ── 视角 1：印尼热带水果（8 词）──
const List<AtlasPin> _kTropPins = [
  AtlasPin(id: 'ft_durian', x: 0.16, y: 0.065, wordId: 'durian', shortLabel: '榴莲', kind: AtlasPinKind.label, displayName: 'Durian', badgeLabel: '热带水果', isMinor: true),
  AtlasPin(id: 'ft_manggis', x: 0.615, y: 0.065, wordId: 'manggis', shortLabel: '山竹', kind: AtlasPinKind.label, displayName: 'Manggis', badgeLabel: '热带水果', isMinor: true),
  AtlasPin(id: 'ft_ramb', x: 0.39, y: 0.155, wordId: 'rambutan', shortLabel: '红毛丹', kind: AtlasPinKind.label, displayName: 'Rambutan', badgeLabel: '热带水果', isMinor: true),
  AtlasPin(id: 'ft_salak', x: 0.84, y: 0.155, wordId: 'salak', shortLabel: '蛇皮果', kind: AtlasPinKind.label, displayName: 'Salak', badgeLabel: '热带水果', isMinor: true),
  AtlasPin(id: 'ft_nangka', x: 0.16, y: 0.845, wordId: 'nangka', shortLabel: '菠萝蜜', kind: AtlasPinKind.label, displayName: 'Nangka', badgeLabel: '热带水果', isMinor: true),
  AtlasPin(id: 'ft_pepaya', x: 0.61, y: 0.845, wordId: 'pepaya', shortLabel: '木瓜', kind: AtlasPinKind.label, displayName: 'Pepaya', badgeLabel: '热带水果'),
  AtlasPin(id: 'ft_belim', x: 0.385, y: 0.935, wordId: 'belimbing', shortLabel: '杨桃', kind: AtlasPinKind.label, displayName: 'Belimbing', badgeLabel: '热带水果', isMinor: true),
  AtlasPin(id: 'ft_kelapa', x: 0.84, y: 0.935, wordId: 'kelapa', shortLabel: '椰子', kind: AtlasPinKind.label, displayName: 'Kelapa', badgeLabel: '热带水果'),
];

const List<_PrLeader> _kTropAnchors = [
  (px: 0.16, py: 0.065, ax: 0.160, ay: 0.340, top: true, minor: true), // durian
  (px: 0.615, py: 0.065, ax: 0.615, ay: 0.365, top: true, minor: true), // manggis
  (px: 0.39, py: 0.155, ax: 0.388, ay: 0.355, top: true, minor: true), // rambutan
  (px: 0.84, py: 0.155, ax: 0.835, ay: 0.355, top: true, minor: true), // salak
  (px: 0.16, py: 0.845, ax: 0.158, ay: 0.665, top: false, minor: true), // nangka
  (px: 0.61, py: 0.845, ax: 0.612, ay: 0.665, top: false, minor: false), // pepaya
  (px: 0.385, py: 0.935, ax: 0.385, ay: 0.665, top: false, minor: true), // belimbing
  (px: 0.84, py: 0.935, ax: 0.835, ay: 0.675, top: false, minor: false), // kelapa
];

// ── 视角 2：常见水果（8 词）──
const List<AtlasPin> _kFruitPins = [
  AtlasPin(id: 'fc_pisang', x: 0.155, y: 0.065, wordId: 'pisang', shortLabel: '香蕉', kind: AtlasPinKind.label, displayName: 'Pisang', badgeLabel: '水果'),
  AtlasPin(id: 'fc_semang', x: 0.63, y: 0.065, wordId: 'semangka', shortLabel: '西瓜', kind: AtlasPinKind.label, displayName: 'Semangka', badgeLabel: '水果'),
  AtlasPin(id: 'fc_mangga', x: 0.39, y: 0.155, wordId: 'mangga', shortLabel: '芒果', kind: AtlasPinKind.label, displayName: 'Mangga', badgeLabel: '水果'),
  AtlasPin(id: 'fc_nanas', x: 0.855, y: 0.155, wordId: 'nanas', shortLabel: '菠萝；凤梨', kind: AtlasPinKind.label, displayName: 'Nanas', badgeLabel: '水果'),
  AtlasPin(id: 'fc_jeruk', x: 0.155, y: 0.845, wordId: 'jeruk', shortLabel: '橙子；柑橘', kind: AtlasPinKind.label, displayName: 'Jeruk', badgeLabel: '水果'),
  AtlasPin(id: 'fc_anggur', x: 0.63, y: 0.845, wordId: 'anggur', shortLabel: '葡萄；葡萄酒', kind: AtlasPinKind.label, displayName: 'Anggur', badgeLabel: '水果'),
  AtlasPin(id: 'fc_apel', x: 0.395, y: 0.935, wordId: 'apel', shortLabel: '苹果', kind: AtlasPinKind.label, displayName: 'Apel', badgeLabel: '水果'),
  AtlasPin(id: 'fc_alpu', x: 0.86, y: 0.935, wordId: 'alpukat', shortLabel: '牛油果；鳄梨', kind: AtlasPinKind.label, displayName: 'Alpukat', badgeLabel: '水果', isMinor: true),
];

const List<_PrLeader> _kFruitAnchors = [
  (px: 0.155, py: 0.065, ax: 0.155, ay: 0.365, top: true, minor: false), // pisang
  (px: 0.63, py: 0.065, ax: 0.632, ay: 0.375, top: true, minor: false), // semangka
  (px: 0.39, py: 0.155, ax: 0.388, ay: 0.365, top: true, minor: false), // mangga
  (px: 0.855, py: 0.155, ax: 0.860, ay: 0.385, top: true, minor: false), // nanas
  (px: 0.155, py: 0.845, ax: 0.152, ay: 0.665, top: false, minor: false), // jeruk
  (px: 0.63, py: 0.845, ax: 0.632, ay: 0.655, top: false, minor: false), // anggur
  (px: 0.395, py: 0.935, ax: 0.395, ay: 0.665, top: false, minor: false), // apel
  (px: 0.86, py: 0.935, ax: 0.865, ay: 0.665, top: false, minor: true), // alpukat
];

// ── 视角 3：常见蔬菜（8 词）──
const List<AtlasPin> _kVegPins = [
  AtlasPin(id: 'vc_wortel', x: 0.16, y: 0.065, wordId: 'wortel', shortLabel: '胡萝卜', kind: AtlasPinKind.label, displayName: 'Wortel', badgeLabel: '蔬菜'),
  AtlasPin(id: 'vc_tomat', x: 0.62, y: 0.065, wordId: 'tomat', shortLabel: '西红柿；番茄', kind: AtlasPinKind.label, displayName: 'Tomat', badgeLabel: '蔬菜'),
  AtlasPin(id: 'vc_kent', x: 0.39, y: 0.155, wordId: 'kentang', shortLabel: '土豆；马铃薯', kind: AtlasPinKind.label, displayName: 'Kentang', badgeLabel: '蔬菜'),
  AtlasPin(id: 'vc_brok', x: 0.845, y: 0.155, wordId: 'brokoli', shortLabel: '西兰花', kind: AtlasPinKind.label, displayName: 'Brokoli', badgeLabel: '蔬菜', isMinor: true),
  AtlasPin(id: 'vc_kubis', x: 0.16, y: 0.845, wordId: 'kubis', shortLabel: '卷心菜；包菜', kind: AtlasPinKind.label, displayName: 'Kubis', badgeLabel: '蔬菜'),
  AtlasPin(id: 'vc_timun', x: 0.615, y: 0.845, wordId: 'mentimun', shortLabel: '黄瓜（口语亦作 timun）', kind: AtlasPinKind.label, displayName: 'Mentimun', badgeLabel: '蔬菜'),
  AtlasPin(id: 'vc_terung', x: 0.395, y: 0.935, wordId: 'terung', shortLabel: '茄子（标准写法）', kind: AtlasPinKind.label, displayName: 'Terung', badgeLabel: '蔬菜'),
  AtlasPin(id: 'vc_jagung', x: 0.84, y: 0.935, wordId: 'jagung', shortLabel: '玉米', kind: AtlasPinKind.label, displayName: 'Jagung', badgeLabel: '蔬菜'),
];

const List<_PrLeader> _kVegAnchors = [
  (px: 0.16, py: 0.065, ax: 0.160, ay: 0.365, top: true, minor: false), // wortel
  (px: 0.62, py: 0.065, ax: 0.618, ay: 0.355, top: true, minor: false), // tomat
  (px: 0.39, py: 0.155, ax: 0.388, ay: 0.365, top: true, minor: false), // kentang
  (px: 0.845, py: 0.155, ax: 0.845, ay: 0.340, top: true, minor: true), // brokoli
  (px: 0.16, py: 0.845, ax: 0.160, ay: 0.660, top: false, minor: false), // kubis
  (px: 0.615, py: 0.845, ax: 0.615, ay: 0.665, top: false, minor: false), // mentimun
  (px: 0.395, py: 0.935, ax: 0.395, ay: 0.665, top: false, minor: false), // terung
  (px: 0.84, py: 0.935, ax: 0.840, ay: 0.660, top: false, minor: false), // jagung
];

// ── 视角 4：印尼家常叶菜与香料 bumbu（8 词）──
const List<AtlasPin> _kHerbsPins = [
  AtlasPin(id: 'vh_bayam', x: 0.155, y: 0.065, wordId: 'bayam', shortLabel: '菠菜；苋菜', kind: AtlasPinKind.label, displayName: 'Bayam', badgeLabel: '叶菜'),
  AtlasPin(id: 'vh_kacang', x: 0.615, y: 0.065, wordId: 'kacang panjang', shortLabel: '长豆角；豇豆', kind: AtlasPinKind.label, displayName: 'Kacang Panjang', badgeLabel: '蔬菜'),
  AtlasPin(id: 'vh_kangk', x: 0.39, y: 0.155, wordId: 'kangkung', shortLabel: '空心菜（印尼国民蔬菜）', kind: AtlasPinKind.label, displayName: 'Kangkung', badgeLabel: '叶菜'),
  AtlasPin(id: 'vh_labu', x: 0.845, y: 0.155, wordId: 'labu', shortLabel: '南瓜；葫芦', kind: AtlasPinKind.label, displayName: 'Labu', badgeLabel: '蔬菜'),
  AtlasPin(id: 'vh_cabai', x: 0.16, y: 0.845, wordId: 'cabai', shortLabel: '辣椒', kind: AtlasPinKind.label, displayName: 'Cabai', badgeLabel: '香料', isMinor: true),
  AtlasPin(id: 'vh_bputih', x: 0.615, y: 0.845, wordId: 'bawang putih', shortLabel: '大蒜', kind: AtlasPinKind.label, displayName: 'Bawang Putih', badgeLabel: '香料', isMinor: true),
  AtlasPin(id: 'vh_bmerah', x: 0.39, y: 0.935, wordId: 'bawang merah', shortLabel: '红葱头（印尼菜灵魂）', kind: AtlasPinKind.label, displayName: 'Bawang Merah', badgeLabel: '香料', isMinor: true),
  AtlasPin(id: 'vh_jahe', x: 0.845, y: 0.935, wordId: 'jahe', shortLabel: '生姜', kind: AtlasPinKind.label, displayName: 'Jahe', badgeLabel: '香料', isMinor: true),
];

const List<_PrLeader> _kHerbsAnchors = [
  (px: 0.155, py: 0.065, ax: 0.155, ay: 0.335, top: true, minor: false), // bayam
  (px: 0.615, py: 0.065, ax: 0.618, ay: 0.355, top: true, minor: false), // kacang panjang
  (px: 0.39, py: 0.155, ax: 0.390, ay: 0.340, top: true, minor: false), // kangkung
  (px: 0.845, py: 0.155, ax: 0.845, ay: 0.355, top: true, minor: false), // labu
  (px: 0.16, py: 0.845, ax: 0.165, ay: 0.665, top: false, minor: true), // cabai
  (px: 0.615, py: 0.845, ax: 0.618, ay: 0.675, top: false, minor: true), // bawang putih
  (px: 0.39, py: 0.935, ax: 0.390, ay: 0.675, top: false, minor: true), // bawang merah
  (px: 0.845, py: 0.935, ax: 0.845, ay: 0.670, top: false, minor: true), // jahe
];

class _ProduceCalloutPainter extends CustomPainter {
  const _ProduceCalloutPainter({
    required this.anchors,
    required this.k,
    required this.isLight,
  });

  final List<_PrLeader> anchors;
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
  bool shouldRepaint(covariant _ProduceCalloutPainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}
