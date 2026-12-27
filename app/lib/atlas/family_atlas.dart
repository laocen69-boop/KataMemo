library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 亲属称谓家谱树图解（绑定 `topc_亲属称谓`）。
///
/// 纯矢量正交家谱树（零图片体积、亮暗双模式自适应、全图面纯印尼语标签与图例）：
/// - 视角 1「血亲家谱」：严格按真实世代排列的直系与旁系家谱（`Buyut` → `Kakek/Nenek` → `Ayah/Ibu` & `Paman/Bibi` → `Kakak`/`Saya`/`Adik` & `Sepupu` → `Keponakan`/`Anak` → `Cucu`）；
/// - 视角 2「姻亲与称呼」：严格区分亲家（`Besan`）、岳父母/公婆（`Mertua`）、配偶手足（`Ipar`）、子女配偶（`Anak ═ Menantu`）+ 高频日常称谓。
final SceneAtlas kFamilyAtlas = SceneAtlas(
  id: 'id_family_tree',
  bookId: 'topc_亲属称谓',
  title: '亲属称谓家谱',
  subtitle: '血亲世系 · 姻亲与称呼（纯印尼语图面）',
  sourceNote: '纯矢量关系示意图（按印尼语亲属称谓体系与 KBBI 规范释义绘制）',
  views: [
    AtlasViewSpec(
      id: 'blood',
      label: '血亲家谱',
      aspectRatio: 0.90,
      primaryLegendLabel: 'Inti',
      minorLegendLabel: 'Kerabat',
      painterBuilder: (ctx) => _BloodTreePainter(
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
        fontFamily: DefaultTextStyle.of(ctx).style.fontFamily,
      ),
      pins: const [
        // G0：曾祖辈
        AtlasPin(id: 'f_buyut', x: 0.50, y: 0.08, wordId: 'buyut', shortLabel: '曾祖父 / 曾祖母（亦指曾孙）', kind: AtlasPinKind.label, displayName: 'Buyut', badgeLabel: '曾祖辈', isMinor: true),
        // G1：祖辈 / 外祖辈
        AtlasPin(id: 'f_kakek', x: 0.36, y: 0.22, wordId: 'kakek', shortLabel: '祖父 / 外祖父（不区分父系母系）', kind: AtlasPinKind.label, displayName: 'Kakek', badgeLabel: '祖辈'),
        AtlasPin(id: 'f_nenek', x: 0.64, y: 0.22, wordId: 'nenek', shortLabel: '祖母 / 外祖母（不区分父系母系）', kind: AtlasPinKind.label, displayName: 'Nenek', badgeLabel: '祖辈'),
        // G2：父母与叔伯姑姨
        AtlasPin(id: 'f_paman', x: 0.14, y: 0.40, wordId: 'paman', shortLabel: '叔叔 / 伯伯 / 舅舅', kind: AtlasPinKind.label, displayName: 'Paman', badgeLabel: '旁系长辈', isMinor: true),
        AtlasPin(id: 'f_ayah', x: 0.39, y: 0.40, wordId: 'ayah', shortLabel: '父亲（较正式，口语 bapak）', kind: AtlasPinKind.label, displayName: 'Ayah', badgeLabel: '直系父母'),
        AtlasPin(id: 'f_ibu', x: 0.61, y: 0.40, wordId: 'ibu', shortLabel: '母亲（亦作女士尊称）', kind: AtlasPinKind.label, displayName: 'Ibu', badgeLabel: '直系父母'),
        AtlasPin(id: 'f_bibi', x: 0.86, y: 0.40, wordId: 'bibi', shortLabel: '姑姑 / 阿姨 / 姨母', kind: AtlasPinKind.label, displayName: 'Bibi', badgeLabel: '旁系长辈', isMinor: true),
        // G3：同辈（中心绘制非词卡锚点 Saya）
        AtlasPin(id: 'f_sepupu', x: 0.14, y: 0.58, wordId: 'sepupu', shortLabel: '堂/表兄弟姐妹（不区分性别与长幼）', kind: AtlasPinKind.label, displayName: 'Sepupu', badgeLabel: '旁系同辈', isMinor: true),
        AtlasPin(id: 'f_kakak', x: 0.33, y: 0.58, wordId: 'kakak', shortLabel: '哥哥 / 姐姐（不区分性别）', kind: AtlasPinKind.label, displayName: 'Kakak', badgeLabel: '兄弟姐妹'),
        AtlasPin(id: 'f_adik', x: 0.72, y: 0.58, wordId: 'adik', shortLabel: '弟弟 / 妹妹（不区分性别）', kind: AtlasPinKind.label, displayName: 'Adik', badgeLabel: '兄弟姐妹'),
        // G4：子辈（侄甥与子女）
        AtlasPin(id: 'f_keponakan', x: 0.33, y: 0.76, wordId: 'keponakan', shortLabel: '侄子 / 侄女 / 外甥 / 外甥女', kind: AtlasPinKind.label, displayName: 'Keponakan', badgeLabel: '旁系晚辈', isMinor: true),
        AtlasPin(id: 'f_anak', x: 0.53, y: 0.76, wordId: 'anak', shortLabel: '儿子 / 女儿 / 孩子', kind: AtlasPinKind.label, displayName: 'Anak', badgeLabel: '直系子辈'),
        // G5：孙辈
        AtlasPin(id: 'f_cucu', x: 0.53, y: 0.92, wordId: 'cucu', shortLabel: '孙子 / 孙女 / 外孙 / 外孙女', kind: AtlasPinKind.label, displayName: 'Cucu', badgeLabel: '直系孙辈'),
      ],
    ),
    AtlasViewSpec(
      id: 'inlaws',
      label: '姻亲与称呼',
      aspectRatio: 0.94,
      primaryLegendLabel: 'Inti / Ipar',
      minorLegendLabel: 'Sebutan',
      painterBuilder: (ctx) => _InlawTreePainter(
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
        fontFamily: DefaultTextStyle.of(ctx).style.fontFamily,
      ),
      pins: const [
        // 亲家层
        AtlasPin(id: 'i_ortu', x: 0.27, y: 0.14, wordId: 'orang tua', shortLabel: '父母；家长（口语 ortu）', kind: AtlasPinKind.label, displayName: 'Orang Tua', badgeLabel: '长辈'),
        AtlasPin(id: 'i_mertua', x: 0.73, y: 0.14, wordId: 'mertua', shortLabel: '公婆 / 岳父母（配偶的父母）', kind: AtlasPinKind.label, displayName: 'Mertua', badgeLabel: '姻亲'),
        AtlasPin(id: 'i_besan', x: 0.50, y: 0.24, wordId: 'besan', shortLabel: '亲家（双方父母互称）', kind: AtlasPinKind.label, displayName: 'Besan', badgeLabel: '亲家', isMinor: true),
        // 夫妻与配偶手足层
        AtlasPin(id: 'i_suami', x: 0.27, y: 0.40, wordId: 'suami', shortLabel: '丈夫', kind: AtlasPinKind.label, displayName: 'Suami', badgeLabel: '配偶'),
        AtlasPin(id: 'i_istri', x: 0.56, y: 0.40, wordId: 'istri', shortLabel: '妻子', kind: AtlasPinKind.label, displayName: 'Istri', badgeLabel: '配偶'),
        AtlasPin(id: 'i_ipar', x: 0.84, y: 0.40, wordId: 'ipar', shortLabel: '配偶的兄弟姐妹（大伯/小姑/连襟等）', kind: AtlasPinKind.label, displayName: 'Ipar', badgeLabel: '姻亲'),
        // 子女与其配偶层（严格画出 Anak ═ Menantu）
        AtlasPin(id: 'i_anak', x: 0.36, y: 0.62, wordId: 'anak', shortLabel: '儿子 / 女儿 / 孩子', kind: AtlasPinKind.label, displayName: 'Anak', badgeLabel: '直系子辈'),
        AtlasPin(id: 'i_menantu', x: 0.66, y: 0.62, wordId: 'menantu', shortLabel: '儿媳 / 女婿（子女的配偶）', kind: AtlasPinKind.label, displayName: 'Menantu', badgeLabel: '姻亲'),
        // 高频日常称呼速查栏
        AtlasPin(id: 'i_om', x: 0.16, y: 0.855, wordId: 'om', shortLabel: '叔叔（非正式，= paman）', kind: AtlasPinKind.label, displayName: 'Om', badgeLabel: '日常称呼', isMinor: true),
        AtlasPin(id: 'i_tante', x: 0.37, y: 0.855, wordId: 'tante', shortLabel: '阿姨 / 姑姑（非正式，= bibi）', kind: AtlasPinKind.label, displayName: 'Tante', badgeLabel: '日常称呼', isMinor: true),
        AtlasPin(id: 'i_saudara', x: 0.60, y: 0.855, wordId: 'saudara', shortLabel: '兄弟姐妹；亲戚；您（正式）', kind: AtlasPinKind.label, displayName: 'Saudara', badgeLabel: '泛称', isMinor: true),
        AtlasPin(id: 'i_keluarga', x: 0.83, y: 0.855, wordId: 'keluarga', shortLabel: '家庭；家人', kind: AtlasPinKind.label, displayName: 'Keluarga', badgeLabel: '总称', isMinor: true),
      ],
    ),
  ],
);

