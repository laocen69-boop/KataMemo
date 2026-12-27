library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 时间与日历图解（绑定 `top_时间日历`）。
///
/// 纯矢量绘制（零图片体积、亮暗双模式自适应、全图面纯印尼语标签与图例）：
/// - 视角 1「报时与时段」：标准钟表 `Lewat / Kurang / Setengah / Seperempat / Tepat`（高亮 `07.30 = setengah delapan` 难点）+ 一日六时段卡片；
/// - 视角 2「时间线与频率」：相对日期轴（`-2` 到 `+2`，中心珊瑚红 `Sekarang`）+ 时间单位阶梯 + `0% → 100%` 频率副词梯度条；
/// - 视角 3「星期与月份」：一周 7 天（周末微红区分）+ 12 个月份桌面日历网格。
final SceneAtlas kTimeCalendarAtlas = SceneAtlas(
  id: 'id_time_calendar',
  bookId: 'top_时间日历',
  title: '时间与日历',
  subtitle: '报时与时段 · 时间线与频率 · 星期与月份（纯印尼语图面）',
  sourceNote: '纯矢量教学示意图（按印尼语标准报时法与 KBBI 规范词形绘制）',
  views: [
    AtlasViewSpec(
      id: 'clock',
      label: '报时与时段',
      aspectRatio: 0.78,
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Waktu',
      painterBuilder: (ctx) => _ClockAndDayPainter(
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
        fontFamily: DefaultTextStyle.of(ctx).style.fontFamily,
      ),
      pins: const [
        // 上半区：钟表报时核心词（右侧绿色 = lewat 过，左侧珊瑚 = kurang 差，6 点 = setengah 半）
        AtlasPin(id: 'tc_tepat', x: 0.50, y: 0.068, wordId: 'tepat', shortLabel: '整点；准时（pukul 08.00 tepat）', kind: AtlasPinKind.label, displayName: 'Tepat', badgeLabel: '报时'),
        AtlasPin(id: 'tc_kurang', x: 0.145, y: 0.30, wordId: 'kurang', shortLabel: '差……分（用于 31–59 分，如 07.50 = delapan kurang sepuluh）', kind: AtlasPinKind.label, displayName: 'Kurang', badgeLabel: '报时'),
        AtlasPin(id: 'tc_lewat', x: 0.855, y: 0.24, wordId: 'lewat', shortLabel: '过……分（用于 01–29 分，如 07.10 = tujuh lewat sepuluh）', kind: AtlasPinKind.label, displayName: 'Lewat', badgeLabel: '报时'),
        AtlasPin(id: 'tc_seperempat', x: 0.828, y: 0.385, wordId: 'seperempat', shortLabel: '一刻钟；15 分钟（07.15 = tujuh lewat seperempat）', kind: AtlasPinKind.label, displayName: 'Seperempat', badgeLabel: '报时', isMinor: true),
        AtlasPin(id: 'tc_setengah', x: 0.50, y: 0.545, wordId: 'setengah', shortLabel: '半点（⚠️ 易错：07.30 读作 setengah delapan，指“到八点的一半”）', kind: AtlasPinKind.label, displayName: 'Setengah', badgeLabel: '报时难点'),
        // 下半区：一日六时段（WAKTU SEHARI）
        AtlasPin(id: 'td_subuh', x: 0.18, y: 0.775, wordId: 'subuh', shortLabel: '拂晓；黎明（约 04.00–05.00）', kind: AtlasPinKind.label, displayName: 'Subuh', badgeLabel: '时段', isMinor: true),
        AtlasPin(id: 'td_pagi', x: 0.50, y: 0.775, wordId: 'pagi', shortLabel: '早上；上午（约 05.00–10.00）', kind: AtlasPinKind.label, displayName: 'Pagi', badgeLabel: '时段'),
        AtlasPin(id: 'td_siang', x: 0.82, y: 0.775, wordId: 'siang', shortLabel: '中午；白天（约 10.00–15.00）', kind: AtlasPinKind.label, displayName: 'Siang', badgeLabel: '时段'),
        AtlasPin(id: 'td_sore', x: 0.18, y: 0.915, wordId: 'sore', shortLabel: '下午；傍晚（约 15.00–18.00）', kind: AtlasPinKind.label, displayName: 'Sore', badgeLabel: '时段'),
        AtlasPin(id: 'td_malam', x: 0.50, y: 0.915, wordId: 'malam', shortLabel: '晚上；夜晚（约 18.00–24.00）', kind: AtlasPinKind.label, displayName: 'Malam', badgeLabel: '时段'),
        AtlasPin(id: 'td_tengah', x: 0.82, y: 0.915, wordId: 'tengah malam', shortLabel: '午夜；半夜（约 24.00）', kind: AtlasPinKind.label, displayName: 'Tengah Malam', badgeLabel: '时段', isMinor: true),
      ],
    ),
    AtlasViewSpec(
      id: 'timeline',
      label: '时间线与频率',
      aspectRatio: 0.79,
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Skala',
      painterBuilder: (ctx) => _TimelineAndFreqPainter(
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
        fontFamily: DefaultTextStyle.of(ctx).style.fontFamily,
      ),
      pins: const [
        // 相对日期轴（-2 / -1 / 0 Sekarang / +1 / +2）
        AtlasPin(id: 'tl_kmrlusa', x: 0.185, y: 0.135, wordId: 'kemarin lusa', shortLabel: '前天（-2）', kind: AtlasPinKind.label, displayName: 'Kemarin Lusa', badgeLabel: '相对日期', isMinor: true),
        AtlasPin(id: 'tl_kemarin', x: 0.34, y: 0.285, wordId: 'kemarin', shortLabel: '昨天（-1）', kind: AtlasPinKind.label, displayName: 'Kemarin', badgeLabel: '相对日期'),
        AtlasPin(id: 'tl_sekarang', x: 0.50, y: 0.135, wordId: 'sekarang', shortLabel: '现在；此刻（0）', kind: AtlasPinKind.label, displayName: 'Sekarang', badgeLabel: '锚点'),
        AtlasPin(id: 'tl_besok', x: 0.66, y: 0.285, wordId: 'besok', shortLabel: '明天（+1）', kind: AtlasPinKind.label, displayName: 'Besok', badgeLabel: '相对日期'),
        AtlasPin(id: 'tl_lusa', x: 0.835, y: 0.135, wordId: 'lusa', shortLabel: '后天（+2）', kind: AtlasPinKind.label, displayName: 'Lusa', badgeLabel: '相对日期', isMinor: true),
        // 时间单位阶梯（由小到大）
        AtlasPin(id: 'tu_detik', x: 0.16, y: 0.465, wordId: 'detik', shortLabel: '秒（最小常用单位）', kind: AtlasPinKind.label, displayName: 'Detik', badgeLabel: '时间单位', isMinor: true),
        AtlasPin(id: 'tu_menit', x: 0.385, y: 0.465, wordId: 'menit', shortLabel: '分钟（= 60 detik）', kind: AtlasPinKind.label, displayName: 'Menit', badgeLabel: '时间单位'),
        AtlasPin(id: 'tu_jam', x: 0.615, y: 0.465, wordId: 'jam', shortLabel: '小时；钟表（= 60 menit）', kind: AtlasPinKind.label, displayName: 'Jam', badgeLabel: '时间单位'),
        AtlasPin(id: 'tu_hari', x: 0.84, y: 0.465, wordId: 'hari', shortLabel: '天；日（= 24 jam）', kind: AtlasPinKind.label, displayName: 'Hari', badgeLabel: '时间单位'),
        AtlasPin(id: 'tu_pekan', x: 0.17, y: 0.565, wordId: 'pekan', shortLabel: '周；星期（7 hari，正式写法；口语常用 minggu）', kind: AtlasPinKind.label, displayName: 'Pekan', badgeLabel: '时间单位', isMinor: true),
        AtlasPin(id: 'tu_bulan', x: 0.39, y: 0.565, wordId: 'bulan', shortLabel: '月；月份（约 30 hari）', kind: AtlasPinKind.label, displayName: 'Bulan', badgeLabel: '时间单位'),
        AtlasPin(id: 'tu_tahun', x: 0.61, y: 0.565, wordId: 'tahun', shortLabel: '年；年度（= 12 bulan）', kind: AtlasPinKind.label, displayName: 'Tahun', badgeLabel: '时间单位'),
        AtlasPin(id: 'tu_abad', x: 0.83, y: 0.565, wordId: 'abad', shortLabel: '世纪（= 100 tahun）', kind: AtlasPinKind.label, displayName: 'Abad', badgeLabel: '时间单位', isMinor: true),
        // 频率副词刻度条（0% → 100%）
        AtlasPin(id: 'fq_never', x: 0.175, y: 0.745, wordId: 'tidak pernah', shortLabel: '从不；从来没有（0%）', kind: AtlasPinKind.label, displayName: 'Tidak Pernah', badgeLabel: '频率', isMinor: true),
        AtlasPin(id: 'fq_jarang', x: 0.32, y: 0.90, wordId: 'jarang', shortLabel: '很少；偶尔（约 20%）', kind: AtlasPinKind.label, displayName: 'Jarang', badgeLabel: '频率', isMinor: true),
        AtlasPin(id: 'fq_kadang', x: 0.515, y: 0.745, wordId: 'kadang-kadang', shortLabel: '有时；偶尔（约 50%）', kind: AtlasPinKind.label, displayName: 'Kadang-kadang', badgeLabel: '频率'),
        AtlasPin(id: 'fq_sering', x: 0.69, y: 0.90, wordId: 'sering', shortLabel: '经常；常常（约 75%）', kind: AtlasPinKind.label, displayName: 'Sering', badgeLabel: '频率'),
        AtlasPin(id: 'fq_selalu', x: 0.855, y: 0.745, wordId: 'selalu', shortLabel: '总是；始终（100%）', kind: AtlasPinKind.label, displayName: 'Selalu', badgeLabel: '频率'),
      ],
    ),
    AtlasViewSpec(
      id: 'calendar',
      label: '星期与月份',
      aspectRatio: 0.80,
      primaryLegendLabel: 'Bulan / Hari',
      minorLegendLabel: 'Akhir Pekan',
      painterBuilder: (ctx) => _CalendarGridPainter(
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
        fontFamily: DefaultTextStyle.of(ctx).style.fontFamily,
      ),
      pins: const [
        // 星期 7 天
        AtlasPin(id: 'wk_senin', x: 0.165, y: 0.145, wordId: 'senin', shortLabel: '星期一', kind: AtlasPinKind.label, displayName: 'Senin', badgeLabel: '星期'),
        AtlasPin(id: 'wk_selasa', x: 0.388, y: 0.145, wordId: 'selasa', shortLabel: '星期二', kind: AtlasPinKind.label, displayName: 'Selasa', badgeLabel: '星期'),
        AtlasPin(id: 'wk_rabu', x: 0.612, y: 0.145, wordId: 'rabu', shortLabel: '星期三', kind: AtlasPinKind.label, displayName: 'Rabu', badgeLabel: '星期'),
        AtlasPin(id: 'wk_kamis', x: 0.835, y: 0.145, wordId: 'kamis', shortLabel: '星期四', kind: AtlasPinKind.label, displayName: 'Kamis', badgeLabel: '星期'),
        AtlasPin(id: 'wk_jumat', x: 0.22, y: 0.245, wordId: 'jumat', shortLabel: '星期五（印尼主麻日，午间礼拜）', kind: AtlasPinKind.label, displayName: 'Jumat', badgeLabel: '星期'),
        AtlasPin(id: 'wk_sabtu', x: 0.50, y: 0.245, wordId: 'sabtu', shortLabel: '星期六（周末）', kind: AtlasPinKind.label, displayName: 'Sabtu', badgeLabel: '周末', isMinor: true),
        AtlasPin(id: 'wk_minggu', x: 0.78, y: 0.245, wordId: 'minggu', shortLabel: '星期日；周（周末，亦作量词“星期”）', kind: AtlasPinKind.label, displayName: 'Minggu', badgeLabel: '周末', isMinor: true),
        // 12 个月份（3 × 4 桌面月历，精确对齐格心 0.192 / 0.500 / 0.808）
        AtlasPin(id: 'mo_01', x: 0.192, y: 0.455, wordId: 'januari', shortLabel: '一月（31 天）', kind: AtlasPinKind.label, displayName: 'Januari', badgeLabel: '月份'),
        AtlasPin(id: 'mo_02', x: 0.500, y: 0.455, wordId: 'februari', shortLabel: '二月（28 / 29 天）', kind: AtlasPinKind.label, displayName: 'Februari', badgeLabel: '月份'),
        AtlasPin(id: 'mo_03', x: 0.808, y: 0.455, wordId: 'maret', shortLabel: '三月（31 天）', kind: AtlasPinKind.label, displayName: 'Maret', badgeLabel: '月份'),
        AtlasPin(id: 'mo_04', x: 0.192, y: 0.608, wordId: 'april', shortLabel: '四月（30 天）', kind: AtlasPinKind.label, displayName: 'April', badgeLabel: '月份'),
        AtlasPin(id: 'mo_05', x: 0.500, y: 0.608, wordId: 'mei', shortLabel: '五月（31 天）', kind: AtlasPinKind.label, displayName: 'Mei', badgeLabel: '月份'),
        AtlasPin(id: 'mo_06', x: 0.808, y: 0.608, wordId: 'juni', shortLabel: '六月（30 天）', kind: AtlasPinKind.label, displayName: 'Juni', badgeLabel: '月份'),
        AtlasPin(id: 'mo_07', x: 0.192, y: 0.761, wordId: 'juli', shortLabel: '七月（31 天）', kind: AtlasPinKind.label, displayName: 'Juli', badgeLabel: '月份'),
        AtlasPin(id: 'mo_08', x: 0.500, y: 0.761, wordId: 'agustus', shortLabel: '八月（31 天；8月17日印尼独立日）', kind: AtlasPinKind.label, displayName: 'Agustus', badgeLabel: '月份'),
        AtlasPin(id: 'mo_09', x: 0.808, y: 0.761, wordId: 'september', shortLabel: '九月（30 天）', kind: AtlasPinKind.label, displayName: 'September', badgeLabel: '月份'),
        AtlasPin(id: 'mo_10', x: 0.192, y: 0.914, wordId: 'oktober', shortLabel: '十月（31 天）', kind: AtlasPinKind.label, displayName: 'Oktober', badgeLabel: '月份'),
        AtlasPin(id: 'mo_11', x: 0.500, y: 0.914, wordId: 'november', shortLabel: '十一月（30 天）', kind: AtlasPinKind.label, displayName: 'November', badgeLabel: '月份'),
        AtlasPin(id: 'mo_12', x: 0.808, y: 0.914, wordId: 'desember', shortLabel: '十二月（31 天）', kind: AtlasPinKind.label, displayName: 'Desember', badgeLabel: '月份'),
      ],
    ),
  ],
);

