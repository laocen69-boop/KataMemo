library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'body_atlas.dart';
import 'clothes_atlas.dart';
import 'color_atlas.dart';
import 'cooking_atlas.dart';
import 'culture_atlas.dart';
import 'direction_atlas.dart';
import 'emotion_atlas.dart';
import 'family_atlas.dart';
import 'food_atlas.dart';
import 'home_atlas.dart';
import 'indonesia_unified_atlas.dart';
import 'kitchen_atlas.dart';
import 'number_atlas.dart';
import 'produce_atlas.dart';
import 'spices_atlas.dart';
import 'stationery_atlas.dart';
import 'street_atlas.dart';
import 'time_calendar_atlas.dart';
import 'transport_atlas.dart';

/// 图解标点的语义类别：地图用 `island` / `city` / `landmark` 做清晰视觉分层；
/// 矢量方位/关系图用 `label`；编号解剖/场景图用默认的 `numbered`。
enum AtlasPinKind { numbered, island, city, landmark, label }

/// 行政区与地理要素层级（仅地图类图解使用；其余图解保持 [none]）。
///
/// 图面严格按层级区分视觉符号，避免把「省 / 首都 / 省会 / 一般市县 / 岛屿 / 水域」混画成同一种圆点：
/// - [capital]：国家首都（红色双环圆点）
/// - [province]：一级行政区 · 省/特区（靛蓝圆角方框徽章）
/// - [provCapital]：二级行政区 · 省会（品牌绿双环圆点）
/// - [city]：市 / 县（品牌绿小圆点）
/// - [island]：岛屿 / 群岛（浅绿胶囊）
/// - [landmark]：火山 / 地标（琥珀菱形）或海峡 / 海域 / 河湖（海蓝菱形）
enum AtlasAdminLevel {
  none,
  capital,
  province,
  provCapital,
  city,
  island,
  landmark,
}

/// 图解上的单个热区标点（归一化坐标 0..1，任意屏幕宽度自适应）。
class AtlasPin {
  const AtlasPin({
    required this.id,
    required this.x,
    required this.y,
    required this.wordId,
    this.shortLabel,
    this.kind = AtlasPinKind.numbered,
    this.displayName,
    this.labelOffset = Offset.zero,
    this.isCapital = false,
    this.isMinor = false,
    this.badgeLabel,
    this.adminLevel = AtlasAdminLevel.none,
    this.drillDownBookId,
  })  : assert(x >= 0 && x <= 1, 'x 必须在 [0, 1] 内'),
        assert(y >= 0 && y <= 1, 'y 必须在 [0, 1] 内');

  /// 视图内唯一标识。
  final String id;

  /// 相对画布宽度的横向位置（0 = 左边，1 = 右边）。
  final double x;

  /// 相对画布高度的纵向位置（0 = 顶边，1 = 底边）。
  final double y;

  /// 绑定的真实词条 `words.id`（小写无声调）。
  final String wordId;

  /// 可选短备注（仅用于底部词卡辅助说明）。
  final String? shortLabel;

  /// 标点样式分类（默认编号圆点；地图区分岛屿/城市/火山海峡）。
  final AtlasPinKind kind;

  /// 图面上显示的精简中文名（仅 `island`/`city`/`landmark` 使用）。
  final String? displayName;

  /// 标签相对标点中心的微调偏移（像素，用于避让相邻海岸线或点位）。
  final Offset labelOffset;

  /// 是否为首都/核心枢纽（`city` 渲染双环重点点）。
  final bool isCapital;

  /// 是否为次要/小面积离岛（`island` 不再画大胶囊，改用低调小圆点与淡化小字）。
  final bool isMinor;

  /// 可选自定义类别徽章文案（覆盖 `kindLabel` 默认值，用于方位/空间/家谱等通用图解）。
  final String? badgeLabel;

  /// 行政区/地理层级（地图专用；`none` 时回退到 [kind] 与 [isCapital]）。
  final AtlasAdminLevel adminLevel;

  /// 可选下钻目标词书 `bookId`（例如总图选中 `Jawa` 后底部词卡显示「进入细图 ▸」）。
  final String? drillDownBookId;

  /// 类别中文短名。
  String get kindLabel {
    if (badgeLabel != null && badgeLabel!.isNotEmpty) return badgeLabel!;
    switch (adminLevel) {
      case AtlasAdminLevel.capital:
        return '国家首都';
      case AtlasAdminLevel.province:
        return '一级行政区 · 省/特区';
      case AtlasAdminLevel.provCapital:
        return '省会城市';
      case AtlasAdminLevel.city:
        return '市 / 县';
      case AtlasAdminLevel.island:
        return '岛屿 / 群岛';
      case AtlasAdminLevel.landmark:
        return '地标 / 自然';
      case AtlasAdminLevel.none:
        break;
    }
    return switch (kind) {
      AtlasPinKind.island => '岛屿/群岛',
      AtlasPinKind.city => isCapital ? '首都' : '城市',
      AtlasPinKind.landmark => '地标/海峡',
      AtlasPinKind.label => '方位',
      AtlasPinKind.numbered => '',
    };
  }