void _drawDoubleMarriage(Canvas canvas, Offset a, Offset b, Paint p) {
  canvas.drawLine(Offset(a.dx, a.dy - 2), Offset(b.dx, b.dy - 2), p);
  canvas.drawLine(Offset(a.dx, a.dy + 2), Offset(b.dx, b.dy + 2), p);
}

void _drawGenBand(
  Canvas canvas,
  Size size,
  double yNorm,
  String label,
  KColors k,
  bool isLight,
  String? fontFamily,
) {
  final y = yNorm * size.height;
  canvas.drawLine(
    Offset(10, y),
    Offset(size.width - 10, y),
    Paint()
      ..color = k.line.withValues(alpha: isLight ? 0.42 : 0.38)
      ..strokeWidth = 0.6,
  );
  final tp = TextPainter(
    text: TextSpan(
      text: label,
      style: TextStyle(
        fontFamily: fontFamily,
        fontSize: 8.5,
        fontWeight: FontWeight.w600,
        color: k.nFaint2.withValues(alpha: 0.85),
        letterSpacing: 0.3,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, Offset(12, y - tp.height - 2.5));
}

class _BloodTreePainter extends CustomPainter {
  const _BloodTreePainter({
    required this.k,
    required this.isLight,
    required this.fontFamily,
  });

  final KColors k;
  final bool isLight;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()
      ..color = isLight ? const Color(0xFFF4F8F8) : const Color(0xFF131E22);
    canvas.drawRect(Offset.zero & size, bg);

    final w = size.width;
    final h = size.height;
    final linePaint = Paint()
      ..color = k.brand.withValues(alpha: isLight ? 0.56 : 0.70)
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;
    final secPaint = Paint()
      ..color = k.nFaint2.withValues(alpha: isLight ? 0.55 : 0.65)
      ..strokeWidth = 1.05
      ..strokeCap = StrokeCap.round;

    // 淡化世代横线分隔
    _drawGenBand(canvas, size, 0.145, 'G0', k, isLight, fontFamily);
    _drawGenBand(canvas, size, 0.31, 'G1', k, isLight, fontFamily);
    _drawGenBand(canvas, size, 0.49, 'G2', k, isLight, fontFamily);
    _drawGenBand(canvas, size, 0.67, 'G3', k, isLight, fontFamily);
    _drawGenBand(canvas, size, 0.84, 'G4', k, isLight, fontFamily);

    // G0 Buyut → G1 Kakek ═ Nenek
    canvas.drawLine(Offset(w * 0.50, h * 0.08), Offset(w * 0.50, h * 0.22), secPaint);
    _drawDoubleMarriage(canvas, Offset(w * 0.36, h * 0.22), Offset(w * 0.64, h * 0.22), linePaint);

    // G1 → G2: Paman / Ayah / Bibi
    canvas.drawLine(Offset(w * 0.50, h * 0.22), Offset(w * 0.50, h * 0.31), linePaint);
    canvas.drawLine(Offset(w * 0.14, h * 0.31), Offset(w * 0.86, h * 0.31), linePaint);
    canvas.drawLine(Offset(w * 0.14, h * 0.31), Offset(w * 0.14, h * 0.40), secPaint);
    canvas.drawLine(Offset(w * 0.39, h * 0.31), Offset(w * 0.39, h * 0.40), linePaint);
    canvas.drawLine(Offset(w * 0.86, h * 0.31), Offset(w * 0.86, h * 0.40), secPaint);

    // G2: Ayah ═ Ibu
    _drawDoubleMarriage(canvas, Offset(w * 0.39, h * 0.40), Offset(w * 0.61, h * 0.40), linePaint);

    // Paman → Sepupu
    canvas.drawLine(Offset(w * 0.14, h * 0.40), Offset(w * 0.14, h * 0.58), secPaint);

    // Ayah ═ Ibu → Kakak / Saya / Adik
    canvas.drawLine(Offset(w * 0.50, h * 0.40), Offset(w * 0.50, h * 0.49), linePaint);
    canvas.drawLine(Offset(w * 0.33, h * 0.49), Offset(w * 0.72, h * 0.49), linePaint);
    canvas.drawLine(Offset(w * 0.33, h * 0.49), Offset(w * 0.33, h * 0.58), linePaint);
    canvas.drawLine(Offset(w * 0.53, h * 0.49), Offset(w * 0.53, h * 0.58), linePaint);
    canvas.drawLine(Offset(w * 0.72, h * 0.49), Offset(w * 0.72, h * 0.58), linePaint);

    // Kakak → Keponakan（笔直无折角）
    canvas.drawLine(Offset(w * 0.33, h * 0.58), Offset(w * 0.33, h * 0.76), secPaint);

    // Saya → Anak → Cucu（笔直无折角）
    canvas.drawLine(Offset(w * 0.53, h * 0.58), Offset(w * 0.53, h * 0.92), linePaint);

    // 中心参照锚点：Saya（珊瑚红圆徽）
    final selfCenter = Offset(w * 0.53, h * 0.58);
    final selfBg = isLight ? const Color(0xFFE05D4F) : const Color(0xFFEB7B70);
    canvas.drawCircle(selfCenter, 14.5, Paint()..color = selfBg);
    canvas.drawCircle(
      selfCenter,
      14.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = Colors.white,
    );
    final sayaTp = TextPainter(
      text: TextSpan(
        text: 'Saya',
        style: TextStyle(
          fontFamily: fontFamily,
          fontSize: 8.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    sayaTp.paint(
      canvas,
      Offset(selfCenter.dx - sayaTp.width / 2, selfCenter.dy - sayaTp.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _BloodTreePainter oldDelegate) =>
      oldDelegate.isLight != isLight ||
      oldDelegate.k != k ||
      oldDelegate.fontFamily != fontFamily;
}

class _InlawTreePainter extends CustomPainter {
  const _InlawTreePainter({
    required this.k,
    required this.isLight,
    required this.fontFamily,
  });

  final KColors k;
  final bool isLight;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()
      ..color = isLight ? const Color(0xFFF4F8F8) : const Color(0xFF131E22);
    canvas.drawRect(Offset.zero & size, bg);

    final w = size.width;
    final h = size.height;
    final linePaint = Paint()
      ..color = k.brand.withValues(alpha: isLight ? 0.58 : 0.72)
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;
    final secPaint = Paint()
      ..color = k.nFaint2.withValues(alpha: isLight ? 0.55 : 0.65)
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;

    // 双方父母 ↔ Besan
    canvas.drawLine(Offset(w * 0.27, h * 0.14), Offset(w * 0.73, h * 0.14), secPaint);
    canvas.drawLine(Offset(w * 0.50, h * 0.14), Offset(w * 0.50, h * 0.24), secPaint);

    // Orang Tua → Suami; Mertua → Istri & Ipar
    canvas.drawLine(Offset(w * 0.27, h * 0.14), Offset(w * 0.27, h * 0.40), linePaint);
    canvas.drawLine(Offset(w * 0.73, h * 0.14), Offset(w * 0.73, h * 0.28), linePaint);
    canvas.drawLine(Offset(w * 0.56, h * 0.28), Offset(w * 0.84, h * 0.28), linePaint);
    canvas.drawLine(Offset(w * 0.56, h * 0.28), Offset(w * 0.56, h * 0.40), linePaint);
    canvas.drawLine(Offset(w * 0.84, h * 0.28), Offset(w * 0.84, h * 0.40), linePaint);

    // Suami ═ Istri → Anak ═ Menantu（严格区分子女与其配偶）
    _drawDoubleMarriage(canvas, Offset(w * 0.27, h * 0.40), Offset(w * 0.56, h * 0.40), linePaint);
    canvas.drawLine(Offset(w * 0.415, h * 0.40), Offset(w * 0.415, h * 0.52), linePaint);
    canvas.drawLine(Offset(w * 0.36, h * 0.52), Offset(w * 0.415, h * 0.52), linePaint);
    canvas.drawLine(Offset(w * 0.36, h * 0.52), Offset(w * 0.36, h * 0.62), linePaint);
    _drawDoubleMarriage(canvas, Offset(w * 0.36, h * 0.62), Offset(w * 0.66, h * 0.62), linePaint);

    // 底部「日常高频称呼」分栏卡片
    final bandRect = Rect.fromLTWH(12, h * 0.74, w - 24, h * 0.205);
    final bandRRect = RRect.fromRectAndRadius(bandRect, const Radius.circular(12));
    canvas.drawRRect(bandRRect, Paint()..color = k.surface);
    canvas.drawRRect(
      bandRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = k.line.withValues(alpha: 0.75),
    );
    final capTp = TextPainter(
      text: TextSpan(
        text: 'SEBUTAN SEHARI-HARI',
        style: TextStyle(
          fontFamily: fontFamily,
          fontSize: 8.0,
          fontWeight: FontWeight.w700,
          color: k.nFaint2,
          letterSpacing: 0.8,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    capTp.paint(canvas, Offset(bandRect.left + 12, bandRect.top + 8));
  }

  @override
  bool shouldRepaint(covariant _InlawTreePainter oldDelegate) =>
      oldDelegate.isLight != isLight ||
      oldDelegate.k != k ||
      oldDelegate.fontFamily != fontFamily;
}
