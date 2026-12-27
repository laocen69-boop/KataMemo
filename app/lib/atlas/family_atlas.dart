library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 亲属称谓家谱树图解（绑定 `topc_亲属称谓`）。
///
/// 纯矢量正交家谱树（零图片体积、亮暗双模式自适应、全图面纯印尼语标签与图例）：
/// - 视角 1「血亲家谱」：严格对称呈现父系（`Pihak Ayah`）与母系（`Pihak Ibu`）两侧长辈与堂表亲，
///   一眼看懂**印尼语不区分父系/母系**（两侧同用 `Kakek/Nenek`、`Paman/Bibi`、`Sepupu`）；
/// - 视角 2「姻亲与称呼」：严格区分亲家（`Besan`）、岳父母/公婆（`Mertua`）、配偶手足（`Ipar`）、
///   子女配偶（`Anak ═ Menantu`）+ 高频日常称谓。
final SceneAtlas kFamilyAtlas = SceneAtlas(
  id: 'id_family_tree',
  bookId: 'topc_亲属称谓',
  title: '亲属称谓家谱',
  subtitle: '父系/母系血亲 · 姻亲与称呼（纯印尼语图面）',
  sourceNote: '纯矢量关系示意图（按印尼语亲属称谓体系与 KBBI 规范释义绘制）',
  views: [
    AtlasViewSpec(
      id: 'blood',
      label: '血亲家谱',
      aspectRatio: 0.84,
      primaryLegendLabel: 'Inti',
      minorLegendLabel: 'Kerabat',
      painterBuilder: (ctx) => _BloodTreePainter(
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
        fontFamily: DefaultTextStyle.of(ctx).style.fontFamily,
      ),
      pins: const [
        // G0：父系与母系各自独立的曾祖辈（不共用连线，避免误读为近亲）
        AtlasPin(id: 'f_buyut_p', x: 0.24, y: 0.075, wordId: 'buyut', shortLabel: '父系曾祖父 / 曾祖母（亦指曾孙，不区分父系母系）', kind: AtlasPinKind.label, displayName: 'Buyut', badgeLabel: '曾祖辈', isMinor: true),
        AtlasPin(id: 'f_buyut_m', x: 0.76, y: 0.075, wordId: 'buyut', shortLabel: '母系外曾祖父 / 外曾祖母（与父系同词 buyut）', kind: AtlasPinKind.label, displayName: 'Buyut', badgeLabel: '外曾祖辈', isMinor: true),
        // G1：父系祖辈（左）与母系外祖辈（右）——对称绘制，直观展示词形完全相同
        AtlasPin(id: 'f_kakek_p', x: 0.13, y: 0.23, wordId: 'kakek', shortLabel: '祖父（父系，与外祖父同词）', kind: AtlasPinKind.label, displayName: 'Kakek', badgeLabel: '祖辈'),
        AtlasPin(id: 'f_nenek_p', x: 0.35, y: 0.23, wordId: 'nenek', shortLabel: '祖母（父系，与外祖母同词）', kind: AtlasPinKind.label, displayName: 'Nenek', badgeLabel: '祖辈'),
        AtlasPin(id: 'f_kakek_m', x: 0.65, y: 0.23, wordId: 'kakek', shortLabel: '外祖父（母系，与祖父同词）', kind: AtlasPinKind.label, displayName: 'Kakek', badgeLabel: '外祖辈'),
        AtlasPin(id: 'f_nenek_m', x: 0.87, y: 0.23, wordId: 'nenek', shortLabel: '外祖母（母系，与祖母同词）', kind: AtlasPinKind.label, displayName: 'Nenek', badgeLabel: '外祖辈'),
        // G2：父系（Paman + Bibi / Ayah）═ 母系（Ibu / Paman + Bibi）
        // 两侧均上下叠排 Paman 与 Bibi，可分别点击且避免误解为单侧只有叔或姨
        AtlasPin(id: 'f_paman_p', x: 0.13, y: 0.378, wordId: 'paman', shortLabel: '伯父 / 叔叔（母系舅舅亦同词 paman）', kind: AtlasPinKind.label, displayName: 'Paman', badgeLabel: '旁系长辈', isMinor: true),
        AtlasPin(id: 'f_bibi_p', x: 0.13, y: 0.452, wordId: 'bibi', shortLabel: '姑姑 / 伯母 / 婶婶（母系姨妈亦同词 bibi）', kind: AtlasPinKind.label, displayName: 'Bibi', badgeLabel: '旁系长辈', isMinor: true),
        AtlasPin(id: 'f_ayah', x: 0.36, y: 0.415, wordId: 'ayah', shortLabel: '父亲（较正式，口语 bapak）', kind: AtlasPinKind.label, displayName: 'Ayah', badgeLabel: '直系父母'),
        AtlasPin(id: 'f_ibu', x: 0.64, y: 0.415, wordId: 'ibu', shortLabel: '母亲（亦作女士尊称）', kind: AtlasPinKind.label, displayName: 'Ibu', badgeLabel: '直系父母'),
        AtlasPin(id: 'f_paman_m', x: 0.87, y: 0.378, wordId: 'paman', shortLabel: '舅舅（父系伯父/叔叔亦同词 paman）', kind: AtlasPinKind.label, displayName: 'Paman', badgeLabel: '旁系长辈', isMinor: true),
        AtlasPin(id: 'f_bibi_m', x: 0.87, y: 0.452, wordId: 'bibi', shortLabel: '姨妈 / 舅妈（父系姑姑/伯母亦同词 bibi）', kind: AtlasPinKind.label, displayName: 'Bibi', badgeLabel: '旁系长辈', isMinor: true),
        // G3：堂表亲 + 兄弟姐妹（中心珊瑚红圆徽为 Saya）
        AtlasPin(id: 'f_sepupu_p', x: 0.13, y: 0.595, wordId: 'sepupu', shortLabel: '堂兄弟姐妹（父系，与表亲同词）', kind: AtlasPinKind.label, displayName: 'Sepupu', badgeLabel: '旁系同辈', isMinor: true),
        AtlasPin(id: 'f_kakak', x: 0.32, y: 0.595, wordId: 'kakak', shortLabel: '哥哥 / 姐姐（不区分性别）', kind: AtlasPinKind.label, displayName: 'Kakak', badgeLabel: '兄弟姐妹'),
        AtlasPin(id: 'f_adik', x: 0.68, y: 0.595, wordId: 'adik', shortLabel: '弟弟 / 妹妹（不区分性别）', kind: AtlasPinKind.label, displayName: 'Adik', badgeLabel: '兄弟姐妹'),
        AtlasPin(id: 'f_sepupu_m', x: 0.87, y: 0.595, wordId: 'sepupu', shortLabel: '表兄弟姐妹（母系，与堂亲同词）', kind: AtlasPinKind.label, displayName: 'Sepupu', badgeLabel: '旁系同辈', isMinor: true),
        // G4：子辈（侄甥与子女）
        AtlasPin(id: 'f_keponakan', x: 0.32, y: 0.77, wordId: 'keponakan', shortLabel: '侄子 / 侄女 / 外甥 / 外甥女', kind: AtlasPinKind.label, displayName: 'Keponakan', badgeLabel: '旁系晚辈', isMinor: true),
        AtlasPin(id: 'f_anak', x: 0.50, y: 0.77, wordId: 'anak', shortLabel: '儿子 / 女儿 / 孩子', kind: AtlasPinKind.label, displayName: 'Anak', badgeLabel: '直系子辈'),
        // G5：孙辈
        AtlasPin(id: 'f_cucu', x: 0.50, y: 0.925, wordId: 'cucu', shortLabel: '孙子 / 孙女 / 外孙 / 外孙女', kind: AtlasPinKind.label, displayName: 'Cucu', badgeLabel: '直系孙辈'),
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

void _drawTinyText(
  Canvas canvas,
  String text,
  Offset center, {
  required Color color,
  required String? fontFamily,
  double fontSize = 8.0,
  FontWeight fontWeight = FontWeight.w600,
  double letterSpacing = 0.3,
  Color? haloColor,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: fontFamily,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        letterSpacing: letterSpacing,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  if (haloColor != null) {
    canvas.drawRect(
      Rect.fromCenter(center: center, width: tp.width + 6, height: tp.height + 2),
      Paint()..color = haloColor,
    );
  }
  tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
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
    Offset(8, y),
    Offset(size.width - 8, y),
    Paint()
      ..color = k.line.withValues(alpha: isLight ? 0.38 : 0.35)
      ..strokeWidth = 0.6,
  );
  final tp = TextPainter(
    text: TextSpan(
      text: label,
      style: TextStyle(
        fontFamily: fontFamily,
        fontSize: 7.5,
        fontWeight: FontWeight.w600,
        color: k.nFaint2.withValues(alpha: 0.72),
        letterSpacing: 0.2,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, Offset(10, y - tp.height - 2));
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
    final bgColor = isLight ? const Color(0xFFF4F8F8) : const Color(0xFF131E22);
    final bg = Paint()..color = bgColor;
    canvas.drawRect(Offset.zero & size, bg);

    final w = size.width;
    final h = size.height;
    final linePaint = Paint()
      ..color = k.brand.withValues(alpha: isLight ? 0.56 : 0.70)
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;
    final secPaint = Paint()
      ..color = k.nFaint2.withValues(alpha: isLight ? 0.52 : 0.62)
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;

    // 淡化世代横线分隔
    _drawGenBand(canvas, size, 0.125, 'G0', k, isLight, fontFamily);
    _drawGenBand(canvas, size, 0.31, 'G1', k, isLight, fontFamily);
    _drawGenBand(canvas, size, 0.515, 'G2', k, isLight, fontFamily);
    _drawGenBand(canvas, size, 0.685, 'G3', k, isLight, fontFamily);
    _drawGenBand(canvas, size, 0.85, 'G4', k, isLight, fontFamily);

    // G0 左右独立 Buyut → 各自 G1 祖辈/外祖辈（互不相连，避免误读为近亲）
    canvas.drawLine(Offset(w * 0.24, h * 0.075), Offset(w * 0.24, h * 0.23), secPaint);
    canvas.drawLine(Offset(w * 0.76, h * 0.075), Offset(w * 0.76, h * 0.23), secPaint);

    // 两侧微标：Pihak Ayah（父系） / Pihak Ibu（母系）
    _drawTinyText(
      canvas,
      'PIHAK AYAH',
      Offset(w * 0.24, h * 0.155),
      color: k.nFaint2.withValues(alpha: 0.92),
      fontFamily: fontFamily,
      fontSize: 7.4,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.7,
      haloColor: bgColor,
    );
    _drawTinyText(
      canvas,
      'PIHAK IBU',
      Offset(w * 0.76, h * 0.155),
      color: k.nFaint2.withValues(alpha: 0.92),
      fontFamily: fontFamily,
      fontSize: 7.4,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.7,
      haloColor: bgColor,
    );

    // G1 父系：Kakek ═ Nenek → (Paman + Bibi) & Ayah
    _drawDoubleMarriage(canvas, Offset(w * 0.13, h * 0.23), Offset(w * 0.35, h * 0.23), linePaint);
    canvas.drawLine(Offset(w * 0.24, h * 0.23), Offset(w * 0.24, h * 0.31), linePaint);
    canvas.drawLine(Offset(w * 0.13, h * 0.31), Offset(w * 0.36, h * 0.31), linePaint);
    canvas.drawLine(Offset(w * 0.13, h * 0.31), Offset(w * 0.13, h * 0.34), secPaint);
    canvas.drawLine(Offset(w * 0.36, h * 0.31), Offset(w * 0.36, h * 0.415), linePaint);

    // G1 母系：Kakek ═ Nenek → Ibu & (Paman + Bibi)
    _drawDoubleMarriage(canvas, Offset(w * 0.65, h * 0.23), Offset(w * 0.87, h * 0.23), linePaint);
    canvas.drawLine(Offset(w * 0.76, h * 0.23), Offset(w * 0.76, h * 0.31), linePaint);
    canvas.drawLine(Offset(w * 0.64, h * 0.31), Offset(w * 0.87, h * 0.31), linePaint);
    canvas.drawLine(Offset(w * 0.64, h * 0.31), Offset(w * 0.64, h * 0.415), linePaint);
    canvas.drawLine(Offset(w * 0.87, h * 0.31), Offset(w * 0.87, h * 0.34), secPaint);

    // 两侧 Paman / Bibi 浅底分组框（表达同一旁系位置兼指叔伯舅与姑伯母姨）
    void drawUncleAuntGroup(double cxNorm) {
      final rect = Rect.fromCenter(
        center: Offset(w * cxNorm, h * 0.415),
        width: w * 0.215,
        height: h * 0.148,
      );
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(10));
      canvas.drawRRect(
        rrect,
        Paint()..color = k.surface.withValues(alpha: isLight ? 0.58 : 0.42),
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.75
          ..color = k.nFaint2.withValues(alpha: isLight ? 0.36 : 0.45),
      );
      // 中间轻量 "/" 分隔提示，视觉上读作 Paman / Bibi
      _drawTinyText(
        canvas,
        '/',
        Offset(w * cxNorm, h * 0.415),
        color: k.nFaint2.withValues(alpha: 0.75),
        fontFamily: fontFamily,
        fontSize: 8.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.0,
      );
    }

    drawUncleAuntGroup(0.13);
    drawUncleAuntGroup(0.87);

    // G2 父母联姻：Ayah ═ Ibu
    _drawDoubleMarriage(canvas, Offset(w * 0.36, h * 0.415), Offset(w * 0.64, h * 0.415), linePaint);

    // 两侧 (Paman / Bibi) 组框底 → 堂/表亲（Sepupu）
    canvas.drawLine(Offset(w * 0.13, h * 0.489), Offset(w * 0.13, h * 0.595), secPaint);
    canvas.drawLine(Offset(w * 0.87, h * 0.489), Offset(w * 0.87, h * 0.595), secPaint);

    // Ayah ═ Ibu → Kakak / Saya / Adik
    canvas.drawLine(Offset(w * 0.50, h * 0.415), Offset(w * 0.50, h * 0.515), linePaint);
    canvas.drawLine(Offset(w * 0.32, h * 0.515), Offset(w * 0.68, h * 0.515), linePaint);
    canvas.drawLine(Offset(w * 0.32, h * 0.515), Offset(w * 0.32, h * 0.595), linePaint);
    canvas.drawLine(Offset(w * 0.50, h * 0.515), Offset(w * 0.50, h * 0.595), linePaint);
    canvas.drawLine(Offset(w * 0.68, h * 0.515), Offset(w * 0.68, h * 0.595), linePaint);

    // Kakak → Keponakan
    canvas.drawLine(Offset(w * 0.32, h * 0.595), Offset(w * 0.32, h * 0.77), secPaint);

    // Saya → Anak → Cucu
    canvas.drawLine(Offset(w * 0.50, h * 0.595), Offset(w * 0.50, h * 0.925), linePaint);

    // 中心参照锚点：Saya（加大珊瑚红圆徽，文字四周留足呼吸）
    final selfCenter = Offset(w * 0.50, h * 0.595);
    final selfBg = isLight ? const Color(0xFFE05D4F) : const Color(0xFFEB7B70);
    canvas.drawCircle(selfCenter, 17.5, Paint()..color = selfBg);
    canvas.drawCircle(
      selfCenter,
      17.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = Colors.white,
    );
    _drawTinyText(
      canvas,
      'Saya',
      selfCenter,
      color: Colors.white,
      fontFamily: fontFamily,
      fontSize: 9.0,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.2,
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
    final bgColor = isLight ? const Color(0xFFF4F8F8) : const Color(0xFF131E22);
    final bg = Paint()..color = bgColor;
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
