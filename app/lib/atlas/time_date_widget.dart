library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import '../widgets/speak_button.dart' show kSpeakGreen;

/// 印尼语日期解析结果（EYD V 规范：顺序为 `星期, 日 月 年`，`hari/bulan/tahun` 小写，专名大写）。
class IndonesianDateReading {
  const IndonesianDateReading({
    required this.year,
    required this.month,
    required this.day,
    required this.weekdayName,
    required this.monthName,
    required this.isLeapYear,
    required this.daysInMonth,
    required this.writtenFormal,
    required this.writtenShort,
    required this.numericDmy,
    required this.spokenFull,
    required this.spokenCompact,
    required this.specialNote,
  });

  final int year;
  final int month;
  final int day;
  final String weekdayName;
  final String monthName;
  final bool isLeapYear;
  final int daysInMonth;

  /// `Senin, 17 Agustus 2026`
  final String writtenFormal;

  /// `17 Agustus 2026`
  final String writtenShort;

  /// `17/08/2026`（印尼常见 DD/MM/YYYY 简写）
  final String numericDmy;

  /// `hari Senin, tanggal tujuh belas bulan Agustus tahun dua ribu dua puluh enam`
  final String spokenFull;

  /// `Senin, tujuh belas Agustus dua ribu dua puluh enam`
  final String spokenCompact;

  /// 特殊日期彩蛋提示（如独立日、闰日等）
  final String? specialNote;
}

