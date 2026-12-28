library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 印尼香料与调料场景图解（绑定 `top_食材调料`）。
///
/// 3 视角易混对比陈列图（全图面纯印尼语标签与图例，亮暗双模式自适应）：
/// - 视角 1「根茎香叶」（`Rimpang & Daun`）：`kunyit`/`jahe`/`lengkuas`/`kencur`/`serai`/`daun salam`/`daun jeruk`/`pandan`（8 词，切面直观区分四大易混姜科根茎）；
/// - 视角 2「干香料」（`Rempah Kering`）：`kemiri`/`ketumbar`/`jintan`/`pala`/`cengkih`/`kayu manis`/`kapulaga`/`bunga lawang`（8 词）；
/// - 视角 3「酱料调味」（`Saus & Bumbu`）：`terasi`/`petis`/`kecap manis`/`kecap asin`/`sambal`/`santan`/`gula aren`/`asam jawa`（8 词）。
final SceneAtlas kSpicesAtlas = SceneAtlas(
  id: 'id_spices',
  bookId: 'top_食材调料',
  title: '香料与调料',
  subtitle: '易混根茎香叶 · 干香料 · 酱料调味（纯印尼语图面）',
  sourceNote: '无文字教学插画（按 KBBI 规范词形与切面特征标注；其余常见调料通过别名直连）',
  views: [
    AtlasViewSpec(
      id: 'rhizomes',
      label: '根茎香叶',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/spices_rhizomes.png',
      primaryLegendLabel: 'Rimpang',
      minorLegendLabel: 'Daun & Batang',
      painterBuilder: (ctx) => _SpicesCalloutPainter(
        anchors: _kRhizomesAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kRhizomesPins,
    ),
    AtlasViewSpec(
      id: 'dry',
      label: '干香料',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/spices_dry.png',
      primaryLegendLabel: 'Biji & Buah',
      minorLegendLabel: 'Rempah Utuh',
      painterBuilder: (ctx) => _SpicesCalloutPainter(
        anchors: _kDryAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kDryPins,
    ),
    AtlasViewSpec(
      id: 'sauces',
      label: '酱料调味',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/spices_sauces.png',
      primaryLegendLabel: 'Saus',
      minorLegendLabel: 'Bumbu Dasar',
      painterBuilder: (ctx) => _SpicesCalloutPainter(
        anchors: _kSaucesAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kSaucesPins,
    ),
  ],
);

typedef _SpLeader = ({double px, double py, double ax, double ay, bool top, bool minor});

// ── 视角 1：根茎香叶（8 词，4 上 + 4 下）──
const List<AtlasPin> _kRhizomesPins = [
  AtlasPin(id: 'sr_kunyit', x: 0.135, y: 0.082, wordId: 'kunyit', shortLabel: '姜黄（切面亮橙黄）', kind: AtlasPinKind.label, displayName: 'Kunyit', badgeLabel: '根茎'),
  AtlasPin(id: 'sr_lengkuas', x: 0.621, y: 0.082, wordId: 'lengkuas', shortLabel: '南姜（白粉红芽节）', kind: AtlasPinKind.label, displayName: 'Lengkuas', badgeLabel: '根茎'),
  AtlasPin(id: 'sr_jahe', x: 0.380, y: 0.180, wordId: 'jahe', shortLabel: '生姜（淡黄纤维肉）', kind: AtlasPinKind.label, displayName: 'Jahe', badgeLabel: '根茎'),
  AtlasPin(id: 'sr_kencur', x: 0.864, y: 0.180, wordId: 'kencur', shortLabel: '沙姜（褐皮雪白心）', kind: AtlasPinKind.label, displayName: 'Kencur', badgeLabel: '根茎'),
  AtlasPin(id: 'sr_serai', x: 0.134, y: 0.820, wordId: 'serai', shortLabel: '香茅；柠檬草', kind: AtlasPinKind.label, displayName: 'Serai', badgeLabel: '茎叶', isMinor: true),
  AtlasPin(id: 'sr_jeruk', x: 0.621, y: 0.820, wordId: 'daun jeruk', shortLabel: '青柠叶（葫芦双叶）', kind: AtlasPinKind.label, displayName: 'Daun Jeruk', badgeLabel: '香叶', isMinor: true),
  AtlasPin(id: 'sr_salam', x: 0.380, y: 0.918, wordId: 'daun salam', shortLabel: '印尼月桂叶', kind: AtlasPinKind.label, displayName: 'Daun Salam', badgeLabel: '香叶', isMinor: true),
  AtlasPin(id: 'sr_pandan', x: 0.864, y: 0.918, wordId: 'pandan', shortLabel: '斑斓叶', kind: AtlasPinKind.label, displayName: 'Pandan', badgeLabel: '香叶', isMinor: true),
];

const List<_SpLeader> _kRhizomesAnchors = [
  (px: 0.135, py: 0.082, ax: 0.135, ay: 0.299, top: true, minor: false), // kunyit
  (px: 0.621, py: 0.082, ax: 0.621, ay: 0.287, top: true, minor: false), // lengkuas
  (px: 0.380, py: 0.180, ax: 0.380, ay: 0.284, top: true, minor: false), // jahe
  (px: 0.864, py: 0.180, ax: 0.864, ay: 0.297, top: true, minor: false), // kencur
  (px: 0.134, py: 0.820, ax: 0.134, ay: 0.709, top: false, minor: true), // serai
  (px: 0.621, py: 0.820, ax: 0.621, ay: 0.704, top: false, minor: true), // daun jeruk
  (px: 0.380, py: 0.918, ax: 0.380, ay: 0.707, top: false, minor: true), // daun salam
  (px: 0.864, py: 0.918, ax: 0.864, ay: 0.713, top: false, minor: true), // pandan
];

// ── 视角 2：干香料（8 词，4 上 + 4 下）──
const List<AtlasPin> _kDryPins = [
  AtlasPin(id: 'sd_kemiri', x: 0.127, y: 0.088, wordId: 'kemiri', shortLabel: '石栗（奶油白坚果）', kind: AtlasPinKind.label, displayName: 'Kemiri', badgeLabel: '籽果'),
  AtlasPin(id: 'sd_jintan', x: 0.620, y: 0.088, wordId: 'jintan', shortLabel: '孜然；小茴香（细长）', kind: AtlasPinKind.label, displayName: 'Jintan', badgeLabel: '籽果'),
  AtlasPin(id: 'sd_ketumbar', x: 0.374, y: 0.186, wordId: 'ketumbar', shortLabel: '芫荽籽（圆粒）', kind: AtlasPinKind.label, displayName: 'Ketumbar', badgeLabel: '籽果'),
  AtlasPin(id: 'sd_pala', x: 0.866, y: 0.186, wordId: 'pala', shortLabel: '肉豆蔻（带红假种皮）', kind: AtlasPinKind.label, displayName: 'Pala', badgeLabel: '籽果'),
  AtlasPin(id: 'sd_cengkih', x: 0.127, y: 0.810, wordId: 'cengkih', shortLabel: '丁香（钉状花蕾）', kind: AtlasPinKind.label, displayName: 'Cengkih', badgeLabel: '干香料', isMinor: true),
  AtlasPin(id: 'sd_kapulaga', x: 0.620, y: 0.810, wordId: 'kapulaga', shortLabel: '豆蔻（淡绿棱荚）', kind: AtlasPinKind.label, displayName: 'Kapulaga', badgeLabel: '干香料', isMinor: true),
  AtlasPin(id: 'sd_kayu', x: 0.373, y: 0.912, wordId: 'kayu manis', shortLabel: '肉桂（树皮卷）', kind: AtlasPinKind.label, displayName: 'Kayu Manis', badgeLabel: '干香料', isMinor: true),
  AtlasPin(id: 'sd_lawang', x: 0.865, y: 0.912, wordId: 'bunga lawang', shortLabel: '八角', kind: AtlasPinKind.label, displayName: 'Bunga Lawang', badgeLabel: '干香料', isMinor: true),
];

const List<_SpLeader> _kDryAnchors = [
  (px: 0.127, py: 0.088, ax: 0.127, ay: 0.327, top: true, minor: false), // kemiri
  (px: 0.620, py: 0.088, ax: 0.620, ay: 0.330, top: true, minor: false), // jintan
  (px: 0.374, py: 0.186, ax: 0.374, ay: 0.318, top: true, minor: false), // ketumbar
  (px: 0.866, py: 0.186, ax: 0.866, ay: 0.323, top: true, minor: false), // pala
  (px: 0.127, py: 0.810, ax: 0.127, ay: 0.674, top: false, minor: true), // cengkih
  (px: 0.620, py: 0.810, ax: 0.620, ay: 0.673, top: false, minor: true), // kapulaga
  (px: 0.373, py: 0.912, ax: 0.373, ay: 0.679, top: false, minor: true), // kayu manis
  (px: 0.865, py: 0.912, ax: 0.865, ay: 0.680, top: false, minor: true), // bunga lawang
];

// ── 视角 3：酱料调味（8 词，4 上 + 4 下）──
const List<AtlasPin> _kSaucesPins = [
  AtlasPin(id: 'ss_terasi', x: 0.128, y: 0.082, wordId: 'terasi', shortLabel: '发酵虾酱块', kind: AtlasPinKind.label, displayName: 'Terasi', badgeLabel: '酱料'),
  AtlasPin(id: 'ss_kmanis', x: 0.627, y: 0.082, wordId: 'kecap manis', shortLabel: '甜酱油（浓黑偏甜）', kind: AtlasPinKind.label, displayName: 'Kecap Manis', badgeLabel: '酱料'),
  AtlasPin(id: 'ss_petis', x: 0.376, y: 0.182, wordId: 'petis', shortLabel: '黑稠虾酱', kind: AtlasPinKind.label, displayName: 'Petis', badgeLabel: '酱料'),
  AtlasPin(id: 'ss_kasin', x: 0.870, y: 0.182, wordId: 'kecap asin', shortLabel: '咸酱油（清薄琥珀）', kind: AtlasPinKind.label, displayName: 'Kecap Asin', badgeLabel: '酱料'),
  AtlasPin(id: 'ss_sambal', x: 0.127, y: 0.818, wordId: 'sambal', shortLabel: '辣椒酱', kind: AtlasPinKind.label, displayName: 'Sambal', badgeLabel: '基础调味', isMinor: true),
  AtlasPin(id: 'ss_gula', x: 0.626, y: 0.818, wordId: 'gula aren', shortLabel: '棕榈糖（饼状）', kind: AtlasPinKind.label, displayName: 'Gula Aren', badgeLabel: '基础调味', isMinor: true),
  AtlasPin(id: 'ss_santan', x: 0.376, y: 0.916, wordId: 'santan', shortLabel: '椰浆', kind: AtlasPinKind.label, displayName: 'Santan', badgeLabel: '基础调味', isMinor: true),
  AtlasPin(id: 'ss_asam', x: 0.862, y: 0.916, wordId: 'asam jawa', shortLabel: '罗望子酱', kind: AtlasPinKind.label, displayName: 'Asam Jawa', badgeLabel: '基础调味', isMinor: true),
];

const List<_SpLeader> _kSaucesAnchors = [
  (px: 0.128, py: 0.082, ax: 0.128, ay: 0.320, top: true, minor: false), // terasi
  (px: 0.627, py: 0.082, ax: 0.588, ay: 0.299, top: true, minor: false), // kecap manis
  (px: 0.376, py: 0.182, ax: 0.376, ay: 0.308, top: true, minor: false), // petis
  (px: 0.870, py: 0.182, ax: 0.870, ay: 0.299, top: true, minor: false), // kecap asin
  (px: 0.127, py: 0.818, ax: 0.127, ay: 0.698, top: false, minor: true), // sambal
  (px: 0.626, py: 0.818, ax: 0.626, ay: 0.701, top: false, minor: true), // gula aren
  (px: 0.376, py: 0.916, ax: 0.376, ay: 0.697, top: false, minor: true), // santan
  (px: 0.862, py: 0.916, ax: 0.870, ay: 0.694, top: false, minor: true), // asam jawa
];

class _SpicesCalloutPainter extends CustomPainter {
  const _SpicesCalloutPainter({
    required this.anchors,
    required this.k,
    required this.isLight,
  });

  final List<_SpLeader> anchors;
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
  bool shouldRepaint(covariant _SpicesCalloutPainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}
