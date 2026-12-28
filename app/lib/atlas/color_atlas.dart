library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 颜色色卡墙图解（绑定 `topc_颜色`）。
///
/// 纯矢量 Pantone 色卡设计（零图片体积、真实色值直觉记忆、亮暗双模式自适应）：
/// - 单页竖向无缝滚动：一次看完「基础色卡 → 深浅与进阶 → 常见扩展」全部 36 色（无碎片 Tab）。
final SceneAtlas kColorAtlas = SceneAtlas(
  id: 'id_color_swatches',
  bookId: 'topc_颜色',
  title: '颜色色卡墙',
  subtitle: '全部 36 色（基础 · 深浅进阶 · 常见扩展，上下滚动一览）',
  sourceNote: '纯矢量色卡（按标准 RGB 色值与 KBBI 规范拼写绘制）',
  views: [
    AtlasViewSpec(
      id: 'all',
      label: '全部色卡',
      aspectRatio: 0.90,
      pins: const [],
      sections: [
        AtlasViewSpec(
          id: 'basic',
          label: 'Warna Dasar · 基础色卡',
          aspectRatio: 0.90,
          primaryLegendLabel: 'Warna Dasar',
          painterBuilder: (ctx) => _ColorSwatchGridPainter(
            swatches: _kBasicSwatches,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _pinsFromSwatches(_kBasicSwatches, isMinor: false, badge: '基础色'),
        ),
        AtlasViewSpec(
          id: 'shades',
          label: 'Warna Turunan · 深浅与进阶',
          aspectRatio: 0.90,
          primaryLegendLabel: 'Warna Dasar',
          minorLegendLabel: 'Warna Turunan',
          painterBuilder: (ctx) => _ColorSwatchGridPainter(
            swatches: _kShadeSwatches,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _pinsFromSwatches(_kShadeSwatches, isMinor: true, badge: '进阶色'),
        ),
        AtlasViewSpec(
          id: 'extra',
          label: 'Warna Ekstra · 常见扩展',
          aspectRatio: 0.90,
          primaryLegendLabel: 'Warna Dasar',
          minorLegendLabel: 'Warna Ekstra',
          painterBuilder: (ctx) => _ColorSwatchGridPainter(
            swatches: _kExtraSwatches,
            k: ctx.k,
            isLight: Theme.of(ctx).brightness == Brightness.light,
          ),
          pins: _pinsFromSwatches(_kExtraSwatches, isMinor: true, badge: '扩展色'),
        ),
      ],
    ),
  ],
);

class _ColorSwatch {
  const _ColorSwatch({
    required this.id,
    required this.wordId,
    required this.label,
    required this.shortNote,
    required this.color,
    this.metallic = false,
  });

  final String id;
  final String wordId;
  final String label;
  final String shortNote;
  final Color color;
  final bool metallic;
}

/// 查询某个颜色词条的真实色块数据（供背词卡助记区直接内嵌色卡预览）。
({Color color, bool metallic})? colorSwatchForWord(String wordId) {
  final target = wordId.trim().toLowerCase();
  for (final list in const [_kBasicSwatches, _kShadeSwatches, _kExtraSwatches]) {
    for (final s in list) {
      if (s.wordId == target) return (color: s.color, metallic: s.metallic);
    }
  }
  return null;
}

const List<_ColorSwatch> _kBasicSwatches = [
  _ColorSwatch(id: 'cb_merah', wordId: 'merah', label: 'Merah', shortNote: '红色', color: Color(0xFFDC2626)),
  _ColorSwatch(id: 'cb_oranye', wordId: 'oranye', label: 'Oranye', shortNote: '橙色（标准印尼语拼写）', color: Color(0xFFEA580C)),
  _ColorSwatch(id: 'cb_kuning', wordId: 'kuning', label: 'Kuning', shortNote: '黄色', color: Color(0xFFEAB308)),
  _ColorSwatch(id: 'cb_hijau', wordId: 'hijau', label: 'Hijau', shortNote: '绿色', color: Color(0xFF16A34A)),
  _ColorSwatch(id: 'cb_biru', wordId: 'biru', label: 'Biru', shortNote: '蓝色', color: Color(0xFF2563EB)),
  _ColorSwatch(id: 'cb_ungu', wordId: 'ungu', label: 'Ungu', shortNote: '紫色', color: Color(0xFF7C3AED)),
  _ColorSwatch(id: 'cb_pink', wordId: 'merah muda', label: 'Merah Muda', shortNote: '粉红（字面：浅红）', color: Color(0xFFEC4899)),
  _ColorSwatch(id: 'cb_cokelat', wordId: 'cokelat', label: 'Cokelat', shortNote: '棕色；巧克力（KBBI 规范作 cokelat）', color: Color(0xFF8B5A2B)),
  _ColorSwatch(id: 'cb_abu', wordId: 'abu-abu', label: 'Abu-abu', shortNote: '灰色（叠词连字符）', color: Color(0xFF6B7280)),
  _ColorSwatch(id: 'cb_hitam', wordId: 'hitam', label: 'Hitam', shortNote: '黑色', color: Color(0xFF1F2937)),
  _ColorSwatch(id: 'cb_putih', wordId: 'putih', label: 'Putih', shortNote: '白色', color: Color(0xFFFFFFFF)),
  _ColorSwatch(id: 'cb_emas', wordId: 'emas', label: 'Emas', shortNote: '金色；黄金', color: Color(0xFFD4AF37), metallic: true),
];

const List<_ColorSwatch> _kShadeSwatches = [
  _ColorSwatch(id: 'cs_mtua', wordId: 'merah tua', label: 'Merah Tua', shortNote: '深红（tua = 深色）', color: Color(0xFF991B1B)),
  _ColorSwatch(id: 'cs_mbata', wordId: 'merah bata', label: 'Merah Bata', shortNote: '砖红（bata = 砖块）', color: Color(0xFFB94A38)),
  _ColorSwatch(id: 'cs_jingga', wordId: 'jingga', label: 'Jingga', shortNote: '橘红；橙黄（较书面）', color: Color(0xFFF97316)),
  _ColorSwatch(id: 'cs_hmuda', wordId: 'hijau muda', label: 'Hijau Muda', shortNote: '浅绿（muda = 浅色）', color: Color(0xFF4ADE80)),
  _ColorSwatch(id: 'cs_hdaun', wordId: 'hijau daun', label: 'Hijau Daun', shortNote: '叶绿（daun = 叶子）', color: Color(0xFF15803D)),
  _ColorSwatch(id: 'cs_htua', wordId: 'hijau tua', label: 'Hijau Tua', shortNote: '深绿（tua = 深色）', color: Color(0xFF14532D)),
  _ColorSwatch(id: 'cs_blangit', wordId: 'biru langit', label: 'Biru Langit', shortNote: '天蓝（langit = 天空）', color: Color(0xFF38BDF8)),
  _ColorSwatch(id: 'cs_btua', wordId: 'biru tua', label: 'Biru Tua', shortNote: '深蓝（tua = 深色）', color: Color(0xFF1E3A8A)),
  _ColorSwatch(id: 'cs_toska', wordId: 'toska', label: 'Toska', shortNote: '青绿；蓝绿（turquoise）', color: Color(0xFF14B8A6)),
  _ColorSwatch(id: 'cs_nila', wordId: 'nila', label: 'Nila', shortNote: '靛蓝；蓝染料', color: Color(0xFF4338CA)),
  _ColorSwatch(id: 'cs_krem', wordId: 'krem', label: 'Krem', shortNote: '米黄色；奶油色（颜色常用 krem）', color: Color(0xFFF5E6C8)),
  _ColorSwatch(id: 'cs_perak', wordId: 'perak', label: 'Perak', shortNote: '银色（如 medali perak 银牌）', color: Color(0xFFC0C5CE), metallic: true),
];

const List<_ColorSwatch> _kExtraSwatches = [
  _ColorSwatch(id: 'ce_bmuda', wordId: 'biru muda', label: 'Biru Muda', shortNote: '浅蓝（muda = 浅色）', color: Color(0xFF93C5FD)),
  _ColorSwatch(id: 'ce_ctua', wordId: 'cokelat tua', label: 'Cokelat Tua', shortNote: '深棕（tua = 深色）', color: Color(0xFF5C3A21)),
  _ColorSwatch(id: 'ce_mmarun', wordId: 'merah marun', label: 'Merah Marun', shortNote: '酒红；栗红（maroon）', color: Color(0xFF800020)),
  _ColorSwatch(id: 'ce_mjambu', wordId: 'merah jambu', label: 'Merah Jambu', shortNote: '粉红（莲雾色，与 merah muda 并用）', color: Color(0xFFF472B6)),
  _ColorSwatch(id: 'ce_mhati', wordId: 'merah hati', label: 'Merah Hati', shortNote: '暗红；猪肝红（字面：肝色红）', color: Color(0xFF6B1D26)),
  _ColorSwatch(id: 'ce_kelabu', wordId: 'kelabu', label: 'Kelabu', shortNote: '灰白；灰色（较书面）', color: Color(0xFF9CA3AF)),
  _ColorSwatch(id: 'ce_khaki', wordId: 'khaki', label: 'Khaki', shortNote: '卡其色', color: Color(0xFFC3B091)),
  _ColorSwatch(id: 'ce_violet', wordId: 'violet', label: 'Violet', shortNote: '紫罗兰色', color: Color(0xFF8B5CF6)),
  _ColorSwatch(id: 'ce_magenta', wordId: 'magenta', label: 'Magenta', shortNote: '品红色', color: Color(0xFFD946EF)),
  _ColorSwatch(id: 'ce_pirang', wordId: 'pirang', label: 'Pirang', shortNote: '金黄；浅棕黄（多指发色）', color: Color(0xFFD9A441)),
  _ColorSwatch(id: 'ce_perunggu', wordId: 'perunggu', label: 'Perunggu', shortNote: '古铜色；青铜', color: Color(0xFF9C6B3C), metallic: true),
  _ColorSwatch(id: 'ce_tembaga', wordId: 'tembaga', label: 'Tembaga', shortNote: '铜色；红铜', color: Color(0xFFB87333), metallic: true),
];

List<AtlasPin> _pinsFromSwatches(
  List<_ColorSwatch> list, {
  required bool isMinor,
  required String badge,
}) {
  // 3 列 × 4 行网格：与 _ColorSwatchGridPainter 的色卡下部胶囊区严格对齐
  const colX = [0.18, 0.50, 0.82];
  const rowY = [0.205, 0.448, 0.692, 0.935];
  return [
    for (var i = 0; i < list.length; i++)
      AtlasPin(
        id: list[i].id,
        x: colX[i % 3],
        y: rowY[i ~/ 3],
        wordId: list[i].wordId,
        shortLabel: list[i].shortNote,
        kind: AtlasPinKind.label,
        displayName: list[i].label,
        badgeLabel: badge,
        isMinor: isMinor,
      ),
  ];
}

class _ColorSwatchGridPainter extends CustomPainter {
  const _ColorSwatchGridPainter({
    required this.swatches,
    required this.k,
    required this.isLight,
  });

  final List<_ColorSwatch> swatches;
  final KColors k;
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()
      ..color = isLight ? const Color(0xFFF3F6F7) : const Color(0xFF131C21);
    canvas.drawRect(Offset.zero & size, bg);

    const padX = 10.0;
    const padY = 9.0;
    const gapX = 8.0;
    const gapY = 8.0;
    const cols = 3;
    const rows = 4;

    final tileW = (size.width - padX * 2 - gapX * (cols - 1)) / cols;
    final tileH = (size.height - padY * 2 - gapY * (rows - 1)) / rows;

    final cardFill = Paint()..color = k.surface;
    final cardStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..color = k.line.withValues(alpha: isLight ? 0.72 : 0.85);

    for (var i = 0; i < swatches.length; i++) {
      final sw = swatches[i];
      final row = i ~/ cols;
      final col = i % cols;
      final rect = Rect.fromLTWH(
        padX + col * (tileW + gapX),
        padY + row * (tileH + gapY),
        tileW,
        tileH,
      );
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(11));
      canvas.drawRRect(rrect, cardFill);
      canvas.drawRRect(rrect, cardStroke);

      // 色块占上部约 62%，底部留出干净空间给印尼语胶囊
      final chipRect = Rect.fromLTWH(
        rect.left + 6,
        rect.top + 6,
        rect.width - 12,
        rect.height * 0.58,
      );
      final chipRRect = RRect.fromRectAndRadius(chipRect, const Radius.circular(7));

      if (sw.metallic) {
        final lightStop = Color.lerp(sw.color, Colors.white, 0.42)!;
        final darkStop = Color.lerp(sw.color, Colors.black, 0.16)!;
        final shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [lightStop, sw.color, darkStop],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(chipRect);
        canvas.drawRRect(chipRRect, Paint()..shader = shader);
      } else {
        canvas.drawRRect(chipRRect, Paint()..color = sw.color);
      }

      // 细腻描边保证 Putih/Krem 在亮底、Hitam 在暗底都轮廓分明
      final luminance = sw.color.computeLuminance();
      final needCrispBorder = (isLight && luminance > 0.75) || (!isLight && luminance < 0.08);
      canvas.drawRRect(
        chipRRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = needCrispBorder ? 1.0 : 0.5
          ..color = needCrispBorder
              ? k.line.withValues(alpha: isLight ? 0.95 : 0.90)
              : Colors.black.withValues(alpha: isLight ? 0.06 : 0.18),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ColorSwatchGridPainter oldDelegate) =>
      oldDelegate.swatches != swatches ||
      oldDelegate.isLight != isLight ||
      oldDelegate.k != k;
}
