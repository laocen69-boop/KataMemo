library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 海陆空交通场景图解（绑定 `topc_交通工具`，全套 6 张严格 2×4 网格 = 48 词）。
///
/// 2 大类 × 3 张竖向滚动陈列图（全部严格 2×4 = 8 图标 / 页，纯印尼语图面，亮暗双模式自适应）：
/// - Tab 1「陆路」（24 词）：
///   - 常见陆路（`Darat Umum`）：`sepeda`/`motor`/`mobil`/`bus`/`kereta api` + 印尼特色 `becak`/`bajaj`/`delman`（8 词）；
///   - 工程与特种（`Kerja & Kota`）：`truk`/`ambulans`/`mobil pemadam kebakaran`/`taksi`/`traktor`/`buldoser`/`forklift`/`kereta gantung`（8 词）；
///   - 通勤与特色（`Kota & ID`）：`mikrolet`/`ojek online`/`bentor`/`mobil bak`/`ekskavator`/`truk kontainer`/`truk sampah`/`truk molen`（8 词）；
/// - Tab 2「海空与轨道」（24 词）：
///   - 常见船机（`Laut & Udara`）：`perahu`/`sampan`/`kapal`/`kapal feri`/`kapal selam`/`pesawat`/`helikopter`/`balon udara`（8 词）；
///   - 特色船艇（`Kapal Khas`）：`pinisi`/`kapal kargo`/`tanker`/`kapal perang`/`yacht`/`rakit`/`kano`/`pesawat amfibi`（8 词）；
///   - 轨道与舟艇（`Rel & Laut`）：`commuter line`/`lokomotif`/`trem`/`monorel`/`kapal nelayan`/`speedboat`/`perahu karet`/`kapal induk`（8 词）。
final SceneAtlas kTransportAtlas = SceneAtlas(
  id: 'id_transport',
  bookId: 'topc_交通工具',
  title: '海陆空交通',
  subtitle: '陆路（24 词）· 海空与轨道（24 词），全套统一 2×4',
  sourceNote: '无文字教学插画（融入印尼特色 becak、bajaj、delman、bentor、mikrolet、sampan、pinisi，按 KBBI 规范词形标注）',
  views: [
    AtlasViewSpec(
      id: 'land_all',
      label: '陆路',
      aspectRatio: 0.96,
      pins: const [],
      sections: [
        AtlasViewSpec(
          id: 'land',
          label: 'Darat Umum · 常见陆路',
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
          id: 'work',
          label: 'Kerja & Kota · 工程与特种',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/transport_work.png',
          primaryLegendLabel: 'Kota',
          minorLegendLabel: 'Kerja',
          painterBuilder: (ctx) => _TransportCalloutPainter(
            anchors: _kWorkAnchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kWorkPins,
        ),
        AtlasViewSpec(
          id: 'city',
          label: 'Kota & ID · 通勤与特色',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/transport_city.png',
          primaryLegendLabel: 'Kota',
          minorLegendLabel: 'Khas ID',
          painterBuilder: (ctx) => _TransportCalloutPainter(
            anchors: _kCityAnchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kCityPins,
        ),
      ],
    ),
    AtlasViewSpec(
      id: 'sea_air_all',
      label: '海空与轨道',
      aspectRatio: 0.96,
      pins: const [],
      sections: [
        AtlasViewSpec(
          id: 'sea_air',
          label: 'Laut & Udara · 常见船机',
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
        AtlasViewSpec(
          id: 'maritime',
          label: 'Kapal Khas · 特色船艇',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/transport_maritime.png',
          primaryLegendLabel: 'Khas ID',
          minorLegendLabel: 'Kerja',
          painterBuilder: (ctx) => _TransportCalloutPainter(
            anchors: _kMaritimeAnchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kMaritimePins,
        ),
        AtlasViewSpec(
          id: 'rail_water',
          label: 'Rel & Laut · 轨道与舟艇',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/transport_rail_water.png',
          primaryLegendLabel: 'Rel',
          minorLegendLabel: 'Laut',
          painterBuilder: (ctx) => _TransportCalloutPainter(
            anchors: _kRailWaterAnchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kRailWaterPins,
        ),
      ],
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

// ── 视角 3：工程与特种车辆（严格 2×4 = 8 词，4 上 + 4 下）──
const List<AtlasPin> _kWorkPins = [
  AtlasPin(id: 'tw_truk', x: 0.150, y: 0.065, wordId: 'truk', shortLabel: '卡车；货车', kind: AtlasPinKind.label, displayName: 'Truk', badgeLabel: '货运'),
  AtlasPin(id: 'tw_damkar', x: 0.617, y: 0.065, wordId: 'mobil pemadam kebakaran', shortLabel: '消防车', kind: AtlasPinKind.label, displayName: 'Mobil Pemadam', badgeLabel: '特种'),
  AtlasPin(id: 'tw_amb', x: 0.383, y: 0.155, wordId: 'ambulans', shortLabel: '救护车', kind: AtlasPinKind.label, displayName: 'Ambulans', badgeLabel: '特种'),
  AtlasPin(id: 'tw_taksi', x: 0.850, y: 0.155, wordId: 'taksi', shortLabel: '出租车', kind: AtlasPinKind.label, displayName: 'Taksi', badgeLabel: '城市'),
  AtlasPin(id: 'tw_traktor', x: 0.150, y: 0.845, wordId: 'traktor', shortLabel: '拖拉机', kind: AtlasPinKind.label, displayName: 'Traktor', badgeLabel: '工程', isMinor: true),
  AtlasPin(id: 'tw_fork', x: 0.617, y: 0.845, wordId: 'forklift', shortLabel: '叉车', kind: AtlasPinKind.label, displayName: 'Forklift', badgeLabel: '工程', isMinor: true),
  AtlasPin(id: 'tw_dozer', x: 0.383, y: 0.935, wordId: 'buldoser', shortLabel: '推土机', kind: AtlasPinKind.label, displayName: 'Buldoser', badgeLabel: '工程', isMinor: true),
  AtlasPin(id: 'tw_gantung', x: 0.850, y: 0.935, wordId: 'kereta gantung', shortLabel: '缆车', kind: AtlasPinKind.label, displayName: 'Kereta Gantung', badgeLabel: '城市'),
];

const List<_TrLeader> _kWorkAnchors = [
  (px: 0.150, py: 0.065, ax: 0.150, ay: 0.310, top: true, minor: false), // truk
  (px: 0.617, py: 0.065, ax: 0.617, ay: 0.320, top: true, minor: false), // mobil pemadam kebakaran
  (px: 0.383, py: 0.155, ax: 0.383, ay: 0.318, top: true, minor: false), // ambulans
  (px: 0.850, py: 0.155, ax: 0.850, ay: 0.320, top: true, minor: false), // taksi
  (px: 0.150, py: 0.845, ax: 0.150, ay: 0.672, top: false, minor: true), // traktor
  (px: 0.617, py: 0.845, ax: 0.617, ay: 0.680, top: false, minor: true), // forklift
  (px: 0.383, py: 0.935, ax: 0.383, ay: 0.705, top: false, minor: true), // buldoser
  (px: 0.850, py: 0.935, ax: 0.850, ay: 0.720, top: false, minor: false), // kereta gantung
];

// ── 视角 4：特色船艇与水上飞机（严格 2×4 = 8 词，4 上 + 4 下）──
const List<AtlasPin> _kMaritimePins = [
  AtlasPin(id: 'tm_pinisi', x: 0.150, y: 0.065, wordId: 'pinisi', shortLabel: '比尼西双桅帆船（南苏拉威西传统帆船）', kind: AtlasPinKind.label, displayName: 'Pinisi', badgeLabel: '印尼特色'),
  AtlasPin(id: 'tm_tanker', x: 0.617, y: 0.065, wordId: 'tanker', shortLabel: '油轮；液货船', kind: AtlasPinKind.label, displayName: 'Tanker', badgeLabel: '货运', isMinor: true),
  AtlasPin(id: 'tm_kargo', x: 0.383, y: 0.155, wordId: 'kapal kargo', shortLabel: '货船；集装箱船', kind: AtlasPinKind.label, displayName: 'Kapal Kargo', badgeLabel: '货运', isMinor: true),
  AtlasPin(id: 'tm_perang', x: 0.850, y: 0.155, wordId: 'kapal perang', shortLabel: '军舰', kind: AtlasPinKind.label, displayName: 'Kapal Perang', badgeLabel: '船舶', isMinor: true),
  AtlasPin(id: 'tm_yacht', x: 0.150, y: 0.845, wordId: 'yacht', shortLabel: '游艇；快艇', kind: AtlasPinKind.label, displayName: 'Yacht', badgeLabel: '休闲'),
  AtlasPin(id: 'tm_kano', x: 0.617, y: 0.845, wordId: 'kano', shortLabel: '独木舟；皮划艇', kind: AtlasPinKind.label, displayName: 'Kano', badgeLabel: '印尼特色'),
  AtlasPin(id: 'tm_rakit', x: 0.383, y: 0.935, wordId: 'rakit', shortLabel: '木筏；竹筏', kind: AtlasPinKind.label, displayName: 'Rakit', badgeLabel: '印尼特色'),
  AtlasPin(id: 'tm_amfibi', x: 0.850, y: 0.935, wordId: 'pesawat amfibi', shortLabel: '水陆两用飞机', kind: AtlasPinKind.label, displayName: 'Pesawat Amfibi', badgeLabel: '航空', isMinor: true),
];

const List<_TrLeader> _kMaritimeAnchors = [
  (px: 0.150, py: 0.065, ax: 0.150, ay: 0.345, top: true, minor: false), // pinisi
  (px: 0.617, py: 0.065, ax: 0.617, ay: 0.352, top: true, minor: true), // tanker
  (px: 0.383, py: 0.155, ax: 0.383, ay: 0.348, top: true, minor: true), // kapal kargo
  (px: 0.850, py: 0.155, ax: 0.850, ay: 0.330, top: true, minor: true), // kapal perang
  (px: 0.150, py: 0.845, ax: 0.150, ay: 0.675, top: false, minor: false), // yacht
  (px: 0.617, py: 0.845, ax: 0.617, ay: 0.652, top: false, minor: false), // kano
  (px: 0.383, py: 0.935, ax: 0.383, ay: 0.672, top: false, minor: false), // rakit
  (px: 0.850, py: 0.935, ax: 0.850, ay: 0.676, top: false, minor: true), // pesawat amfibi
];

// ── 视角 5：通勤与特色车辆（严格 2×4 = 8 词，4 上 + 4 下）──
const List<AtlasPin> _kCityPins = [
  AtlasPin(id: 'tc_mikro', x: 0.150, y: 0.065, wordId: 'mikrolet', shortLabel: '小巴；面包车公交', kind: AtlasPinKind.label, displayName: 'Mikrolet', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'tc_bentor', x: 0.617, y: 0.065, wordId: 'bentor', shortLabel: '机动三轮车（becak motor）', kind: AtlasPinKind.label, displayName: 'Bentor', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'tc_ojol', x: 0.383, y: 0.155, wordId: 'ojek online', shortLabel: '网约摩的（简称 ojol）', kind: AtlasPinKind.label, displayName: 'Ojek Online', badgeLabel: '城市'),
  AtlasPin(id: 'tc_bak', x: 0.850, y: 0.155, wordId: 'mobil bak', shortLabel: '敞篷小货车；皮卡', kind: AtlasPinKind.label, displayName: 'Mobil Bak', badgeLabel: '货运'),
  AtlasPin(id: 'tc_eks', x: 0.150, y: 0.845, wordId: 'ekskavator', shortLabel: '挖掘机', kind: AtlasPinKind.label, displayName: 'Ekskavator', badgeLabel: '工程'),
  AtlasPin(id: 'tc_sampah', x: 0.617, y: 0.845, wordId: 'truk sampah', shortLabel: '垃圾车', kind: AtlasPinKind.label, displayName: 'Truk Sampah', badgeLabel: '城市'),
  AtlasPin(id: 'tc_kont', x: 0.383, y: 0.935, wordId: 'truk kontainer', shortLabel: '集装箱卡车', kind: AtlasPinKind.label, displayName: 'Truk Kontainer', badgeLabel: '货运'),
  AtlasPin(id: 'tc_molen', x: 0.850, y: 0.935, wordId: 'truk molen', shortLabel: '混凝土搅拌车', kind: AtlasPinKind.label, displayName: 'Truk Molen', badgeLabel: '工程'),
];

const List<_TrLeader> _kCityAnchors = [
  (px: 0.150, py: 0.065, ax: 0.150, ay: 0.312, top: true, minor: true), // mikrolet
  (px: 0.617, py: 0.065, ax: 0.625, ay: 0.338, top: true, minor: true), // bentor
  (px: 0.383, py: 0.155, ax: 0.383, ay: 0.312, top: true, minor: false), // ojek online
  (px: 0.850, py: 0.155, ax: 0.850, ay: 0.348, top: true, minor: false), // mobil bak
  (px: 0.150, py: 0.845, ax: 0.150, ay: 0.692, top: false, minor: false), // ekskavator
  (px: 0.617, py: 0.845, ax: 0.617, ay: 0.686, top: false, minor: false), // truk sampah
  (px: 0.383, py: 0.935, ax: 0.383, ay: 0.680, top: false, minor: false), // truk kontainer
  (px: 0.850, py: 0.935, ax: 0.850, ay: 0.686, top: false, minor: false), // truk molen
];

// ── 视角 6：轨道与舟艇（严格 2×4 = 8 词，4 上 + 4 下）──
const List<AtlasPin> _kRailWaterPins = [
  AtlasPin(id: 'tr_krl', x: 0.150, y: 0.065, wordId: 'commuter line', shortLabel: '通勤城铁；市郊快轨', kind: AtlasPinKind.label, displayName: 'Commuter Line', badgeLabel: '轨道'),
  AtlasPin(id: 'tr_trem', x: 0.617, y: 0.065, wordId: 'trem', shortLabel: '有轨电车', kind: AtlasPinKind.label, displayName: 'Trem', badgeLabel: '轨道'),
  AtlasPin(id: 'tr_loko', x: 0.383, y: 0.155, wordId: 'lokomotif', shortLabel: '火车头', kind: AtlasPinKind.label, displayName: 'Lokomotif', badgeLabel: '轨道'),
  AtlasPin(id: 'tr_mono', x: 0.850, y: 0.155, wordId: 'monorel', shortLabel: '单轨列车', kind: AtlasPinKind.label, displayName: 'Monorel', badgeLabel: '轨道'),
  AtlasPin(id: 'tr_nel', x: 0.150, y: 0.845, wordId: 'kapal nelayan', shortLabel: '渔船（印尼传统舷外浮木船）', kind: AtlasPinKind.label, displayName: 'Kapal Nelayan', badgeLabel: '水路', isMinor: true),
  AtlasPin(id: 'tr_karet', x: 0.617, y: 0.845, wordId: 'perahu karet', shortLabel: '橡皮船；冲锋舟', kind: AtlasPinKind.label, displayName: 'Perahu Karet', badgeLabel: '水路', isMinor: true),
  AtlasPin(id: 'tr_speed', x: 0.383, y: 0.935, wordId: 'speedboat', shortLabel: '快艇；汽艇', kind: AtlasPinKind.label, displayName: 'Speedboat', badgeLabel: '水路', isMinor: true),
  AtlasPin(id: 'tr_induk', x: 0.850, y: 0.935, wordId: 'kapal induk', shortLabel: '航空母舰', kind: AtlasPinKind.label, displayName: 'Kapal Induk', badgeLabel: '水路', isMinor: true),
];

const List<_TrLeader> _kRailWaterAnchors = [
  (px: 0.150, py: 0.065, ax: 0.150, ay: 0.330, top: true, minor: false), // commuter line
  (px: 0.617, py: 0.065, ax: 0.617, ay: 0.332, top: true, minor: false), // trem
  (px: 0.383, py: 0.155, ax: 0.383, ay: 0.320, top: true, minor: false), // lokomotif
  (px: 0.850, py: 0.155, ax: 0.850, ay: 0.330, top: true, minor: false), // monorel
  (px: 0.150, py: 0.845, ax: 0.150, ay: 0.680, top: false, minor: true), // kapal nelayan
  (px: 0.617, py: 0.845, ax: 0.617, ay: 0.672, top: false, minor: true), // perahu karet
  (px: 0.383, py: 0.935, ax: 0.383, ay: 0.675, top: false, minor: true), // speedboat
  (px: 0.850, py: 0.935, ax: 0.850, ay: 0.675, top: false, minor: true), // kapal induk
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