  /// 是否属于水域类地标（海峡/海域/河流/湖泊/大洋）→ 渲染为海蓝菱形以与火山/古迹区分。
  bool get isWaterLandmark {
    if (kind != AtlasPinKind.landmark &&
        adminLevel != AtlasAdminLevel.landmark) {
      return false;
    }
    final bl = badgeLabel ?? '';
    if (bl.contains('海峡') ||
        bl.contains('海域') ||
        bl.contains('河') ||
        bl.contains('湖') ||
        bl.contains('洋')) {
      return true;
    }
    final dn = displayName ?? '';
    return dn.startsWith('Selat ') ||
        dn.startsWith('Laut ') ||
        dn.startsWith('Sungai ') ||
        dn.startsWith('Danau ') ||
        dn.startsWith('Samudra ') ||
        dn.startsWith('Bengawan ');
  }
}

/// 单个图解视角（例如人体图的「正面」「背面」「五官」「内脏」）。
///
/// 支持三种内容来源：
/// - `assetPath`：经核验的真实参考图资源（PNG/WebP）；
/// - `painterBuilder`：纯几何矢量绘制（如罗盘、空间方位示意箱、色卡墙），零图片体积；
/// - `customBuilder`：可交互学习组件（如可拖动调时的印尼语报时钟表）。
class AtlasViewSpec {
  const AtlasViewSpec({
    required this.id,
    required this.label,
    required this.aspectRatio,
    required this.pins,
    this.assetPath,
    this.painterBuilder,
    this.interactivePainterBuilder,
    this.customBuilder,
    this.primaryLegendLabel,
    this.minorLegendLabel,
    this.isDetailGeoMap = false,
    this.sections = const [],
  }) : assert(aspectRatio > 0, 'aspectRatio 必须大于 0');

  /// 同一 Tab 内竖向滚动堆叠的子图块（消除「基础 / 进阶 / 扩展 / 更多」等碎片 Tab）。
  /// 若非空，整页模式上下无缝滚动展示；内嵌预览模式自动定位到包含目标词的那一块。
  final List<AtlasViewSpec> sections;

  List<AtlasViewSpec> get effectiveSections =>
      sections.isNotEmpty ? sections : [this];

  List<AtlasPin> get allPins =>
      sections.isNotEmpty ? [for (final s in sections) ...s.pins] : pins;

  final String id;
  final String label;

  /// 画布宽高比（宽 / 高），用来保证缩放后热区与底图严格对齐。
  final double aspectRatio;

  final String? assetPath;
  final CustomPainter Function(BuildContext context)? painterBuilder;

  /// 可选联动底图绘制器：传入当前选中词 `selectedWordId`（用于地图高亮当前选中省份多边形）。
  final CustomPainter Function(BuildContext context, String? selectedWordId)?
      interactivePainterBuilder;

  /// 精细地理分图标志：开启后岛屿用无边框斜体地图文字呈现，避免多余气泡遮挡城市与省界。
  final bool isDetailGeoMap;

  /// 可选自定义交互视角组件（提供时替代 `InteractiveViewer` 与静态底部词卡；接收 `initialWordId` 以便按词自动拨到对应状态）。
  final Widget Function(BuildContext context, String? initialWordId)? customBuilder;

  /// 可选底栏图例文案（覆盖 `AtlasPinKind.label` 默认的 `Arah Utama` / `Arah Lain`）。
  final String? primaryLegendLabel;
  final String? minorLegendLabel;

  final List<AtlasPin> pins;
}

/// 一套完整的场景图解，绑定到一个真实的词书节点 `BookNode.id`。
class SceneAtlas {
  const SceneAtlas({
    required this.id,
    required this.bookId,
    required this.title,
    required this.views,
    this.subtitle = '',
    this.sourceNote = '',
  });

  final String id;

  /// 对应 `books.json` 的真实 `id`（如 `top_身体部位`、`topc_方向方位`、`prop`）。
  final String bookId;

  final String title;
  final String subtitle;

  /// 图资来源与核验说明（知识性图解必须注明参考来源）。
  final String sourceNote;

  final List<AtlasViewSpec> views;
}

/// 词条到图解标点的反向引用（助记区联动用，零图片复制）。
class AtlasRef {
  const AtlasRef({
    required this.atlas,
    required this.view,
    required this.pin,
    required this.pinNumber,
  });

  final SceneAtlas atlas;
  final AtlasViewSpec view;
  final AtlasPin pin;

  /// 在该视角内的 1-based 编号，与图中圆点数字一致。
  final int pinNumber;
}

/// 图解防重叠门禁返回的冲突标点对。
class AtlasPinOverlap {
  const AtlasPinOverlap({
    required this.a,
    required this.b,
    required this.distance,
  });

  final AtlasPin a;
  final AtlasPin b;

  /// 以画布宽度为基准的归一化欧氏距离。
  final double distance;

  @override
  String toString() =>
      '${a.id}(${a.wordId}) <-> ${b.id}(${b.wordId}): dist=${distance.toStringAsFixed(3)}';
}

/// 全局图解注册表与几何防重叠校验工具。
///
/// ⚠️ **生产列表 `kSceneAtlases` 默认保持为空**：只有经真实图资核验、
///    通过 [findOverlappingPins] 零重叠检查且所有 `wordId` 核对存在于词库的图解
///    才允许注册上线，杜绝占位假图或死入口。
class SceneAtlasRegistry {
  SceneAtlasRegistry._();

