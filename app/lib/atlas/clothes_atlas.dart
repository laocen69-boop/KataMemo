library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 日常穿搭与印尼服饰场景图解（绑定 `top_服饰穿着`）。
///
/// 3 视角教学陈列图（全图面纯印尼语标签与图例，亮暗双模式自适应）：
/// - 视角 1「日常」（`Pakaian`）：8 件核心衣物（`kaus`/`kemeja`/`jaket`/`sweter`/`celana panjang`/`celana pendek`/`rok`/`gaun`）；
/// - 视角 2「鞋配」（`Aksesori`）：8 件鞋帽配饰（`topi`/`kacamata`/`jam tangan`/`sabuk`/`kaus kaki`/`sepatu`/`sandal`/`tas`）；
/// - 视角 3「印尼」（`Busana ID`）：8 件印尼经典与礼拜服饰（`peci`/`belangkon`/`jilbab`/`selendang`/`batik`/`baju koko`/`kebaya`/`sarung`）。
final SceneAtlas kClothesAtlas = SceneAtlas(
  id: 'id_clothing',
  bookId: 'top_服饰穿着',
  title: '日常穿搭与服饰',
  subtitle: '日常衣物 · 鞋帽配饰 · 印尼传统服饰（纯印尼语图面）',
  sourceNote: '无文字服装教学插画（融入印尼特色 peci、belangkon、jilbab、batik、baju koko、kebaya、sarung，按 KBBI 规范词形标注）',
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
    AtlasViewSpec(
      id: 'accessories',
      label: '鞋配',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/clothes_accessories.png',
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Detail',
      painterBuilder: (ctx) => _ClothesCalloutPainter(
        anchors: _kAccessoriesAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kAccessoriesPins,
    ),
    AtlasViewSpec(
      id: 'indonesian',
      label: '印尼',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/clothes_indonesian.png',
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Khas ID',
      painterBuilder: (ctx) => _ClothesCalloutPainter(
        anchors: _kIndonesianAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kIndonesianPins,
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

// ── 视角 2：鞋帽配饰（8 词，4 上 + 4 下，垂直一一对应）──
const List<AtlasPin> _kAccessoriesPins = [
  // 上排
  AtlasPin(id: 'ca_topi', x: 0.155, y: 0.065, wordId: 'topi', shortLabel: '帽子', kind: AtlasPinKind.label, displayName: 'Topi', badgeLabel: '配饰'),
  AtlasPin(id: 'ca_jamt', x: 0.62, y: 0.065, wordId: 'jam tangan', shortLabel: '手表', kind: AtlasPinKind.label, displayName: 'Jam Tangan', badgeLabel: '配饰'),
  AtlasPin(id: 'ca_kaca', x: 0.39, y: 0.155, wordId: 'kacamata', shortLabel: '眼镜', kind: AtlasPinKind.label, displayName: 'Kacamata', badgeLabel: '配饰', isMinor: true),
  AtlasPin(id: 'ca_sabuk', x: 0.845, y: 0.155, wordId: 'sabuk', shortLabel: '腰带；皮带', kind: AtlasPinKind.label, displayName: 'Sabuk', badgeLabel: '配饰', isMinor: true),
  // 下排
  AtlasPin(id: 'ca_kaki', x: 0.16, y: 0.845, wordId: 'kaus kaki', shortLabel: '袜子；长袜', kind: AtlasPinKind.label, displayName: 'Kaus Kaki', badgeLabel: '鞋袜', isMinor: true),
  AtlasPin(id: 'ca_sandal', x: 0.62, y: 0.845, wordId: 'sandal', shortLabel: '凉鞋；拖鞋', kind: AtlasPinKind.label, displayName: 'Sandal', badgeLabel: '鞋袜'),
  AtlasPin(id: 'ca_sepatu', x: 0.39, y: 0.935, wordId: 'sepatu', shortLabel: '鞋子', kind: AtlasPinKind.label, displayName: 'Sepatu', badgeLabel: '鞋袜'),
  AtlasPin(id: 'ca_tas', x: 0.85, y: 0.935, wordId: 'tas', shortLabel: '包；袋子', kind: AtlasPinKind.label, displayName: 'Tas', badgeLabel: '包袋'),
];

const List<_CloLeader> _kAccessoriesAnchors = [
  (px: 0.155, py: 0.065, ax: 0.160, ay: 0.335, top: true, minor: false), // topi
  (px: 0.62, py: 0.065, ax: 0.618, ay: 0.330, top: true, minor: false), // jam tangan
  (px: 0.39, py: 0.155, ax: 0.392, ay: 0.340, top: true, minor: true), // kacamata
  (px: 0.845, py: 0.155, ax: 0.850, ay: 0.355, top: true, minor: true), // sabuk
  (px: 0.16, py: 0.845, ax: 0.155, ay: 0.660, top: false, minor: true), // kaus kaki
  (px: 0.62, py: 0.845, ax: 0.625, ay: 0.655, top: false, minor: false), // sandal
  (px: 0.39, py: 0.935, ax: 0.390, ay: 0.670, top: false, minor: false), // sepatu
  (px: 0.85, py: 0.935, ax: 0.848, ay: 0.665, top: false, minor: false), // tas
];

// ── 视角 3：印尼传统与礼拜服饰（8 词，4 上 + 4 下，垂直一一对应）──
const List<AtlasPin> _kIndonesianPins = [
  // 上排
  AtlasPin(id: 'ci_peci', x: 0.165, y: 0.065, wordId: 'peci', shortLabel: '无檐绒帽（印尼男帽）', kind: AtlasPinKind.label, displayName: 'Peci', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'ci_jilbab', x: 0.615, y: 0.065, wordId: 'jilbab', shortLabel: '穆斯林头巾；希贾布', kind: AtlasPinKind.label, displayName: 'Jilbab', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'ci_blang', x: 0.395, y: 0.155, wordId: 'belangkon', shortLabel: '布朗空帽（爪哇蜡染男帽）', kind: AtlasPinKind.label, displayName: 'Belangkon', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'ci_selen', x: 0.83, y: 0.155, wordId: 'selendang', shortLabel: '披巾；纱巾', kind: AtlasPinKind.label, displayName: 'Selendang', badgeLabel: '印尼特色', isMinor: true),
  // 下排
  AtlasPin(id: 'ci_batik', x: 0.165, y: 0.845, wordId: 'batik', shortLabel: '蜡染；蜡染衫', kind: AtlasPinKind.label, displayName: 'Batik', badgeLabel: '印尼特色'),
  AtlasPin(id: 'ci_kebaya', x: 0.615, y: 0.845, wordId: 'kebaya', shortLabel: '卡巴雅（传统女式长袖上衣）', kind: AtlasPinKind.label, displayName: 'Kebaya', badgeLabel: '印尼特色'),
  AtlasPin(id: 'ci_koko', x: 0.39, y: 0.935, wordId: 'baju koko', shortLabel: '立领穆斯林男上衣', kind: AtlasPinKind.label, displayName: 'Baju Koko', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'ci_sarung', x: 0.84, y: 0.935, wordId: 'sarung', shortLabel: '纱笼', kind: AtlasPinKind.label, displayName: 'Sarung', badgeLabel: '印尼特色'),
];

const List<_CloLeader> _kIndonesianAnchors = [
  (px: 0.165, py: 0.065, ax: 0.165, ay: 0.335, top: true, minor: true), // peci
  (px: 0.615, py: 0.065, ax: 0.615, ay: 0.330, top: true, minor: true), // jilbab
  (px: 0.395, py: 0.155, ax: 0.390, ay: 0.335, top: true, minor: true), // belangkon
  (px: 0.83, py: 0.155, ax: 0.835, ay: 0.330, top: true, minor: true), // selendang
  (px: 0.165, py: 0.845, ax: 0.165, ay: 0.660, top: false, minor: false), // batik
  (px: 0.615, py: 0.845, ax: 0.620, ay: 0.655, top: false, minor: false), // kebaya
  (px: 0.39, py: 0.935, ax: 0.390, ay: 0.655, top: false, minor: true), // baju koko
  (px: 0.84, py: 0.935, ax: 0.835, ay: 0.660, top: false, minor: false), // sarung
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
