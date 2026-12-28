library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 书桌文具场景图解（绑定 `topc_学习用品`，全套 6 张统一 2×4 网格 = 48 词，主题覆盖率 83/83 = 100%）。
///
/// 2 大类 × 3 张竖向滚动陈列图（全部严格 2×4 = 8 图标 / 页，纯印尼语图面，亮暗双模式自适应）：
/// - Tab 1「书写与绘图」（24 词）：
///   - 书桌书写（`Meja Tulis`）：`buku`/`kamus`/`kertas`/`pensil`/`pena`/`penggaris`/`penghapus`/`rautan`（8 词）；
///   - 绘图美术（`Gambar & Warna`）：`jangka`/`busur derajat`/`pensil warna`/`krayon`/`cat air`/`kuas`/`palet`/`tinta`（8 词）；
///   - 书桌进阶（`Meja Belajar`）：`lampu belajar`/`kursi belajar`/`pensil mekanik`/`penggaris segitiga`/`spidol papan tulis`/`penghapus papan tulis`/`lem stik`/`catatan tempel`（8 词）；
/// - Tab 2「收纳与教室」（24 词）：
///   - 剪裁收纳（`Alat Tulis`）：`gunting`/`stapler`/`klip`/`lem`/`lakban`/`spidol`/`map`/`kotak pensil`（8 词）；
///   - 教室办公（`Kelas & Kantor`）：`tas`/`papan tulis`/`kapur tulis`/`kalkulator`/`stempel`/`pita koreksi`/`globe`/`proyektor`（8 词）；
///   - 活页与小物（`Binder & Meja`）：`binder`/`papan klip`/`pelubang kertas`/`stabilo`/`paku payung`/`stiker`/`pembatas buku`/`kalender meja`（8 词）。
final SceneAtlas kStationeryAtlas = SceneAtlas(
  id: 'id_stationery',
  bookId: 'topc_学习用品',
  title: '书桌文具',
  subtitle: '书写与绘图（24 词）· 收纳与教室（24 词），全套统一 2×4',
  sourceNote: '无文字教学插画（按 KBBI 规范词形标注；其余同主题词通过别名直连）',
  views: [
    AtlasViewSpec(
      id: 'writing_all',
      label: '书写与绘图',
      aspectRatio: 0.96,
      pins: const [],
      sections: [
        AtlasViewSpec(
          id: 'desk',
          label: 'Meja Tulis · 书桌书写',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/stationery_desk.png',
          primaryLegendLabel: 'Utama',
          minorLegendLabel: 'Detail',
          painterBuilder: (ctx) => _StationeryCalloutPainter(
            anchors: _kDeskAnchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kDeskPins,
        ),
        AtlasViewSpec(
          id: 'art',
          label: 'Gambar & Warna · 绘图美术',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/stationery_art.png',
          primaryLegendLabel: 'Utama',
          minorLegendLabel: 'Detail',
          painterBuilder: (ctx) => _StationeryCalloutPainter(
            anchors: _kArtAnchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kArtPins,
        ),
        AtlasViewSpec(
          id: 'study2',
          label: 'Meja Belajar · 书桌进阶',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/stationery_study2.png',
          primaryLegendLabel: 'Utama',
          minorLegendLabel: 'Detail',
          painterBuilder: (ctx) => _StationeryCalloutPainter(
            anchors: _kStudy2Anchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kStudy2Pins,
        ),
      ],
    ),
    AtlasViewSpec(
      id: 'tools_all',
      label: '收纳与教室',
      aspectRatio: 0.96,
      pins: const [],
      sections: [
        AtlasViewSpec(
          id: 'tools',
          label: 'Alat Tulis · 剪裁收纳',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/stationery_tools.png',
          primaryLegendLabel: 'Utama',
          minorLegendLabel: 'Detail',
          painterBuilder: (ctx) => _StationeryCalloutPainter(
            anchors: _kToolsAnchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kToolsPins,
        ),
        AtlasViewSpec(
          id: 'classroom',
          label: 'Kelas & Kantor · 教室办公',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/stationery_classroom.png',
          primaryLegendLabel: 'Utama',
          minorLegendLabel: 'Detail',
          painterBuilder: (ctx) => _StationeryCalloutPainter(
            anchors: _kClassroomAnchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kClassroomPins,
        ),
        AtlasViewSpec(
          id: 'study',
          label: 'Binder & Meja · 活页与小物',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/stationery_study.png',
          primaryLegendLabel: 'Utama',
          minorLegendLabel: 'Detail',
          painterBuilder: (ctx) => _StationeryCalloutPainter(
            anchors: _kStudyAnchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kStudyPins,
        ),
      ],
    ),
  ],
);

typedef _StLeader = ({double px, double py, double ax, double ay, bool top, bool minor});

// ── 视角 1：书桌书写（8 词，4 上 + 4 下）──
const List<AtlasPin> _kDeskPins = [
  AtlasPin(id: 'sd_buku', x: 0.17, y: 0.065, wordId: 'buku', shortLabel: '书；书本', kind: AtlasPinKind.label, displayName: 'Buku', badgeLabel: '书籍'),
  AtlasPin(id: 'sd_kertas', x: 0.63, y: 0.065, wordId: 'kertas', shortLabel: '纸；纸张', kind: AtlasPinKind.label, displayName: 'Kertas', badgeLabel: '书写'),
  AtlasPin(id: 'sd_kamus', x: 0.40, y: 0.155, wordId: 'kamus', shortLabel: '词典；字典', kind: AtlasPinKind.label, displayName: 'Kamus', badgeLabel: '书籍'),
  AtlasPin(id: 'sd_pensil', x: 0.85, y: 0.155, wordId: 'pensil', shortLabel: '铅笔', kind: AtlasPinKind.label, displayName: 'Pensil', badgeLabel: '书写'),
  AtlasPin(id: 'sd_pena', x: 0.165, y: 0.845, wordId: 'pena', shortLabel: '钢笔', kind: AtlasPinKind.label, displayName: 'Pena', badgeLabel: '书写'),
  AtlasPin(id: 'sd_hapus', x: 0.63, y: 0.845, wordId: 'penghapus', shortLabel: '橡皮擦；板擦', kind: AtlasPinKind.label, displayName: 'Penghapus', badgeLabel: '文具', isMinor: true),
  AtlasPin(id: 'sd_garis', x: 0.40, y: 0.935, wordId: 'penggaris', shortLabel: '尺子', kind: AtlasPinKind.label, displayName: 'Penggaris', badgeLabel: '文具', isMinor: true),
  AtlasPin(id: 'sd_rautan', x: 0.85, y: 0.935, wordId: 'rautan', shortLabel: '卷笔刀', kind: AtlasPinKind.label, displayName: 'Rautan', badgeLabel: '文具', isMinor: true),
];

const List<_StLeader> _kDeskAnchors = [
  (px: 0.17, py: 0.065, ax: 0.170, ay: 0.335, top: true, minor: false), // buku
  (px: 0.63, py: 0.065, ax: 0.635, ay: 0.335, top: true, minor: false), // kertas
  (px: 0.40, py: 0.155, ax: 0.400, ay: 0.335, top: true, minor: false), // kamus
  (px: 0.85, py: 0.155, ax: 0.850, ay: 0.330, top: true, minor: false), // pensil
  (px: 0.165, py: 0.845, ax: 0.168, ay: 0.640, top: false, minor: false), // pena
  (px: 0.63, py: 0.845, ax: 0.630, ay: 0.650, top: false, minor: true), // penghapus
  (px: 0.40, py: 0.935, ax: 0.400, ay: 0.650, top: false, minor: true), // penggaris
  (px: 0.85, py: 0.935, ax: 0.850, ay: 0.655, top: false, minor: true), // rautan
];

// ── 视角 2：剪裁收纳（8 词，4 上 + 4 下）──
const List<AtlasPin> _kToolsPins = [
  AtlasPin(id: 'st_gunting', x: 0.15, y: 0.065, wordId: 'gunting', shortLabel: '剪刀', kind: AtlasPinKind.label, displayName: 'Gunting', badgeLabel: '工具'),
  AtlasPin(id: 'st_klip', x: 0.615, y: 0.065, wordId: 'klip', shortLabel: '回形针；夹子', kind: AtlasPinKind.label, displayName: 'Klip', badgeLabel: '收纳', isMinor: true),
  AtlasPin(id: 'st_stapler', x: 0.38, y: 0.155, wordId: 'stapler', shortLabel: '订书机', kind: AtlasPinKind.label, displayName: 'Stapler', badgeLabel: '工具', isMinor: true),
  AtlasPin(id: 'st_lem', x: 0.845, y: 0.155, wordId: 'lem', shortLabel: '胶水；黏合剂', kind: AtlasPinKind.label, displayName: 'Lem', badgeLabel: '工具'),
  AtlasPin(id: 'st_lakban', x: 0.15, y: 0.845, wordId: 'lakban', shortLabel: '宽胶带；封箱胶', kind: AtlasPinKind.label, displayName: 'Lakban', badgeLabel: '工具', isMinor: true),
  AtlasPin(id: 'st_map', x: 0.615, y: 0.845, wordId: 'map', shortLabel: '文件夹', kind: AtlasPinKind.label, displayName: 'Map', badgeLabel: '收纳'),
  AtlasPin(id: 'st_spidol', x: 0.38, y: 0.935, wordId: 'spidol', shortLabel: '记号笔；马克笔', kind: AtlasPinKind.label, displayName: 'Spidol', badgeLabel: '书写', isMinor: true),
  AtlasPin(id: 'st_kotak', x: 0.84, y: 0.935, wordId: 'kotak pensil', shortLabel: '铅笔盒；笔袋', kind: AtlasPinKind.label, displayName: 'Kotak Pensil', badgeLabel: '收纳'),
];

const List<_StLeader> _kToolsAnchors = [
  (px: 0.15, py: 0.065, ax: 0.145, ay: 0.355, top: true, minor: false), // gunting
  (px: 0.615, py: 0.065, ax: 0.618, ay: 0.360, top: true, minor: true), // klip
  (px: 0.38, py: 0.155, ax: 0.380, ay: 0.365, top: true, minor: true), // stapler
  (px: 0.845, py: 0.155, ax: 0.848, ay: 0.365, top: true, minor: false), // lem
  (px: 0.15, py: 0.845, ax: 0.145, ay: 0.640, top: false, minor: true), // lakban
  (px: 0.615, py: 0.845, ax: 0.618, ay: 0.650, top: false, minor: false), // map
  (px: 0.38, py: 0.935, ax: 0.380, ay: 0.645, top: false, minor: true), // spidol
  (px: 0.84, py: 0.935, ax: 0.845, ay: 0.655, top: false, minor: false), // kotak pensil
];

// ── 视角 3：绘图美术（8 词，4 上 + 4 下）──
const List<AtlasPin> _kArtPins = [
  AtlasPin(id: 'sa_jangka', x: 0.150, y: 0.065, wordId: 'jangka', shortLabel: '圆规（亦指期限）', kind: AtlasPinKind.label, displayName: 'Jangka', badgeLabel: '绘图'),
  AtlasPin(id: 'sa_pwarna', x: 0.617, y: 0.065, wordId: 'pensil warna', shortLabel: '彩色铅笔', kind: AtlasPinKind.label, displayName: 'Pensil Warna', badgeLabel: '美术'),
  AtlasPin(id: 'sa_busur', x: 0.383, y: 0.155, wordId: 'busur derajat', shortLabel: '量角器', kind: AtlasPinKind.label, displayName: 'Busur Derajat', badgeLabel: '绘图', isMinor: true),
  AtlasPin(id: 'sa_krayon', x: 0.850, y: 0.155, wordId: 'krayon', shortLabel: '蜡笔', kind: AtlasPinKind.label, displayName: 'Krayon', badgeLabel: '美术', isMinor: true),
  AtlasPin(id: 'sa_catair', x: 0.150, y: 0.845, wordId: 'cat air', shortLabel: '水彩颜料', kind: AtlasPinKind.label, displayName: 'Cat Air', badgeLabel: '美术'),
  AtlasPin(id: 'sa_palet', x: 0.617, y: 0.845, wordId: 'palet', shortLabel: '调色盘；托盘', kind: AtlasPinKind.label, displayName: 'Palet', badgeLabel: '美术', isMinor: true),
  AtlasPin(id: 'sa_kuas', x: 0.383, y: 0.935, wordId: 'kuas', shortLabel: '画笔；漆刷', kind: AtlasPinKind.label, displayName: 'Kuas', badgeLabel: '美术'),
  AtlasPin(id: 'sa_tinta', x: 0.850, y: 0.935, wordId: 'tinta', shortLabel: '墨水；油墨', kind: AtlasPinKind.label, displayName: 'Tinta', badgeLabel: '书写', isMinor: true),
];

const List<_StLeader> _kArtAnchors = [
  (px: 0.150, py: 0.065, ax: 0.165, ay: 0.295, top: true, minor: false), // jangka
  (px: 0.617, py: 0.065, ax: 0.617, ay: 0.315, top: true, minor: false), // pensil warna
  (px: 0.383, py: 0.155, ax: 0.383, ay: 0.297, top: true, minor: true), // busur derajat
  (px: 0.850, py: 0.155, ax: 0.850, ay: 0.296, top: true, minor: true), // krayon
  (px: 0.150, py: 0.845, ax: 0.150, ay: 0.725, top: false, minor: false), // cat air
  (px: 0.617, py: 0.845, ax: 0.617, ay: 0.724, top: false, minor: true), // palet
  (px: 0.383, py: 0.935, ax: 0.383, ay: 0.655, top: false, minor: false), // kuas
  (px: 0.850, py: 0.935, ax: 0.850, ay: 0.758, top: false, minor: true), // tinta
];

// ── 视角 4：教室办公（8 词，4 上 + 4 下）──
const List<AtlasPin> _kClassroomPins = [
  AtlasPin(id: 'sc_tas', x: 0.150, y: 0.065, wordId: 'tas', shortLabel: '书包；背包', kind: AtlasPinKind.label, displayName: 'Tas', badgeLabel: '教室'),
  AtlasPin(id: 'sc_kapur', x: 0.617, y: 0.065, wordId: 'kapur tulis', shortLabel: '粉笔', kind: AtlasPinKind.label, displayName: 'Kapur Tulis', badgeLabel: '教室', isMinor: true),
  AtlasPin(id: 'sc_papan', x: 0.383, y: 0.155, wordId: 'papan tulis', shortLabel: '黑板；白板', kind: AtlasPinKind.label, displayName: 'Papan Tulis', badgeLabel: '教室'),
  AtlasPin(id: 'sc_kalk', x: 0.850, y: 0.155, wordId: 'kalkulator', shortLabel: '计算器', kind: AtlasPinKind.label, displayName: 'Kalkulator', badgeLabel: '学习'),
  AtlasPin(id: 'sc_stempel', x: 0.150, y: 0.845, wordId: 'stempel', shortLabel: '印章；戳记', kind: AtlasPinKind.label, displayName: 'Stempel', badgeLabel: '办公', isMinor: true),
  AtlasPin(id: 'sc_globe', x: 0.617, y: 0.845, wordId: 'globe', shortLabel: '地球仪', kind: AtlasPinKind.label, displayName: 'Globe', badgeLabel: '教室', isMinor: true),
  AtlasPin(id: 'sc_pita', x: 0.383, y: 0.935, wordId: 'pita koreksi', shortLabel: '修正带', kind: AtlasPinKind.label, displayName: 'Pita Koreksi', badgeLabel: '文具'),
  AtlasPin(id: 'sc_proy', x: 0.850, y: 0.935, wordId: 'proyektor', shortLabel: '投影仪；放映机', kind: AtlasPinKind.label, displayName: 'Proyektor', badgeLabel: '教室', isMinor: true),
];

const List<_StLeader> _kClassroomAnchors = [
  (px: 0.150, py: 0.065, ax: 0.150, ay: 0.240, top: true, minor: false), // tas
  (px: 0.617, py: 0.065, ax: 0.617, ay: 0.287, top: true, minor: true), // kapur tulis
  (px: 0.383, py: 0.155, ax: 0.383, ay: 0.282, top: true, minor: false), // papan tulis
  (px: 0.850, py: 0.155, ax: 0.850, ay: 0.257, top: true, minor: false), // kalkulator
  (px: 0.150, py: 0.845, ax: 0.150, ay: 0.695, top: false, minor: true), // stempel
  (px: 0.617, py: 0.845, ax: 0.617, ay: 0.758, top: false, minor: true), // globe
  (px: 0.383, py: 0.935, ax: 0.383, ay: 0.678, top: false, minor: false), // pita koreksi
  (px: 0.850, py: 0.935, ax: 0.850, ay: 0.675, top: false, minor: true), // proyektor
];

// ── 视角 5：活页与小物（严格 2×4 = 8 词，4 上 + 4 下）──
const List<AtlasPin> _kStudyPins = [
  AtlasPin(id: 'ss_binder', x: 0.150, y: 0.065, wordId: 'binder', shortLabel: '活页夹；装订器', kind: AtlasPinKind.label, displayName: 'Binder', badgeLabel: '收纳'),
  AtlasPin(id: 'ss_punch', x: 0.617, y: 0.065, wordId: 'pelubang kertas', shortLabel: '打孔机', kind: AtlasPinKind.label, displayName: 'Pelubang Kertas', badgeLabel: '工具'),
  AtlasPin(id: 'ss_clipb', x: 0.383, y: 0.155, wordId: 'papan klip', shortLabel: '剪贴板；垫板', kind: AtlasPinKind.label, displayName: 'Papan Klip', badgeLabel: '收纳', isMinor: true),
  AtlasPin(id: 'ss_stab', x: 0.850, y: 0.155, wordId: 'stabilo', shortLabel: '荧光笔（品牌词通用化）', kind: AtlasPinKind.label, displayName: 'Stabilo', badgeLabel: '书写'),
  AtlasPin(id: 'ss_pin', x: 0.150, y: 0.845, wordId: 'paku payung', shortLabel: '图钉；大头钉', kind: AtlasPinKind.label, displayName: 'Paku Payung', badgeLabel: '收纳', isMinor: true),
  AtlasPin(id: 'ss_bmark', x: 0.617, y: 0.845, wordId: 'pembatas buku', shortLabel: '书签', kind: AtlasPinKind.label, displayName: 'Pembatas Buku', badgeLabel: '阅读'),
  AtlasPin(id: 'ss_stiker', x: 0.383, y: 0.935, wordId: 'stiker', shortLabel: '贴纸；不干胶', kind: AtlasPinKind.label, displayName: 'Stiker', badgeLabel: '文具', isMinor: true),
  AtlasPin(id: 'ss_kal', x: 0.850, y: 0.935, wordId: 'kalender meja', shortLabel: '台历', kind: AtlasPinKind.label, displayName: 'Kalender Meja', badgeLabel: '桌面', isMinor: true),
];

const List<_StLeader> _kStudyAnchors = [
  (px: 0.150, py: 0.065, ax: 0.150, ay: 0.280, top: true, minor: false), // binder
  (px: 0.617, py: 0.065, ax: 0.617, ay: 0.288, top: true, minor: false), // pelubang kertas
  (px: 0.383, py: 0.155, ax: 0.383, ay: 0.255, top: true, minor: true), // papan klip
  (px: 0.850, py: 0.155, ax: 0.850, ay: 0.295, top: true, minor: false), // stabilo
  (px: 0.150, py: 0.845, ax: 0.185, ay: 0.695, top: false, minor: true), // paku payung
  (px: 0.617, py: 0.845, ax: 0.608, ay: 0.695, top: false, minor: false), // pembatas buku
  (px: 0.383, py: 0.935, ax: 0.383, ay: 0.730, top: false, minor: true), // stiker
  (px: 0.850, py: 0.935, ax: 0.850, ay: 0.705, top: false, minor: true), // kalender meja
];

// ── 视角 6：书桌进阶（严格 2×4 = 8 词，4 上 + 4 下）──
const List<AtlasPin> _kStudy2Pins = [
  AtlasPin(id: 's2_lampu', x: 0.150, y: 0.065, wordId: 'lampu belajar', shortLabel: '台灯；学习灯', kind: AtlasPinKind.label, displayName: 'Lampu Belajar', badgeLabel: '桌面'),
  AtlasPin(id: 's2_mekanik', x: 0.617, y: 0.065, wordId: 'pensil mekanik', shortLabel: '自动铅笔', kind: AtlasPinKind.label, displayName: 'Pensil Mekanik', badgeLabel: '书写'),
  AtlasPin(id: 's2_kursi', x: 0.383, y: 0.155, wordId: 'kursi belajar', shortLabel: '学习椅', kind: AtlasPinKind.label, displayName: 'Kursi Belajar', badgeLabel: '桌面'),
  AtlasPin(id: 's2_segitiga', x: 0.850, y: 0.155, wordId: 'penggaris segitiga', shortLabel: '三角尺', kind: AtlasPinKind.label, displayName: 'Penggaris Segitiga', badgeLabel: '绘图', isMinor: true),
  AtlasPin(id: 's2_spidolp', x: 0.150, y: 0.845, wordId: 'spidol papan tulis', shortLabel: '白板笔', kind: AtlasPinKind.label, displayName: 'Spidol Papan Tulis', badgeLabel: '教室'),
  AtlasPin(id: 's2_lemstik', x: 0.617, y: 0.845, wordId: 'lem stik', shortLabel: '固体胶棒', kind: AtlasPinKind.label, displayName: 'Lem Stik', badgeLabel: '文具', isMinor: true),
  AtlasPin(id: 's2_hapusp', x: 0.383, y: 0.935, wordId: 'penghapus papan tulis', shortLabel: '黑板擦；白板擦', kind: AtlasPinKind.label, displayName: 'Penghapus Papan', badgeLabel: '教室', isMinor: true),
  AtlasPin(id: 's2_tempel', x: 0.850, y: 0.935, wordId: 'catatan tempel', shortLabel: '便利贴', kind: AtlasPinKind.label, displayName: 'Catatan Tempel', badgeLabel: '书写'),
];

const List<_StLeader> _kStudy2Anchors = [
  (px: 0.150, py: 0.065, ax: 0.150, ay: 0.258, top: true, minor: false), // lampu belajar
  (px: 0.617, py: 0.065, ax: 0.625, ay: 0.335, top: true, minor: false), // pensil mekanik
  (px: 0.383, py: 0.155, ax: 0.383, ay: 0.268, top: true, minor: false), // kursi belajar
  (px: 0.850, py: 0.155, ax: 0.818, ay: 0.340, top: true, minor: true), // penggaris segitiga
  (px: 0.150, py: 0.845, ax: 0.150, ay: 0.680, top: false, minor: false), // spidol papan tulis
  (px: 0.617, py: 0.845, ax: 0.592, ay: 0.705, top: false, minor: true), // lem stik
  (px: 0.383, py: 0.935, ax: 0.383, ay: 0.700, top: false, minor: true), // penghapus papan tulis
  (px: 0.850, py: 0.935, ax: 0.850, ay: 0.700, top: false, minor: false), // catatan tempel
];

class _StationeryCalloutPainter extends CustomPainter {
  const _StationeryCalloutPainter({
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
  bool shouldRepaint(covariant _StationeryCalloutPainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}