  /// 已上线、经真实图资核验的图解列表。
  static final List<SceneAtlas> kSceneAtlases = <SceneAtlas>[
    kDirectionAtlas,
    kColorAtlas,
    kFamilyAtlas,
    kTimeCalendarAtlas,
    kBodyAtlas,
    kHomeAtlas,
    kKitchenAtlas,
    kClothesAtlas,
    kStationeryAtlas,
    kTransportAtlas,
    kProduceAtlas,
    kEmotionAtlas,
    kNumberAtlas,
    kFoodAtlas,
    kSpicesAtlas,
    kCookingAtlas,
    kCultureAtlas,
    kStreetAtlas,
    kIndonesiaUnifiedAtlas,
  ];

  static Map<String, List<AtlasRef>>? _defaultRefCache;

  /// 检查同一视角内是否存在间距过近/可能重叠的标点。
  ///
  /// - `AtlasPinKind.numbered` 标点：以画布宽度为 1.0 计算中心距，要求 `>= minDistance`
  ///   （默认 `0.095`，在 320px 宽屏下约 ≥ 30px，大于 `24px` 标点圆直径并留有缝隙）。
  /// - 分层地图标点（`island`/`city`/`landmark`）：按 [referenceWidth] 换算真实渲染
  ///   热区矩形（岛屿胶囊叠加 `labelOffset`），检查任意两热区不发生重叠碰撞。
  static List<AtlasPinOverlap> findOverlappingPins(
    List<AtlasPin> pins, {
    double minDistance = 0.095,
    double aspectRatio = 1.0,
    double referenceWidth = 362.0,
  }) {
    final safeRatio = aspectRatio > 0 ? aspectRatio : 1.0;
    final refW = referenceWidth > 0 ? referenceWidth : 362.0;
    final refH = refW / safeRatio;

    Rect markerRect(AtlasPin p) {
      if (p.adminLevel == AtlasAdminLevel.province) {
        final label = p.displayName ?? p.wordId;
        var textW = 0.0;
        for (final rune in label.runes) {
          textW += rune < 128 ? 5.2 : 8.8;
        }
        return Rect.fromCenter(
          center: Offset(p.x * refW + p.labelOffset.dx, p.y * refH + p.labelOffset.dy),
          width: textW + 8.0,
          height: 15.0,
        );
      }
      if ((p.kind == AtlasPinKind.island && !p.isMinor) ||
          p.kind == AtlasPinKind.label) {
        final isSemantic = p.kind == AtlasPinKind.label;
        final label = p.displayName ?? p.wordId;
        var textW = 0.0;
        for (final rune in label.runes) {
          textW += rune < 128
              ? (isSemantic ? 5.8 : 5.6)
              : (isSemantic ? 9.8 : 9.5);
        }
        final w = textW + (isSemantic ? 16.0 : 10.0);
        final h = isSemantic ? 22.0 : 18.0;
        return Rect.fromCenter(
          center: Offset(p.x * refW + p.labelOffset.dx, p.y * refH + p.labelOffset.dy),
          width: w,
          height: h,
        );
      }
      final s = p.kind == AtlasPinKind.landmark
          ? 11.4
          : (p.isCapital || p.adminLevel == AtlasAdminLevel.capital
              ? 13.0
              : (p.adminLevel == AtlasAdminLevel.provCapital
                  ? 11.0
                  : (p.isMinor ? 6.0 : 7.5)));
      return Rect.fromCenter(
        center: Offset(p.x * refW, p.y * refH),
        width: s,
        height: s,
      );
    }

    final overlaps = <AtlasPinOverlap>[];
    for (var i = 0; i < pins.length; i++) {
      for (var j = i + 1; j < pins.length; j++) {
        final a = pins[i];
        final b = pins[j];
        if (a.kind == AtlasPinKind.numbered && b.kind == AtlasPinKind.numbered) {
          final dx = a.x - b.x;
          // 纵向按宽高比换算回与横向同一物理尺度，避免矮胖画布误判
          final dy = (a.y - b.y) / safeRatio;
          final dist = math.sqrt(dx * dx + dy * dy);
          if (dist < minDistance) {
            overlaps.add(AtlasPinOverlap(a: a, b: b, distance: dist));
          }
        } else {
          final ra = markerRect(a);
          final rb = markerRect(b);
          if (ra.overlaps(rb)) {
            final dx = (ra.center.dx - rb.center.dx) / refW;
            final dy = (ra.center.dy - rb.center.dy) / refW;
            overlaps.add(AtlasPinOverlap(
              a: a,
              b: b,
              distance: math.sqrt(dx * dx + dy * dy),
            ));
          }
        }
      }
    }
    return overlaps;
  }

  /// 查找某词书绑定的图解。
  static SceneAtlas? atlasForBook(
    String bookId, {
    List<SceneAtlas>? atlases,
  }) {
    if (atlases == null && kIdnUnifiedBookIds.contains(bookId)) {
      return kIndonesiaUnifiedAtlas;
    }
    final normalized = (bookId == 'pkp_all' || bookId == 'prop')
        ? 'pk_place'
        : bookId;
    final list = atlases ?? kSceneAtlases;
    for (final a in list) {
      if (a.bookId == normalized) return a;
    }
    return null;
  }

