library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 热带果蔬与香料场景图解（绑定 `topc_水果`，同时通过别名联动 `topc_蔬菜作物`）。
///
/// 2 大类 · 8 张植物学教学陈列图（水果 4 张竖向滚动 / 蔬菜与香料 4 张竖向滚动，全图面纯印尼语标签与图例，亮暗双模式自适应）：
/// - 视角 1「热带」（`Buah Tropis`）：榴莲、红毛丹、山竹、蛇皮果、菠萝蜜、杨桃、木瓜、椰子（8 词）；
/// - 视角 2「水果」（`Buah Umum`）：香蕉、芒果、西瓜、菠萝、橙子、苹果、葡萄、牛油果（8 词）；
/// - 视角 3「核果」（`Buah Segar`）：桃、草莓、樱桃、李子、石榴、柿子、猕猴桃、杏（8 词）；
/// - 视角 4「特色」（`Buah Khas`）：椰枣、无花果、橄榄、百香果、火龙果、腰果、缅甸李、马托阿果、面包果、释迦果（10 词）；
/// - 视角 5「蔬菜」（`Sayuran`）：胡萝卜、土豆、番茄、西兰花、卷心菜、茄子、黄瓜、玉米（8 词）；
/// - 视角 6「香料」（`Sayur & Bumbu`）：菠菜、空心菜、长豆角、南瓜、辣椒、红葱、大蒜、生姜（8 词）；
/// - 视角 7「豆菌」（`Kacang & Sayur`）：花生、大豆、豆芽、蘑菇、秋葵、苦瓜、竹笋、臭豆（8 词）；
/// - 视角 8「根瓜」（`Sayur Khas`）：花椰菜、芦笋、棱角丝瓜、沙葛、臭豆果、红甜菜（6 词）。
final SceneAtlas kProduceAtlas = SceneAtlas(
  id: 'id_produce',
  bookId: 'topc_水果',
  title: '热带果蔬与香料',
  subtitle: '水果（34 词）· 蔬菜与香料（30 词），上下滚动一览',
  sourceNote: '无文字教学插画（融入印尼代表果蔬与 bumbu 香料，按 KBBI 规范词形标注）',
  views: [
    AtlasViewSpec(
      id: 'fruits_all',
      label: '水果',
      aspectRatio: 0.96,
      pins: const [],
      sections: [
        AtlasViewSpec(
          id: 'tropical',
          label: 'Buah Tropis · 热带水果',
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
          label: 'Buah Umum · 常见水果',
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
          id: 'fruit_extra1',
          label: 'Buah Segar · 核果与浆果',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/fruit_extra1.png',
          primaryLegendLabel: 'Utama',
          minorLegendLabel: 'Detail',
          painterBuilder: (ctx) => _ProduceCalloutPainter(
            anchors: _kFruitExtra1Anchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kFruitExtra1Pins,
        ),
        AtlasViewSpec(
          id: 'fruit_extra2',
          label: 'Buah Khas · 特色与干果',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/fruit_extra2.png',
          primaryLegendLabel: 'Utama',
          minorLegendLabel: 'Khas ID',
          painterBuilder: (ctx) => _ProduceCalloutPainter(
            anchors: _kFruitExtra2Anchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kFruitExtra2Pins,
        ),
      ],
    ),
    AtlasViewSpec(
      id: 'vegs_all',
      label: '蔬菜',
      aspectRatio: 0.96,
      pins: const [],
      sections: [
        AtlasViewSpec(
          id: 'veg',
          label: 'Sayuran · 常见蔬菜',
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
          id: 'veg_extra',
          label: 'Kacang & Jamur · 豆菌与特色菜',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/veg_extra.png',
          primaryLegendLabel: 'Umum',
          minorLegendLabel: 'Khas ID',
          painterBuilder: (ctx) => _ProduceCalloutPainter(
            anchors: _kVegExtraAnchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kVegExtraPins,
        ),
        AtlasViewSpec(
          id: 'veg_extra2',
          label: 'Sayur Khas · 根瓜与特色菜',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/veg_extra2.png',
          primaryLegendLabel: 'Umum',
          minorLegendLabel: 'Khas ID',
          painterBuilder: (ctx) => _ProduceCalloutPainter(
            anchors: _kVegExtra2Anchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kVegExtra2Pins,
        ),
        AtlasViewSpec(
          id: 'herbs',
          label: 'Sayur & Bumbu · 叶菜与香料',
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

// ── 视角 3：核果与浆果（8 词，补齐水果）──
const List<AtlasPin> _kFruitExtra1Pins = [
  AtlasPin(id: 'fe1_persik', x: 0.163, y: 0.065, wordId: 'persik', shortLabel: '桃；桃子', kind: AtlasPinKind.label, displayName: 'Persik', badgeLabel: '水果'),
  AtlasPin(id: 'fe1_ceri', x: 0.614, y: 0.065, wordId: 'ceri', shortLabel: '樱桃', kind: AtlasPinKind.label, displayName: 'Ceri', badgeLabel: '水果'),
  AtlasPin(id: 'fe1_strob', x: 0.387, y: 0.155, wordId: 'stroberi', shortLabel: '草莓', kind: AtlasPinKind.label, displayName: 'Stroberi', badgeLabel: '水果'),
  AtlasPin(id: 'fe1_plum', x: 0.843, y: 0.155, wordId: 'plum', shortLabel: '李子', kind: AtlasPinKind.label, displayName: 'Plum', badgeLabel: '水果', isMinor: true),
  AtlasPin(id: 'fe1_delima', x: 0.155, y: 0.845, wordId: 'delima', shortLabel: '石榴', kind: AtlasPinKind.label, displayName: 'Delima', badgeLabel: '水果', isMinor: true),
  AtlasPin(id: 'fe1_kiwi', x: 0.616, y: 0.845, wordId: 'kiwi', shortLabel: '猕猴桃', kind: AtlasPinKind.label, displayName: 'Kiwi', badgeLabel: '水果'),
  AtlasPin(id: 'fe1_kesemek', x: 0.385, y: 0.935, wordId: 'kesemek', shortLabel: '柿子', kind: AtlasPinKind.label, displayName: 'Kesemek', badgeLabel: '水果', isMinor: true),
  AtlasPin(id: 'fe1_aprikot', x: 0.842, y: 0.935, wordId: 'aprikot', shortLabel: '杏；杏子', kind: AtlasPinKind.label, displayName: 'Aprikot', badgeLabel: '水果', isMinor: true),
];

const List<_PrLeader> _kFruitExtra1Anchors = [
  (px: 0.163, py: 0.065, ax: 0.163, ay: 0.278, top: true, minor: false), // persik
  (px: 0.614, py: 0.065, ax: 0.614, ay: 0.279, top: true, minor: false), // ceri
  (px: 0.387, py: 0.155, ax: 0.387, ay: 0.278, top: true, minor: false), // stroberi
  (px: 0.843, py: 0.155, ax: 0.843, ay: 0.279, top: true, minor: true), // plum
  (px: 0.155, py: 0.845, ax: 0.155, ay: 0.708, top: false, minor: true), // delima
  (px: 0.616, py: 0.845, ax: 0.616, ay: 0.715, top: false, minor: false), // kiwi
  (px: 0.385, py: 0.935, ax: 0.385, ay: 0.715, top: false, minor: true), // kesemek
  (px: 0.842, py: 0.935, ax: 0.842, ay: 0.716, top: false, minor: true), // aprikot
];

// ── 视角 4：特色与干果（10 词，补齐水果至 60/60 = 100%）──
const List<AtlasPin> _kFruitExtra2Pins = [
  AtlasPin(id: 'fe2_kurma', x: 0.115, y: 0.065, wordId: 'kurma', shortLabel: '椰枣；海枣', kind: AtlasPinKind.label, displayName: 'Kurma', badgeLabel: '干果', isMinor: true),
  AtlasPin(id: 'fe2_zaitun', x: 0.500, y: 0.065, wordId: 'zaitun', shortLabel: '橄榄', kind: AtlasPinKind.label, displayName: 'Zaitun', badgeLabel: '水果'),
  AtlasPin(id: 'fe2_naga', x: 0.885, y: 0.065, wordId: 'buah naga', shortLabel: '火龙果', kind: AtlasPinKind.label, displayName: 'Buah Naga', badgeLabel: '热带水果', isMinor: true),
  AtlasPin(id: 'fe2_tin', x: 0.307, y: 0.155, wordId: 'tin', shortLabel: '无花果', kind: AtlasPinKind.label, displayName: 'Tin', badgeLabel: '水果'),
  AtlasPin(id: 'fe2_markisa', x: 0.693, y: 0.155, wordId: 'markisa', shortLabel: '百香果', kind: AtlasPinKind.label, displayName: 'Markisa', badgeLabel: '热带水果', isMinor: true),
  AtlasPin(id: 'fe2_jambu', x: 0.115, y: 0.845, wordId: 'jambu monyet', shortLabel: '腰果', kind: AtlasPinKind.label, displayName: 'Jambu Monyet', badgeLabel: '热带水果', isMinor: true),
  AtlasPin(id: 'fe2_matoa', x: 0.500, y: 0.845, wordId: 'matoa', shortLabel: '马托阿果（巴布亚）', kind: AtlasPinKind.label, displayName: 'Matoa', badgeLabel: '印尼特产', isMinor: true),
  AtlasPin(id: 'fe2_srikaya', x: 0.885, y: 0.845, wordId: 'srikaya', shortLabel: '释迦果；番荔枝', kind: AtlasPinKind.label, displayName: 'Srikaya', badgeLabel: '热带水果', isMinor: true),
  AtlasPin(id: 'fe2_kedon', x: 0.307, y: 0.935, wordId: 'kedondong', shortLabel: '缅甸李；酸梅果', kind: AtlasPinKind.label, displayName: 'Kedondong', badgeLabel: '热带水果', isMinor: true),
  AtlasPin(id: 'fe2_sukun', x: 0.693, y: 0.935, wordId: 'sukun', shortLabel: '面包果', kind: AtlasPinKind.label, displayName: 'Sukun', badgeLabel: '热带水果', isMinor: true),
];

const List<_PrLeader> _kFruitExtra2Anchors = [
  (px: 0.115, py: 0.065, ax: 0.115, ay: 0.317, top: true, minor: true), // kurma
  (px: 0.500, py: 0.065, ax: 0.500, ay: 0.303, top: true, minor: false), // zaitun
  (px: 0.885, py: 0.065, ax: 0.885, ay: 0.296, top: true, minor: true), // buah naga
  (px: 0.307, py: 0.155, ax: 0.285, ay: 0.312, top: true, minor: false), // tin
  (px: 0.693, py: 0.155, ax: 0.693, ay: 0.300, top: true, minor: true), // markisa
  (px: 0.115, py: 0.845, ax: 0.115, ay: 0.707, top: false, minor: true), // jambu monyet
  (px: 0.500, py: 0.845, ax: 0.500, ay: 0.692, top: false, minor: true), // matoa
  (px: 0.885, py: 0.845, ax: 0.885, ay: 0.695, top: false, minor: true), // srikaya
  (px: 0.307, py: 0.935, ax: 0.307, ay: 0.692, top: false, minor: true), // kedondong
  (px: 0.693, py: 0.935, ax: 0.693, ay: 0.698, top: false, minor: true), // sukun
];

// ── 视角 5：常见蔬菜（8 词）──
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

// ── 视角 7：豆菌与印尼特色蔬菜（8 词）──
const List<AtlasPin> _kVegExtraPins = [
  AtlasPin(id: 've_kacang', x: 0.154, y: 0.065, wordId: 'kacang', shortLabel: '花生；豆类', kind: AtlasPinKind.label, displayName: 'Kacang', badgeLabel: '豆类'),
  AtlasPin(id: 've_taoge', x: 0.641, y: 0.065, wordId: 'taoge', shortLabel: '豆芽', kind: AtlasPinKind.label, displayName: 'Taoge', badgeLabel: '蔬菜'),
  AtlasPin(id: 've_kedelai', x: 0.383, y: 0.155, wordId: 'kedelai', shortLabel: '大豆；黄豆', kind: AtlasPinKind.label, displayName: 'Kedelai', badgeLabel: '豆类'),
  AtlasPin(id: 've_jamur', x: 0.844, y: 0.155, wordId: 'jamur', shortLabel: '蘑菇；菌类', kind: AtlasPinKind.label, displayName: 'Jamur', badgeLabel: '菌类'),
  AtlasPin(id: 've_okra', x: 0.153, y: 0.845, wordId: 'okra', shortLabel: '秋葵', kind: AtlasPinKind.label, displayName: 'Okra', badgeLabel: '蔬菜'),
  AtlasPin(id: 've_rebung', x: 0.643, y: 0.845, wordId: 'rebung', shortLabel: '竹笋', kind: AtlasPinKind.label, displayName: 'Rebung', badgeLabel: '蔬菜', isMinor: true),
  AtlasPin(id: 've_peria', x: 0.385, y: 0.935, wordId: 'peria', shortLabel: '苦瓜；凉瓜', kind: AtlasPinKind.label, displayName: 'Peria', badgeLabel: '蔬菜'),
  AtlasPin(id: 've_petai', x: 0.842, y: 0.935, wordId: 'petai', shortLabel: '臭豆（印尼特色）', kind: AtlasPinKind.label, displayName: 'Petai', badgeLabel: '印尼特产', isMinor: true),
];

const List<_PrLeader> _kVegExtraAnchors = [
  (px: 0.154, py: 0.065, ax: 0.154, ay: 0.296, top: true, minor: false), // kacang
  (px: 0.641, py: 0.065, ax: 0.641, ay: 0.278, top: true, minor: false), // taoge
  (px: 0.383, py: 0.155, ax: 0.383, ay: 0.312, top: true, minor: false), // kedelai
  (px: 0.844, py: 0.155, ax: 0.844, ay: 0.302, top: true, minor: false), // jamur
  (px: 0.153, py: 0.845, ax: 0.175, ay: 0.710, top: false, minor: false), // okra
  (px: 0.643, py: 0.845, ax: 0.618, ay: 0.710, top: false, minor: true), // rebung
  (px: 0.385, py: 0.935, ax: 0.385, ay: 0.716, top: false, minor: false), // peria
  (px: 0.842, py: 0.935, ax: 0.842, ay: 0.716, top: false, minor: true), // petai
];

// ── 视角 8：根瓜与特色蔬菜（6 词）──
const List<AtlasPin> _kVegExtra2Pins = [
  AtlasPin(id: 've2_bk', x: 0.195, y: 0.075, wordId: 'bunga kol', shortLabel: '花椰菜；菜花', kind: AtlasPinKind.label, displayName: 'Bunga Kol', badgeLabel: '蔬菜'),
  AtlasPin(id: 've2_gambas', x: 0.805, y: 0.075, wordId: 'gambas', shortLabel: '棱角丝瓜（= oyong）', kind: AtlasPinKind.label, displayName: 'Gambas', badgeLabel: '印尼蔬菜', isMinor: true),
  AtlasPin(id: 've2_aspar', x: 0.500, y: 0.155, wordId: 'asparagus', shortLabel: '芦笋', kind: AtlasPinKind.label, displayName: 'Asparagus', badgeLabel: '蔬菜'),
  AtlasPin(id: 've2_bengk', x: 0.195, y: 0.845, wordId: 'bengkuang', shortLabel: '沙葛；豆薯', kind: AtlasPinKind.label, displayName: 'Bengkuang', badgeLabel: '根茎', isMinor: true),
  AtlasPin(id: 've2_bit', x: 0.805, y: 0.845, wordId: 'bit', shortLabel: '红甜菜头', kind: AtlasPinKind.label, displayName: 'Bit', badgeLabel: '根茎'),
  AtlasPin(id: 've2_jengkol', x: 0.500, y: 0.925, wordId: 'jengkol', shortLabel: '狗果；臭豆果', kind: AtlasPinKind.label, displayName: 'Jengkol', badgeLabel: '印尼特产', isMinor: true),
];

const List<_PrLeader> _kVegExtra2Anchors = [
  (px: 0.195, py: 0.075, ax: 0.195, ay: 0.285, top: true, minor: false), // bunga kol
  (px: 0.805, py: 0.075, ax: 0.822, ay: 0.305, top: true, minor: true), // gambas
  (px: 0.500, py: 0.155, ax: 0.500, ay: 0.268, top: true, minor: false), // asparagus
  (px: 0.195, py: 0.845, ax: 0.195, ay: 0.728, top: false, minor: true), // bengkuang
  (px: 0.805, py: 0.845, ax: 0.805, ay: 0.725, top: false, minor: false), // bit
  (px: 0.500, py: 0.925, ax: 0.500, ay: 0.728, top: false, minor: true), // jengkol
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
