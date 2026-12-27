library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'body_silhouettes.dart';
import 'scene_atlas.dart';

/// 身体部位场景图解（绑定 `top_身体部位`，`count=755`）。
///
/// 4 视角精准解剖标注（全图面纯印尼语标签与图例，亮暗双模式自适应）：
/// - 视角 1「正面」：Wikimedia Commons CC0 中立人体矢量轮廓（`body_silhouettes.dart`），零位图体积；
/// - 视角 2「背面」：Wikimedia Commons CC0 中立人体背面矢量轮廓（含臀沟轮廓），零位图体积；
/// - 视角 3「五官」：透明底医学风无文字正面头像参考图（`body_face.png`，22 KB）；
/// - 视角 4「内脏」：透明底医学风无文字内脏结构参考图（`body_organs.png`，37 KB）。
final SceneAtlas kBodyAtlas = SceneAtlas(
  id: 'id_body_parts',
  bookId: 'top_身体部位',
  title: '身体部位',
  subtitle: '正面 · 背面 · 五官 · 内脏（纯印尼语图面）',
  sourceNote: '正/背面轮廓源自 Wikimedia Commons CC0 矢量图；五官与内脏为无文字教学矢量插画（按标准解剖位置与 KBBI 规范词形标注）',
  views: [
    AtlasViewSpec(
      id: 'front',
      label: '正面',
      aspectRatio: 0.92,
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Bagian Lain',
      painterBuilder: (ctx) => _SilhouetteCalloutPainter(
        paths: kBodyFrontPaths,
        figAspect: kBodyFrontAspect,
        anchors: _kFrontAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kFrontPins,
    ),
    AtlasViewSpec(
      id: 'back',
      label: '背面',
      aspectRatio: 0.92,
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Bagian Lain',
      painterBuilder: (ctx) => _SilhouetteCalloutPainter(
        paths: kBodyBackPaths,
        figAspect: kBodyBackAspect,
        anchors: _kBackAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kBackPins,
    ),
    AtlasViewSpec(
      id: 'face',
      label: '五官',
      aspectRatio: 0.92,
      assetPath: 'assets/atlas/body_face.png',
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Detail',
      painterBuilder: (ctx) => _OverlayCalloutPainter(
        anchors: _kFaceAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kFacePins,
    ),
    AtlasViewSpec(
      id: 'organs',
      label: '内脏',
      aspectRatio: 0.92,
      assetPath: 'assets/atlas/body_organs.png',
      primaryLegendLabel: 'Organ Inti',
      minorLegendLabel: 'Organ Lain',
      painterBuilder: (ctx) => _OverlayCalloutPainter(
        anchors: _kOrganAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kOrganPins,
    ),
  ],
);

typedef _LeaderSpec = ({double px, double py, double ax, double ay, bool left, bool minor});

// 正面 silhouette figHeight = 0.92 * h, centered in 0.92 canvas (figW = 0.465 * h = 0.505 * w -> x=0.248..0.752, y=0.04..0.96)
Offset _silPt(double sx, double sy, double figAspect, double viewAspect) {
  const figH = 0.92;
  const oy = (1.0 - figH) / 2;
  final figW = figH * figAspect / viewAspect;
  final ox = (1.0 - figW) / 2;
  return Offset(ox + sx * figW, oy + sy * figH);
}

// ── 视角 1：正面（13 词）──
const List<AtlasPin> _kFrontPins = [
  // 左列
  AtlasPin(id: 'bf_rambut', x: 0.145, y: 0.10, wordId: 'rambut', shortLabel: '头发；毛发', kind: AtlasPinKind.label, displayName: 'Rambut', badgeLabel: '头部'),
  AtlasPin(id: 'bf_wajah', x: 0.145, y: 0.255, wordId: 'wajah', shortLabel: '脸；面容（较正式）', kind: AtlasPinKind.label, displayName: 'Wajah', badgeLabel: '头部'),
  AtlasPin(id: 'bf_bahu', x: 0.145, y: 0.41, wordId: 'bahu', shortLabel: '肩；肩膀', kind: AtlasPinKind.label, displayName: 'Bahu', badgeLabel: '上身'),
  AtlasPin(id: 'bf_siku', x: 0.145, y: 0.565, wordId: 'siku', shortLabel: '手肘', kind: AtlasPinKind.label, displayName: 'Siku', badgeLabel: '上肢', isMinor: true),
  AtlasPin(id: 'bf_tangan', x: 0.145, y: 0.72, wordId: 'tangan', shortLabel: '手；手臂', kind: AtlasPinKind.label, displayName: 'Tangan', badgeLabel: '上肢'),
  AtlasPin(id: 'bf_lutut', x: 0.145, y: 0.875, wordId: 'lutut', shortLabel: '膝盖', kind: AtlasPinKind.label, displayName: 'Lutut', badgeLabel: '下肢'),
  // 右列（7 项均匀分布）
  AtlasPin(id: 'bf_kepala', x: 0.855, y: 0.085, wordId: 'kepala', shortLabel: '头；首领', kind: AtlasPinKind.label, displayName: 'Kepala', badgeLabel: '头部'),
  AtlasPin(id: 'bf_leher', x: 0.855, y: 0.22, wordId: 'leher', shortLabel: '脖子；颈部', kind: AtlasPinKind.label, displayName: 'Leher', badgeLabel: '上身'),
  AtlasPin(id: 'bf_dada', x: 0.855, y: 0.355, wordId: 'dada', shortLabel: '胸部；胸膛', kind: AtlasPinKind.label, displayName: 'Dada', badgeLabel: '上身'),
  AtlasPin(id: 'bf_perut', x: 0.855, y: 0.49, wordId: 'perut', shortLabel: '肚子；腹部', kind: AtlasPinKind.label, displayName: 'Perut', badgeLabel: '上身'),
  AtlasPin(id: 'bf_paha', x: 0.855, y: 0.625, wordId: 'paha', shortLabel: '大腿', kind: AtlasPinKind.label, displayName: 'Paha', badgeLabel: '下肢', isMinor: true),
  AtlasPin(id: 'bf_kaki', x: 0.855, y: 0.76, wordId: 'kaki', shortLabel: '脚；腿', kind: AtlasPinKind.label, displayName: 'Kaki', badgeLabel: '下肢'),
  AtlasPin(id: 'bf_jarikaki', x: 0.855, y: 0.895, wordId: 'jari kaki', shortLabel: '脚趾', kind: AtlasPinKind.label, displayName: 'Jari Kaki', badgeLabel: '足部', isMinor: true),
];

final List<_LeaderSpec> _kFrontAnchors = [
  _makeSilLeader(0.145, 0.10, 0.45, 0.025, true, false, kBodyFrontAspect), // rambut
  _makeSilLeader(0.145, 0.255, 0.46, 0.075, true, false, kBodyFrontAspect), // wajah
  _makeSilLeader(0.145, 0.41, 0.30, 0.175, true, false, kBodyFrontAspect), // bahu
  _makeSilLeader(0.145, 0.565, 0.19, 0.345, true, true, kBodyFrontAspect), // siku
  _makeSilLeader(0.145, 0.72, 0.11, 0.495, true, false, kBodyFrontAspect), // tangan
  _makeSilLeader(0.145, 0.875, 0.37, 0.715, true, false, kBodyFrontAspect), // lutut
  _makeSilLeader(0.855, 0.085, 0.57, 0.045, false, false, kBodyFrontAspect), // kepala
  _makeSilLeader(0.855, 0.22, 0.55, 0.130, false, false, kBodyFrontAspect), // leher
  _makeSilLeader(0.855, 0.355, 0.56, 0.240, false, false, kBodyFrontAspect), // dada
  _makeSilLeader(0.855, 0.49, 0.55, 0.365, false, false, kBodyFrontAspect), // perut
  _makeSilLeader(0.855, 0.625, 0.62, 0.570, false, true, kBodyFrontAspect), // paha
  _makeSilLeader(0.855, 0.76, 0.61, 0.945, false, false, kBodyFrontAspect), // kaki
  _makeSilLeader(0.855, 0.895, 0.62, 0.985, false, true, kBodyFrontAspect), // jari kaki
];

// ── 视角 2：背面（12 词）──
const List<AtlasPin> _kBackPins = [
  // 左列（7 项均匀分布，含后脑勺与膝窝）
  AtlasPin(id: 'bb_bkepala', x: 0.19, y: 0.085, wordId: 'belakang kepala', shortLabel: '后脑勺；脑后', kind: AtlasPinKind.label, displayName: 'Belakang Kepala', badgeLabel: '头部', isMinor: true),
  AtlasPin(id: 'bb_tengkuk', x: 0.145, y: 0.22, wordId: 'tengkuk', shortLabel: '后颈；项部', kind: AtlasPinKind.label, displayName: 'Tengkuk', badgeLabel: '颈背', isMinor: true),
  AtlasPin(id: 'bb_pundak', x: 0.145, y: 0.355, wordId: 'pundak', shortLabel: '肩膀', kind: AtlasPinKind.label, displayName: 'Pundak', badgeLabel: '上背'),
  AtlasPin(id: 'bb_lengan', x: 0.145, y: 0.49, wordId: 'lengan', shortLabel: '胳膊；手臂', kind: AtlasPinKind.label, displayName: 'Lengan', badgeLabel: '上肢'),
  AtlasPin(id: 'bb_pantat', x: 0.145, y: 0.625, wordId: 'pantat', shortLabel: '屁股；臀部', kind: AtlasPinKind.label, displayName: 'Pantat', badgeLabel: '臀部', isMinor: true),
  AtlasPin(id: 'bb_blutut', x: 0.16, y: 0.76, wordId: 'belakang lutut', shortLabel: '膝窝；膝盖后侧', kind: AtlasPinKind.label, displayName: 'Belakang Lutut', badgeLabel: '下肢', isMinor: true),
  AtlasPin(id: 'bb_betis', x: 0.145, y: 0.895, wordId: 'betis', shortLabel: '小腿；腓肠', kind: AtlasPinKind.label, displayName: 'Betis', badgeLabel: '下肢'),
  // 右列
  AtlasPin(id: 'bb_punggung', x: 0.855, y: 0.14, wordId: 'punggung', shortLabel: '背部；脊背', kind: AtlasPinKind.label, displayName: 'Punggung', badgeLabel: '背部'),
  AtlasPin(id: 'bb_ketiak', x: 0.855, y: 0.315, wordId: 'ketiak', shortLabel: '腋窝', kind: AtlasPinKind.label, displayName: 'Ketiak', badgeLabel: '腋下', isMinor: true),
  AtlasPin(id: 'bb_pinggang', x: 0.855, y: 0.49, wordId: 'pinggang', shortLabel: '腰；腰部', kind: AtlasPinKind.label, displayName: 'Pinggang', badgeLabel: '腰部'),
  AtlasPin(id: 'bb_tumit', x: 0.855, y: 0.665, wordId: 'tumit', shortLabel: '脚后跟；踵部', kind: AtlasPinKind.label, displayName: 'Tumit', badgeLabel: '足部'),
  AtlasPin(id: 'bb_telapak', x: 0.855, y: 0.84, wordId: 'telapak kaki', shortLabel: '脚掌；足底', kind: AtlasPinKind.label, displayName: 'Telapak Kaki', badgeLabel: '足部', isMinor: true),
];

final List<_LeaderSpec> _kBackAnchors = [
  _makeSilLeader(0.19, 0.085, 0.47, 0.055, true, true, kBodyBackAspect), // belakang kepala
  _makeSilLeader(0.145, 0.22, 0.45, 0.115, true, true, kBodyBackAspect), // tengkuk
  _makeSilLeader(0.145, 0.355, 0.30, 0.175, true, false, kBodyBackAspect), // pundak
  _makeSilLeader(0.145, 0.49, 0.225, 0.255, true, false, kBodyBackAspect), // lengan
  _makeSilLeader(0.145, 0.625, 0.41, 0.475, true, true, kBodyBackAspect), // pantat
  _makeSilLeader(0.16, 0.76, 0.355, 0.705, true, true, kBodyBackAspect), // belakang lutut
  _makeSilLeader(0.145, 0.895, 0.34, 0.790, true, false, kBodyBackAspect), // betis
  _makeSilLeader(0.855, 0.14, 0.56, 0.250, false, false, kBodyBackAspect), // punggung
  _makeSilLeader(0.855, 0.315, 0.70, 0.265, false, true, kBodyBackAspect), // ketiak
  _makeSilLeader(0.855, 0.49, 0.65, 0.380, false, false, kBodyBackAspect), // pinggang
  _makeSilLeader(0.855, 0.665, 0.65, 0.935, false, false, kBodyBackAspect), // tumit
  _makeSilLeader(0.855, 0.84, 0.66, 0.975, false, true, kBodyBackAspect), // telapak kaki
];

// ── 视角 3：五官（12 词，精确对应 body_face.png 626×680 实测像素）──
const List<AtlasPin> _kFacePins = [
  // 左列
  AtlasPin(id: 'fc_rambut', x: 0.135, y: 0.14, wordId: 'rambut', shortLabel: '头发；毛发', kind: AtlasPinKind.label, displayName: 'Rambut', badgeLabel: '五官'),
  AtlasPin(id: 'fc_alis', x: 0.135, y: 0.285, wordId: 'alis', shortLabel: '眉毛', kind: AtlasPinKind.label, displayName: 'Alis', badgeLabel: '五官'),
  AtlasPin(id: 'fc_mata', x: 0.135, y: 0.43, wordId: 'mata', shortLabel: '眼睛', kind: AtlasPinKind.label, displayName: 'Mata', badgeLabel: '五官'),
  AtlasPin(id: 'fc_telinga', x: 0.135, y: 0.575, wordId: 'telinga', shortLabel: '耳朵', kind: AtlasPinKind.label, displayName: 'Telinga', badgeLabel: '五官'),
  AtlasPin(id: 'fc_pipi', x: 0.135, y: 0.72, wordId: 'pipi', shortLabel: '脸颊', kind: AtlasPinKind.label, displayName: 'Pipi', badgeLabel: '五官', isMinor: true),
  AtlasPin(id: 'fc_gigi', x: 0.135, y: 0.865, wordId: 'gigi', shortLabel: '牙齿', kind: AtlasPinKind.label, displayName: 'Gigi', badgeLabel: '口腔'),
  // 右列
  AtlasPin(id: 'fc_dahi', x: 0.865, y: 0.14, wordId: 'dahi', shortLabel: '额头；前额', kind: AtlasPinKind.label, displayName: 'Dahi', badgeLabel: '面部', isMinor: true),
  AtlasPin(id: 'fc_bulumata', x: 0.865, y: 0.285, wordId: 'bulu mata', shortLabel: '睫毛', kind: AtlasPinKind.label, displayName: 'Bulu Mata', badgeLabel: '眼部', isMinor: true),
  AtlasPin(id: 'fc_hidung', x: 0.865, y: 0.43, wordId: 'hidung', shortLabel: '鼻子', kind: AtlasPinKind.label, displayName: 'Hidung', badgeLabel: '五官'),
  AtlasPin(id: 'fc_bibir', x: 0.865, y: 0.575, wordId: 'bibir', shortLabel: '嘴唇', kind: AtlasPinKind.label, displayName: 'Bibir', badgeLabel: '五官'),
  AtlasPin(id: 'fc_lidah', x: 0.865, y: 0.72, wordId: 'lidah', shortLabel: '舌头', kind: AtlasPinKind.label, displayName: 'Lidah', badgeLabel: '口腔'),
  AtlasPin(id: 'fc_dagu', x: 0.865, y: 0.865, wordId: 'dagu', shortLabel: '下巴', kind: AtlasPinKind.label, displayName: 'Dagu', badgeLabel: '面部', isMinor: true),
];

const List<_LeaderSpec> _kFaceAnchors = [
  (px: 0.135, py: 0.14, ax: 0.371, ay: 0.218, left: true, minor: false), // rambut
  (px: 0.135, py: 0.285, ax: 0.392, ay: 0.399, left: true, minor: false), // alis
  (px: 0.135, py: 0.43, ax: 0.398, ay: 0.459, left: true, minor: false), // mata
  (px: 0.135, py: 0.575, ax: 0.269, ay: 0.499, left: true, minor: false), // telinga
  (px: 0.135, py: 0.72, ax: 0.365, ay: 0.588, left: true, minor: true), // pipi
  (px: 0.135, py: 0.865, ax: 0.478, ay: 0.651, left: true, minor: false), // gigi
  (px: 0.865, py: 0.14, ax: 0.526, ay: 0.314, left: false, minor: true), // dahi
  (px: 0.865, py: 0.285, ax: 0.638, ay: 0.444, left: false, minor: true), // bulu mata
  (px: 0.865, py: 0.43, ax: 0.521, ay: 0.562, left: false, minor: false), // hidung
  (px: 0.865, py: 0.575, ax: 0.558, ay: 0.629, left: false, minor: false), // bibir
  (px: 0.865, py: 0.72, ax: 0.521, ay: 0.680, left: false, minor: false), // lidah
  (px: 0.865, py: 0.865, ax: 0.526, ay: 0.762, left: false, minor: true), // dagu
];

// ── 视角 4：内脏（9 词，精确对应 body_organs.png 626×680 实测像素）──
const List<AtlasPin> _kOrganPins = [
  // 左列
  AtlasPin(id: 'og_tenggorokan', x: 0.185, y: 0.15, wordId: 'tenggorokan', shortLabel: '喉咙；嗓子；气管', kind: AtlasPinKind.label, displayName: 'Tenggorokan', badgeLabel: '呼吸/咽喉'),
  AtlasPin(id: 'og_paru', x: 0.165, y: 0.34, wordId: 'paru-paru', shortLabel: '肺（日常最常用叠词）', kind: AtlasPinKind.label, displayName: 'Paru-paru', badgeLabel: '核心器官'),
  AtlasPin(id: 'og_hati', x: 0.145, y: 0.53, wordId: 'hati', shortLabel: '肝脏（亦指内心/心情）', kind: AtlasPinKind.label, displayName: 'Hati', badgeLabel: '核心器官'),
  AtlasPin(id: 'og_empedu', x: 0.145, y: 0.70, wordId: 'empedu', shortLabel: '胆囊；胆汁', kind: AtlasPinKind.label, displayName: 'Empedu', badgeLabel: '消化器官', isMinor: true),
  AtlasPin(id: 'og_usus', x: 0.145, y: 0.865, wordId: 'usus', shortLabel: '肠子；肠道', kind: AtlasPinKind.label, displayName: 'Usus', badgeLabel: '核心器官'),
  // 右列
  AtlasPin(id: 'og_otak', x: 0.855, y: 0.15, wordId: 'otak', shortLabel: '大脑；头脑', kind: AtlasPinKind.label, displayName: 'Otak', badgeLabel: '核心器官'),
  AtlasPin(id: 'og_jantung', x: 0.855, y: 0.38, wordId: 'jantung', shortLabel: '心脏（解剖在胸腔偏左）', kind: AtlasPinKind.label, displayName: 'Jantung', badgeLabel: '核心器官'),
  AtlasPin(id: 'og_lambung', x: 0.855, y: 0.61, wordId: 'lambung', shortLabel: '胃', kind: AtlasPinKind.label, displayName: 'Lambung', badgeLabel: '核心器官'),
  AtlasPin(id: 'og_ginjal', x: 0.855, y: 0.82, wordId: 'ginjal', shortLabel: '肾脏', kind: AtlasPinKind.label, displayName: 'Ginjal', badgeLabel: '泌尿器官', isMinor: true),
];

const List<_LeaderSpec> _kOrganAnchors = [
  (px: 0.185, py: 0.15, ax: 0.489, ay: 0.302, left: true, minor: false), // tenggorokan
  (px: 0.165, py: 0.34, ax: 0.425, ay: 0.430, left: true, minor: false), // paru-paru
  (px: 0.145, py: 0.53, ax: 0.440, ay: 0.544, left: true, minor: false), // hati
  (px: 0.145, py: 0.70, ax: 0.435, ay: 0.597, left: true, minor: true), // empedu
  (px: 0.145, py: 0.865, ax: 0.440, ay: 0.693, left: true, minor: false), // usus
  (px: 0.855, py: 0.15, ax: 0.519, ay: 0.135, left: false, minor: false), // otak
  (px: 0.855, py: 0.38, ax: 0.519, ay: 0.460, left: false, minor: false), // jantung
  (px: 0.855, py: 0.61, ax: 0.539, ay: 0.566, left: false, minor: false), // lambung
  (px: 0.855, py: 0.82, ax: 0.598, ay: 0.553, left: false, minor: true), // ginjal
];

_LeaderSpec _makeSilLeader(
  double px,
  double py,
  double sx,
  double sy,
  bool left,
  bool minor,
  double figAspect,
) {
  final pt = _silPt(sx, sy, figAspect, 0.92);
  return (px: px, py: py, ax: pt.dx, ay: pt.dy, left: left, minor: minor);
}

void _drawLeaders(Canvas canvas, Size size, List<_LeaderSpec> anchors, KColors k, bool isLight) {
  final w = size.width;
  final h = size.height;
  for (final a in anchors) {
    final pStart = Offset(a.px * w, a.py * h);
    final pEnd = Offset(a.ax * w, a.ay * h);
    // 折线：先水平出胶囊，再斜指准确解剖圆点，视觉整洁不杂乱
    final elbowX = a.left ? w * 0.255 : w * 0.745;
    final elbow = Offset(elbowX, pStart.dy);

    final lineColor = a.minor
        ? k.nFaint2.withValues(alpha: isLight ? 0.52 : 0.62)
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

class _SilhouetteCalloutPainter extends CustomPainter {
  const _SilhouetteCalloutPainter({
    required this.paths,
    required this.figAspect,
    required this.anchors,
    required this.k,
    required this.isLight,
  });

  final List<({bool fill, String data})> paths;
  final double figAspect;
  final List<_LeaderSpec> anchors;
  final KColors k;
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    final bgColor = isLight ? const Color(0xFFF3F8F9) : const Color(0xFF131E22);
    canvas.drawRect(Offset.zero & size, Paint()..color = bgColor);

    const figHFrac = 0.92;
    final figH = size.height * figHFrac;
    final figW = figH * figAspect;
    final dst = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: figW,
      height: figH,
    );

    final fillPaint = Paint()
      ..color = isLight ? const Color(0xFFE7F1EF) : const Color(0xFF1F3235)
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = isLight ? const Color(0xFF2C4A47) : const Color(0xFF7CB7AD)
      ..strokeWidth = 1.25
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (final entry in paths) {
      final path = buildNormalizedPath(entry.data, dst);
      if (entry.fill) {
        canvas.drawPath(path, fillPaint);
      }
      canvas.drawPath(path, strokePaint);
    }

    _drawLeaders(canvas, size, anchors, k, isLight);
  }

  @override
  bool shouldRepaint(covariant _SilhouetteCalloutPainter oldDelegate) =>
      oldDelegate.paths != paths ||
      oldDelegate.isLight != isLight ||
      oldDelegate.k != k;
}

class _OverlayCalloutPainter extends CustomPainter {
  const _OverlayCalloutPainter({
    required this.anchors,
    required this.k,
    required this.isLight,
  });

  final List<_LeaderSpec> anchors;
  final KColors k;
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    _drawLeaders(canvas, size, anchors, k, isLight);
  }

  @override
  bool shouldRepaint(covariant _OverlayCalloutPainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}