  static bool hasAtlasForBook(
    String bookId, {
    List<SceneAtlas>? atlases,
  }) =>
      atlasForBook(bookId, atlases: atlases) != null;

  /// 是否有任意「主题词库」（`top_` / `topc_`）已上线图解。
  static bool hasAnyTopicAtlas({List<SceneAtlas>? atlases}) {
    final list = atlases ?? kSceneAtlases;
    return list.any(
      (a) => a.bookId.startsWith('top_') || a.bookId.startsWith('topc_'),
    );
  }

  /// 同主题高频衍生/复合词 → 图解锚点词回退映射（不污染图面标点数，查词仍能跳到对应图解位置）。
  /// ⚠️ 增删键后必须通过 `scene_atlas_test.dart` 的「全部别名均命中真实图解标点」断言。
  static const Map<String, String> kAtlasWordAliases = <String, String>{
    // 亲属称谓（family_atlas）
    'ayah mertua': 'mertua',
    'ibu mertua': 'mertua',
    'camer': 'mertua',
    'kakak ipar': 'ipar',
    'adik ipar': 'ipar',
    'ipar laki-laki': 'ipar',
    'ipar perempuan': 'ipar',
    'menantu laki-laki': 'menantu',
    'menantu perempuan': 'menantu',
    'mantu': 'menantu',
    'kakek buyut': 'buyut',
    'nenek buyut': 'buyut',
    'piut': 'cucu',
    'cicit': 'cucu',
    'ponakan': 'keponakan',
    'saudara kandung': 'saudara',
    'saudara tiri': 'saudara',
    'saudara angkat': 'saudara',
    'saudara sepupu': 'sepupu',
    'anak kandung': 'anak',
    'anak tiri': 'anak',
    'anak angkat': 'anak',
    'anak sulung': 'anak',
    'anak tengah': 'anak',
    'anak bungsu': 'anak',
    'anak tunggal': 'anak',
    'semata wayang': 'anak',
    'ayah tiri': 'ayah',
    'ibu tiri': 'ibu',
    'orang tua kandung': 'orang tua',
    'orang tua tiri': 'orang tua',
    'orang tua angkat': 'orang tua',
    'kakak kandung': 'kakak',
    'adik kandung': 'adik',
    'suami istri': 'suami',
    'pakcik': 'paman',
    'makcik': 'bibi',
    'opa': 'kakek',
    'oma': 'nenek',
    'mbah': 'kakek',
    'bapak': 'ayah',
    'mama': 'ibu',
    'papa': 'ayah',
    'ayahanda': 'ayah',
    'ibunda': 'ibu',
    'adinda': 'adik',
    'kakanda': 'kakak',
    'ayunda': 'kakak',
    // 时间与日历（time_calendar_atlas）
    'hari ini': 'sekarang',
    'setiap hari': 'selalu',
    'kadang': 'kadang-kadang',
    'kapan-kapan': 'jarang',
    'dini hari': 'subuh',
    'fajar': 'subuh',
    'senja': 'sore',
    'petang': 'sore',
    'tengah hari': 'siang',
    'esok': 'besok',
    'besok lusa': 'lusa',
    'semalam': 'malam',
    'tadi': 'sekarang',
    'nanti': 'sekarang',
    'kini': 'sekarang',
    'terkadang': 'kadang-kadang',
    'kerap': 'sering',
    'senantiasa': 'selalu',
    'sesekali': 'kadang-kadang',
    'biasanya': 'sering',
    'pernah': 'tidak pernah',
    'sepekan': 'pekan',
    'sebulan': 'bulan',
    'setahun': 'tahun',
    'dekade': 'tahun',
    'tanggal': 'bulan',
    'pukul': 'jam',
    'lebih': 'lewat',
    'pas': 'tepat',
    // 方向与空间介词（direction_atlas）
    'sebelah': 'samping',
    'di atas': 'atas',
    'di bawah': 'bawah',
    'di dalam': 'dalam',
    'di luar': 'luar',
    'di depan': 'depan',
    'seberang': 'depan',
    'sekeliling': 'tengah',
    'sekitar': 'tengah',
    'sisi': 'samping',
    'tepi': 'samping',
    'ujung': 'depan',
    'pinggir': 'samping',
    'dekat': 'samping',
    'jauh': 'belakang',
    'antara': 'tengah',
    'arah': 'utara',
    // 颜色色阶（color_atlas）
    'kuning gading': 'krem',
    'kuning langsat': 'kuning',
    'hijau lumut': 'hijau tua',
    'biru laut': 'biru',
    'biru dongker': 'biru tua',
    'merah darah': 'merah tua',
    'merah delima': 'merah',
    'merah cabai': 'merah',
    'cokelat muda': 'cokelat',
    'hitam pekat': 'hitam',
    'putih bersih': 'putih',
    // 身体部位（body_atlas）
    'mulut': 'bibir',
    'gusi': 'gigi',
    'rahang': 'dagu',
    'lubang hidung': 'hidung',
    'kelopak mata': 'mata',
    'kumis': 'bibir',
    'jenggot': 'dagu',
    'bokong': 'pantat',
    'pusar': 'perut',
    'pinggul': 'pinggang',
    'tulang belakang': 'punggung',
    'jari': 'tangan',
    'jempol': 'tangan',
    'ibu jari': 'tangan',
    'jari telunjuk': 'tangan',
    'jari tengah': 'tangan',
    'jari manis': 'tangan',
    'jari kelingking': 'tangan',
    'kuku': 'tangan',
    'telapak tangan': 'tangan',
    'punggung tangan': 'tangan',
    'pergelangan tangan': 'tangan',
    'pergelangan kaki': 'kaki',
    'mata kaki': 'kaki',
    'kelingking kaki': 'kaki',
    'ibu kaki': 'kaki',
    'punggung kaki': 'kaki',
    'lekuk lutut': 'lutut',
    'lipat lutut': 'lutut',
    'belakang tangan': 'tangan',
    'ibu tangan': 'tangan',
    'kerongkongan': 'tenggorokan',
    'limpa': 'lambung',
    'pankreas': 'lambung',
    'telapak': 'tangan',
    'tengkorak': 'kepala',
    // 房间与家居（home_atlas，联动 topc_房屋居所）
    'rumah': 'atap',
    'kamar': 'ranjang',
    'ruang': 'sofa',
    'lantai': 'karpet',
    'bangku': 'kursi',
    'bufet': 'rak',
    'plafon': 'lampu',
    'tiang': 'dinding',
    'tangga': 'balkon',
    'taman': 'halaman',
    'pintu depan': 'pintu',
    'pintu belakang': 'pintu',
    'lukisan': 'jam dinding',
    'bantal kursi': 'sofa',
    'bantal guling': 'guling',
    'lemari pakaian': 'lemari',
    'meja rias': 'cermin',
    'laci': 'meja',
    'kamar mandi': 'bak mandi',
    'pasta gigi': 'sikat gigi',
    'ember': 'gayung',
    'dipan': 'ranjang',
    'kamar tidur': 'ranjang',
    'tempat tidur': 'ranjang',
    'katil': 'ranjang',
    'ruangan': 'sofa',
    'pintu masuk': 'pintu',
    'pintu keluar': 'pintu',
    'kamar kecil': 'toilet',
    'tingkap': 'jendela',
    'bubungan': 'atap',
    // 厨房与餐桌（kitchen_atlas，联动 topc_餐具）
    'dapur': 'kompor',
    'kuali': 'wajan',
    'periuk': 'panci',
    'kukusan': 'dandang',
    'lesung': 'cobek',
    'sangkalan': 'talenan',
    'nampan': 'teko',
    'mangkok': 'mangkuk',
    'botol': 'gelas',
    'meja makan': 'piring',
    'teko teh': 'teko',
    // 日常穿搭与服饰（clothes_atlas）
    'baju': 'kaus',
    'celana': 'celana panjang',
    'mantel': 'jaket',
    'rompi': 'jaket',
    'jas': 'kemeja',
    'seragam': 'kemeja',
    'jas hujan': 'jaket',
    'daster': 'gaun',
    'piama': 'kemeja',
    'kerah': 'kemeja',
    'lengan baju': 'kemeja',
    'saku': 'celana panjang',
    'kancing': 'kemeja',
    'ritsleting': 'jaket',
    'baju kurung': 'gaun',
    'sepatu bot': 'sepatu',
    'sepatu safety': 'sepatu',
    'selop': 'sandal',
    'ikat pinggang': 'sabuk',
    'gesper': 'sabuk',
    'ransel': 'tas',
    'dompet': 'tas',
    'kacamata hitam': 'kacamata',
    'jam tangan pintar': 'jam tangan',
    'syal': 'selendang',
    'songkok': 'peci',
    'kopiah': 'peci',
    'udeng': 'belangkon',
    'hijab': 'jilbab',
    'kerudung': 'jilbab',
    'mukena': 'jilbab',
    'songket': 'batik',
    'tenun': 'batik',
    'dasi': 'kemeja',
    'helm': 'topi',
    'cincin': 'jam tangan',
    'kalung': 'kemeja',
    'gelang': 'jam tangan',
    'anting': 'topi',
    'celemek': 'kemeja',
    'jubah': 'gaun',
    // 书桌文具（stationery_atlas，topc_学习用品）
    'pulpen': 'pena',
    'bolpoin': 'pena',
    'buku tulis': 'buku',
    'buku gambar': 'buku',
    'buku paket': 'buku',
    'buku harian': 'buku',
    'buku catatan': 'buku',
    'buku pelajaran': 'buku',
    'buku latihan': 'buku',
    'buku saku': 'buku',
    'memo': 'buku',
    'agenda': 'buku',
    'notes': 'buku',
    'selotip': 'lakban',
    'pita perekat': 'lakban',
    'amplop': 'kertas',
    'kertas karton': 'kertas',
    'kertas hvs': 'kertas',
    'kertas lipat': 'kertas',
    'kertas buram': 'kertas',
    'spidol permanen': 'spidol',
    'isi stapler': 'stapler',
    'penjepit kertas': 'klip',
    'tas sekolah': 'tas',
    'cat minyak': 'cat air',
    'cat akrilik': 'cat air',
    'kapur': 'kapur tulis',
    'cairan koreksi': 'pita koreksi',
    'mistar': 'penggaris',
    'peruncing': 'rautan',
    'papan pengumuman': 'papan tulis',
    'bola dunia': 'globe',
    'cap': 'stempel',
    'stempel tanggal': 'stempel',
    'rak buku': 'lemari',
    'lemari buku': 'lemari',
    // 海陆空交通（transport_atlas，topc_交通工具）
    'taksi online': 'taksi',
    'mobil pribadi': 'mobil',
    'mobil sewaan': 'mobil',
    'oto': 'mobil',
    'angkot': 'mobil',
    'truk tangki': 'truk',
    'bus sekolah': 'bus',
    'bus antarkota': 'bus',
    'bus malam': 'bus',
    'kereta': 'kereta api',
    'kereta cepat': 'kereta api',
    'kereta bawah tanah': 'kereta api',
    'kereta listrik': 'kereta api',
    'kereta barang': 'kereta api',
    'ojek': 'motor',
    'skuter': 'motor',
    'sepeda motor': 'motor',
    'sepeda listrik': 'sepeda',
    'andong': 'delman',
    'bemo': 'bajaj',
    'kapal laut': 'kapal',
    'kapal penumpang': 'kapal',
    'kapal barang': 'kapal kargo',
    'kapal layar': 'pinisi',
    'kapal pesiar': 'yacht',
    'kapal tanker': 'tanker',
    'mikrolet': 'mobil',
    'ojek online': 'motor',
    'ojol': 'motor',
    'commuter line': 'kereta api',
    'bentor': 'bajaj',
    'kapal nelayan': 'perahu',
    'speedboat': 'yacht',
    'ekskavator': 'buldoser',
    'mobil bak': 'truk',
    'pikap': 'truk',
    'truk kontainer': 'truk',
    'truk sampah': 'truk',
    'truk molen': 'truk',
    'metromini': 'bus',
    'transjakarta': 'bus',
    'lokomotif': 'kereta api',
    'gerbong': 'kereta api',
    'monorel': 'kereta api',
    'trem': 'kereta api',
    'kereta kuda': 'delman',
    'sado': 'delman',
    'dokar': 'delman',
    'sepeda gunung': 'sepeda',
    'skuter listrik': 'motor',
    'motor listrik': 'motor',
    'mobil listrik': 'mobil',
    'mobil sport': 'mobil',
    'jet': 'pesawat',
    'pesawat jet': 'pesawat',
    'kapal induk': 'kapal perang',
    'perahu karet': 'perahu',
    'perahu layar': 'pinisi',
    'sekoci': 'perahu',
    'tongkang': 'kapal kargo',
    'feri': 'kapal feri',
    'jukung': 'kano',
    'gondola': 'sampan',
    'perahu motor': 'perahu',
    'perahu naga': 'perahu',
    'kapal terbang': 'pesawat',
    'pesawat terbang': 'pesawat',
    'pesawat kargo': 'pesawat',
    'pesawat tempur': 'pesawat',
    'roket': 'pesawat',
    // 热带果蔬与香料（produce_atlas，联动 topc_蔬菜作物）
    'duku': 'rambutan',
    'leci': 'rambutan',
    'lici': 'rambutan',
    'kelengkeng': 'rambutan',
    'lengkeng': 'rambutan',
    'langsat': 'rambutan',
    'sirsak': 'nangka',
    'cempedak': 'nangka',
    'sawo': 'manggis',
    'jeruk bali': 'jeruk',
    'jeruk nipis': 'jeruk',
    'lemon': 'jeruk',
    'limau': 'jeruk',
    'melon': 'semangka',
    'anggur kering': 'anggur',
    'jambu': 'apel',
    'jambu biji': 'apel',
    'jambu air': 'apel',
    'pir': 'apel',
    'kol': 'kubis',
    'kol merah': 'kubis',
    'kembang kol': 'brokoli',
    'terong': 'terung',
    'timun': 'mentimun',
    'ketimun': 'mentimun',
    'sawi': 'bayam',
    'sawi hijau': 'bayam',
    'sawi putih': 'bayam',
    'pakcoi': 'bayam',
    'kailan': 'bayam',
    'selada': 'bayam',
    'seledri': 'kangkung',
    'kemangi': 'kangkung',
    'buncis': 'kacang panjang',
    'kacang tanah': 'kacang',
    'kacang hijau': 'kacang',
    'kacang merah': 'kacang',
    'kacang polong': 'kacang',
    'kacang-kacangan': 'kacang',
    'jamur merang': 'jamur',
    'jamur tiram': 'jamur',
    'jamur kancing': 'jamur',
    'jamur kuping': 'jamur',
    'jamur shitake': 'jamur',
    'kecambah': 'taoge',
    'pare': 'peria',
    'oyong': 'gambas',
    'kacang kapri': 'kacang panjang',
    'labu siam': 'labu',
    'jagung manis': 'jagung',
    'lobak': 'wortel',
    'singkong': 'kentang',
    'ubi': 'kentang',
    'ubi jalar': 'kentang',
    'ubi kayu': 'kentang',
    'talas': 'kentang',
    'jeruk mandarin': 'jeruk',
    'jeruk purut': 'jeruk',
    'blewah': 'semangka',
    'timun suri': 'semangka',
    'buah tin': 'tin',
    'kismis': 'anggur',
    'cabai rawit': 'cabai',
    'cabe': 'cabai',
    'cili': 'cabai',
    'rica': 'cabai',
    'paprika': 'cabai',
    'bawang': 'bawang merah',
    'bawang bombai': 'bawang merah',
    'bawang daun': 'bawang merah',
    // 情绪感受（emotion_atlas，联动 top_情感心理，覆盖 topc_情绪感受 43/44）
    'bergembira': 'gembira',
    'bersenang-senang': 'senang',
    'bahagia': 'senang',
    'ceria': 'gembira',
    'semangat': 'gembira',
    'antusias': 'gembira',
    'berduka': 'sedih',
    'bersedih': 'sedih',
    'kesedihan': 'sedih',
    'kesusahan': 'sedih',
    'patah hati': 'sedih',
    'menangis': 'sedih',
    'kesepian': 'sedih',
    'terharu': 'sedih',
    'rindu': 'sedih',
    'kangen': 'sedih',
    'gusar': 'marah',
    'jengkel': 'marah',
    'marah-marah': 'marah',
    'kesal': 'marah',
    'benci': 'marah',
    'gentar': 'takut',
    'jeri': 'takut',
    'ketakutan': 'takut',
    'panik': 'takut',
    'terkejut': 'kaget',
    'heran': 'kaget',
    'kagum': 'kaget',
    'malu-malu': 'malu',
    'tersipu': 'malu',
    'kebosanan': 'bosan',
    'lelah': 'bosan',
    'capek': 'bosan',
    'mengantuk': 'bosan',
    'frustrasi': 'kecewa',
    'kekecewaan': 'kecewa',
    'putus asa': 'kecewa',
    'menyesal': 'kecewa',
    'kekhawatiran': 'khawatir',
    'mengkhawatirkan': 'khawatir',
    'jangan khawatir': 'khawatir',
    'cemas': 'khawatir',
    'stres': 'khawatir',
    'kepuasan': 'puas',
    'lega': 'puas',
    'nyaman': 'puas',
    'bersyukur': 'puas',
    'dengki': 'cemburu',
    'iri': 'cemburu',
    'kecemburuan': 'cemburu',
    'kedengkian': 'cemburu',
    'panas hati': 'cemburu',
    'kegugupan': 'grogi',
    'ketegangan': 'grogi',
    'tegang': 'grogi',
    'gugup': 'grogi',
    'penasaran': 'bingung',
    'salah tingkah': 'bingung',
    'sombong': 'bangga',
    'sabar': 'tenang',
    'aman': 'tenang',
    'duka': 'sedih',
    'pilu': 'sedih',
    'sakit hati': 'sedih',
    'dongkol': 'marah',
    'geram': 'marah',
    'murka': 'marah',
    'sebal': 'marah',
    'gelisah': 'khawatir',
    'gundah': 'khawatir',
    'risau': 'khawatir',
    'girang': 'gembira',
    'riang': 'gembira',
    'sukacita': 'gembira',
    'takjub': 'kaget',
    'segan': 'malu',
    'sungkan': 'malu',
    // 数字与序数（number_atlas，覆盖 topc_数字 58/58 与 topc_序数 4/4）
    'angka bulat': 'angka',
    'bilangan': 'angka',
    'bilangan bulat': 'angka',
    'nomor': 'angka',
    'dua-duanya': 'berdua',
    'jutaan': 'juta',
    'lusinan': 'lusin',
    'miliaran': 'miliar',
    'ratusan': 'ratus',
    'ribuan': 'ribu',
    'separuh': 'setengah',
    'seperdua': 'setengah',
    'triliunan': 'triliun',
    'kelima': 'keempat',
    'ketujuh': 'keenam',
    'kedelapan': 'kesembilan',
    'kesatu': 'pertama',
    'keseratus': 'seratus',
    'keseribu': 'seribu',
    'enam belas': 'belas',
    'seperenam': 'seperlima',
    'sepertujuh': 'seperlima',
    'seperdelapan': 'seperlima',
    'sepersembilan': 'seperlima',
    'sepersepuluh': 'seperlima',
    'berlima': 'berempat',
    'berenam': 'berempat',
    'berpuluh-puluh': 'puluhan',
    'beratus-ratus': 'ratus',
    'beribu-ribu': 'ribu',
    'berjuta-juta': 'juta',
    'kodi': 'lusin',
    // 餐饮饮食（food_atlas）
    'nasi': 'nasi goreng',
    'nasi putih': 'nasi goreng',
    'nasi kuning': 'nasi goreng',
    'nasi uduk': 'nasi goreng',
    'nasi padang': 'nasi goreng',
    'lontong': 'ketupat',
    'rawon': 'soto',
    'gudeg': 'rendang',
    'mi goreng': 'mie goreng',
    'mi ayam': 'mie goreng',
    'mi': 'mie goreng',
    'bubur': 'bubur ayam',
    'sop': 'sup',
    'tahu': 'tempe',
    'ayam goreng': 'ikan bakar',
    'daging': 'rendang',
    'ikan': 'ikan bakar',
    'udang': 'ikan bakar',
    'kepiting': 'ikan bakar',
    'cumi-cumi': 'ikan bakar',
    'kebab': 'sate',
    'gorengan': 'pisang goreng',
    'kue': 'martabak',
    'biskuit': 'roti',
    'keju': 'roti',
    'burger': 'roti',
    'pempek': 'bakso',
    'dimsum': 'bakso',
    'air': 'air mineral',
    'air putih': 'air mineral',
    'teh manis': 'teh',
    'teh tarik': 'teh',
    'jamu': 'teh',
    'wedang jahe': 'teh',
    'es jeruk': 'es teh',
    'soda': 'es teh',
    'sirup': 'es teh',
    'bir': 'es teh',
    'kopi hitam': 'kopi',
    'kopi susu': 'kopi',
    'jus': 'jus alpukat',
    'es campur': 'es cendol',
    'es krim': 'es cendol',
    // 香料与调料（top_食材调料）高频延伸/基础词
    'jahe merah': 'jahe',
    'lada': 'ketumbar',
    'merica': 'ketumbar',
    'adas': 'jintan',
    'bumbu': 'sambal',
    'rempah': 'ketumbar',
    'rempah-rempah': 'ketumbar',
    'kecap': 'kecap manis',
    'saus': 'kecap manis',
    'saus tiram': 'kecap asin',
    'cabai merah': 'sambal',
    'gula merah': 'gula aren',
    'gula jawa': 'gula aren',
    'gula pasir': 'gula aren',
    'kaldu': 'santan',
    'garam': 'kecap asin',
    'cuka': 'asam jawa',
    'belimbing wuluh': 'asam jawa',
    'ebi': 'terasi',
    'kelapa parut': 'santan',
    'sambal terasi': 'sambal',
    'sambal matah': 'sambal',
    'sambal bajak': 'sambal',
    // 烹饪技法（top_烹饪厨艺）meN- 动词派生形直连
    'menggoreng': 'goreng',
    'menumis': 'tumis',
    'merebus': 'rebus',
    'mengukus': 'kukus',
    'membakar': 'bakar',
    'memanggang': 'panggang',
    'mengasap': 'asap',
    'mengiris': 'iris',
    'memotong': 'potong',
    'mencincang': 'cincang',
    'memarut': 'parut',
    'mengupas': 'kupas',
    'mengaduk': 'aduk',
    'mengocok': 'kocok',
    'menyaring': 'saring',
    'rendam': 'rebus',
    'merendam': 'rebus',
    'mendidih': 'rebus',
    'tiris': 'saring',
    'peras': 'saring',
    // 宗教与传统（top_宗教信仰 / top_节日庆典）延伸词直连
    'langgar': 'musala',
    'surau': 'musala',
    'kubah': 'masjid',
    'menara': 'masjid',
    'sajadah': 'masjid',
    'tasbih': 'masjid',
    'katedral': 'gereja',
    'wayang kulit': 'wayang',
    'reog': 'wayang',
    'lemper': 'ketupat',
    'kemenyan': 'dupa',
    'lebaran': 'ketupat',
    'idulfitri': 'masjid',
    'natal': 'gereja',
    // 街头与建筑（top_城市建筑）高频延伸词直连
    'kaki lima': 'gerobak',
    'pedagang kaki lima': 'gerobak',
    'dermaga': 'terminal',
    'pelabuhan': 'terminal',
    'bandara': 'terminal',
    'bengkel': 'toko',
    'kantor pos': 'toko',
    'kantor polisi': 'puskesmas',
    'balai desa': 'puskesmas',
    'pendopo': 'pasar',
    'rumah gadang': 'pasar',
    'pos ronda': 'kios',
    'trotoar': 'halte',
    'alun-alun': 'pasar',
    'perempatan': 'halte',
    'pertigaan': 'halte',
    'gang': 'kios',
  };

