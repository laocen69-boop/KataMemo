library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 书桌文具场景图解（绑定 `topc_学习用品`，全节点 19/19 覆盖）。
///
/// 2 视角教学陈列图（全图面纯印尼语标签与图例，亮暗双模式自适应）：
/// - 视角 1「书桌」（`Meja Tulis`）：`buku`/`kamus`/`kertas`/`pensil`/`pena`/`penggaris`/`penghapus`/`rautan`（8 词）；
/// - 视角 2「工具」（`Alat Tulis`）：`gunting`/`stapler`/`klip`/`lem`/`lakban`/`spidol`/`map`/`kotak pensil`（8 词）。
final SceneAtlas kStationeryAtlas = SceneAtlas(
  id: 'id_stationery',
  bookId: 'topc_学习用品',
  title: '书桌文具',
  subtitle: '书桌书写 · 剪裁收纳（纯印尼语图面）',
  sourceNote: '无文字教学插画（按 KBBI 规范词形标注；其余同主题词通过别名直连）',
  views: [
    AtlasViewSpec(
      id: 'desk',
      label: '书桌',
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
      id: 'tools',
      label: '工具',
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
