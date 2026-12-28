library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 印尼街头与易混建筑场景图解（绑定 `top_城市建筑`）。
///
/// 2 视角日常高频辨析图（全图面纯印尼语标签与图例，亮暗双模式自适应）：
/// - 视角 1「商业与摊贩」（`Belanja & Jajan`）：`warung`/`toko`/`minimarket`/`pasar`/`kios`/`angkringan`/`gerobak`/`mal`（8 词）；
/// - 视角 2「服务与交通」（`Layanan & Jalan`）：`puskesmas`/`apotek`/`klinik`/`rumah sakit`/`halte`/`terminal`/`stasiun`/`spbu`（8 词）。
final SceneAtlas kStreetAtlas = SceneAtlas(
  id: 'id_street',
  bookId: 'top_城市建筑',
  title: '街头与建筑',
  subtitle: '商业摊贩 · 医疗与交通节点（纯印尼语图面）',
  sourceNote: '无文字教学插画（按 KBBI 规范词形与印尼街景层级标注；无任何品牌标识）',
  views: [
    AtlasViewSpec(
      id: 'market',
      label: '商业与摊贩',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/street_market.png',
      primaryLegendLabel: 'Toko & Pasar',
      minorLegendLabel: 'Kaki Lima',
      painterBuilder: (ctx) => _StreetCalloutPainter(
        anchors: _kMarketAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kMarketPins,
    ),
    AtlasViewSpec(
      id: 'civic',
      label: '服务与交通',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/street_civic.png',
      primaryLegendLabel: 'Kesehatan',
      minorLegendLabel: 'Transportasi',
      painterBuilder: (ctx) => _StreetCalloutPainter(
        anchors: _kCivicAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kCivicPins,
    ),
  ],
);

typedef _StLeader = ({double px, double py, double ax, double ay, bool top, bool minor});

// ── 视角 1：商业与摊贩（8 词）──
const List<AtlasPin> _kMarketPins = [
  AtlasPin(id: 'sm_warung', x: 0.141, y: 0.082, wordId: 'warung', shortLabel: '街边小食店/杂货铺', kind: AtlasPinKind.label, displayName: 'Warung', badgeLabel: '街边店'),
  AtlasPin(id: 'sm_mini', x: 0.613, y: 0.082, wordId: 'minimarket', shortLabel: '便利店；小超市', kind: AtlasPinKind.label, displayName: 'Minimarket', badgeLabel: '商业'),
  AtlasPin(id: 'sm_toko', x: 0.377, y: 0.180, wordId: 'toko', shortLabel: '商店；铺面', kind: AtlasPinKind.label, displayName: 'Toko', badgeLabel: '商业'),
  AtlasPin(id: 'sm_pasar', x: 0.850, y: 0.180, wordId: 'pasar', shortLabel: '传统集市；菜场', kind: AtlasPinKind.label, displayName: 'Pasar', badgeLabel: '集市'),
  AtlasPin(id: 'sm_kios', x: 0.141, y: 0.820, wordId: 'kios', shortLabel: '售货亭；小档口', kind: AtlasPinKind.label, displayName: 'Kios', badgeLabel: '摊贩', isMinor: true),
  AtlasPin(id: 'sm_gerobak', x: 0.614, y: 0.820, wordId: 'gerobak', shortLabel: '手推小吃车', kind: AtlasPinKind.label, displayName: 'Gerobak', badgeLabel: '摊贩', isMinor: true),
  AtlasPin(id: 'sm_angkringan', x: 0.375, y: 0.918, wordId: 'angkringan', shortLabel: '爪哇夜间小吃摊', kind: AtlasPinKind.label, displayName: 'Angkringan', badgeLabel: '摊贩', isMinor: true),
  AtlasPin(id: 'sm_mal', x: 0.848, y: 0.918, wordId: 'mal', shortLabel: '大型购物商场', kind: AtlasPinKind.label, displayName: 'Mal', badgeLabel: '商业'),
];

const List<_StLeader> _kMarketAnchors = [
  (px: 0.141, py: 0.082, ax: 0.141, ay: 0.300, top: true, minor: false), // warung
  (px: 0.613, py: 0.082, ax: 0.613, ay: 0.302, top: true, minor: false), // minimarket
  (px: 0.377, py: 0.180, ax: 0.377, ay: 0.302, top: true, minor: false), // toko
  (px: 0.850, py: 0.180, ax: 0.850, ay: 0.294, top: true, minor: false), // pasar
  (px: 0.141, py: 0.820, ax: 0.141, ay: 0.697, top: false, minor: true), // kios
  (px: 0.614, py: 0.820, ax: 0.614, ay: 0.701, top: false, minor: true), // gerobak
  (px: 0.375, py: 0.918, ax: 0.375, ay: 0.704, top: false, minor: true), // angkringan
  (px: 0.848, py: 0.918, ax: 0.848, ay: 0.694, top: false, minor: false), // mal
];

// ── 视角 2：服务与交通（8 词）──
const List<AtlasPin> _kCivicPins = [
  AtlasPin(id: 'sc_puskesmas', x: 0.142, y: 0.082, wordId: 'puskesmas', shortLabel: '社区卫生中心', kind: AtlasPinKind.label, displayName: 'Puskesmas', badgeLabel: '医疗'),
  AtlasPin(id: 'sc_klinik', x: 0.612, y: 0.082, wordId: 'klinik', shortLabel: '诊所；门诊部', kind: AtlasPinKind.label, displayName: 'Klinik', badgeLabel: '医疗'),
  AtlasPin(id: 'sc_apotek', x: 0.373, y: 0.180, wordId: 'apotek', shortLabel: '药房', kind: AtlasPinKind.label, displayName: 'Apotek', badgeLabel: '医疗'),
  AtlasPin(id: 'sc_rs', x: 0.825, y: 0.180, wordId: 'rumah sakit', shortLabel: '综合医院', kind: AtlasPinKind.label, displayName: 'Rumah Sakit', badgeLabel: '医疗'),
  AtlasPin(id: 'sc_halte', x: 0.139, y: 0.820, wordId: 'halte', shortLabel: '公交站台', kind: AtlasPinKind.label, displayName: 'Halte', badgeLabel: '交通', isMinor: true),
  AtlasPin(id: 'sc_stasiun', x: 0.615, y: 0.820, wordId: 'stasiun', shortLabel: '火车站', kind: AtlasPinKind.label, displayName: 'Stasiun', badgeLabel: '交通', isMinor: true),
  AtlasPin(id: 'sc_terminal', x: 0.375, y: 0.918, wordId: 'terminal', shortLabel: '客运总站/终点站', kind: AtlasPinKind.label, displayName: 'Terminal', badgeLabel: '交通', isMinor: true),
  AtlasPin(id: 'sc_spbu', x: 0.849, y: 0.918, wordId: 'spbu', shortLabel: '加油站（公共燃油站）', kind: AtlasPinKind.label, displayName: 'SPBU', badgeLabel: '交通', isMinor: true),
];

const List<_StLeader> _kCivicAnchors = [
  (px: 0.142, py: 0.082, ax: 0.142, ay: 0.323, top: true, minor: false), // puskesmas
  (px: 0.612, py: 0.082, ax: 0.612, ay: 0.309, top: true, minor: false), // klinik
  (px: 0.373, py: 0.180, ax: 0.373, ay: 0.320, top: true, minor: false), // apotek
  (px: 0.825, py: 0.180, ax: 0.850, ay: 0.297, top: true, minor: false), // rumah sakit
  (px: 0.139, py: 0.820, ax: 0.139, ay: 0.698, top: false, minor: true), // halte
  (px: 0.615, py: 0.820, ax: 0.615, ay: 0.700, top: false, minor: true), // stasiun
  (px: 0.375, py: 0.918, ax: 0.375, ay: 0.695, top: false, minor: true), // terminal
  (px: 0.849, py: 0.918, ax: 0.849, ay: 0.700, top: false, minor: true), // spbu
];

class _StreetCalloutPainter extends CustomPainter {
  const _StreetCalloutPainter({
    required this.anchors,
    required this.k,
    required this.isLight,
  });

  final List<_StLeader> anchors;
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
  bool shouldRepaint(covariant _StreetCalloutPainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}
