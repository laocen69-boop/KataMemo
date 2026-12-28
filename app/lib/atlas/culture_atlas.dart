library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 印尼宗教场所与传统文化器物场景图解（绑定 `top_宗教信仰`）。
///
/// 2 视角文化辨析图（全图面纯印尼语标签与图例，亮暗双模式自适应）：
/// - 视角 1「宗教场所」（`Tempat Ibadah`）：`masjid`/`musala`/`pura`/`candi`/`vihara`/`gereja`/`kelenteng`/`gapura`（8 词）；
/// - 视角 2「传统器物」（`Budaya & Tradisi`）：`wayang`/`angklung`/`gamelan`/`keris`/`kendang`/`tumpeng`/`ketupat`/`dupa`（8 词）。
final SceneAtlas kCultureAtlas = SceneAtlas(
  id: 'id_culture',
  bookId: 'top_宗教信仰',
  title: '宗教与传统',
  subtitle: '易混宗教场所 · 传统乐器与节庆器物（纯印尼语图面）',
  sourceNote: '无文字教学插画（按 KBBI 规范词形与印尼多元文化建筑特征标注）',
  views: [
    AtlasViewSpec(
      id: 'worship',
      label: '宗教场所',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/culture_worship.png',
      primaryLegendLabel: 'Ibadah',
      minorLegendLabel: 'Sejarah & Gerbang',
      painterBuilder: (ctx) => _CultCalloutPainter(
        anchors: _kWorshipAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kWorshipPins,
    ),
    AtlasViewSpec(
      id: 'tradition',
      label: '传统器物',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/culture_tradition.png',
      primaryLegendLabel: 'Seni & Musik',
      minorLegendLabel: 'Upacara',
      painterBuilder: (ctx) => _CultCalloutPainter(
        anchors: _kTraditionAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kTraditionPins,
    ),
  ],
);

typedef _ClLeader = ({double px, double py, double ax, double ay, bool top, bool minor});

// ── 视角 1：宗教场所（8 词）──
const List<AtlasPin> _kWorshipPins = [
  AtlasPin(id: 'cw_masjid', x: 0.141, y: 0.080, wordId: 'masjid', shortLabel: '清真寺（有圆顶与宣礼塔）', kind: AtlasPinKind.label, displayName: 'Masjid', badgeLabel: '宗教场所'),
  AtlasPin(id: 'cw_pura', x: 0.616, y: 0.080, wordId: 'pura', shortLabel: '巴厘印度教寺庙', kind: AtlasPinKind.label, displayName: 'Pura', badgeLabel: '宗教场所'),
  AtlasPin(id: 'cw_musala', x: 0.379, y: 0.178, wordId: 'musala', shortLabel: '小型祷告室（无宣礼塔）', kind: AtlasPinKind.label, displayName: 'Musala', badgeLabel: '宗教场所'),
  AtlasPin(id: 'cw_candi', x: 0.855, y: 0.178, wordId: 'candi', shortLabel: '古代石造佛塔/神庙', kind: AtlasPinKind.label, displayName: 'Candi', badgeLabel: '古迹', isMinor: true),
  AtlasPin(id: 'cw_vihara', x: 0.140, y: 0.822, wordId: 'vihara', shortLabel: '佛寺（白墙金钟形佛塔）', kind: AtlasPinKind.label, displayName: 'Vihara', badgeLabel: '宗教场所'),
  AtlasPin(id: 'cw_kelenteng', x: 0.616, y: 0.822, wordId: 'kelenteng', shortLabel: '华人庙宇（红瓦灯笼）', kind: AtlasPinKind.label, displayName: 'Kelenteng', badgeLabel: '宗教场所'),
  AtlasPin(id: 'cw_gereja', x: 0.371, y: 0.918, wordId: 'gereja', shortLabel: '教堂', kind: AtlasPinKind.label, displayName: 'Gereja', badgeLabel: '宗教场所'),
  AtlasPin(id: 'cw_gapura', x: 0.855, y: 0.918, wordId: 'gapura', shortLabel: '牌楼；巴厘对开石门', kind: AtlasPinKind.label, displayName: 'Gapura', badgeLabel: '门楼', isMinor: true),
];

const List<_ClLeader> _kWorshipAnchors = [
  (px: 0.141, py: 0.080, ax: 0.141, ay: 0.287, top: true, minor: false), // masjid
  (px: 0.616, py: 0.080, ax: 0.616, ay: 0.287, top: true, minor: false), // pura
  (px: 0.379, py: 0.178, ax: 0.379, ay: 0.308, top: true, minor: false), // musala
  (px: 0.855, py: 0.178, ax: 0.855, ay: 0.297, top: true, minor: true), // candi
  (px: 0.140, py: 0.822, ax: 0.140, ay: 0.710, top: false, minor: false), // vihara
  (px: 0.616, py: 0.822, ax: 0.616, ay: 0.710, top: false, minor: false), // kelenteng
  (px: 0.371, py: 0.918, ax: 0.371, ay: 0.710, top: false, minor: false), // gereja
  (px: 0.855, py: 0.918, ax: 0.855, ay: 0.710, top: false, minor: true), // gapura
];

// ── 视角 2：传统器物（8 词）──
const List<AtlasPin> _kTraditionPins = [
  AtlasPin(id: 'ct_wayang', x: 0.135, y: 0.075, wordId: 'wayang', shortLabel: '皮影戏；哇扬偶', kind: AtlasPinKind.label, displayName: 'Wayang', badgeLabel: '艺术'),
  AtlasPin(id: 'ct_gamelan', x: 0.634, y: 0.075, wordId: 'gamelan', shortLabel: '甘美兰打击乐器', kind: AtlasPinKind.label, displayName: 'Gamelan', badgeLabel: '乐器'),
  AtlasPin(id: 'ct_angklung', x: 0.375, y: 0.172, wordId: 'angklung', shortLabel: '竹筒摇琴（昂格隆）', kind: AtlasPinKind.label, displayName: 'Angklung', badgeLabel: '乐器'),
  AtlasPin(id: 'ct_keris', x: 0.890, y: 0.172, wordId: 'keris', shortLabel: '克力士波刃短剑', kind: AtlasPinKind.label, displayName: 'Keris', badgeLabel: '器物'),
  AtlasPin(id: 'ct_kendang', x: 0.130, y: 0.828, wordId: 'kendang', shortLabel: '传统双面手鼓', kind: AtlasPinKind.label, displayName: 'Kendang', badgeLabel: '乐器'),
  AtlasPin(id: 'ct_ketupat', x: 0.634, y: 0.828, wordId: 'ketupat', shortLabel: '椰叶编织节庆饭包', kind: AtlasPinKind.label, displayName: 'Ketupat', badgeLabel: '节庆', isMinor: true),
  AtlasPin(id: 'ct_tumpeng', x: 0.377, y: 0.924, wordId: 'tumpeng', shortLabel: '黄姜锥形庆典饭塔', kind: AtlasPinKind.label, displayName: 'Tumpeng', badgeLabel: '节庆', isMinor: true),
  AtlasPin(id: 'ct_dupa', x: 0.878, y: 0.924, wordId: 'dupa', shortLabel: '线香；焚香', kind: AtlasPinKind.label, displayName: 'Dupa', badgeLabel: '仪式', isMinor: true),
];

const List<_ClLeader> _kTraditionAnchors = [
  (px: 0.135, py: 0.075, ax: 0.135, ay: 0.269, top: true, minor: false), // wayang
  (px: 0.634, py: 0.075, ax: 0.634, ay: 0.314, top: true, minor: false), // gamelan
  (px: 0.375, py: 0.172, ax: 0.375, ay: 0.284, top: true, minor: false), // angklung
  (px: 0.890, py: 0.172, ax: 0.890, ay: 0.273, top: true, minor: false), // keris
  (px: 0.130, py: 0.828, ax: 0.130, ay: 0.721, top: false, minor: false), // kendang
  (px: 0.634, py: 0.828, ax: 0.634, ay: 0.730, top: false, minor: true), // ketupat
  (px: 0.377, py: 0.924, ax: 0.377, ay: 0.710, top: false, minor: true), // tumpeng
  (px: 0.878, py: 0.924, ax: 0.878, ay: 0.727, top: false, minor: true), // dupa
];

class _CultCalloutPainter extends CustomPainter {
  const _CultCalloutPainter({
    required this.anchors,
    required this.k,
    required this.isLight,
  });

  final List<_ClLeader> anchors;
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
  bool shouldRepaint(covariant _CultCalloutPainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}
