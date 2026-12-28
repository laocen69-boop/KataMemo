library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 日常穿搭与印尼服饰场景图解（绑定 `top_服饰穿着`，全套 6 张严格 2×4 网格 = 48 词）。
///
/// 3 大类 × 2 张竖向滚动陈列图（全部严格 2×4 = 8 图标 / 页，纯印尼语图面，亮暗双模式自适应）：
/// - Tab 1「日常」（16 词）：
///   - 日常衣物（`Pakaian`）：`kaus`/`kemeja`/`jaket`/`sweter`/`celana panjang`/`celana pendek`/`rok`/`gaun`（8 词）；
///   - 外套与居家（`Luar & Rumah`）：`jas`/`rompi`/`jas hujan`/`mantel`/`daster`/`piama`/`dasi`/`baju renang`（8 词）；
/// - Tab 2「鞋配」（16 词）：
///   - 鞋帽包袜（`Aksesori`）：`topi`/`kacamata`/`jam tangan`/`sabuk`/`kaus kaki`/`sepatu`/`sandal`/`tas`（8 词）；
///   - 配饰与首饰（`Pelengkap`）：`syal`/`sarung tangan`/`helm`/`dompet`/`kalung`/`gelang`/`cincin`/`anting`（8 词）；
/// - Tab 3「印尼」（16 词）：
///   - 印尼经典（`Busana ID`）：`peci`/`belangkon`/`jilbab`/`selendang`/`batik`/`baju koko`/`kebaya`/`sarung`（8 词）；
///   - 地方与礼拜（`Busana Daerah`）：`songkok`/`udeng`/`mukena`/`gamis`/`songket`/`ulos`/`baju bodo`/`surjan`（8 词）。
final SceneAtlas kClothesAtlas = SceneAtlas(
  id: 'id_clothing',
  bookId: 'top_服饰穿着',
  title: '日常穿搭与服饰',
  subtitle: '日常（16 词）· 鞋配（16 词）· 印尼（16 词），全套统一 2×4',
  sourceNote: '无文字服装教学插画（融入印尼特色 peci、belangkon、jilbab、batik、baju koko、kebaya、sarung、songkok、udeng、mukena、gamis、songket、ulos、baju bodo、surjan，按 KBBI 规范词形标注）',
  views: [
    AtlasViewSpec(
      id: 'everyday_all',
      label: '日常',
      aspectRatio: 0.96,
      pins: const [],
      sections: [
        AtlasViewSpec(
          id: 'everyday',
          label: 'Pakaian · 日常衣物',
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
          id: 'outer',
          label: 'Luar & Rumah · 外套与居家',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/clothes_outer.png',
          primaryLegendLabel: 'Luar',
          minorLegendLabel: 'Rumah',
          painterBuilder: (ctx) => _ClothesCalloutPainter(
            anchors: _kOuterAnchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kOuterPins,
        ),
      ],
    ),
    AtlasViewSpec(
      id: 'accessories_all',
      label: '鞋配',
      aspectRatio: 0.96,
      pins: const [],
      sections: [
        AtlasViewSpec(
          id: 'accessories',
          label: 'Aksesori · 鞋帽包袜',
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
          id: 'details',
          label: 'Pelengkap · 配饰与首饰',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/clothes_details.png',
          primaryLegendLabel: 'Harian',
          minorLegendLabel: 'Perhiasan',
          painterBuilder: (ctx) => _ClothesCalloutPainter(
            anchors: _kDetailsAnchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kDetailsPins,
        ),
      ],
    ),
    AtlasViewSpec(
      id: 'indonesian_all',
      label: '印尼',
      aspectRatio: 0.96,
      pins: const [],
      sections: [
        AtlasViewSpec(
          id: 'indonesian',
          label: 'Busana ID · 印尼经典',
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
        AtlasViewSpec(
          id: 'trad_extra',
          label: 'Busana Daerah · 地方与礼拜',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/clothes_trad_extra.png',
          primaryLegendLabel: 'Ibadah',
          minorLegendLabel: 'Daerah',
          painterBuilder: (ctx) => _ClothesCalloutPainter(
            anchors: _kTradExtraAnchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kTradExtraPins,
        ),
      ],
    ),
  ],
);

typedef _CloLeader = ({double px, double py, double ax, double ay, bool top, bool minor});

// ── Tab 1 · 图 1：日常衣物（8 词）──
const List<AtlasPin> _kEverydayPins = [
  AtlasPin(id: 'cl_kaus', x: 0.19, y: 0.065, wordId: 'kaus', shortLabel: 'T恤；汗衫', kind: AtlasPinKind.label, displayName: 'Kaus', badgeLabel: '上装'),
  AtlasPin(id: 'cl_jaket', x: 0.60, y: 0.065, wordId: 'jaket', shortLabel: '夹克；外套', kind: AtlasPinKind.label, displayName: 'Jaket', badgeLabel: '外套'),
  AtlasPin(id: 'cl_kemeja', x: 0.39, y: 0.155, wordId: 'kemeja', shortLabel: '衬衫', kind: AtlasPinKind.label, displayName: 'Kemeja', badgeLabel: '上装'),
  AtlasPin(id: 'cl_sweter', x: 0.81, y: 0.155, wordId: 'sweter', shortLabel: '毛衣', kind: AtlasPinKind.label, displayName: 'Sweter', badgeLabel: '外套', isMinor: true),
  AtlasPin(id: 'cl_cpnj', x: 0.195, y: 0.845, wordId: 'celana panjang', shortLabel: '长裤', kind: AtlasPinKind.label, displayName: 'Celana Panjang', badgeLabel: '下装'),
  AtlasPin(id: 'cl_rok', x: 0.60, y: 0.845, wordId: 'rok', shortLabel: '裙子；半身裙', kind: AtlasPinKind.label, displayName: 'Rok', badgeLabel: '下装'),
  AtlasPin(id: 'cl_cpdk', x: 0.41, y: 0.935, wordId: 'celana pendek', shortLabel: '短裤', kind: AtlasPinKind.label, displayName: 'Celana Pendek', badgeLabel: '下装', isMinor: true),
  AtlasPin(id: 'cl_gaun', x: 0.82, y: 0.935, wordId: 'gaun', shortLabel: '连衣裙；礼服', kind: AtlasPinKind.label, displayName: 'Gaun', badgeLabel: '裙装'),
];

const List<_CloLeader> _kEverydayAnchors = [
  (px: 0.19, py: 0.065, ax: 0.190, ay: 0.330, top: true, minor: false),
  (px: 0.60, py: 0.065, ax: 0.605, ay: 0.330, top: true, minor: false),
  (px: 0.39, py: 0.155, ax: 0.395, ay: 0.330, top: true, minor: false),
  (px: 0.81, py: 0.155, ax: 0.815, ay: 0.330, top: true, minor: true),
  (px: 0.195, py: 0.845, ax: 0.185, ay: 0.620, top: false, minor: false),
  (px: 0.60, py: 0.845, ax: 0.605, ay: 0.590, top: false, minor: false),
  (px: 0.41, py: 0.935, ax: 0.395, ay: 0.580, top: false, minor: true),
  (px: 0.82, py: 0.935, ax: 0.815, ay: 0.620, top: false, minor: false),
];

// ── Tab 1 · 图 2：外套与居家（8 词）──
const List<AtlasPin> _kOuterPins = [
  AtlasPin(id: 'co_jas', x: 0.150, y: 0.065, wordId: 'jas', shortLabel: '西装上衣；礼服外套', kind: AtlasPinKind.label, displayName: 'Jas', badgeLabel: '外套'),
  AtlasPin(id: 'co_jhuj', x: 0.617, y: 0.065, wordId: 'jas hujan', shortLabel: '雨衣', kind: AtlasPinKind.label, displayName: 'Jas Hujan', badgeLabel: '外套'),
  AtlasPin(id: 'co_rompi', x: 0.383, y: 0.155, wordId: 'rompi', shortLabel: '马甲；背心', kind: AtlasPinKind.label, displayName: 'Rompi', badgeLabel: '外套'),
  AtlasPin(id: 'co_mantel', x: 0.850, y: 0.155, wordId: 'mantel', shortLabel: '大衣；风衣', kind: AtlasPinKind.label, displayName: 'Mantel', badgeLabel: '外套'),
  AtlasPin(id: 'co_daster', x: 0.150, y: 0.845, wordId: 'daster', shortLabel: '家居宽松连衣裙', kind: AtlasPinKind.label, displayName: 'Daster', badgeLabel: '居家', isMinor: true),
  AtlasPin(id: 'co_dasi', x: 0.617, y: 0.845, wordId: 'dasi', shortLabel: '领带', kind: AtlasPinKind.label, displayName: 'Dasi', badgeLabel: '正装', isMinor: true),
  AtlasPin(id: 'co_piama', x: 0.383, y: 0.935, wordId: 'piama', shortLabel: '睡衣', kind: AtlasPinKind.label, displayName: 'Piama', badgeLabel: '居家', isMinor: true),
  AtlasPin(id: 'co_renang', x: 0.850, y: 0.935, wordId: 'baju renang', shortLabel: '泳衣', kind: AtlasPinKind.label, displayName: 'Baju Renang', badgeLabel: '运动', isMinor: true),
];

const List<_CloLeader> _kOuterAnchors = [
  (px: 0.150, py: 0.065, ax: 0.150, ay: 0.345, top: true, minor: false), // jas
  (px: 0.617, py: 0.065, ax: 0.617, ay: 0.355, top: true, minor: false), // jas hujan
  (px: 0.383, py: 0.155, ax: 0.383, ay: 0.345, top: true, minor: false), // rompi
  (px: 0.850, py: 0.155, ax: 0.850, ay: 0.355, top: true, minor: false), // mantel
  (px: 0.150, py: 0.845, ax: 0.150, ay: 0.650, top: false, minor: true), // daster
  (px: 0.617, py: 0.845, ax: 0.617, ay: 0.650, top: false, minor: true), // dasi
  (px: 0.383, py: 0.935, ax: 0.365, ay: 0.630, top: false, minor: true), // piama (pajama shirt body)
  (px: 0.850, py: 0.935, ax: 0.850, ay: 0.650, top: false, minor: true), // baju renang
];

// ── Tab 2 · 图 1：鞋帽包袜（8 词）──
const List<AtlasPin> _kAccessoriesPins = [
  AtlasPin(id: 'ca_topi', x: 0.155, y: 0.065, wordId: 'topi', shortLabel: '帽子', kind: AtlasPinKind.label, displayName: 'Topi', badgeLabel: '配饰'),
  AtlasPin(id: 'ca_jamt', x: 0.62, y: 0.065, wordId: 'jam tangan', shortLabel: '手表', kind: AtlasPinKind.label, displayName: 'Jam Tangan', badgeLabel: '配饰'),
  AtlasPin(id: 'ca_kaca', x: 0.39, y: 0.155, wordId: 'kacamata', shortLabel: '眼镜', kind: AtlasPinKind.label, displayName: 'Kacamata', badgeLabel: '配饰', isMinor: true),
  AtlasPin(id: 'ca_sabuk', x: 0.845, y: 0.155, wordId: 'sabuk', shortLabel: '腰带；皮带', kind: AtlasPinKind.label, displayName: 'Sabuk', badgeLabel: '配饰', isMinor: true),
  AtlasPin(id: 'ca_kaki', x: 0.16, y: 0.845, wordId: 'kaus kaki', shortLabel: '袜子；长袜', kind: AtlasPinKind.label, displayName: 'Kaus Kaki', badgeLabel: '鞋袜', isMinor: true),
  AtlasPin(id: 'ca_sandal', x: 0.62, y: 0.845, wordId: 'sandal', shortLabel: '凉鞋；拖鞋', kind: AtlasPinKind.label, displayName: 'Sandal', badgeLabel: '鞋袜'),
  AtlasPin(id: 'ca_sepatu', x: 0.39, y: 0.935, wordId: 'sepatu', shortLabel: '鞋子', kind: AtlasPinKind.label, displayName: 'Sepatu', badgeLabel: '鞋袜'),
  AtlasPin(id: 'ca_tas', x: 0.85, y: 0.935, wordId: 'tas', shortLabel: '包；袋子', kind: AtlasPinKind.label, displayName: 'Tas', badgeLabel: '包袋'),
];

const List<_CloLeader> _kAccessoriesAnchors = [
  (px: 0.155, py: 0.065, ax: 0.160, ay: 0.335, top: true, minor: false),
  (px: 0.62, py: 0.065, ax: 0.618, ay: 0.330, top: true, minor: false),
  (px: 0.39, py: 0.155, ax: 0.392, ay: 0.340, top: true, minor: true),
  (px: 0.845, py: 0.155, ax: 0.850, ay: 0.355, top: true, minor: true),
  (px: 0.16, py: 0.845, ax: 0.155, ay: 0.660, top: false, minor: true),
  (px: 0.62, py: 0.845, ax: 0.625, ay: 0.655, top: false, minor: false),
  (px: 0.39, py: 0.935, ax: 0.390, ay: 0.670, top: false, minor: false),
  (px: 0.85, py: 0.935, ax: 0.848, ay: 0.665, top: false, minor: false),
];

// ── Tab 2 · 图 2：配饰与首饰（8 词）──
const List<AtlasPin> _kDetailsPins = [
  AtlasPin(id: 'cd_syal', x: 0.150, y: 0.065, wordId: 'syal', shortLabel: '围巾；披肩', kind: AtlasPinKind.label, displayName: 'Syal', badgeLabel: '配饰'),
  AtlasPin(id: 'cd_helm', x: 0.617, y: 0.065, wordId: 'helm', shortLabel: '头盔（骑行常见）', kind: AtlasPinKind.label, displayName: 'Helm', badgeLabel: '出行'),
  AtlasPin(id: 'cd_stang', x: 0.383, y: 0.155, wordId: 'sarung tangan', shortLabel: '手套', kind: AtlasPinKind.label, displayName: 'Sarung Tangan', badgeLabel: '配饰'),
  AtlasPin(id: 'cd_dompet', x: 0.850, y: 0.155, wordId: 'dompet', shortLabel: '钱包；皮夹', kind: AtlasPinKind.label, displayName: 'Dompet', badgeLabel: '包袋'),
  AtlasPin(id: 'cd_kalung', x: 0.150, y: 0.845, wordId: 'kalung', shortLabel: '项链', kind: AtlasPinKind.label, displayName: 'Kalung', badgeLabel: '首饰', isMinor: true),
  AtlasPin(id: 'cd_cincin', x: 0.617, y: 0.845, wordId: 'cincin', shortLabel: '戒指', kind: AtlasPinKind.label, displayName: 'Cincin', badgeLabel: '首饰', isMinor: true),
  AtlasPin(id: 'cd_gelang', x: 0.383, y: 0.935, wordId: 'gelang', shortLabel: '手镯；手链', kind: AtlasPinKind.label, displayName: 'Gelang', badgeLabel: '首饰', isMinor: true),
  AtlasPin(id: 'cd_anting', x: 0.850, y: 0.935, wordId: 'anting', shortLabel: '耳环；耳坠', kind: AtlasPinKind.label, displayName: 'Anting', badgeLabel: '首饰', isMinor: true),
];

const List<_CloLeader> _kDetailsAnchors = [
  (px: 0.150, py: 0.065, ax: 0.150, ay: 0.350, top: true, minor: false), // syal
  (px: 0.617, py: 0.065, ax: 0.617, ay: 0.335, top: true, minor: false), // helm
  (px: 0.383, py: 0.155, ax: 0.345, ay: 0.350, top: true, minor: false), // sarung tangan (left glove)
  (px: 0.850, py: 0.155, ax: 0.850, ay: 0.350, top: true, minor: false), // dompet
  (px: 0.150, py: 0.845, ax: 0.150, ay: 0.745, top: false, minor: true), // kalung (pearl pendant)
  (px: 0.617, py: 0.845, ax: 0.617, ay: 0.678, top: false, minor: true), // cincin (gemstone)
  (px: 0.383, py: 0.935, ax: 0.383, ay: 0.680, top: false, minor: true), // gelang (front gold rim)
  (px: 0.850, py: 0.935, ax: 0.808, ay: 0.695, top: false, minor: true), // anting (left coral drop)
];

// ── Tab 3 · 图 1：印尼经典服饰（8 词）──
const List<AtlasPin> _kIndonesianPins = [
  AtlasPin(id: 'ci_peci', x: 0.165, y: 0.065, wordId: 'peci', shortLabel: '无檐绒帽（印尼男帽，≈ songkok）', kind: AtlasPinKind.label, displayName: 'Peci', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'ci_jilbab', x: 0.615, y: 0.065, wordId: 'jilbab', shortLabel: '穆斯林头巾；希贾布', kind: AtlasPinKind.label, displayName: 'Jilbab', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'ci_blang', x: 0.395, y: 0.155, wordId: 'belangkon', shortLabel: '布朗空帽（爪哇蜡染男帽）', kind: AtlasPinKind.label, displayName: 'Belangkon', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'ci_selen', x: 0.83, y: 0.155, wordId: 'selendang', shortLabel: '披巾；纱巾', kind: AtlasPinKind.label, displayName: 'Selendang', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'ci_batik', x: 0.165, y: 0.845, wordId: 'batik', shortLabel: '蜡染；蜡染衫', kind: AtlasPinKind.label, displayName: 'Batik', badgeLabel: '印尼特色'),
  AtlasPin(id: 'ci_kebaya', x: 0.615, y: 0.845, wordId: 'kebaya', shortLabel: '卡巴雅（传统女式长袖上衣）', kind: AtlasPinKind.label, displayName: 'Kebaya', badgeLabel: '印尼特色'),
  AtlasPin(id: 'ci_koko', x: 0.39, y: 0.935, wordId: 'baju koko', shortLabel: '穆斯林男式立领上衣', kind: AtlasPinKind.label, displayName: 'Baju Koko', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'ci_sarung', x: 0.84, y: 0.935, wordId: 'sarung', shortLabel: '纱笼', kind: AtlasPinKind.label, displayName: 'Sarung', badgeLabel: '印尼特色'),
];

const List<_CloLeader> _kIndonesianAnchors = [
  (px: 0.165, py: 0.065, ax: 0.165, ay: 0.335, top: true, minor: true),
  (px: 0.615, py: 0.065, ax: 0.615, ay: 0.330, top: true, minor: true),
  (px: 0.395, py: 0.155, ax: 0.390, ay: 0.335, top: true, minor: true),
  (px: 0.83, py: 0.155, ax: 0.835, ay: 0.330, top: true, minor: true),
  (px: 0.165, py: 0.845, ax: 0.165, ay: 0.660, top: false, minor: false),
  (px: 0.615, py: 0.845, ax: 0.620, ay: 0.655, top: false, minor: false),
  (px: 0.39, py: 0.935, ax: 0.390, ay: 0.655, top: false, minor: true),
  (px: 0.84, py: 0.935, ax: 0.835, ay: 0.660, top: false, minor: false),
];

// ── Tab 3 · 图 2：地方与礼拜服饰（8 词）──
const List<AtlasPin> _kTradExtraPins = [
  AtlasPin(id: 'ct_songkok', x: 0.150, y: 0.065, wordId: 'songkok', shortLabel: '宋谷帽（黑丝绒男帽，≈ peci）', kind: AtlasPinKind.label, displayName: 'Songkok', badgeLabel: '礼拜'),
  AtlasPin(id: 'ct_mukena', x: 0.617, y: 0.065, wordId: 'mukena', shortLabel: '穆斯林女子礼拜服', kind: AtlasPinKind.label, displayName: 'Mukena', badgeLabel: '礼拜'),
  AtlasPin(id: 'ct_udeng', x: 0.383, y: 0.155, wordId: 'udeng', shortLabel: '传统男式头巾（巴厘/爪哇）', kind: AtlasPinKind.label, displayName: 'Udeng', badgeLabel: '地方', isMinor: true),
  AtlasPin(id: 'ct_gamis', x: 0.850, y: 0.155, wordId: 'gamis', shortLabel: '长袍（穆斯林宽松长款连衣袍）', kind: AtlasPinKind.label, displayName: 'Gamis', badgeLabel: '礼拜'),
  AtlasPin(id: 'ct_songket', x: 0.150, y: 0.845, wordId: 'songket', shortLabel: '宋吉锦（金银线传统织锦）', kind: AtlasPinKind.label, displayName: 'Songket', badgeLabel: '地方', isMinor: true),
  AtlasPin(id: 'ct_bodo', x: 0.617, y: 0.845, wordId: 'baju bodo', shortLabel: '博多服（布吉斯-望加锡女装）', kind: AtlasPinKind.label, displayName: 'Baju Bodo', badgeLabel: '地方', isMinor: true),
  AtlasPin(id: 'ct_ulos', x: 0.383, y: 0.935, wordId: 'ulos', shortLabel: '乌洛斯（巴塔克传统织锦披肩）', kind: AtlasPinKind.label, displayName: 'Ulos', badgeLabel: '地方', isMinor: true),
  AtlasPin(id: 'ct_surjan', x: 0.850, y: 0.935, wordId: 'surjan', shortLabel: '爪哇立领男上衣（lurik 条纹）', kind: AtlasPinKind.label, displayName: 'Surjan', badgeLabel: '地方', isMinor: true),
];

const List<_CloLeader> _kTradExtraAnchors = [
  (px: 0.150, py: 0.065, ax: 0.150, ay: 0.365, top: true, minor: false), // songkok
  (px: 0.617, py: 0.065, ax: 0.617, ay: 0.350, top: true, minor: false), // mukena
  (px: 0.383, py: 0.155, ax: 0.383, ay: 0.350, top: true, minor: true), // udeng
  (px: 0.850, py: 0.155, ax: 0.850, ay: 0.350, top: true, minor: false), // gamis
  (px: 0.150, py: 0.845, ax: 0.150, ay: 0.650, top: false, minor: true), // songket
  (px: 0.617, py: 0.845, ax: 0.617, ay: 0.650, top: false, minor: true), // baju bodo
  (px: 0.383, py: 0.935, ax: 0.355, ay: 0.665, top: false, minor: true), // ulos (left maroon drape)
  (px: 0.850, py: 0.935, ax: 0.850, ay: 0.650, top: false, minor: true), // surjan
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
