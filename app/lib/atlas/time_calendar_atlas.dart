library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import '../widgets/speak_button.dart' show kSpeakGreen;
import 'scene_atlas.dart';

/// 印尼语报时解析结果（EYD V 规范：点号分隔 `07.30`，覆盖主读法 + 多种等价/口语/24小时制读法）。
class IndonesianTimeReading {
  const IndonesianTimeReading({
    required this.hour24,
    required this.minute,
    required this.digital,
    required this.phrase,
    required this.period,
    required this.periodZh,
    required this.ruleKey,
    required this.ruleLabel,
    required this.alternatives,
    required this.explanation,
  });

  final int hour24;
  final int minute;
  final String digital;
  final String phrase;
  final String period;
  final String periodZh;

  /// `'tepat' | 'lewat' | 'seperempat' | 'setengah' | 'kurang'`
  final String ruleKey;
  final String ruleLabel;

  /// 其他常见合法读法（如 `lebih`、`jam` 口语简称、直读、正式 24 小时制）。
  final List<({String tag, String text})> alternatives;
  final String explanation;
}

const List<String> _kNumWords = [
  'nol',
  'satu',
  'dua',
  'tiga',
  'empat',
  'lima',
  'enam',
  'tujuh',
  'delapan',
  'sembilan',
  'sepuluh',
  'sebelas',
];

/// 把 `0..59` 转换为规范印尼语数词（EYD V 分写规则）。
String indonesianNumberWord(int n) {
  final v = n.clamp(0, 59);
  if (v < 12) return _kNumWords[v];
  if (v < 20) return '${_kNumWords[v - 10]} belas';
  final tens = v ~/ 10;
  final rem = v % 10;
  final head = '${_kNumWords[tens]} puluh';
  return rem == 0 ? head : '$head ${_kNumWords[rem]}';
}