void _drawText(
  Canvas canvas,
  String text,
  Offset center, {
  required Color color,
  required String? fontFamily,
  double fontSize = 8.0,
  FontWeight fontWeight = FontWeight.w600,
  double letterSpacing = 0.2,
  TextAlign align = TextAlign.center,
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
    textAlign: align,
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
}

void _drawSectionCard(
  Canvas canvas,
  Rect rect,
  String caption,
  KColors k,
  bool isLight,
  String? fontFamily,
) {
  final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(12));
  canvas.drawRRect(rrect, Paint()..color = k.surface);
  canvas.drawRRect(
    rrect,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = k.line.withValues(alpha: isLight ? 0.72 : 0.85),
  );
  final tp = TextPainter(
    text: TextSpan(
      text: caption,
      style: TextStyle(
        fontFamily: fontFamily,
        fontSize: 7.8,
        fontWeight: FontWeight.w700,
        color: k.nFaint2,
        letterSpacing: 0.8,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, Offset(rect.left + 11, rect.top + 8));
}

class _ClockAndDayPainter extends CustomPainter {
  const _ClockAndDayPainter({
    required this.k,
    required this.isLight,
    required this.fontFamily,
  });

  final KColors k;
  final bool isLight;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    final bgColor = isLight ? const Color(0xFFF3F8F9) : const Color(0xFF131E22);
    canvas.drawRect(Offset.zero & size, Paint()..color = bgColor);

    final w = size.width;
    final h = size.height;

    // ── 上半区：报时钟表 ──
    final center = Offset(w * 0.50, h * 0.305);
    final r = math.min(w * 0.245, h * 0.185);
    final clockRect = Rect.fromCircle(center: center, radius: r);

    // 钟面底盘
    canvas.drawCircle(center, r + 4, Paint()..color = k.surface);
    canvas.drawCircle(
      center,
      r + 4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = k.line.withValues(alpha: isLight ? 0.85 : 0.90),
    );

    // 右半扇区（01–29 分：LEWAT 品牌绿浅晕）
    canvas.drawArc(
      clockRect,
      -math.pi / 2,
      math.pi,
      true,
      Paint()..color = k.brand.withValues(alpha: isLight ? 0.12 : 0.20),
    );
    // 左半扇区（31–59 分：KURANG 珊瑚浅晕）
    final coral = isLight ? const Color(0xFFE05D4F) : const Color(0xFFEB7B70);
    canvas.drawArc(
      clockRect,
      math.pi / 2,
      math.pi,
      true,
      Paint()..color = coral.withValues(alpha: isLight ? 0.11 : 0.18),
    );

    // 内圈白/暗遮罩，做出优雅双色圆环
    canvas.drawCircle(center, r * 0.72, Paint()..color = k.surface);

    // 12 小时刻度
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      final isMajor = i % 3 == 0;
      final rIn = r * (isMajor ? 0.80 : 0.86);
      final rOut = r * 0.95;
      canvas.drawLine(
        Offset(center.dx + math.sin(a) * rIn, center.dy - math.cos(a) * rIn),
        Offset(center.dx + math.sin(a) * rOut, center.dy - math.cos(a) * rOut),
        Paint()
          ..color = isMajor
              ? (i == 6 ? k.brand : k.nFaint2)
              : k.nFaint2.withValues(alpha: 0.45)
          ..strokeWidth = isMajor ? 1.8 : 0.9
          ..strokeCap = StrokeCap.round,
      );
    }

    // 钟面 12 / 3 / 6 / 9
    _drawText(canvas, '12', Offset(center.dx, center.dy - r * 0.62), color: k.nInk, fontFamily: fontFamily, fontSize: 10.5, fontWeight: FontWeight.w700);
    _drawText(canvas, '3', Offset(center.dx + r * 0.62, center.dy), color: k.brand, fontFamily: fontFamily, fontSize: 10.5, fontWeight: FontWeight.w700);
    _drawText(canvas, '6', Offset(center.dx, center.dy + r * 0.62), color: k.brand, fontFamily: fontFamily, fontSize: 10.5, fontWeight: FontWeight.w700);
    _drawText(canvas, '9', Offset(center.dx - r * 0.62, center.dy), color: coral, fontFamily: fontFamily, fontSize: 10.5, fontWeight: FontWeight.w700);

    // 弧内微标 LEWAT / KURANG
    _drawText(canvas, '+ menit', Offset(center.dx + r * 0.36, center.dy - r * 0.25), color: k.brand.withValues(alpha: 0.85), fontFamily: fontFamily, fontSize: 7.0, fontWeight: FontWeight.w700);
    _drawText(canvas, '− menit', Offset(center.dx - r * 0.36, center.dy - r * 0.25), color: coral.withValues(alpha: 0.90), fontFamily: fontFamily, fontSize: 7.0, fontWeight: FontWeight.w700);

    // 示范指针：07:30（setengah delapan）
    // 时针指向 7.5 点（225°）
    const hourAngle = 7.5 * math.pi / 6;
    canvas.drawLine(
      center,
      Offset(center.dx + math.sin(hourAngle) * r * 0.42, center.dy - math.cos(hourAngle) * r * 0.42),
      Paint()
        ..color = k.nInk
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
    // 分针指向 6 点（180°），止于数字 6 上方避免压字
    canvas.drawLine(
      center,
      Offset(center.dx, center.dy + r * 0.47),
      Paint()
        ..color = k.brand
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(center, 3.6, Paint()..color = k.nInk);
    canvas.drawCircle(center, 1.5, Paint()..color = k.surface);

    // 示范条：07.30 = setengah delapan
    final tipRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(w * 0.50, h * 0.618), width: w * 0.58, height: 20),
      const Radius.circular(10),
    );
    canvas.drawRRect(tipRect, Paint()..color = k.brand.withValues(alpha: isLight ? 0.10 : 0.18));
    _drawText(
      canvas,
      '07.30 = setengah delapan',
      Offset(w * 0.50, h * 0.618),
      color: isLight ? k.deep : k.brand,
      fontFamily: fontFamily,
      fontSize: 8.6,
      fontWeight: FontWeight.w700,
    );

    // ── 下半区：一日六时段卡片（WAKTU SEHARI） ──
    final dayBox = Rect.fromLTWH(10, h * 0.665, w - 20, h * 0.305);
    _drawSectionCard(canvas, dayBox, 'WAKTU SEHARI', k, isLight, fontFamily);

    const times = ['04–05', '05–10', '10–15', '15–18', '18–24', '24.00'];
    const colX = [0.18, 0.50, 0.82];
    const rowTopY = [0.73, 0.865];

    for (var i = 0; i < 6; i++) {
      final col = i % 3;
      final row = i ~/ 3;
      final cx = w * colX[col];
      final cy = h * rowTopY[row];
      _drawSkyIcon(canvas, i, Offset(cx - 17, cy), coral);
      _drawText(
        canvas,
        times[i],
        Offset(cx + 9, cy),
        color: k.nFaint2,
        fontFamily: fontFamily,
        fontSize: 8.0,
        fontWeight: FontWeight.w600,
      );
    }
  }

  void _drawSkyIcon(Canvas canvas, int idx, Offset c, Color coral) {
    final amber = isLight ? const Color(0xFFD97706) : const Color(0xFFF59E0B);
    final indigo = isLight ? const Color(0xFF4F46E5) : const Color(0xFF818CF8);
    switch (idx) {
      case 0: // Subuh: 地平线微曦
        canvas.drawLine(Offset(c.dx - 7, c.dy + 2), Offset(c.dx + 7, c.dy + 2), Paint()..color = indigo.withValues(alpha: 0.7)..strokeWidth = 1.2);
        canvas.drawArc(Rect.fromCircle(center: Offset(c.dx, c.dy + 2), radius: 4.5), math.pi, math.pi, true, Paint()..color = coral.withValues(alpha: 0.85));
      case 1: // Pagi: 日出金阳
        canvas.drawCircle(c, 4.5, Paint()..color = amber);
        canvas.drawLine(Offset(c.dx - 7, c.dy + 4.5), Offset(c.dx + 7, c.dy + 4.5), Paint()..color = k.brand.withValues(alpha: 0.6)..strokeWidth = 1.1);
      case 2: // Siang: 烈日光芒
        canvas.drawCircle(c, 4.2, Paint()..color = amber);
        for (var i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          canvas.drawLine(
            Offset(c.dx + math.cos(a) * 5.6, c.dy + math.sin(a) * 5.6),
            Offset(c.dx + math.cos(a) * 7.2, c.dy + math.sin(a) * 7.2),
            Paint()..color = amber..strokeWidth = 1.1..strokeCap = StrokeCap.round,
          );
        }
      case 3: // Sore: 橙红落日
        canvas.drawArc(Rect.fromCircle(center: Offset(c.dx, c.dy + 2.5), radius: 4.8), math.pi, math.pi, true, Paint()..color = const Color(0xFFEA580C));
        canvas.drawLine(Offset(c.dx - 7, c.dy + 2.5), Offset(c.dx + 7, c.dy + 2.5), Paint()..color = k.nFaint2..strokeWidth = 1.1);
      case 4: // Malam: 弯月
        final path = Path()..addOval(Rect.fromCircle(center: c, radius: 4.8));
        final cut = Path()..addOval(Rect.fromCircle(center: Offset(c.dx + 2.6, c.dy - 1.5), radius: 4.2));
        final moon = Path.combine(PathOperation.difference, path, cut);
        canvas.drawPath(moon, Paint()..color = indigo);
      case 5: // Tengah malam: 星月夜
        final path = Path()..addOval(Rect.fromCircle(center: Offset(c.dx - 1.5, c.dy + 0.5), radius: 4.2));
        final cut = Path()..addOval(Rect.fromCircle(center: Offset(c.dx + 1.0, c.dy - 1.0), radius: 3.7));
        canvas.drawPath(Path.combine(PathOperation.difference, path, cut), Paint()..color = indigo);
        canvas.drawCircle(Offset(c.dx + 4.5, c.dy - 3.5), 1.3, Paint()..color = amber);
        canvas.drawCircle(Offset(c.dx + 5.5, c.dy + 1.5), 1.0, Paint()..color = amber.withValues(alpha: 0.8));
    }
  }

  @override
  bool shouldRepaint(covariant _ClockAndDayPainter oldDelegate) =>
      oldDelegate.isLight != isLight ||
      oldDelegate.k != k ||
      oldDelegate.fontFamily != fontFamily;
}

