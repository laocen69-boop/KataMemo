library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 厨房与餐桌场景图解（绑定 `topc_厨房用具`，同时通过别名联动 `topc_餐具`）。
///
/// 3 大分区教学插画（全图面纯印尼语标签与图例，亮暗双模式自适应）：
/// - 视角 1「厨房」（`Dapur`）：冰箱、水壶、搅拌机、电饭锅、炉灶、烤箱、炖锅、炒锅、锅铲（9 词）；
/// - 视角 2「厨具」（`Alat & Perawatan`，竖向双图滚动）：
///   - 常用厨具：刀、砧板、筛网、擦板、保温瓶 + 印尼特色石臼 `cobek`/捣杵 `ulekan`/蒸锅 `dandang`/饭勺 `centong`（9 词）；
///   - 清洁与收纳：锅盖、擦盘布、洗洁精、调料盒、开瓶器、密封罐、饭菜罩 `tudung saji`、饮水机 `dispenser`（8 词）；
/// - 视角 3「餐桌」（`Meja Makan`）：茶壶、茶杯、玻璃杯、吸管、餐巾、叉子、盘子、碗、勺子、筷子（10 词）。
final SceneAtlas kKitchenAtlas = SceneAtlas(
  id: 'id_kitchen_dining',
  bookId: 'topc_厨房用具',
  title: '厨房与餐桌',
  subtitle: '厨房 · 厨具与收纳 · 餐桌（纯印尼语图面）',
  sourceNote: '无文字教学插画（融入印尼特色 cobek、ulekan、dandang、centong，按 KBBI 规范词形标注）',
  views: [
    AtlasViewSpec(
      id: 'kitchen',
      label: '厨房',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/kitchen_room.png',
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Detail',
      painterBuilder: (ctx) => _KitchenCalloutPainter(
        anchors: _kKitchenAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kKitchenPins,
    ),
    AtlasViewSpec(
      id: 'tools_all',
      label: '厨具',
      aspectRatio: 0.96,
      pins: const [],
      sections: [
        AtlasViewSpec(
          id: 'tools',
          label: 'Alat Masak · 常用厨具',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/kitchen_tools.png',
          primaryLegendLabel: 'Utama',
          minorLegendLabel: 'Khas ID',
          painterBuilder: (ctx) => _KitchenCalloutPainter(
            anchors: _kToolsAnchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kToolsPins,
        ),
        AtlasViewSpec(
          id: 'storage',
          label: 'Perawatan & Simpan · 清洁与收纳',
          aspectRatio: 0.96,
          assetPath: 'assets/atlas/kitchen_extras.png',
          primaryLegendLabel: 'Utama',
          minorLegendLabel: 'Khas ID',
          painterBuilder: (ctx) => _KitchenCalloutPainter(
            anchors: _kKitchenExtrasAnchors,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _kKitchenExtrasPins,
        ),
      ],
    ),
    AtlasViewSpec(
      id: 'table',
      label: '餐桌',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/kitchen_table.png',
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Detail',
      painterBuilder: (ctx) => _KitchenCalloutPainter(
        anchors: _kTableAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kTablePins,
    ),
  ],
);

typedef _KitLeader = ({double px, double py, double ax, double ay, bool top, bool minor});

// ── 视角 1：厨房（9 词，5 上 + 4 下，零压胶囊）──
const List<AtlasPin> _kKitchenPins = [
  // 上排
  AtlasPin(id: 'kr_kulkas', x: 0.16, y: 0.065, wordId: 'kulkas', shortLabel: '冰箱；冰柜', kind: AtlasPinKind.label, displayName: 'Kulkas', badgeLabel: '家电'),
  AtlasPin(id: 'kr_blender', x: 0.43, y: 0.065, wordId: 'blender', shortLabel: '搅拌机', kind: AtlasPinKind.label, displayName: 'Blender', badgeLabel: '家电', isMinor: true),
  AtlasPin(id: 'kr_spatula', x: 0.81, y: 0.065, wordId: 'spatula', shortLabel: '锅铲；抹刀', kind: AtlasPinKind.label, displayName: 'Spatula', badgeLabel: '厨具', isMinor: true),
  AtlasPin(id: 'kr_ketel', x: 0.30, y: 0.155, wordId: 'ketel', shortLabel: '水壶', kind: AtlasPinKind.label, displayName: 'Ketel', badgeLabel: '家电', isMinor: true),
  AtlasPin(id: 'kr_panci', x: 0.59, y: 0.155, wordId: 'panci', shortLabel: '炖锅；带柄锅', kind: AtlasPinKind.label, displayName: 'Panci', badgeLabel: '锅具'),
  // 下排
  AtlasPin(id: 'kr_rice', x: 0.28, y: 0.845, wordId: 'penanak nasi', shortLabel: '电饭锅', kind: AtlasPinKind.label, displayName: 'Penanak Nasi', badgeLabel: '家电'),
  AtlasPin(id: 'kr_oven', x: 0.65, y: 0.845, wordId: 'oven', shortLabel: '烤箱', kind: AtlasPinKind.label, displayName: 'Oven', badgeLabel: '家电'),
  AtlasPin(id: 'kr_kompor', x: 0.50, y: 0.935, wordId: 'kompor', shortLabel: '炉灶；炉子', kind: AtlasPinKind.label, displayName: 'Kompor', badgeLabel: '厨房'),
  AtlasPin(id: 'kr_wajan', x: 0.85, y: 0.935, wordId: 'wajan', shortLabel: '炒锅；煎锅', kind: AtlasPinKind.label, displayName: 'Wajan', badgeLabel: '锅具'),
];

const List<_KitLeader> _kKitchenAnchors = [
  (px: 0.16, py: 0.065, ax: 0.240, ay: 0.455, top: true, minor: false), // kulkas
  (px: 0.43, py: 0.065, ax: 0.428, ay: 0.515, top: true, minor: true), // blender
  (px: 0.81, py: 0.065, ax: 0.666, ay: 0.495, top: true, minor: true), // spatula
  (px: 0.30, py: 0.155, ax: 0.365, ay: 0.530, top: true, minor: true), // ketel
  (px: 0.59, py: 0.155, ax: 0.585, ay: 0.535, top: true, minor: false), // panci
  (px: 0.28, py: 0.845, ax: 0.498, ay: 0.538, top: false, minor: false), // penanak nasi
  (px: 0.65, py: 0.845, ax: 0.625, ay: 0.650, top: false, minor: false), // oven
  (px: 0.50, py: 0.935, ax: 0.595, ay: 0.570, top: false, minor: false), // kompor
  (px: 0.85, py: 0.935, ax: 0.678, ay: 0.550, top: false, minor: false), // wajan
];

// ── 视角 2：厨具（9 词，5 上 + 4 下，垂直一一对应）──
const List<AtlasPin> _kToolsPins = [
  // 上排
  AtlasPin(id: 'kt_pisau', x: 0.15, y: 0.065, wordId: 'pisau', shortLabel: '刀；菜刀', kind: AtlasPinKind.label, displayName: 'Pisau', badgeLabel: '厨具'),
  AtlasPin(id: 'kt_saringan', x: 0.50, y: 0.065, wordId: 'saringan', shortLabel: '筛子；过滤器', kind: AtlasPinKind.label, displayName: 'Saringan', badgeLabel: '厨具'),
  AtlasPin(id: 'kt_termos', x: 0.84, y: 0.065, wordId: 'termos', shortLabel: '保温瓶', kind: AtlasPinKind.label, displayName: 'Termos', badgeLabel: '器具'),
  AtlasPin(id: 'kt_talenan', x: 0.31, y: 0.155, wordId: 'talenan', shortLabel: '砧板；菜板', kind: AtlasPinKind.label, displayName: 'Talenan', badgeLabel: '厨具'),
  AtlasPin(id: 'kt_parutan', x: 0.66, y: 0.155, wordId: 'parutan', shortLabel: '擦板（刨椰丝/姜蒜用）', kind: AtlasPinKind.label, displayName: 'Parutan', badgeLabel: '厨具'),
  // 下排（印尼厨房经典 4 件）
  AtlasPin(id: 'kt_cobek', x: 0.22, y: 0.845, wordId: 'cobek', shortLabel: '石臼（捣辣椒酱 sambal 用）', kind: AtlasPinKind.label, displayName: 'Cobek', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'kt_dandang', x: 0.63, y: 0.845, wordId: 'dandang', shortLabel: '大蒸锅（蒸米饭/糕点）', kind: AtlasPinKind.label, displayName: 'Dandang', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'kt_ulekan', x: 0.44, y: 0.935, wordId: 'ulekan', shortLabel: '石捣杵（与 cobek 配对）', kind: AtlasPinKind.label, displayName: 'Ulekan', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'kt_centong', x: 0.83, y: 0.935, wordId: 'centong', shortLabel: '饭勺；长柄勺', kind: AtlasPinKind.label, displayName: 'Centong', badgeLabel: '印尼特色', isMinor: true),
];

const List<_KitLeader> _kToolsAnchors = [
  (px: 0.15, py: 0.065, ax: 0.148, ay: 0.285, top: true, minor: false), // pisau
  (px: 0.50, py: 0.065, ax: 0.500, ay: 0.300, top: true, minor: false), // saringan
  (px: 0.84, py: 0.065, ax: 0.825, ay: 0.310, top: true, minor: false), // termos
  (px: 0.31, py: 0.155, ax: 0.310, ay: 0.320, top: true, minor: false), // talenan
  (px: 0.66, py: 0.155, ax: 0.665, ay: 0.320, top: true, minor: false), // parutan
  (px: 0.22, py: 0.845, ax: 0.238, ay: 0.695, top: false, minor: true), // cobek
  (px: 0.63, py: 0.845, ax: 0.635, ay: 0.695, top: false, minor: true), // dandang
  (px: 0.44, py: 0.935, ax: 0.440, ay: 0.675, top: false, minor: true), // ulekan
  (px: 0.83, py: 0.935, ax: 0.828, ay: 0.680, top: false, minor: true), // centong
];

// ── 视角 3：餐桌（10 词，4 上 + 6 下，联动 topc_餐具）──
const List<AtlasPin> _kTablePins = [
  // 上排
  AtlasPin(id: 'tb_teko', x: 0.22, y: 0.065, wordId: 'teko', shortLabel: '茶壶', kind: AtlasPinKind.label, displayName: 'Teko', badgeLabel: '餐具'),
  AtlasPin(id: 'tb_gelas', x: 0.68, y: 0.065, wordId: 'gelas', shortLabel: '玻璃杯', kind: AtlasPinKind.label, displayName: 'Gelas', badgeLabel: '餐具'),
  AtlasPin(id: 'tb_cangkir', x: 0.50, y: 0.155, wordId: 'cangkir', shortLabel: '茶杯（带柄小杯）', kind: AtlasPinKind.label, displayName: 'Cangkir', badgeLabel: '餐具'),
  AtlasPin(id: 'tb_sedotan', x: 0.85, y: 0.155, wordId: 'sedotan', shortLabel: '吸管', kind: AtlasPinKind.label, displayName: 'Sedotan', badgeLabel: '餐具', isMinor: true),
  // 下排
  AtlasPin(id: 'tb_serbet', x: 0.17, y: 0.845, wordId: 'serbet', shortLabel: '餐巾；擦手巾', kind: AtlasPinKind.label, displayName: 'Serbet', badgeLabel: '餐具', isMinor: true),
  AtlasPin(id: 'tb_piring', x: 0.47, y: 0.845, wordId: 'piring', shortLabel: '盘子；碟子', kind: AtlasPinKind.label, displayName: 'Piring', badgeLabel: '餐具'),
  AtlasPin(id: 'tb_sendok', x: 0.78, y: 0.845, wordId: 'sendok', shortLabel: '勺子', kind: AtlasPinKind.label, displayName: 'Sendok', badgeLabel: '餐具'),
  AtlasPin(id: 'tb_garpu', x: 0.30, y: 0.935, wordId: 'garpu', shortLabel: '叉子', kind: AtlasPinKind.label, displayName: 'Garpu', badgeLabel: '餐具'),
  AtlasPin(id: 'tb_mangkuk', x: 0.63, y: 0.935, wordId: 'mangkuk', shortLabel: '碗', kind: AtlasPinKind.label, displayName: 'Mangkuk', badgeLabel: '餐具'),
  AtlasPin(id: 'tb_sumpit', x: 0.87, y: 0.935, wordId: 'sumpit', shortLabel: '筷子', kind: AtlasPinKind.label, displayName: 'Sumpit', badgeLabel: '餐具', isMinor: true),
];

const List<_KitLeader> _kTableAnchors = [
  (px: 0.22, py: 0.065, ax: 0.285, ay: 0.350, top: true, minor: false), // teko
  (px: 0.68, py: 0.065, ax: 0.700, ay: 0.335, top: true, minor: false), // gelas
  (px: 0.50, py: 0.155, ax: 0.520, ay: 0.375, top: true, minor: false), // cangkir
  (px: 0.85, py: 0.155, ax: 0.800, ay: 0.365, top: true, minor: true), // sedotan
  (px: 0.17, py: 0.845, ax: 0.195, ay: 0.640, top: false, minor: true), // serbet
  (px: 0.47, py: 0.845, ax: 0.468, ay: 0.645, top: false, minor: false), // piring
  (px: 0.78, py: 0.845, ax: 0.790, ay: 0.625, top: false, minor: false), // sendok
  (px: 0.30, py: 0.935, ax: 0.306, ay: 0.640, top: false, minor: false), // garpu
  (px: 0.63, py: 0.935, ax: 0.686, ay: 0.645, top: false, minor: false), // mangkuk
  (px: 0.87, py: 0.935, ax: 0.848, ay: 0.645, top: false, minor: true), // sumpit
];

// ── 视角 4：清洁与收纳补充（8 词，4 上 + 4 下，垂直一一对应）──
const List<AtlasPin> _kKitchenExtrasPins = [
  // 上排
  AtlasPin(id: 'kx_tutup', x: 0.17, y: 0.065, wordId: 'tutup panci', shortLabel: '锅盖', kind: AtlasPinKind.label, displayName: 'Tutup Panci', badgeLabel: '锅具'),
  AtlasPin(id: 'kx_sabun', x: 0.61, y: 0.065, wordId: 'sabun cuci piring', shortLabel: '洗洁精；餐具洗涤剂', kind: AtlasPinKind.label, displayName: 'Sabun Cuci Piring', badgeLabel: '清洁'),
  AtlasPin(id: 'kx_lap', x: 0.39, y: 0.155, wordId: 'lap piring', shortLabel: '擦盘布；厨房抹布', kind: AtlasPinKind.label, displayName: 'Lap Piring', badgeLabel: '清洁'),
  AtlasPin(id: 'kx_bumbu', x: 0.785, y: 0.155, wordId: 'tempat bumbu', shortLabel: '调料盒；调料罐', kind: AtlasPinKind.label, displayName: 'Tempat Bumbu', badgeLabel: '收纳'),
  // 下排
  AtlasPin(id: 'kx_buka', x: 0.19, y: 0.845, wordId: 'pembuka botol', shortLabel: '开瓶器', kind: AtlasPinKind.label, displayName: 'Pembuka Botol', badgeLabel: '工具'),
  AtlasPin(id: 'kx_tudung', x: 0.62, y: 0.845, wordId: 'tudung saji', shortLabel: '饭菜罩（防尘防蚊）', kind: AtlasPinKind.label, displayName: 'Tudung Saji', badgeLabel: '印尼特色', isMinor: true),
  AtlasPin(id: 'kx_stoples', x: 0.39, y: 0.935, wordId: 'stoples', shortLabel: '密封罐（标准写法）', kind: AtlasPinKind.label, displayName: 'Stoples', badgeLabel: '收纳'),
  AtlasPin(id: 'kx_disp', x: 0.84, y: 0.935, wordId: 'dispenser', shortLabel: '饮水机（桶装水）', kind: AtlasPinKind.label, displayName: 'Dispenser', badgeLabel: '印尼特色', isMinor: true),
];

const List<_KitLeader> _kKitchenExtrasAnchors = [
  (px: 0.17, py: 0.065, ax: 0.170, ay: 0.315, top: true, minor: false), // tutup panci
  (px: 0.61, py: 0.065, ax: 0.620, ay: 0.330, top: true, minor: false), // sabun cuci piring
  (px: 0.39, py: 0.155, ax: 0.405, ay: 0.325, top: true, minor: false), // lap piring
  (px: 0.785, py: 0.155, ax: 0.835, ay: 0.330, top: true, minor: false), // tempat bumbu
  (px: 0.19, py: 0.845, ax: 0.165, ay: 0.650, top: false, minor: false), // pembuka botol
  (px: 0.62, py: 0.845, ax: 0.620, ay: 0.660, top: false, minor: true), // tudung saji
  (px: 0.39, py: 0.935, ax: 0.390, ay: 0.655, top: false, minor: false), // stoples
  (px: 0.84, py: 0.935, ax: 0.840, ay: 0.640, top: false, minor: true), // dispenser
];

class _KitchenCalloutPainter extends CustomPainter {
  const _KitchenCalloutPainter({
    required this.anchors,
    required this.k,
    required this.isLight,
  });

  final List<_KitLeader> anchors;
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
  bool shouldRepaint(covariant _KitchenCalloutPainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}
