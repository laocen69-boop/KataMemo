library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 房间与家居场景图解（绑定 `topc_房间家具`，同时通过别名联动 `topc_房屋居所`）。
///
/// 5 视角建筑剖面与物品陈列教学图（全图面纯印尼语标签与图例，亮暗双模式自适应）：
/// - 视角 1「客厅」（`Ruang Tamu`）：10 词
/// - 视角 2「卧室」（`Kamar Tidur`，含印尼特色长抱枕 `guling`）：10 词
/// - 视角 3「浴室」（`Kamar Mandi`，含传统水池 `bak mandi` 与水瓢 `gayung`）：9 词
/// - 视角 4「外观」（`Eksterior Rumah`，含红瓦屋顶、露台 `teras`、围栏 `pagar`、庭院 `halaman`）：9 词
/// - 视角 5「小物」（家电与家居小物：花瓶、书桌、茶几、浴帘、电风扇、插座、衣架、床单）：8 词
///
/// 采用「居中大图 + 上下双排交错标签」布局：室内家具幅面最大化（即使 `320px` 窄屏亦清晰易读、零交叉零截断）。
final SceneAtlas kHomeAtlas = SceneAtlas(
  id: 'id_home_furniture',
  bookId: 'topc_房间家具',
  title: '房间与家居',
  subtitle: '客厅 · 卧室 · 浴室 · 外观 · 家电小物（纯印尼语图面）',
  sourceNote: '无文字建筑剖面教学插画（融入印尼居家特色 guling、bak mandi、gayung，按 KBBI 规范词形标注）',
  views: [
    AtlasViewSpec(
      id: 'living',
      label: '客厅',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/home_living.png',
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Detail',
      painterBuilder: (ctx) => _VerticalCalloutPainter(
        anchors: _kLivingAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kLivingPins,
    ),
    AtlasViewSpec(
      id: 'bedroom',
      label: '卧室',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/home_bedroom.png',
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Detail',
      painterBuilder: (ctx) => _VerticalCalloutPainter(
        anchors: _kBedroomAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kBedroomPins,
    ),
    AtlasViewSpec(
      id: 'bath',
      label: '浴室',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/home_bath.png',
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Detail',
      painterBuilder: (ctx) => _VerticalCalloutPainter(
        anchors: _kBathAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kBathPins,
    ),
    AtlasViewSpec(
      id: 'exterior',
      label: '外观',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/home_exterior.png',
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Detail',
      painterBuilder: (ctx) => _VerticalCalloutPainter(
        anchors: _kExteriorAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kExteriorPins,
    ),
    AtlasViewSpec(
      id: 'extras',
      label: '小物',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/home_extras.png',
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Detail',
      painterBuilder: (ctx) => _VerticalCalloutPainter(
        anchors: _kHomeExtrasAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kHomeExtrasPins,
    ),
  ],
);

typedef _HomeLeader = ({double px, double py, double ax, double ay, bool top, bool minor});

// ── 视角 1：客厅（10 词，5 上 + 5 下，零交叉）──
const List<AtlasPin> _kLivingPins = [
  // 上排（错开 x 坐标，零压胶囊）
  AtlasPin(id: 'hl_tirai', x: 0.145, y: 0.065, wordId: 'tirai', shortLabel: '窗帘；门帘；帷幕', kind: AtlasPinKind.label, displayName: 'Tirai', badgeLabel: '客厅', isMinor: true),
  AtlasPin(id: 'hl_lampu', x: 0.45, y: 0.065, wordId: 'lampu', shortLabel: '灯；灯光', kind: AtlasPinKind.label, displayName: 'Lampu', badgeLabel: '客厅'),
  AtlasPin(id: 'hl_tv', x: 0.81, y: 0.065, wordId: 'televisi', shortLabel: '电视', kind: AtlasPinKind.label, displayName: 'Televisi', badgeLabel: '客厅'),
  AtlasPin(id: 'hl_jendela', x: 0.295, y: 0.155, wordId: 'jendela', shortLabel: '窗户；窗口', kind: AtlasPinKind.label, displayName: 'Jendela', badgeLabel: '客厅'),
  AtlasPin(id: 'hl_jam', x: 0.635, y: 0.155, wordId: 'jam dinding', shortLabel: '挂钟；墙钟', kind: AtlasPinKind.label, displayName: 'Jam Dinding', badgeLabel: '客厅', isMinor: true),
  // 下排
  AtlasPin(id: 'hl_sofa', x: 0.19, y: 0.845, wordId: 'sofa', shortLabel: '沙发', kind: AtlasPinKind.label, displayName: 'Sofa', badgeLabel: '客厅'),
  AtlasPin(id: 'hl_meja', x: 0.50, y: 0.845, wordId: 'meja', shortLabel: '桌子', kind: AtlasPinKind.label, displayName: 'Meja', badgeLabel: '客厅'),
  AtlasPin(id: 'hl_rak', x: 0.82, y: 0.845, wordId: 'rak', shortLabel: '架子；书架；搁架', kind: AtlasPinKind.label, displayName: 'Rak', badgeLabel: '客厅', isMinor: true),
  AtlasPin(id: 'hl_karpet', x: 0.34, y: 0.935, wordId: 'karpet', shortLabel: '地毯', kind: AtlasPinKind.label, displayName: 'Karpet', badgeLabel: '客厅', isMinor: true),
  AtlasPin(id: 'hl_kursi', x: 0.66, y: 0.935, wordId: 'kursi', shortLabel: '椅子；席位', kind: AtlasPinKind.label, displayName: 'Kursi', badgeLabel: '客厅'),
];

const List<_HomeLeader> _kLivingAnchors = [
  (px: 0.145, py: 0.065, ax: 0.215, ay: 0.365, top: true, minor: true), // tirai
  (px: 0.45, py: 0.065, ax: 0.500, ay: 0.395, top: true, minor: false), // lampu
  (px: 0.81, py: 0.065, ax: 0.645, ay: 0.550, top: true, minor: false), // televisi
  (px: 0.295, py: 0.155, ax: 0.268, ay: 0.440, top: true, minor: false), // jendela
  (px: 0.635, py: 0.155, ax: 0.595, ay: 0.435, top: true, minor: true), // jam dinding
  (px: 0.19, py: 0.845, ax: 0.305, ay: 0.635, top: false, minor: false), // sofa
  (px: 0.50, py: 0.845, ax: 0.495, ay: 0.635, top: false, minor: false), // meja
  (px: 0.82, py: 0.845, ax: 0.742, ay: 0.600, top: false, minor: true), // rak
  (px: 0.34, py: 0.935, ax: 0.460, ay: 0.700, top: false, minor: true), // karpet
  (px: 0.66, py: 0.935, ax: 0.655, ay: 0.665, top: false, minor: false), // kursi
];

// ── 视角 2：卧室（10 词，6 上 + 4 下，含印尼长抱枕 guling）──
const List<AtlasPin> _kBedroomPins = [
  // 上排（错开 x 坐标，零压胶囊）
  AtlasPin(id: 'hb_ac', x: 0.31, y: 0.065, wordId: 'ac', shortLabel: '空调（缩写）', kind: AtlasPinKind.label, displayName: 'AC', badgeLabel: '卧室'),
  AtlasPin(id: 'hb_bantal', x: 0.54, y: 0.065, wordId: 'bantal', shortLabel: '枕头；靠垫', kind: AtlasPinKind.label, displayName: 'Bantal', badgeLabel: '卧室'),
  AtlasPin(id: 'hb_lemari', x: 0.84, y: 0.065, wordId: 'lemari', shortLabel: '柜子；衣橱', kind: AtlasPinKind.label, displayName: 'Lemari', badgeLabel: '卧室'),
  AtlasPin(id: 'hb_tirai', x: 0.16, y: 0.155, wordId: 'tirai', shortLabel: '窗帘；门帘', kind: AtlasPinKind.label, displayName: 'Tirai', badgeLabel: '卧室', isMinor: true),
  AtlasPin(id: 'hb_guling', x: 0.40, y: 0.155, wordId: 'guling', shortLabel: '长抱枕（印尼卧室必备）', kind: AtlasPinKind.label, displayName: 'Guling', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'hb_lampuid', x: 0.65, y: 0.155, wordId: 'lampu tidur', shortLabel: '床头灯；小夜灯', kind: AtlasPinKind.label, displayName: 'Lampu Tidur', badgeLabel: '卧室', isMinor: true),
  // 下排
  AtlasPin(id: 'hb_ranjang', x: 0.19, y: 0.845, wordId: 'ranjang', shortLabel: '床架；床', kind: AtlasPinKind.label, displayName: 'Ranjang', badgeLabel: '卧室'),
  AtlasPin(id: 'hb_selimut', x: 0.49, y: 0.845, wordId: 'selimut', shortLabel: '被子；毛毯', kind: AtlasPinKind.label, displayName: 'Selimut', badgeLabel: '卧室'),
  AtlasPin(id: 'hb_cermin', x: 0.81, y: 0.845, wordId: 'cermin', shortLabel: '镜子', kind: AtlasPinKind.label, displayName: 'Cermin', badgeLabel: '卧室'),
  AtlasPin(id: 'hb_kasur', x: 0.34, y: 0.935, wordId: 'kasur', shortLabel: '床垫', kind: AtlasPinKind.label, displayName: 'Kasur', badgeLabel: '卧室', isMinor: true),
];

const List<_HomeLeader> _kBedroomAnchors = [
  (px: 0.31, py: 0.065, ax: 0.255, ay: 0.330, top: true, minor: false), // ac
  (px: 0.54, py: 0.065, ax: 0.465, ay: 0.568, top: true, minor: false), // bantal
  (px: 0.84, py: 0.065, ax: 0.700, ay: 0.475, top: true, minor: false), // lemari
  (px: 0.16, py: 0.155, ax: 0.195, ay: 0.480, top: true, minor: true), // tirai
  (px: 0.40, py: 0.155, ax: 0.408, ay: 0.595, top: true, minor: true), // guling
  (px: 0.65, py: 0.155, ax: 0.570, ay: 0.560, top: true, minor: true), // lampu tidur
  (px: 0.19, py: 0.845, ax: 0.255, ay: 0.720, top: false, minor: false), // ranjang
  (px: 0.49, py: 0.845, ax: 0.455, ay: 0.638, top: false, minor: false), // selimut
  (px: 0.81, py: 0.845, ax: 0.785, ay: 0.625, top: false, minor: false), // cermin
  (px: 0.34, py: 0.935, ax: 0.320, ay: 0.672, top: false, minor: true), // kasur
];

// ── 视角 3：浴室（9 词，5 上 + 4 下，含印尼传统 bak mandi 与 gayung）──
const List<AtlasPin> _kBathPins = [
  // 上排
  AtlasPin(id: 'hk_handuk', x: 0.17, y: 0.065, wordId: 'handuk', shortLabel: '毛巾；浴巾', kind: AtlasPinKind.label, displayName: 'Handuk', badgeLabel: '浴室'),
  AtlasPin(id: 'hk_cermin', x: 0.42, y: 0.065, wordId: 'cermin', shortLabel: '镜子', kind: AtlasPinKind.label, displayName: 'Cermin', badgeLabel: '浴室'),
  AtlasPin(id: 'hk_bak', x: 0.78, y: 0.065, wordId: 'bak mandi', shortLabel: '蓄水浴池（印尼传统浴室）', kind: AtlasPinKind.label, displayName: 'Bak Mandi', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'hk_keran', x: 0.34, y: 0.155, wordId: 'keran', shortLabel: '水龙头', kind: AtlasPinKind.label, displayName: 'Keran', badgeLabel: '浴室', isMinor: true),
  AtlasPin(id: 'hk_toilet', x: 0.59, y: 0.155, wordId: 'toilet', shortLabel: '马桶；卫生间', kind: AtlasPinKind.label, displayName: 'Toilet', badgeLabel: '浴室'),
  // 下排
  AtlasPin(id: 'hk_sabun', x: 0.18, y: 0.845, wordId: 'sabun', shortLabel: '肥皂', kind: AtlasPinKind.label, displayName: 'Sabun', badgeLabel: '洗漱'),
  AtlasPin(id: 'hk_wastafel', x: 0.49, y: 0.845, wordId: 'wastafel', shortLabel: '洗手台', kind: AtlasPinKind.label, displayName: 'Wastafel', badgeLabel: '浴室', isMinor: true),
  AtlasPin(id: 'hk_gayung', x: 0.78, y: 0.845, wordId: 'gayung', shortLabel: '水瓢（舀水洗澡用具）', kind: AtlasPinKind.label, displayName: 'Gayung', badgeLabel: '印尼特色'),
  AtlasPin(id: 'hk_sikat', x: 0.32, y: 0.935, wordId: 'sikat gigi', shortLabel: '牙刷', kind: AtlasPinKind.label, displayName: 'Sikat Gigi', badgeLabel: '洗漱', isMinor: true),
];

const List<_HomeLeader> _kBathAnchors = [
  (px: 0.17, py: 0.065, ax: 0.225, ay: 0.490, top: true, minor: false), // handuk
  (px: 0.42, py: 0.065, ax: 0.360, ay: 0.420, top: true, minor: false), // cermin
  (px: 0.78, py: 0.065, ax: 0.705, ay: 0.575, top: true, minor: true), // bak mandi
  (px: 0.34, py: 0.155, ax: 0.352, ay: 0.515, top: true, minor: true), // keran
  (px: 0.59, py: 0.155, ax: 0.502, ay: 0.570, top: true, minor: false), // toilet
  (px: 0.18, py: 0.845, ax: 0.268, ay: 0.558, top: false, minor: false), // sabun
  (px: 0.49, py: 0.845, ax: 0.355, ay: 0.548, top: false, minor: true), // wastafel
  (px: 0.78, py: 0.845, ax: 0.630, ay: 0.575, top: false, minor: false), // gayung
  (px: 0.32, py: 0.935, ax: 0.285, ay: 0.535, top: false, minor: true), // sikat gigi
];

// ── 视角 4：房屋外观（9 词，4 上 + 5 下，零交叉联动 topc_房屋居所）──
const List<AtlasPin> _kExteriorPins = [
  // 上排
  AtlasPin(id: 'he_balkon', x: 0.20, y: 0.065, wordId: 'balkon', shortLabel: '阳台', kind: AtlasPinKind.label, displayName: 'Balkon', badgeLabel: '外观', isMinor: true),
  AtlasPin(id: 'he_atap', x: 0.50, y: 0.065, wordId: 'atap', shortLabel: '屋顶', kind: AtlasPinKind.label, displayName: 'Atap', badgeLabel: '外观'),
  AtlasPin(id: 'he_dinding', x: 0.84, y: 0.065, wordId: 'dinding', shortLabel: '墙壁；外墙', kind: AtlasPinKind.label, displayName: 'Dinding', badgeLabel: '外观'),
  AtlasPin(id: 'he_jendela', x: 0.68, y: 0.155, wordId: 'jendela', shortLabel: '窗户', kind: AtlasPinKind.label, displayName: 'Jendela', badgeLabel: '外观'),
  // 下排（单调递增 x 序：零交叉）
  AtlasPin(id: 'he_halaman', x: 0.18, y: 0.845, wordId: 'halaman', shortLabel: '院子；庭院', kind: AtlasPinKind.label, displayName: 'Halaman', badgeLabel: '外观'),
  AtlasPin(id: 'he_pintu', x: 0.45, y: 0.845, wordId: 'pintu', shortLabel: '门；出入口', kind: AtlasPinKind.label, displayName: 'Pintu', badgeLabel: '外观'),
  AtlasPin(id: 'he_garasi', x: 0.80, y: 0.845, wordId: 'garasi', shortLabel: '车库', kind: AtlasPinKind.label, displayName: 'Garasi', badgeLabel: '外观', isMinor: true),
  AtlasPin(id: 'he_teras', x: 0.30, y: 0.935, wordId: 'teras', shortLabel: '露台；门廊', kind: AtlasPinKind.label, displayName: 'Teras', badgeLabel: '外观', isMinor: true),
  AtlasPin(id: 'he_pagar', x: 0.60, y: 0.935, wordId: 'pagar', shortLabel: '围栏；栅栏', kind: AtlasPinKind.label, displayName: 'Pagar', badgeLabel: '外观'),
];

const List<_HomeLeader> _kExteriorAnchors = [
  (px: 0.20, py: 0.065, ax: 0.382, ay: 0.470, top: true, minor: true), // balkon
  (px: 0.50, py: 0.065, ax: 0.510, ay: 0.285, top: true, minor: false), // atap
  (px: 0.84, py: 0.065, ax: 0.710, ay: 0.390, top: true, minor: false), // dinding
  (px: 0.68, py: 0.155, ax: 0.662, ay: 0.440, top: true, minor: false), // jendela
  (px: 0.18, py: 0.845, ax: 0.265, ay: 0.725, top: false, minor: false), // halaman
  (px: 0.45, py: 0.845, ax: 0.388, ay: 0.635, top: false, minor: false), // pintu
  (px: 0.80, py: 0.845, ax: 0.635, ay: 0.640, top: false, minor: true), // garasi
  (px: 0.30, py: 0.935, ax: 0.340, ay: 0.665, top: false, minor: true), // teras
  (px: 0.60, py: 0.935, ax: 0.455, ay: 0.748, top: false, minor: false), // pagar
];

// ── 视角 5：更多家居补充（8 词，4 上 + 4 下，零交叉）──
const List<AtlasPin> _kHomeExtrasPins = [
  // 上排
  AtlasPin(id: 'hx_vas', x: 0.14, y: 0.065, wordId: 'vas bunga', shortLabel: '花瓶', kind: AtlasPinKind.label, displayName: 'Vas Bunga', badgeLabel: '客厅', isMinor: true),
  AtlasPin(id: 'hx_mkopi', x: 0.61, y: 0.065, wordId: 'meja kopi', shortLabel: '茶几；咖啡桌', kind: AtlasPinKind.label, displayName: 'Meja Kopi', badgeLabel: '客厅'),
  AtlasPin(id: 'hx_mbelajar', x: 0.35, y: 0.155, wordId: 'meja belajar', shortLabel: '书桌；学习桌', kind: AtlasPinKind.label, displayName: 'Meja Belajar', badgeLabel: '卧室'),
  AtlasPin(id: 'hx_tiraim', x: 0.84, y: 0.155, wordId: 'tirai mandi', shortLabel: '浴帘', kind: AtlasPinKind.label, displayName: 'Tirai Mandi', badgeLabel: '浴室', isMinor: true),
  // 下排
  AtlasPin(id: 'hx_kipas', x: 0.16, y: 0.845, wordId: 'kipas angin', shortLabel: '电风扇', kind: AtlasPinKind.label, displayName: 'Kipas Angin', badgeLabel: '家电'),
  AtlasPin(id: 'hx_hanger', x: 0.60, y: 0.845, wordId: 'gantungan baju', shortLabel: '衣架', kind: AtlasPinKind.label, displayName: 'Gantungan Baju', badgeLabel: '收纳', isMinor: true),
  AtlasPin(id: 'hx_stop', x: 0.35, y: 0.935, wordId: 'stopkontak', shortLabel: '插座（印尼双圆孔）', kind: AtlasPinKind.label, displayName: 'Stopkontak', badgeLabel: '家电', isMinor: true),
  AtlasPin(id: 'hx_seprai', x: 0.84, y: 0.935, wordId: 'seprai', shortLabel: '床单（标准写法）', kind: AtlasPinKind.label, displayName: 'Seprai', badgeLabel: '卧室'),
];

const List<_HomeLeader> _kHomeExtrasAnchors = [
  (px: 0.14, py: 0.065, ax: 0.110, ay: 0.360, top: true, minor: true), // vas bunga
  (px: 0.61, py: 0.065, ax: 0.615, ay: 0.340, top: true, minor: false), // meja kopi
  (px: 0.35, py: 0.155, ax: 0.355, ay: 0.310, top: true, minor: false), // meja belajar
  (px: 0.84, py: 0.155, ax: 0.855, ay: 0.320, top: true, minor: true), // tirai mandi
  (px: 0.16, py: 0.845, ax: 0.110, ay: 0.610, top: false, minor: false), // kipas angin
  (px: 0.60, py: 0.845, ax: 0.610, ay: 0.655, top: false, minor: true), // gantungan baju
  (px: 0.35, py: 0.935, ax: 0.350, ay: 0.665, top: false, minor: true), // stopkontak
  (px: 0.84, py: 0.935, ax: 0.845, ay: 0.665, top: false, minor: false), // seprai
];

class _VerticalCalloutPainter extends CustomPainter {
  const _VerticalCalloutPainter({
    required this.anchors,
    required this.k,
    required this.isLight,
  });

  final List<_HomeLeader> anchors;
  final KColors k;
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    for (final a in anchors) {
      final pStart = Offset(a.px * w, a.py * h);
      final pEnd = Offset(a.ax * w, a.ay * h);
      // 垂直出胶囊，到画布上下边界附近折线指向精确物体圆点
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
  bool shouldRepaint(covariant _VerticalCalloutPainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}