class _TimelineAndFreqPainter extends CustomPainter {
  const _TimelineAndFreqPainter({
    required this.k,
    required this.isLight,
    required this.fontFamily,
  });

  final KColors k;
  final bool isLight;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    final bgColor = isLight ? const Color(0xFFF3F8F9) : const Color(0xFF131E22);
    canvas.drawRect(Offset.zero & size, Paint()..color = bgColor);

    final w = size.width;
    final h = size.height;
    final coral = isLight ? const Color(0xFFE05D4F) : const Color(0xFFEB7B70);

    // ── 卡片 1：相对日期时间轴（GARIS WAKTU） ──
    final card1 = Rect.fromLTWH(10, 8, w - 20, h * 0.34);
    _drawSectionCard(canvas, card1, 'GARIS WAKTU', k, isLight, fontFamily);

    final axisY = h * 0.21;
    final axisPaint = Paint()
      ..color = k.brand.withValues(alpha: isLight ? 0.65 : 0.78)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.10, axisY), Offset(w * 0.90, axisY), axisPaint);
    // 右箭头
    canvas.drawLine(Offset(w * 0.90, axisY), Offset(w * 0.875, axisY - 4.5), axisPaint);
    canvas.drawLine(Offset(w * 0.90, axisY), Offset(w * 0.875, axisY + 4.5), axisPaint);

    const stops = [
      (x: 0.185, top: true, tag: '-2'),
      (x: 0.34, top: false, tag: '-1'),
      (x: 0.50, top: true, tag: '0'),
      (x: 0.66, top: false, tag: '+1'),
      (x: 0.835, top: true, tag: '+2'),
    ];
    for (final s in stops) {
      final p = Offset(w * s.x, axisY);
      final isNow = s.tag == '0';
      final targetY = s.top ? h * 0.165 : h * 0.255;
      canvas.drawLine(
        p,
        Offset(p.dx, targetY),
        Paint()
          ..color = (isNow ? coral : k.nFaint2).withValues(alpha: 0.55)
          ..strokeWidth = 1.0,
      );
      canvas.drawCircle(p, isNow ? 5.2 : 3.5, Paint()..color = isNow ? coral : k.brand);
      if (isNow) {
        canvas.drawCircle(
          p,
          5.2,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = Colors.white,
        );
      }
      _drawText(
        canvas,
        s.tag,
        Offset(p.dx, s.top ? axisY + 11 : axisY - 11),
        color: isNow ? coral : k.nFaint2,
        fontFamily: fontFamily,
        fontSize: 8.2,
        fontWeight: FontWeight.w700,
      );
    }

    // ── 卡片 2：时间单位阶梯（SATUAN WAKTU） ──
    final card2 = Rect.fromLTWH(10, h * 0.375, w - 20, h * 0.255);
    _drawSectionCard(canvas, card2, 'SATUAN WAKTU', k, isLight, fontFamily);

    // 淡色递增箭头条，严格对齐每颗单位胶囊中心
    const row1X = [0.16, 0.385, 0.615, 0.84];
    const row2X = [0.17, 0.39, 0.61, 0.83];
    for (var i = 0; i < 4; i++) {
      final barH = 3.6 + i * 1.4;
      final barRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * row1X[i], h * 0.506 - (barH - 3.6) / 2), width: w * 0.165, height: barH),
        const Radius.circular(2),
      );
      canvas.drawRRect(barRect, Paint()..color = k.brand.withValues(alpha: 0.20 + i * 0.14));
    }
    for (var i = 0; i < 4; i++) {
      final barH = 4.0 + i * 1.6;
      final barRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * row2X[i], h * 0.608 - (barH - 4.0) / 2), width: w * 0.165, height: barH),
        const Radius.circular(2),
      );
      canvas.drawRRect(barRect, Paint()..color = k.brand.withValues(alpha: 0.34 + i * 0.16));
    }

    // ── 卡片 3：频率副词梯度条（FREKUENSI 0% → 100%） ──
    final card3 = Rect.fromLTWH(10, h * 0.655, w - 20, h * 0.315);
    _drawSectionCard(canvas, card3, 'FREKUENSI (0% → 100%)', k, isLight, fontFamily);

    final barRect = Rect.fromLTWH(w * 0.10, h * 0.815, w * 0.80, 12);
    final barRRect = RRect.fromRectAndRadius(barRect, const Radius.circular(6));
    final shader = LinearGradient(
      colors: [
        isLight ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
        isLight ? const Color(0xFF93C5FD) : const Color(0xFF3B82F6),
        k.brand,
      ],
    ).createShader(barRect);
    canvas.drawRRect(barRRect, Paint()..shader = shader);

    const freqTicks = [
      (x: 0.14, top: true, pct: '0%', pinX: 0.175),
      (x: 0.30, top: false, pct: '20%', pinX: 0.32),
      (x: 0.515, top: true, pct: '50%', pinX: 0.515),
      (x: 0.70, top: false, pct: '75%', pinX: 0.69),
      (x: 0.88, top: true, pct: '100%', pinX: 0.855),
    ];
    for (final t in freqTicks) {
      final bx = w * t.x;
      final by = t.top ? barRect.top : barRect.bottom;
      final ty = t.top ? h * 0.775 : h * 0.868;
      canvas.drawLine(
        Offset(bx, by),
        Offset(w * t.pinX, ty),
        Paint()
          ..color = k.nFaint2.withValues(alpha: 0.5)
          ..strokeWidth = 1.0,
      );
      canvas.drawCircle(Offset(bx, barRect.center.dy), 3.6, Paint()..color = Colors.white);
      canvas.drawCircle(
        Offset(bx, barRect.center.dy),
        3.6,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = k.nInk.withValues(alpha: 0.45),
      );
      _drawText(
        canvas,
        t.pct,
        Offset(bx, t.top ? barRect.bottom + 9 : barRect.top - 9),
        color: k.nFaint2,
        fontFamily: fontFamily,
        fontSize: 7.4,
        fontWeight: FontWeight.w700,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TimelineAndFreqPainter oldDelegate) =>
      oldDelegate.isLight != isLight ||
      oldDelegate.k != k ||
      oldDelegate.fontFamily != fontFamily;
}