/// 根据 24 小时制 `(hour24, minute)` 计算地道印尼语报时表达与语法说明。
IndonesianTimeReading formatIndonesianTime(int hour24, int minute) {
  final h = ((hour24 % 24) + 24) % 24;
  final m = ((minute % 60) + 60) % 60;
  final hh = h.toString().padLeft(2, '0');
  final mm = m.toString().padLeft(2, '0');
  final digital = '$hh.$mm';

  // 时段归属（参考印尼语日常约定）
  final String period;
  final String periodZh;
  if (h == 0 && m == 0) {
    period = 'tengah malam';
    periodZh = '午夜';
  } else if (h < 4) {
    period = 'dini hari';
    periodZh = '凌晨';
  } else if (h < 5) {
    period = 'subuh';
    periodZh = '拂晓';
  } else if (h < 11) {
    period = 'pagi';
    periodZh = '早上';
  } else if (h < 15) {
    period = 'siang';
    periodZh = '中午';
  } else if (h < 18) {
    period = 'sore';
    periodZh = '下午';
  } else {
    period = 'malam';
    periodZh = '晚上';
  }

  final h12 = h % 12 == 0 ? 12 : h % 12;
  final nextH12 = (h + 1) % 12 == 0 ? 12 : (h + 1) % 12;
  final hWord = indonesianNumberWord(h12);
  final nextHWord = indonesianNumberWord(nextH12);
  final h24Word = indonesianNumberWord(h);
  final mWord = indonesianNumberWord(m);
  final mDigitWord = m == 0 ? 'nol nol' : (m < 10 ? 'nol $mWord' : mWord);
  final mColloqWord = m == 0 ? 'pas' : (m < 10 ? 'kosong $mWord' : mWord);

  final alts = <({String tag, String text})>[];
  void add24h() {
    if (h >= 13) {
      alts.add((
        tag: '24时制',
        text: m == 0 ? 'pukul $h24Word tepat' : 'pukul $h24Word $mDigitWord',
      ));
    } else if (h == 0) {
      alts.add((
        tag: '24时制',
        text: m == 0 ? 'pukul nol nol' : 'pukul nol $mDigitWord',
      ));
    }
  }

  if (m == 0) {
    alts.add((tag: '口语', text: 'jam $hWord / jam $hWord pas'));
    if (h == 12) {
      alts.add((tag: '常用', text: 'tengah hari（正午）'));
    } else if (h > 0) {
      alts.add((tag: '直说', text: 'pukul $hWord $period'));
    }
    add24h();
    return IndonesianTimeReading(
      hour24: h,
      minute: m,
      digital: digital,
      phrase: 'pukul $hWord tepat',
      period: period,
      periodZh: periodZh,
      ruleKey: 'tepat',
      ruleLabel: 'Tepat',
      alternatives: alts,
      explanation: h == 0
          ? '零点整（午夜），口语常说 pukul dua belas tengah malam。'
          : '整点：正式用 pukul … tepat，日常常省 tepat 直接说 jam $hWord。',
    );
  }
  if (m == 15) {
    alts.add((tag: 'lebih', text: 'pukul $hWord lebih seperempat'));
    alts.add((tag: '直读', text: 'pukul $hWord lewat lima belas'));
    alts.add((tag: '口语', text: 'jam $hWord lima belas'));
    add24h();
    return IndonesianTimeReading(
      hour24: h,
      minute: m,
      digital: digital,
      phrase: 'pukul $hWord lewat seperempat',
      period: period,
      periodZh: periodZh,
      ruleKey: 'seperempat',
      ruleLabel: 'Seperempat',
      alternatives: alts,
      explanation: '过一刻（15 分）：seperempat = 四分之一；lewat 与 lebih 均表“过”。',
    );
  }
  if (m == 30) {
    alts.add((tag: '直读', text: 'pukul $hWord lewat tiga puluh'));
    alts.add((tag: 'lebih', text: 'pukul $hWord lebih tiga puluh'));
    alts.add((tag: '口语', text: 'jam $hWord tiga puluh'));
    add24h();
    return IndonesianTimeReading(
      hour24: h,
      minute: m,
      digital: digital,
      phrase: 'pukul setengah $nextHWord',
      period: period,
      periodZh: periodZh,
      ruleKey: 'setengah',
      ruleLabel: 'Setengah',
      alternatives: alts,
      explanation: '最易错！半点要说“到下一个整点 $nextHWord 的一半”，怕绕口也可用直读。',
    );
  }
  if (m == 45) {
    alts.add((tag: '直读', text: 'pukul $hWord lewat empat puluh lima'));
    alts.add((tag: 'lebih', text: 'pukul $hWord lebih empat puluh lima'));
    alts.add((tag: '口语', text: 'jam $hWord empat puluh lima'));
    add24h();
    return IndonesianTimeReading(
      hour24: h,
      minute: m,
      digital: digital,
      phrase: 'pukul $nextHWord kurang seperempat',
      period: period,
      periodZh: periodZh,
      ruleKey: 'kurang',
      ruleLabel: 'Kurang',
      alternatives: alts,
      explanation: '差一刻到下一个整点 $nextHWord：用 kurang + seperempat，也可用直读。',
    );
  }
  if (m < 30) {
    alts.add((tag: 'lebih', text: 'pukul $hWord lebih $mWord'));
    alts.add((tag: '口语', text: 'jam $hWord $mColloqWord'));
    add24h();
    return IndonesianTimeReading(
      hour24: h,
      minute: m,
      digital: digital,
      phrase: 'pukul $hWord lewat $mWord',
      period: period,
      periodZh: periodZh,
      ruleKey: 'lewat',
      ruleLabel: 'Lewat',
      alternatives: alts,
      explanation: '01–29 分：当前小时 $hWord + lewat/lebih（过）+ $mWord。',
    );
  }
  final rem = 60 - m;
  final remWord = indonesianNumberWord(rem);
  alts.add((tag: '直读', text: 'pukul $hWord lewat $mWord'));
  alts.add((tag: 'lebih', text: 'pukul $hWord lebih $mWord'));
  alts.add((tag: '口语', text: 'jam $hWord $mWord'));
  add24h();
  return IndonesianTimeReading(
    hour24: h,
    minute: m,
    digital: digital,
    phrase: 'pukul $nextHWord kurang $remWord',
    period: period,
    periodZh: periodZh,
    ruleKey: 'kurang',
    ruleLabel: 'Kurang',
    alternatives: alts,
    explanation: '31–59 分：下一小时 $nextHWord + kurang（差）+ $remWord；也常直接念数字。',
  );
}

