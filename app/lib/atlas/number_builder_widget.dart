library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/k_colors.dart';
import '../widgets/speak_button.dart' show kSpeakGreen;

/// 印尼语数词分解块（用于彩色数位胶囊展示）。
class NumberChunk {
  const NumberChunk({
    required this.scale,
    required this.digits,
    required this.indonesian,
    required this.highlightSe,
  });

  /// `'triliun' | 'miliar' | 'juta' | 'ribu' | 'ratusan' | 'satuan'`
  final String scale;
  final String digits;
  final String indonesian;
  final bool highlightSe;
}

/// 印尼语整数解析结果（EYD V 规范：千分位用点号 `.`，`sebelas`/`seratus`/`seribu` 用 `se-` 前缀）。
class IndonesianNumberReading {
  const IndonesianNumberReading({
    required this.value,
    required this.formatted,
    required this.words,
    required this.altWords,
    required this.chunks,
    required this.ruleBadge,
    required this.ruleHint,
  });

  final int value;
  final String formatted;
  final String words;
  final String? altWords;
  final List<NumberChunk> chunks;
  final String ruleBadge;
  final String ruleHint;
}

const List<String> _kDigits = [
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

/// 按印尼语 EYD V 规则给整数加点号千分位（如 `1250000 → "1.250.000"`）。
String formatIndonesianInt(int value) {
  final neg = value < 0;
  final s = value.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return neg ? '-$buf' : buf.toString();
}

String _under1000Words(int n) {
  assert(n >= 0 && n <= 999);
  if (n < 12) return _kDigits[n];
  if (n < 20) return '${_kDigits[n - 10]} belas';
  if (n < 100) {
    final t = n ~/ 10;
    final r = n % 10;
    return r == 0 ? '${_kDigits[t]} puluh' : '${_kDigits[t]} puluh ${_kDigits[r]}';
  }
  final h = n ~/ 100;
  final r = n % 100;
  final head = h == 1 ? 'seratus' : '${_kDigits[h]} ratus';
  return r == 0 ? head : '$head ${_under1000Words(r)}';
}

/// 将 `0..999_999_999_999_999` 转换为规范印尼语基数词与数位分解。
IndonesianNumberReading formatIndonesianNumber(int raw) {
  final v = raw.clamp(0, 999999999999999);
  final formatted = formatIndonesianInt(v);

  if (v == 0) {
    return const IndonesianNumberReading(
      value: 0,
      formatted: '0',
      words: 'nol',
      altWords: 'kosong（电话号码 / 车牌 / 门牌口语）',
      chunks: [
        NumberChunk(scale: 'satuan', digits: '0', indonesian: 'nol', highlightSe: false),
      ],
      ruleBadge: 'nol ≠ kosong',
      ruleHint: '数学与计数用 nol；报电话号码、房号等逐位读时印尼语常说 kosong。',
    );
  }

  final triliun = (v ~/ 1000000000000) % 1000;
  final miliar = (v ~/ 1000000000) % 1000;
  final juta = (v ~/ 1000000) % 1000;
  final ribu = (v ~/ 1000) % 1000;
  final unit = v % 1000;

  final parts = <String>[];
  final chunks = <NumberChunk>[];
  var usesSe = false;

  if (triliun > 0) {
    final w = '${_under1000Words(triliun)} triliun';
    parts.add(w);
    chunks.add(NumberChunk(scale: 'triliun', digits: '$triliun', indonesian: w, highlightSe: triliun == 1));
  }
  if (miliar > 0) {
    final w = '${_under1000Words(miliar)} miliar';
    parts.add(w);
    chunks.add(NumberChunk(scale: 'miliar', digits: '$miliar', indonesian: w, highlightSe: false));
  }
  if (juta > 0) {
    final w = '${_under1000Words(juta)} juta';
    parts.add(w);
    chunks.add(NumberChunk(scale: 'juta', digits: '$juta', indonesian: w, highlightSe: juta == 1));
  }
  if (ribu > 0) {
    final isSeribu = ribu == 1;
    if (isSeribu) usesSe = true;
    final w = isSeribu ? 'seribu' : '${_under1000Words(ribu)} ribu';
    parts.add(w);
    chunks.add(NumberChunk(scale: 'ribu', digits: '$ribu', indonesian: w, highlightSe: isSeribu));
  }
  if (unit > 0) {
    final isSeUnit = unit == 10 || unit == 11 || (unit >= 100 && unit < 200);
    if (isSeUnit) usesSe = true;
    final w = _under1000Words(unit);
    parts.add(w);
    chunks.add(NumberChunk(scale: unit >= 100 ? 'ratusan' : 'satuan', digits: '$unit', indonesian: w, highlightSe: isSeUnit));
  }

  final words = parts.join(' ');
  String? altWords;
  if (v == 1000000) {
    altWords = 'sejuta（“一百万”紧凑说法，= satu juta）';
  } else if (v == 1000000000000) {
    altWords = 'setriliun（“一万亿”紧凑说法，= satu triliun）';
  } else if (v >= 10000 && v <= 999999 && unit == 0) {
    altWords = 'Rp $formatted（印尼盾标价，用点号分隔千位）';
  }

  final String ruleBadge;
  final String ruleHint;
  if (ribu == 1) {
    ruleBadge = 'seribu（非 satu ribu）';
    ruleHint = '1.000 固定写作 seribu，不能说 *satu ribu；但 1.000.000 可说 satu juta 或 sejuta。';
  } else if (unit >= 100 && unit < 200) {
    ruleBadge = 'seratus（非 satu ratus）';
    ruleHint = '100–199 的百位固定写作 seratus，如 125 → seratus dua puluh lima。';
  } else if (v == 11 || unit == 11) {
    ruleBadge = 'sebelas（非 satu belas）';
    ruleHint = '11 固定写作 sebelas，12–19 才是 dua belas … sembilan belas。';
  } else if (v == 10 || unit == 10) {
    ruleBadge = 'sepuluh（非 satu puluh）';
    ruleHint = '10 固定写作 sepuluh；20–99 才是 dua puluh … sembilan puluh。';
  } else if (usesSe) {
    ruleBadge = 'se- 前缀规则';
    ruleHint = 'sepuluh / sebelas / seratus / seribu 均以 se- 连写，不拆成 satu + 单位。';
  } else if (v >= 1000000000) {
    ruleBadge = 'miliar = 十亿';
    ruleHint = '注意：1 miliar = 10⁹（十亿），1 triliun = 10¹²（万亿），不可混淆中英文进位。';
  } else if (v >= 1000000) {
    ruleBadge = 'juta = 百万';
    ruleHint = '印尼语按 3 位一进位（ribu 千 / juta 百万 / miliar 十亿 / triliun 万亿），千分位用点号 .。';
  } else if (v >= 1000) {
    ruleBadge = '点号 . 分隔千位';
    ruleHint = '印尼语千分位用点号 .（1.500），小数点用逗号 ,（3,14）。';
  } else {
    ruleBadge = 'EYD V 分写规范';
    ruleHint = 'puluh / belas / ratus / ribu 与前面的数字词一律分写（如 dua puluh tiga）。';
  }

  return IndonesianNumberReading(
    value: v,
    formatted: formatted,
    words: words,
    altWords: altWords,
    chunks: chunks,
    ruleBadge: ruleBadge,
    ruleHint: ruleHint,
  );
}

/// 将 `1..100` 转换为规范印尼语序数词（EYD V：`pertama` 特例，其余 `ke-` 连写）。
({String word, String numeric, String note}) formatIndonesianOrdinal(int n) {
  final v = n.clamp(1, 100);
  if (v == 1) {
    return (
      word: 'pertama',
      numeric: 'ke-1',
      note: '“第一”日常用 pertama；正式公文偶用 kesatu。阿拉伯数字简写加连字符 ke-1。',
    );
  }
  if (v < 12) {
    return (
      word: 'ke${_kDigits[v]}',
      numeric: 'ke-$v',
      note: '单个词序数词 ke 与数词连写（如 kedua / ketiga / kesebelas），阿拉伯数字写 ke-$v。',
    );
  }
  final base = _under1000Words(v);
  return (
    word: 'ke$base',
    numeric: 'ke-$v',
    note: '多词组合序数词（≥12）写阿拉伯数字加连字符 ke-$v；写字母时 ke 并入首词，如 ke$base。',
  );
}

/// 分数表达（特例：`setengah`/`sepertiga`/`seperempat`/`seperlima`，一般 `a per b`）。
({String word, String alt, String note}) formatIndonesianFraction(int num, int den) {
  if (num == 1 && den == 2) {
    return (word: 'setengah', alt: 'seperdua（数学正式）', note: '“一半”日常用 setengah（也可说 separuh），数学式表达用 seperdua。');
  }
  if (num == 1 && den == 3) {
    return (word: 'sepertiga', alt: 'satu per tiga', note: '1/3 固定高频整词 sepertiga。');
  }
  if (num == 1 && den == 4) {
    return (word: 'seperempat', alt: 'satu per empat', note: '1/4 固定高频整词 seperempat（报时也表示一刻钟）。');
  }
  if (num == 1 && den == 5) {
    return (word: 'seperlima', alt: 'satu per lima', note: '1/5 固定整词 seperlima。');
  }
  final nw = num == 1 ? 'satu' : _under1000Words(num);
  final dw = _under1000Words(den);
  return (word: '$nw per $dw', alt: '$num/$den', note: '一般分数结构为「分子 + per + 分母」，如 $num/$den → $nw per $dw。');
}

/// 小数拼读（印尼语逗号 `koma`，小数点后逐位读数字！）。
String formatIndonesianDecimal(String raw) {
  final parts = raw.split(',');
  final intPart = int.tryParse(parts[0].replaceAll('.', '')) ?? 0;
  final intWords = formatIndonesianNumber(intPart).words;
  if (parts.length < 2 || parts[1].isEmpty) return intWords;
  final fracWords = [
    for (final ch in parts[1].split(''))
      if (int.tryParse(ch) != null) _kDigits[int.parse(ch)],
  ].join(' ');
  return '$intWords koma $fracWords';
}

// ── 互动组件 1：数字拼读器（Bilangan） ────────────────────────────────────────

class InteractiveNumberBuilder extends StatefulWidget {
  const InteractiveNumberBuilder({super.key, this.initialWordId});

  final String? initialWordId;

  @override
  State<InteractiveNumberBuilder> createState() => _InteractiveNumberBuilderState();
}

class _InteractiveNumberBuilderState extends State<InteractiveNumberBuilder> {
  final math.Random _rng = math.Random();
  final TextEditingController _inputCtrl = TextEditingController();

  int _value = 1945;
  bool _quizMode = false;
  bool _revealed = false;

  static const Map<String, int> _kWordPresets = {
    'nol': 0,
    'kosong': 0,
    'satu': 1,
    'dua': 2,
    'tiga': 3,
    'empat': 4,
    'lima': 5,
    'enam': 6,
    'tujuh': 7,
    'delapan': 8,
    'sembilan': 9,
    'sepuluh': 10,
    'sebelas': 11,
    'belas': 15,
    'puluh': 30,
    'puluhan': 40,
    'seratus': 100,
    'ratus': 200,
    'ratusan': 300,
    'seribu': 1000,
    'ribu': 2000,
    'ribuan': 5000,
    'juta': 2000000,
    'sejuta': 1000000,
    'jutaan': 3000000,
    'miliar': 1000000000,
    'miliaran': 2000000000,
    'triliun': 2000000000000,
    'setriliun': 1000000000000,
    'triliunan': 3000000000000,
    'angka': 123,
    'angka bulat': 42,
    'bilangan': 250,
    'bilangan bulat': 100,
    'nomor': 8,
  };

  @override
  void initState() {
    super.initState();
    _applyInitialWord(widget.initialWordId);
    _syncInputText();
  }

  @override
  void didUpdateWidget(covariant InteractiveNumberBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialWordId != widget.initialWordId) {
      setState(() {
        _applyInitialWord(widget.initialWordId);
        _quizMode = false;
        _revealed = false;
        _syncInputText();
      });
    }
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  void _applyInitialWord(String? wordId) {
    if (wordId == null) return;
    final preset = _kWordPresets[wordId];
    if (preset != null) {
      _value = preset;
    }
  }

  void _syncInputText() {
    final s = _value.toString();
    if (_inputCtrl.text != s) {
      _inputCtrl.value = TextEditingValue(
        text: s,
        selection: TextSelection.collapsed(offset: s.length),
      );
    }
  }

  void _setVal(int v) {
    final clamped = v.clamp(0, 999999999999999);
    setState(() {
      _value = clamped;
      _revealed = false;
      _syncInputText();
    });
  }

  void _randomQuiz() {
    final bucket = _rng.nextInt(5);
    final int next;
    switch (bucket) {
      case 0:
        next = _rng.nextInt(100);
        break;
      case 1:
        next = 100 + _rng.nextInt(900);
        break;
      case 2:
        next = 1000 + _rng.nextInt(99000);
        break;
      case 3:
        next = 100000 + _rng.nextInt(9900000);
        break;
      default:
        next = [10, 11, 100, 115, 1000, 1250, 17500, 1500000, 1000000000][_rng.nextInt(9)];
        break;
    }
    setState(() {
      _value = next;
      _quizMode = true;
      _revealed = false;
      _syncInputText();
    });
  }

  Color _scaleColor(String scale, KColors k) {
    switch (scale) {
      case 'triliun':
        return const Color(0xFF7C3AED);
      case 'miliar':
        return const Color(0xFFDB2777);
      case 'juta':
        return const Color(0xFF0284C7);
      case 'ribu':
        return const Color(0xFFD97706);
      case 'ratusan':
        return k.brand;
      default:
        return k.nT1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final reading = formatIndonesianNumber(_value);
    final showAnswer = !_quizMode || _revealed;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶部操作栏：数字显示 + 自测开关
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: k.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: k.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (showAnswer)
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: k.tint,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            reading.ruleBadge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: k.brand),
                          ),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: k.alt,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '自测中 · 先默读',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: k.nT2),
                        ),
                      ),
                    const Spacer(),
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => setState(() {
                        _quizMode = !_quizMode;
                        _revealed = false;
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _quizMode ? k.brand : k.alt,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: _quizMode ? k.brand : k.border),
                        ),
                        child: Text(
                          _quizMode ? '退出自测' : '考考我',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _quizMode ? Colors.white : k.nT1,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.center,
                  child: Text(
                    reading.formatted,
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: k.text,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (showAnswer) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: k.tint.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: k.brand.withValues(alpha: 0.25)),
                    ),
                    child: Column(
                      children: [
                        Text(
                          reading.words,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            height: 1.35,
                            color: k.brand,
                          ),
                        ),
                        if (reading.altWords != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            reading.altWords!,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11.5, color: k.nT2),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final c in reading.chunks)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: _scaleColor(c.scale, k).withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: c.highlightSe
                                  ? const Color(0xFFD97706)
                                  : _scaleColor(c.scale, k).withValues(alpha: 0.35),
                              width: c.highlightSe ? 1.2 : 0.8,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                c.indonesian,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: _scaleColor(c.scale, k),
                                ),
                              ),
                              Text(
                                c.scale == 'satuan' ? '个/十' : (c.scale == 'ratusan' ? '百位' : c.scale),
                                style: TextStyle(fontSize: 9.5, color: k.nT2),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    reading.ruleHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, height: 1.4, color: k.nT2),
                  ),
                ] else ...[
                  ElevatedButton.icon(
                    onPressed: () => setState(() => _revealed = true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kSpeakGreen,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text('揭晓读法与拆解', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),

          // 直接输入 + 随机出题
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: TextField(
                    controller: _inputCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(15),
                    ],
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: k.text,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.pin_outlined, size: 18, color: k.nT2),
                      hintText: '输入 0–999万亿 任意整数',
                      hintStyle: TextStyle(fontSize: 12, color: k.nT2),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                      filled: true,
                      fillColor: k.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: k.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: k.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: k.brand, width: 1.4),
                      ),
                    ),
                    onChanged: (txt) {
                      final parsed = int.tryParse(txt);
                      if (parsed != null) {
                        setState(() {
                          _value = parsed.clamp(0, 999999999999999);
                          _revealed = false;
                        });
                      } else if (txt.isEmpty) {
                        setState(() {
                          _value = 0;
                          _revealed = false;
                        });
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 40,
                child: OutlinedButton.icon(
                  onPressed: _randomQuiz,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: k.brand,
                    side: BorderSide(color: k.brand.withValues(alpha: 0.45)),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.casino_outlined, size: 16),
                  label: const Text('随机', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // 步进按钮（3+3 窄屏不溢出）
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              _stepChip(k, '+1', () => _setVal(_value + 1)),
              _stepChip(k, '+10', () => _setVal(_value + 10)),
              _stepChip(k, '+100', () => _setVal(_value + 100)),
              _stepChip(k, '+1.000', () => _setVal(_value + 1000)),
              _stepChip(k, '×10', () => _setVal(_value == 0 ? 10 : _value * 10)),
              _stepChip(k, '÷10', () => _setVal(_value ~/ 10)),
            ],
          ),
          const SizedBox(height: 8),

          // 关键规则速跳预设（自测模式下隐藏文字词形，彻底防剧透）
          if (showAnswer) ...[
            Text('关键易错数字速跳', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: k.nT2)),
            const SizedBox(height: 5),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in const [
                  (0, '0 · nol'),
                  (10, '10 · sepuluh'),
                  (11, '11 · sebelas'),
                  (100, '100 · seratus'),
                  (1000, '1.000 · seribu'),
                  (1945, '1945'),
                  (15000, '15.000'),
                  (1000000, '1 jt'),
                  (1000000000, '1 M'),
                ])
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _setVal(p.$1),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: _value == p.$1 ? k.tint : k.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _value == p.$1 ? k.brand : k.border,
                        ),
                      ),
                      child: Text(
                        p.$2,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: _value == p.$1 ? FontWeight.w700 : FontWeight.w500,
                          color: _value == p.$1 ? k.brand : k.nT1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _stepChip(KColors k, String label, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: k.alt,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: k.text,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

// ── 互动组件 2：序数 · 分数 · 小数 · 群数 ─────────────────────────────────────

class InteractiveOrdinalFractionWidget extends StatefulWidget {
  const InteractiveOrdinalFractionWidget({super.key, this.initialWordId});

  final String? initialWordId;

  @override
  State<InteractiveOrdinalFractionWidget> createState() =>
      _InteractiveOrdinalFractionWidgetState();
}

class _InteractiveOrdinalFractionWidgetState
    extends State<InteractiveOrdinalFractionWidget> {
  /// `0=序数`, `1=分数`, `2=小数&%`, `3=群数&概数`
  int _mode = 0;
  int _ord = 1;
  int _fracNum = 1;
  int _fracDen = 4;
  String _decRaw = '3,14';
  int _percent = 75;

  @override
  void initState() {
    super.initState();
    _applyInitialWord(widget.initialWordId);
  }

  @override
  void didUpdateWidget(covariant InteractiveOrdinalFractionWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialWordId != widget.initialWordId) {
      setState(() => _applyInitialWord(widget.initialWordId));
    }
  }

  void _applyInitialWord(String? wid) {
    if (wid == null) return;
    const ordMap = {
      'pertama': 1,
      'kedua': 2,
      'ketiga': 3,
      'keempat': 4,
      'keenam': 6,
      'kesembilan': 9,
      'kesepuluh': 10,
      'kesebelas': 11,
    };
    if (ordMap.containsKey(wid)) {
      _mode = 0;
      _ord = ordMap[wid]!;
      return;
    }
    const fracMap = {
      'setengah': (1, 2),
      'separuh': (1, 2),
      'seperdua': (1, 2),
      'sepertiga': (1, 3),
      'seperempat': (1, 4),
      'seperlima': (1, 5),
      'pecahan': (3, 4),
    };
    if (fracMap.containsKey(wid)) {
      _mode = 1;
      _fracNum = fracMap[wid]!.$1;
      _fracDen = fracMap[wid]!.$2;
      return;
    }
    if (wid == 'desimal' || wid == 'persen') {
      _mode = 2;
      return;
    }
    if (const {
      'berdua',
      'bertiga',
      'berempat',
      'dua-duanya',
      'lusin',
      'lusinan',
    }.contains(wid)) {
      _mode = 3;
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final m in const [
                (0, '序数 Tingkat'),
                (1, '分数 Pecahan'),
                (2, '小数 & %'),
                (3, '群数 & 概数'),
              ])
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => setState(() => _mode = m.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: _mode == m.$1 ? k.brand : k.alt,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      m.$2,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _mode == m.$1 ? Colors.white : k.nT1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: k.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: k.border),
            ),
            child: switch (_mode) {
              0 => _buildOrdinal(k),
              1 => _buildFraction(k),
              2 => _buildDecimalPercent(k),
              _ => _buildGroup(k),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildOrdinal(KColors k) {
    final ord = formatIndonesianOrdinal(_ord);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              icon: Icon(Icons.remove_circle_outline, color: k.brand),
              onPressed: _ord > 1 ? () => setState(() => _ord--) : null,
            ),
            Text(
              ord.numeric,
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                color: k.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            IconButton(
              icon: Icon(Icons.add_circle_outline, color: k.brand),
              onPressed: _ord < 100 ? () => setState(() => _ord++) : null,
            ),
          ],
        ),
        Slider(
          value: _ord.toDouble(),
          min: 1,
          max: 100,
          divisions: 99,
          activeColor: k.brand,
          onChanged: (v) => setState(() => _ord = v.round()),
        ),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            color: k.tint.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            ord.word,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: k.brand),
          ),
        ),
        const SizedBox(height: 8),
        Text(ord.note, textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, height: 1.4, color: k.nT2)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            for (final n in const [1, 2, 3, 4, 6, 9, 10, 11, 21, 100])
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _ord = n),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: _ord == n ? k.tint : k.alt,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _ord == n ? k.brand : Colors.transparent),
                  ),
                  child: Text(
                    'ke-$n',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _ord == n ? k.brand : k.nT1,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildFraction(KColors k) {
    final fr = formatIndonesianFraction(_fracNum, _fracDen);
    final ratio = (_fracNum / _fracDen).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '$_fracNum / $_fracDen',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: k.text),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Row(
            children: [
              for (var i = 0; i < _fracDen; i++)
                Expanded(
                  child: Container(
                    height: 18,
                    margin: EdgeInsets.only(right: i + 1 < _fracDen ? 2 : 0),
                    color: i < _fracNum ? k.brand : k.alt,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '约 ${(ratio * 100).round()}%',
          textAlign: TextAlign.right,
          style: TextStyle(fontSize: 10.5, color: k.nT2),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            color: k.tint.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: [
              Text(fr.word, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: k.brand)),
              const SizedBox(height: 2),
              Text(fr.alt, style: TextStyle(fontSize: 11.5, color: k.nT2)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(fr.note, textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, height: 1.4, color: k.nT2)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            for (final f in const [(1, 2), (1, 3), (1, 4), (1, 5), (2, 3), (3, 4), (2, 5)])
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() {
                  _fracNum = f.$1;
                  _fracDen = f.$2;
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: (_fracNum == f.$1 && _fracDen == f.$2) ? k.tint : k.alt,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: (_fracNum == f.$1 && _fracDen == f.$2) ? k.brand : Colors.transparent,
                    ),
                  ),
                  child: Text(
                    '${f.$1}/${f.$2}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: (_fracNum == f.$1 && _fracDen == f.$2) ? k.brand : k.nT1,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildDecimalPercent(KColors k) {
    final decWords = formatIndonesianDecimal(_decRaw);
    final pctWords = '${formatIndonesianNumber(_percent).words} persen';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('小数（逗号 koma，小数位逐位读）', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: k.nT2)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: k.tint.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: [
              Text(_decRaw, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: k.text)),
              const SizedBox(height: 2),
              Text(decWords, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: k.brand)),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            for (final d in const ['0,5', '1,25', '3,14', '12,08', '99,9'])
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _decRaw = d),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: _decRaw == d ? k.tint : k.alt,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(d, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _decRaw == d ? k.brand : k.nT1)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text('百分比（persen）', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: k.nT2)),
        const SizedBox(height: 4),
        Text(
          '$_percent%  →  $pctWords',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: k.brand),
        ),
        Slider(
          value: _percent.toDouble(),
          min: 0,
          max: 100,
          divisions: 20,
          activeColor: k.brand,
          onChanged: (v) => setState(() => _percent = v.round()),
        ),
      ],
    );
  }

  Widget _buildGroup(KColors k) {
    const items = [
      ('berdua', '两人一起；双方'),
      ('bertiga', '三人一组'),
      ('berempat', '四人一组'),
      ('dua-duanya', '两者都；两个都'),
      ('lusin', '一打（12 个）'),
      ('lusinan', '成打的'),
      ('puluhan', '几十；数十'),
      ('ratusan', '几百；数百'),
      ('ribuan', '几千；成千上万'),
      ('jutaan', '数百万'),
      ('miliaran', '数十亿'),
      ('triliunan', '数万亿'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'ber- + 数词表“几人同行/一组”；-an 后缀表概数“数十/数百/数千”',
          style: TextStyle(fontSize: 11.5, height: 1.4, color: k.nT2),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final it in items)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: k.alt,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: k.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(it.$1, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: k.brand)),
                    Text(it.$2, style: TextStyle(fontSize: 10.5, color: k.nT2)),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