const List<String> _kDateNumWords = [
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

const List<String> kIndonesianWeekdays = [
  'Senin',
  'Selasa',
  'Rabu',
  'Kamis',
  'Jumat',
  'Sabtu',
  'Minggu',
];

const List<String> kIndonesianMonths = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

/// 判断公历年份是否为闰年。
bool isGregorianLeapYear(int year) =>
    (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0);

/// 返回指定年月的实际天数（自动处理 2 月闰年 28/29 天）。
int daysInGregorianMonth(int year, int month) {
  switch (month) {
    case 2:
      return isGregorianLeapYear(year) ? 29 : 28;
    case 4:
    case 6:
    case 9:
    case 11:
      return 30;
    default:
      return 31;
  }
}

/// 将 `0..999` 转换为规范印尼语基数词（EYD V 分写，`seratus` 非 `satu ratus`）。
String _under1000(int n) {
  final v = n.clamp(0, 999);
  if (v < 12) return _kDateNumWords[v];
  if (v < 20) return '${_kDateNumWords[v - 10]} belas';
  if (v < 100) {
    final tens = v ~/ 10;
    final rem = v % 10;
    final head = '${_kDateNumWords[tens]} puluh';
    return rem == 0 ? head : '$head ${_kDateNumWords[rem]}';
  }
  final hundreds = v ~/ 100;
  final rem = v % 100;
  final head = hundreds == 1 ? 'seratus' : '${_kDateNumWords[hundreds]} ratus';
  return rem == 0 ? head : '$head ${_under1000(rem)}';
}

/// 将公历年份（`1..9999`）转换为规范印尼语读法（`seribu` 非 `satu ribu`）。
String indonesianYearWord(int year) {
  final y = year.clamp(1, 9999);
  if (y < 1000) return _under1000(y);
  final thousands = y ~/ 1000;
  final rem = y % 1000;
  final head = thousands == 1 ? 'seribu' : '${_under1000(thousands)} ribu';
  return rem == 0 ? head : '$head ${_under1000(rem)}';
}

/// 根据 `(year, month, day)` 计算真实星期及规范印尼语日期读写法。
IndonesianDateReading formatIndonesianDate(int year, int month, int day) {
  final safeY = year.clamp(1900, 2100);
  final safeM = month.clamp(1, 12);
  final maxD = daysInGregorianMonth(safeY, safeM);
  final safeD = day.clamp(1, maxD);
  final dt = DateTime(safeY, safeM, safeD);
  final wd = kIndonesianWeekdays[dt.weekday - 1];
  final mn = kIndonesianMonths[safeM - 1];
  final dWord = _under1000(safeD);
  final yWord = indonesianYearWord(safeY);
  final dd = safeD.toString().padLeft(2, '0');
  final mm = safeM.toString().padLeft(2, '0');

  String? special;
  if (safeM == 8 && safeD == 17) {
    special = safeY == 1945
        ? '印尼独立日（Hari Kemerdekaan RI，1945 年宣布独立）'
        : '印尼独立纪念日（Hari Kemerdekaan RI）';
  } else if (safeM == 2 && safeD == 29) {
    special = '闰日（tahun kabisat，仅闰年 2 月有 29 天）';
  } else if (safeM == 1 && safeD == 1) {
    special = '元旦（Tahun Baru Masehi）';
  }

  return IndonesianDateReading(
    year: safeY,
    month: safeM,
    day: safeD,
    weekdayName: wd,
    monthName: mn,
    isLeapYear: isGregorianLeapYear(safeY),
    daysInMonth: maxD,
    writtenFormal: '$wd, $safeD $mn $safeY',
    writtenShort: '$safeD $mn $safeY',
    numericDmy: '$dd/$mm/$safeY',
    spokenFull: 'hari $wd, tanggal $dWord bulan $mn tahun $yWord',
    spokenCompact: '$wd, $dWord $mn $yWord',
    specialNote: special,
  );
}

/// 按图解定位跳入的星期/月份词条 ID 给出最具教学代表性的初始日期。
({int year, int month, int day})? dateForWord(String? wordId) {
  if (wordId == null || wordId.isEmpty) return null;
  final w = wordId.toLowerCase();
  if (w == 'agustus') return (year: 1945, month: 8, day: 17);
  if (w == 'februari') return (year: 2024, month: 2, day: 29);
  const monthIdx = <String, int>{
    'januari': 1,
    'maret': 3,
    'april': 4,
    'mei': 5,
    'juni': 6,
    'juli': 7,
    'september': 9,
    'oktober': 10,
    'november': 11,
    'desember': 12,
  };
  final m = monthIdx[w];
  if (m != null) return (year: 2026, month: m, day: 1);

  // 2026-08-17 为星期一（Senin），顺推一周真实星期
  const dayOffset = <String, int>{
    'senin': 17,
    'selasa': 18,
    'rabu': 19,
    'kamis': 20,
    'jumat': 21,
    'sabtu': 22,
    'minggu': 23,
  };
  final d = dayOffset[w];
  if (d != null) return (year: 2026, month: 8, day: d);
  return null;
}

/// 可交互印尼语具体日期与星期/月份学习组件（默认展示当前常见学习日期 `2026-08-17` 独立日示例）。
class InteractiveDateBuilder extends StatefulWidget {
  const InteractiveDateBuilder({
    super.key,
    this.initialYear = 2026,
    this.initialMonth = 8,
    this.initialDay = 17,
    this.initialWordId,
  });

  final int initialYear;
  final int initialMonth;
  final int initialDay;
  final String? initialWordId;

  @override
  State<InteractiveDateBuilder> createState() => _InteractiveDateBuilderState();
}

class _InteractiveDateBuilderState extends State<InteractiveDateBuilder> {
  late int _year;
  late int _month;
  late int _day;
  bool _quizHidden = false;
  final math.Random _rng = math.Random();

  @override
  void initState() {
    super.initState();
    final mapped = dateForWord(widget.initialWordId);
    _year = (mapped?.year ?? widget.initialYear).clamp(1900, 2100);
    _month = (mapped?.month ?? widget.initialMonth).clamp(1, 12);
    _day = (mapped?.day ?? widget.initialDay).clamp(1, daysInGregorianMonth(_year, _month));
  }

  @override
  void didUpdateWidget(covariant InteractiveDateBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialWordId != widget.initialWordId) {
      final mapped = dateForWord(widget.initialWordId);
      if (mapped != null) {
        _year = mapped.year;
        _month = mapped.month;
        _day = mapped.day;
        _quizHidden = false;
      }
    }
  }

  void _setYear(int nextY) {
    final y = nextY.clamp(1900, 2100);
    final maxD = daysInGregorianMonth(y, _month);
    setState(() {
      _year = y;
      if (_day > maxD) _day = maxD;
    });
  }

  void _setMonth(int nextM) {
    final m = nextM.clamp(1, 12);
    final maxD = daysInGregorianMonth(_year, m);
    setState(() {
      _month = m;
      if (_day > maxD) _day = maxD;
    });
  }

  void _setDay(int nextD) {
    final maxD = daysInGregorianMonth(_year, _month);
    setState(() {
      _day = nextD.clamp(1, maxD);
    });
  }

  void _randomQuiz() {
    const sampleYears = [1945, 1998, 2000, 2024, 2026, 2027];
    final y = sampleYears[_rng.nextInt(sampleYears.length)];
    final m = 1 + _rng.nextInt(12);
    final d = 1 + _rng.nextInt(daysInGregorianMonth(y, m));
    setState(() {
      _year = y;
      _month = m;
      _day = d;
      _quizHidden = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final coral = isLight ? const Color(0xFFE05D4F) : const Color(0xFFEB7B70);
    final bgColor = isLight ? const Color(0xFFF3F8F9) : const Color(0xFF131E22);
    final info = formatIndonesianDate(_year, _month, _day);
    final isWeekend = info.weekdayName == 'Sabtu' || info.weekdayName == 'Minggu';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
                child: Column(
                  children: [
                    // ── 星期 7 天（单行横向自适应，节省竖屏高度） ──
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(9, 6, 9, 7),
                      decoration: BoxDecoration(
                        color: k.surface,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: k.line.withValues(alpha: 0.72), width: 0.8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'NAMA HARI (7 HARI)',
                                style: TextStyle(
                                  fontSize: 7.6,
                                  fontWeight: FontWeight.w700,
                                  color: k.nFaint2,
                                  letterSpacing: 0.7,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                info.numericDmy,
                                key: const ValueKey('date.dmy'),
                                style: TextStyle(
                                  fontSize: 10.2,
                                  fontWeight: FontWeight.w700,
                                  color: kSpeakGreen,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (var i = 0; i < kIndonesianWeekdays.length; i++) ...[
                                  if (i > 0) const SizedBox(width: 4),
                                  _dayNameChip(
                                    kIndonesianWeekdays[i],
                                    active: info.weekdayName == kIndonesianWeekdays[i],
                                    weekend: i >= 5,
                                    coral: coral,
                                    k: k,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    // ── 日期与年份选择器（TANGGAL & TAHUN） ──
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(9, 6, 9, 7),
                      decoration: BoxDecoration(
                        color: k.surface,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: k.line.withValues(alpha: 0.72), width: 0.8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _miniStep('−', () => _setDay(_day - 1), k, key: const ValueKey('date.dPrev')),
                              const SizedBox(width: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: kSpeakGreen.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Text(
                                  '$_day 日',
                                  key: const ValueKey('date.dayLabel'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: kSpeakGreen,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              _miniStep('+', () => _setDay(_day + 1), k, key: const ValueKey('date.dNext')),
                              const Spacer(),
                              _quickChip('1', _day == 1, () => _setDay(1), k, key: const ValueKey('date.d1')),
                              const SizedBox(width: 4),
                              _quickChip('17', _day == 17, () => _setDay(17), k, key: const ValueKey('date.d17')),
                              const SizedBox(width: 4),
                              _quickChip(
                                '${info.daysInMonth}',
                                _day == info.daysInMonth,
                                () => _setDay(info.daysInMonth),
                                k,
                                key: const ValueKey('date.dEnd'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              _miniStep('−', () => _setYear(_year - 1), k, key: const ValueKey('date.yPrev')),
                              const SizedBox(width: 6),
                              Text(
                                '$_year',
                                key: const ValueKey('date.yearLabel'),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: k.nInk,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(width: 6),
                              _miniStep('+', () => _setYear(_year + 1), k, key: const ValueKey('date.yNext')),
                              const Spacer(),
                              _quickChip('1945', _year == 1945, () {
                                _setYear(1945);
                                _setMonth(8);
                                _setDay(17);
                              }, k, key: const ValueKey('date.y1945')),
                              const SizedBox(width: 4),
                              _quickChip('2024', _year == 2024, () {
                                _setYear(2024);
                                _setMonth(2);
                                _setDay(29);
                              }, k, key: const ValueKey('date.y2024')),
                              const SizedBox(width: 4),
                              _quickChip('2026', _year == 2026, () => _setYear(2026), k, key: const ValueKey('date.y2026')),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    // ── 12 个月份紧凑 4×3 月历选择网格（直省 ~130px 竖屏高度） ──
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 7),
                      decoration: BoxDecoration(
                        color: k.surface,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: k.line.withValues(alpha: 0.72), width: 0.8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'NAMA BULAN (12 BULAN)',
                            style: TextStyle(
                              fontSize: 7.6,
                              fontWeight: FontWeight.w700,
                              color: k.nFaint2,
                              letterSpacing: 0.7,
                            ),
                          ),
                          const SizedBox(height: 5),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 4,
                              mainAxisSpacing: 5,
                              crossAxisSpacing: 5,
                              childAspectRatio: 1.72,
                            ),
                            itemCount: 12,
                            itemBuilder: (ctx, i) {
                              final mNum = i + 1;
                              final selected = _month == mNum;
                              final isAug = mNum == 8;
                              final maxD = daysInGregorianMonth(_year, mNum);
                              final accent = isAug ? coral : kSpeakGreen;
                              return GestureDetector(
                                key: ValueKey('date.m$mNum'),
                                onTap: () => _setMonth(mNum),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 140),
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? accent
                                        : (isLight ? const Color(0xFFF8FAFB) : const Color(0xFF1A282D)),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: selected ? accent : k.line.withValues(alpha: 0.75),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            mNum.toString().padLeft(2, '0'),
                                            style: TextStyle(
                                              fontSize: 7.6,
                                              fontWeight: FontWeight.w800,
                                              color: selected ? Colors.white.withValues(alpha: 0.9) : accent,
                                              fontFeatures: const [FontFeature.tabularFigures()],
                                            ),
                                          ),
                                          const Spacer(),
                                          Text(
                                            '$maxD hr',
                                            style: TextStyle(
                                              fontSize: 6.8,
                                              fontWeight: FontWeight.w600,
                                              color: selected ? Colors.white.withValues(alpha: 0.85) : k.nFaint2,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 1),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          kIndonesianMonths[i],
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize: 9.8,
                                            fontWeight: FontWeight.w700,
                                            color: selected ? Colors.white : k.nT1,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // 底栏图例 + 随机考考我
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
                    Expanded(
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _miniDot(kSpeakGreen, 'Bulan / Hari'),
                          _miniDot(coral, 'Akhir Pekan'),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      key: const ValueKey('date.quiz'),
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
        const SizedBox(height: 8),
        // ── 实时印尼语日期读写法卡（紧凑一屏版） ──
        Container(
          key: const ValueKey('date.readoutCard'),
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: (isWeekend ? coral : kSpeakGreen).withValues(alpha: 0.4),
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
                      color: (isWeekend ? coral : kSpeakGreen).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _quizHidden ? '自测中' : (isWeekend ? '周末' : '日期写法'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isWeekend && !_quizHidden ? coral : kSpeakGreen,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${info.numericDmy}（日/月/年）',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: k.nT2,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  if (_quizHidden)
                    TextButton.icon(
                      key: const ValueKey('date.reveal'),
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
              const SizedBox(height: 5),
              if (_quizHidden)
                GestureDetector(
                  onTap: () => setState(() => _quizHidden = false),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                    decoration: BoxDecoration(
                      color: k.nFaint2.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: k.line.withValues(alpha: 0.7)),
                    ),
                    child: Text(
                      '先试着用印尼语写出并读出 $_year年$_month月$_day日，点此揭晓',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: k.nT2),
                    ),
                  ),
                )
              else ...[
                Text(
                  info.writtenFormal,
                  key: const ValueKey('date.written'),
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: k.nT1,
                  ),
                ),
                const SizedBox(height: 5),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(9, 6, 9, 5),
                  decoration: BoxDecoration(
                    color: k.nFaint2.withValues(alpha: 0.055),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: k.line.withValues(alpha: 0.65), width: 0.7),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _altRow('完整', info.spokenFull, k),
                      const SizedBox(height: 2.5),
                      _altRow('简洁', info.spokenCompact, k),
                      if (info.specialNote != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          info.specialNote!,
                          style: TextStyle(
                            fontSize: 10.4,
                            fontWeight: FontWeight.w600,
                            color: info.month == 8 && info.day == 17 ? coral : kSpeakGreen,
                          ),
                        ),
                      ],
                      const SizedBox(height: 2.5),
                      Text(
                        '顺序：星期, 日 月 年；日期用基数词，类名小写。',
                        style: TextStyle(fontSize: 9.8, color: k.nFaint2, height: 1.25),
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

  Widget _altRow(String tag, String text, KColors k) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          padding: const EdgeInsets.symmetric(vertical: 1),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: k.line.withValues(alpha: 0.8), width: 0.65),
          ),
          child: Text(
            tag,
            style: TextStyle(fontSize: 9.2, fontWeight: FontWeight.w700, color: k.nT2),
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 11.8, fontWeight: FontWeight.w600, color: k.nT1, height: 1.35),
          ),
        ),
      ],
    );
  }

  Widget _dayNameChip(
    String name, {
    required bool active,
    required bool weekend,
    required Color coral,
    required KColors k,
  }) {
    final accent = weekend ? coral : kSpeakGreen;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: active
            ? accent
            : (weekend ? coral.withValues(alpha: 0.09) : k.nFaint2.withValues(alpha: 0.08)),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: active ? accent : (weekend ? coral.withValues(alpha: 0.35) : k.line.withValues(alpha: 0.7)),
          width: 0.8,
        ),
      ),
      child: Text(
        name,
        style: TextStyle(
          fontSize: 10.2,
          fontWeight: active ? FontWeight.w700 : FontWeight.w600,
          color: active ? Colors.white : (weekend ? coral : k.nT1),
        ),
      ),
    );
  }

  Widget _miniStep(String label, VoidCallback onTap, KColors k, {Key? key}) {
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: k.nFaint2.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: k.line.withValues(alpha: 0.8), width: 0.75),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: k.nT1, height: 1.0),
        ),
      ),
    );
  }

  Widget _quickChip(String label, bool active, VoidCallback onTap, KColors k, {Key? key}) {
    return GestureDetector(
      key: key,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 3.5),
        decoration: BoxDecoration(
          color: active ? kSpeakGreen : k.nFaint2.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? kSpeakGreen : k.line.withValues(alpha: 0.75),
            width: 0.75,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : k.nT2,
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