class _CalendarGridPainter extends CustomPainter {
  const _CalendarGridPainter({
    required this.k,
    required this.isLight,
    required this.fontFamily,
  });

  final KColors k;
  final bool isLight;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    final bgColor = isLight ? const Color(0xFFF3F8F9) : const Color(0xFF131E22);
    canvas.drawRect(Offset.zero & size, Paint()..color = bgColor);

    final w = size.width;
    final h = size.height;
    final coral = isLight ? const Color(0xFFE05D4F) : const Color(0xFFEB7B70);

    // ── 上卡片：一周 7 天（NAMA HARI） ──
    final weekCard = Rect.fromLTWH(10, 8, w - 20, h * 0.29);
    _drawSectionCard(canvas, weekCard, 'NAMA HARI (7 HARI)', k, isLight, fontFamily);

    // 周末微红底托提示（Sabtu / Minggu）
    final wkndRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.37, h * 0.205, w * 0.54, h * 0.08),
      const Radius.circular(10),
    );
    canvas.drawRRect(wkndRect, Paint()..color = coral.withValues(alpha: isLight ? 0.09 : 0.14));

    // ── 下卡片：12 个月份桌面月历网格（NAMA BULAN） ──
    final moCard = Rect.fromLTWH(10, h * 0.33, w - 20, h * 0.65);
    _drawSectionCard(canvas, moCard, 'NAMA BULAN (12 BULAN)', k, isLight, fontFamily);

    const padX = 18.0;
    const gapX = 8.0;
    const gapY = 8.0;
    const cols = 3;
    const rows = 4;
    final gridTop = h * 0.388;
    final gridBottom = h * 0.962;
    final tileW = (w - padX * 2 - gapX * (cols - 1)) / cols;
    final tileH = (gridBottom - gridTop - gapY * (rows - 1)) / rows;

    const daysInMonth = ['31', '28/29', '31', '30', '31', '30', '31', '31', '30', '31', '30', '31'];

    for (var i = 0; i < 12; i++) {
      final col = i % cols;
      final row = i ~/ cols;
      final rect = Rect.fromLTWH(
        padX + col * (tileW + gapX),
        gridTop + row * (tileH + gapY),
        tileW,
        tileH,
      );
      final rr = RRect.fromRectAndRadius(rect, const Radius.circular(9));
      canvas.drawRRect(rr, Paint()..color = isLight ? const Color(0xFFF8FAFB) : const Color(0xFF1A282D));
      canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.75
          ..color = k.line.withValues(alpha: isLight ? 0.70 : 0.80),
      );

      // 月份顶部撕页色条（编号 01–12 + 天数）
      final headH = tileH * 0.34;
      final headRect = Rect.fromLTWH(rect.left, rect.top, rect.width, headH);
      canvas.save();
      canvas.clipRRect(rr);
      final isAug = i == 7; // 8月17日印尼独立日，轻微珊瑚强调
      canvas.drawRect(
        headRect,
        Paint()..color = (isAug ? coral : k.brand).withValues(alpha: isLight ? 0.14 : 0.24),
      );
      canvas.restore();

      final numStr = (i + 1).toString().padLeft(2, '0');
      _drawText(
        canvas,
        numStr,
        Offset(rect.left + 15, headRect.center.dy),
        color: isAug ? coral : (isLight ? k.deep : k.brand),
        fontFamily: fontFamily,
        fontSize: 9.0,
        fontWeight: FontWeight.w800,
      );
      _drawText(
        canvas,
        '${daysInMonth[i]} hr',
        Offset(rect.right - 22, headRect.center.dy),
        color: k.nFaint2,
        fontFamily: fontFamily,
        fontSize: 6.8,
        fontWeight: FontWeight.w600,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CalendarGridPainter oldDelegate) =>
      oldDelegate.isLight != isLight ||
      oldDelegate.k != k ||
      oldDelegate.fontFamily != fontFamily;
}