  /// 反查某个词条出现在哪些图解标点中（先精确匹配 pins，再查 [kAtlasWordAliases] 回退）。
  static List<AtlasRef> lookupAtlasRefs(
    String wordId, {
    List<SceneAtlas>? atlases,
  }) {
    final map = atlases != null
        ? _buildRefMap(atlases)
        : (_defaultRefCache ??= _buildRefMap(kSceneAtlases));
    final direct = map[wordId];
    if (direct != null && direct.isNotEmpty) return direct;
    final aliasTarget = kAtlasWordAliases[wordId];
    if (aliasTarget != null) {
      return map[aliasTarget] ?? const [];
    }
    return const [];
  }

  static Map<String, List<AtlasRef>> _buildRefMap(List<SceneAtlas> list) {
    if (list.isEmpty) return const {};
    final map = <String, List<AtlasRef>>{};
    for (final atlas in list) {
      for (final view in atlas.views) {
        for (final sec in view.effectiveSections) {
          for (var i = 0; i < sec.pins.length; i++) {
            final pin = sec.pins[i];
            (map[pin.wordId] ??= <AtlasRef>[]).add(
              AtlasRef(atlas: atlas, view: sec, pin: pin, pinNumber: i + 1),
            );
          }
        }
      }
    }
    return map;
  }
}