/// 时间与日历图解（绑定 `top_时间日历`）。
///
/// 纯矢量绘制（零图片体积、亮暗双模式自适应、全图面纯印尼语标签与图例）：
/// - 视角 1「报时与时段」：**可拖动手动调时**的印尼语报时钟表（实时算 `Tepat / Lewat / Seperempat / Setengah / Kurang` + 自测出题模式 + 一日六时段快捷跳转）；
/// - 视角 2「时间线与频率」：相对日期轴（`-2` 到 `+2`，中心珊瑚红 `Sekarang`）+ 时间单位阶梯 + `0% → 100%` 频率副词梯度条；
/// - 视角 3「星期与月份」：一周 7 天（周末微红区分）+ 12 个月份桌面日历网格。
final SceneAtlas kTimeCalendarAtlas = SceneAtlas(
  id: 'id_time_calendar',
  bookId: 'top_时间日历',
  title: '时间与日历',
  subtitle: '可拖动报时钟 · 时间线与频率 · 星期与月份',
  sourceNote: '纯矢量交互教学组件（按印尼语标准报时法 EYD V 与 KBBI 规范词形绘制）',
  views: [
    AtlasViewSpec(
      id: 'clock',
      label: '报时与时段',
      aspectRatio: 0.78,
      primaryLegendLabel: 'Utama',
      minorLegendLabel: 'Waktu',
      customBuilder: (_) => const InteractiveTimeClock(),
      // 保留静态 pins 供助记卡反向定位（AtlasMnemonicBanner）与零重叠测试校验
      pins: const [
        AtlasPin(id: 'tc_tepat', x: 0.50, y: 0.068, wordId: 'tepat', shortLabel: '整点；准时（pukul 08.00 tepat）', kind: AtlasPinKind.label, displayName: 'Tepat', badgeLabel: '报时'),
        AtlasPin(id: 'tc_kurang', x: 0.145, y: 0.30, wordId: 'kurang', shortLabel: '差……分（用于 31–59 分，如 07.50 = delapan kurang sepuluh）', kind: AtlasPinKind.label, displayName: 'Kurang', badgeLabel: '报时'),
        AtlasPin(id: 'tc_lewat', x: 0.855, y: 0.24, wordId: 'lewat', shortLabel: '过……分（用于 01–29 分，如 07.10 = tujuh lewat sepuluh）', kind: AtlasPinKind.label, displayName: 'Lewat', badgeLabel: '报时'),
        AtlasPin(id: 'tc_seperempat', x: 0.828, y: 0.385, wordId: 'seperempat', shortLabel: '一刻钟；15 分钟（07.15 = tujuh lewat seperempat）', kind: AtlasPinKind.label, displayName: 'Seperempat', badgeLabel: '报时', isMinor: true),
        AtlasPin(id: 'tc_setengah', x: 0.50, y: 0.545, wordId: 'setengah', shortLabel: '半点（易错：07.30 读作 setengah delapan，指“到八点的一半”）', kind: AtlasPinKind.label, displayName: 'Setengah', badgeLabel: '报时难点'),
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

/// 可手动拖动调时的印尼语报时钟表组件（默认 `07.30` = `setengah delapan`）。
class InteractiveTimeClock extends StatefulWidget {
  const InteractiveTimeClock({
    super.key,
    this.initialTotalMinutes = 7 * 60 + 30,
  });

  final int initialTotalMinutes;

  @override
  State<InteractiveTimeClock> createState() => _InteractiveTimeClockState();
}

class _InteractiveTimeClockState extends State<InteractiveTimeClock> {
  static const int _dayMins = 24 * 60;
  late int _totalMinutes;
  bool _quizHidden = false;
  int _lastMinuteInHour = 30;
  final math.Random _rng = math.Random();

  static const List<({String label, String range, int hour, int minute})> _periods = [
    (label: 'Dini Hari', range: '00–04', hour: 2, minute: 30),
    (label: 'Subuh', range: '04–05', hour: 4, minute: 30),
    (label: 'Pagi', range: '05–11', hour: 7, minute: 30),
    (label: 'Siang', range: '11–15', hour: 12, minute: 15),
    (label: 'Sore', range: '15–18', hour: 16, minute: 45),
    (label: 'Malam', range: '18–24', hour: 20, minute: 0),
    (label: 'Tengah Malam', range: '24.00', hour: 0, minute: 0),
  ];

  @override
  void initState() {
    super.initState();
    _totalMinutes = ((widget.initialTotalMinutes % _dayMins) + _dayMins) % _dayMins;
    _lastMinuteInHour = _totalMinutes % 60;
  }

  void _stepMinutes(int delta) {
    setState(() {
      _totalMinutes = ((_totalMinutes + delta) % _dayMins + _dayMins) % _dayMins;
      _lastMinuteInHour = _totalMinutes % 60;
    });
  }

  void _jumpTo(int hour24, int minute) {
    setState(() {
      _totalMinutes = (hour24 % 24) * 60 + (minute % 60);
      _lastMinuteInHour = _totalMinutes % 60;
      _quizHidden = false;
    });
  }

  void _randomQuiz() {
    // 偏向高频教学刻度（整点/15/30/45/5分倍数）
    const picks = [0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55];
    final nextH = _rng.nextInt(24);
    final nextM = picks[_rng.nextInt(picks.length)];
    setState(() {
      _totalMinutes = nextH * 60 + nextM;
      _lastMinuteInHour = nextM;
      _quizHidden = true;
    });
  }

  void _handleDialDrag(Offset localPos, Size dialSize) {
    final center = Offset(dialSize.width / 2, dialSize.height / 2);
    final dx = localPos.dx - center.dx;
    final dy = localPos.dy - center.dy;
    if (dx * dx + dy * dy < 36) return;

    var angle = math.atan2(dx, -dy);
    if (angle < 0) angle += 2 * math.pi;
    final rawMin = (angle / (2 * math.pi) * 60).round() % 60;
    final snappedMin = ((rawMin / 5).round() * 5) % 60;

    // 跨过 12 点线时自动进位 / 退位一小时（连续旋转自然切换 AM/PM 与时段）
    var delta = snappedMin - _lastMinuteInHour;
    if (delta > 30) {
      delta -= 60;
    } else if (delta < -30) {
      delta += 60;
    }
    if (delta == 0) return;

    setState(() {
      _totalMinutes = ((_totalMinutes + delta) % _dayMins + _dayMins) % _dayMins;
      _lastMinuteInHour = snappedMin;
    });
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final coral = isLight ? const Color(0xFFE05D4F) : const Color(0xFFEB7B70);
    final h24 = _totalMinutes ~/ 60;
    final m = _totalMinutes % 60;
    final info = formatIndonesianTime(h24, m);
    final bgColor = isLight ? const Color(0xFFF3F8F9) : const Color(0xFF131E22);
    final fontFamily = DefaultTextStyle.of(context).style.fontFamily;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── 互动表盘卡片 ──
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: k.line.withValues(alpha: 0.75), width: 0.8),
            boxShadow: isLight
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.035),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Container(
                color: bgColor,
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                child: Column(
                  children: [
                    // 顶部数字读数 + 拖动提示
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: k.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: k.line.withValues(alpha: 0.8), width: 0.8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                info.digital,
                                key: const ValueKey('clock.digital'),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: k.nInk,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                info.period,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: kSpeakGreen,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        Icon(Icons.touch_app_outlined, size: 13, color: k.nFaint2),
                        const SizedBox(width: 3),
                        Text(
                          '拖动分针调时',
                          style: TextStyle(fontSize: 10.5, color: k.nFaint2),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // 交互表盘 + 规则高亮微标
                    SizedBox(
                      height: 232,
                      child: LayoutBuilder(
                        builder: (ctx, c) {
                          final dialBoxSize = Size(c.maxWidth, c.maxHeight);
                          return Stack(
                            alignment: Alignment.center,
                            children: [
                              GestureDetector(
                                key: const ValueKey('clock.dial'),
                                behavior: HitTestBehavior.opaque,
                                onTapDown: (d) => _handleDialDrag(d.localPosition, dialBoxSize),
                                onPanStart: (d) => _handleDialDrag(d.localPosition, dialBoxSize),
                                onPanUpdate: (d) => _handleDialDrag(d.localPosition, dialBoxSize),
                                child: SizedBox(
                                  width: c.maxWidth,
                                  height: c.maxHeight,
                                  child: CustomPaint(
                                    painter: _InteractiveDialPainter(
                                      hour24: h24,
                                      minute: m,
                                      k: k,
                                      isLight: isLight,
                                      coral: coral,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 0,
                                child: _ruleChip('Tepat', !_quizHidden && info.ruleKey == 'tepat', kSpeakGreen, k),
                              ),
                              Positioned(
                                right: 0,
                                child: _ruleChip(
                                  !_quizHidden && m == 15 ? 'Seperempat' : 'Lewat',
                                  !_quizHidden && (info.ruleKey == 'lewat' || info.ruleKey == 'seperempat'),
                                  kSpeakGreen,
                                  k,
                                  compact: dialBoxSize.width < 305,
                                ),
                              ),
                              Positioned(
                                bottom: 0,
                                child: _ruleChip('Setengah', !_quizHidden && info.ruleKey == 'setengah', kSpeakGreen, k),
                              ),
                              Positioned(
                                left: 2,
                                child: _ruleChip('Kurang', !_quizHidden && info.ruleKey == 'kurang', coral, k),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    // 快捷步进按钮栏（窄屏整齐排成 3+3，宽屏自然一行 6 个）
                    LayoutBuilder(
                      builder: (ctx, c) {
                        final buttons = [
                          _stepBtn('−1时', () => _stepMinutes(-60), k, key: const ValueKey('clock.m1h')),
                          _stepBtn('−15分', () => _stepMinutes(-15), k, key: const ValueKey('clock.m15')),
                          _stepBtn('−5分', () => _stepMinutes(-5), k, key: const ValueKey('clock.m5')),
                          _stepBtn('+5分', () => _stepMinutes(5), k, key: const ValueKey('clock.p5')),
                          _stepBtn('+15分', () => _stepMinutes(15), k, key: const ValueKey('clock.p15')),
                          _stepBtn('+1时', () => _stepMinutes(60), k, key: const ValueKey('clock.p1h')),
                        ];
                        if (c.maxWidth < 318) {
                          return Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  buttons[0],
                                  const SizedBox(width: 6),
                                  buttons[1],
                                  const SizedBox(width: 6),
                                  buttons[2],
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  buttons[3],
                                  const SizedBox(width: 6),
                                  buttons[4],
                                  const SizedBox(width: 6),
                                  buttons[5],
                                ],
                              ),
                            ],
                          );
                        }
                        return Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 6,
                          runSpacing: 6,
                          children: buttons,
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    // 一日六时段快捷跳转条
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(9, 7, 9, 8),
                      decoration: BoxDecoration(
                        color: k.surface,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: k.line.withValues(alpha: 0.7), width: 0.75),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'WAKTU SEHARI',
                            style: TextStyle(
                              fontSize: 7.8,
                              fontWeight: FontWeight.w700,
                              color: k.nFaint2,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final p in _periods)
                                GestureDetector(
                                  key: ValueKey('clock.period-${p.label}'),
                                  onTap: () => _jumpTo(p.hour, p.minute),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 140),
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: info.period.toLowerCase() == p.label.toLowerCase()
                                          ? kSpeakGreen
                                          : k.nFaint2.withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: info.period.toLowerCase() == p.label.toLowerCase()
                                            ? kSpeakGreen
                                            : k.line.withValues(alpha: 0.7),
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Text(
                                      '${p.label} ${p.range}',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: info.period.toLowerCase() == p.label.toLowerCase()
                                            ? Colors.white
                                            : k.nT1,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // 底栏图例 + 随机自测按钮
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: k.nFaint2.withValues(alpha: 0.05),
                  border: Border(
                    top: BorderSide(color: k.line.withValues(alpha: 0.5), width: 0.6),
                  ),
                ),
                child: Row(
                  children: [
                    _miniDot(kSpeakGreen, 'Lewat (+)'),
                    const SizedBox(width: 10),
                    _miniDot(coral, 'Kurang (−)'),
                    const Spacer(),
                    GestureDetector(
                      key: const ValueKey('clock.quiz'),
                      onTap: _randomQuiz,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.shuffle_rounded, size: 13, color: kSpeakGreen),
                          const SizedBox(width: 3),
                          Text(
                            '随机考考我',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: kSpeakGreen,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // ── 实时印尼语报时读法卡 ──
        Container(
          key: const ValueKey('clock.readoutCard'),
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: (info.ruleKey == 'kurang' ? coral : kSpeakGreen).withValues(alpha: 0.4),
              width: 0.9,
            ),
            boxShadow: isLight
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.035),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (info.ruleKey == 'kurang' ? coral : kSpeakGreen).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _quizHidden ? '自测中' : info.ruleLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _quizHidden
                            ? kSpeakGreen
                            : (info.ruleKey == 'kurang' ? coral : kSpeakGreen),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${info.digital} · ${info.periodZh}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: k.nT2,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  if (_quizHidden)
                    TextButton.icon(
                      key: const ValueKey('clock.reveal'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: kSpeakGreen,
                      ),
                      onPressed: () => setState(() => _quizHidden = false),
                      icon: const Icon(Icons.visibility_outlined, size: 14),
                      label: const Text('看答案', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (_quizHidden)
                GestureDetector(
                  onTap: () => setState(() => _quizHidden = false),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                    decoration: BoxDecoration(
                      color: k.nFaint2.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: k.line.withValues(alpha: 0.7)),
                    ),
                    child: Text(
                      '先试着用印尼语读出 ${info.digital}（${info.periodZh}），点此揭晓答案',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: k.nT2),
                    ),
                  ),
                )
              else ...[
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: info.phrase,
                        style: TextStyle(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w800,
                          color: k.nT1,
                        ),
                      ),
                      TextSpan(
                        text: '  ${info.period}',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: kSpeakGreen,
                        ),
                      ),
                    ],
                  ),
                  key: const ValueKey('clock.phrase'),
                ),
                const SizedBox(height: 5),
                Text(
                  info.explanation,
                  style: TextStyle(fontSize: 12.2, height: 1.42, color: k.nT1),
                ),
                const SizedBox(height: 9),
                Container(
                  key: const ValueKey('clock.alternatives'),
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 7),
                  decoration: BoxDecoration(
                    color: k.nFaint2.withValues(alpha: 0.055),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: k.line.withValues(alpha: 0.65), width: 0.7),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '其他常见读法',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: k.nT2,
                        ),
                      ),
                      const SizedBox(height: 5),
                      for (final alt in info.alternatives)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3.5),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 42,
                                padding: const EdgeInsets.symmetric(vertical: 1),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: k.surface,
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(color: k.line.withValues(alpha: 0.8), width: 0.65),
                                ),
                                child: Text(
                                  alt.tag,
                                  style: TextStyle(
                                    fontSize: 9.2,
                                    fontWeight: FontWeight.w700,
                                    color: k.nT2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  alt.text,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: k.nT1,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 2),
                      Text(
                        '提示：时刻用 pukul、时长用 jam；lewat 与 lebih 通用。',
                        style: TextStyle(fontSize: 10.2, color: k.nFaint2, height: 1.35),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _ruleChip(String text, bool active, Color accent, KColors k, {bool compact = false}) {
    return IgnorePointer(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: EdgeInsets.symmetric(horizontal: compact ? 5.5 : 8, vertical: 3),
        decoration: BoxDecoration(
          color: active ? accent : k.surface.withValues(alpha: 0.90),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: active ? Colors.white : k.line.withValues(alpha: 0.85),
            width: active ? 1.2 : 0.8,
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: compact ? 8.6 : 9.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w600,
            color: active ? Colors.white : k.nT2,
          ),
        ),
      ),
    );
  }

  Widget _stepBtn(String label, VoidCallback onTap, KColors k, {Key? key}) {
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: k.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: k.line.withValues(alpha: 0.85), width: 0.8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: k.nT1,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }

  Widget _miniDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.85), shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 10.5, color: context.k.nT2)),
      ],
    );
  }
}

class _InteractiveDialPainter extends CustomPainter {
  const _InteractiveDialPainter({
    required this.hour24,
    required this.minute,
    required this.k,
    required this.isLight,
    required this.coral,
    required this.fontFamily,
  });

  final int hour24;
  final int minute;
  final KColors k;
  final bool isLight;
  final Color coral;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    // 兼顾 320px 窄屏：保证左右 Seperempat / Kurang 胶囊与拖动圆柄互不压挡
    final r = math.min(size.width < 305 ? size.width * 0.21 : size.width * 0.228, size.height * 0.345);
    final clockRect = Rect.fromCircle(center: center, radius: r);

    // 钟面底盘
    canvas.drawCircle(center, r + 5, Paint()..color = k.surface);
    canvas.drawCircle(
      center,
      r + 5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = k.line.withValues(alpha: isLight ? 0.85 : 0.9),
    );

    // 右半绿晕（lewat 01–29）与左半珊瑚晕（kurang 31–59）
    canvas.drawArc(
      clockRect,
      -math.pi / 2,
      math.pi,
      true,
      Paint()..color = k.brand.withValues(alpha: isLight ? 0.13 : 0.21),
    );
    canvas.drawArc(
      clockRect,
      math.pi / 2,
      math.pi,
      true,
      Paint()..color = coral.withValues(alpha: isLight ? 0.12 : 0.20),
    );

    // 动态扇形高亮：从 12 点到当前分针位置（直觉区分 lewat 弧 vs kurang 剩余弧）
    if (minute > 0 && minute < 30) {
      canvas.drawArc(
        clockRect,
        -math.pi / 2,
        minute / 60 * 2 * math.pi,
        true,
        Paint()..color = k.brand.withValues(alpha: isLight ? 0.24 : 0.34),
      );
    } else if (minute > 30) {
      final remSweep = (60 - minute) / 60 * 2 * math.pi;
      canvas.drawArc(
        clockRect,
        -math.pi / 2 - remSweep,
        remSweep,
        true,
        Paint()..color = coral.withValues(alpha: isLight ? 0.24 : 0.34),
      );
    }

    canvas.drawCircle(center, r * 0.72, Paint()..color = k.surface);

    // 12 小时刻度
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      final isMajor = i % 3 == 0;
      final rIn = r * (isMajor ? 0.79 : 0.86);
      final rOut = r * 0.95;
      canvas.drawLine(
        Offset(center.dx + math.sin(a) * rIn, center.dy - math.cos(a) * rIn),
        Offset(center.dx + math.sin(a) * rOut, center.dy - math.cos(a) * rOut),
        Paint()
          ..color = isMajor ? (i == 6 ? k.brand : k.nFaint2) : k.nFaint2.withValues(alpha: 0.42)
          ..strokeWidth = isMajor ? 1.8 : 0.9
          ..strokeCap = StrokeCap.round,
      );
    }

    // 动态时针
    final hourAngle = ((hour24 % 12) + minute / 60.0) * math.pi / 6;
    canvas.drawLine(
      center,
      Offset(center.dx + math.sin(hourAngle) * r * 0.40, center.dy - math.cos(hourAngle) * r * 0.40),
      Paint()
        ..color = k.nInk
        ..strokeWidth = 2.9
        ..strokeCap = StrokeCap.round,
    );

    // 动态分针 + 可拖动圆柄（画在数字底托之下，避免压住 12/3/6/9）
    final minAngle = (minute / 60.0) * 2 * math.pi;
    final minColor = minute > 30 ? coral : kSpeakGreen;
    final knobPos = Offset(
      center.dx + math.sin(minAngle) * r * 0.86,
      center.dy - math.cos(minAngle) * r * 0.86,
    );
    canvas.drawLine(
      center,
      knobPos,
      Paint()
        ..color = minColor
        ..strokeWidth = 2.1
        ..strokeCap = StrokeCap.round,
    );

    // 12 / 3 / 6 / 9 带表盘同色圆底遮罩，确保指针穿过时字迹依旧锐利无遮挡
    final numeralSpecs = [
      ('12', Offset(center.dx, center.dy - r * 0.59), k.nInk),
      ('3', Offset(center.dx + r * 0.59, center.dy), k.brand),
      ('6', Offset(center.dx, center.dy + r * 0.59), k.brand),
      ('9', Offset(center.dx - r * 0.59, center.dy), coral),
    ];
    for (final (lbl, pos, clr) in numeralSpecs) {
      canvas.drawCircle(pos, 9.2, Paint()..color = k.surface);
      _drawText(canvas, lbl, pos, color: clr, fontFamily: fontFamily, fontSize: 10.5, fontWeight: FontWeight.w700);
    }

    // 可拖动圆柄位于外环圆周上（最上层，清晰可抓取）
    canvas.drawCircle(knobPos, 8.2, Paint()..color = minColor);
    canvas.drawCircle(
      knobPos,
      8.2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = Colors.white,
    );

    // 中心轴心
    canvas.drawCircle(center, 4.0, Paint()..color = k.nInk);
    canvas.drawCircle(center, 1.7, Paint()..color = k.surface);
  }

  @override
  bool shouldRepaint(covariant _InteractiveDialPainter oldDelegate) =>
      oldDelegate.hour24 != hour24 ||
      oldDelegate.minute != minute ||
      oldDelegate.isLight != isLight ||
      oldDelegate.k != k ||
      oldDelegate.fontFamily != fontFamily;
}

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
      (x: 0.12, top: true, pct: '0%', pinX: 0.175),
      (x: 0.26, top: false, pct: '20%', pinX: 0.32),
      (x: 0.50, top: true, pct: '50%', pinX: 0.515),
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

      final headH = tileH * 0.34;
      final headRect = Rect.fromLTWH(rect.left, rect.top, rect.width, headH);
      canvas.save();
      canvas.clipRRect(rr);
      final isAug = i == 7;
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
