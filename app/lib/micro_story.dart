/// 难词 + 薄弱语法「微情景串烧」纯函数与提示词构造。
library;

import 'dart:convert';

class MicroStoryBlank {
  final String sentence;
  final String answer;
  final String hint;

  const MicroStoryBlank({
    required this.sentence,
    required this.answer,
    required this.hint,
  });
}

class MicroStoryResult {
  final String title;
  final String idText;
  final String zhText;
  final List<String> targetWords;
  final String grammarFocus;
  final List<MicroStoryBlank> clozeBlanks;
  final bool isDemo;

  const MicroStoryResult({
    required this.title,
    required this.idText,
    required this.zhText,
    required this.targetWords,
    this.grammarFocus = '',
    this.clozeBlanks = const [],
    this.isDemo = false,
  });
}

/// 构造生成「难词 / 近期在学词 + 薄弱语法」微情景短文的提示词。
String buildMicroStoryPrompt({
  required List<({String word, String zh})> targetWords,
  String learnerWeakSpots = '',
  int bipaLevel = 3,
  String sourceLabel = '最容易遗忘',
}) {
  final wordLines = [
    for (final w in targetWords)
      '- ${w.word}${w.zh.trim().isEmpty ? '' : '（${w.zh.trim()}）'}',
  ].join('\n');
  final weakBlock = learnerWeakSpots.trim().isEmpty
      ? ''
      : '\n请同时针对以下学生薄弱点设计 1-2 处自然用法示范：\n${learnerWeakSpots.trim()}\n';

  return '''你是印尼语教学专家（严格遵守 EYD V 与 KBBI VI 规范，难度控制在 BIPA $bipaLevel）。
请把下面这组学生$sourceLabel的印尼语目标词，自然地串进一篇 **80–130 词** 的连贯日常微情景短文里：
$wordLines
$weakBlock
要求：
1. 必须自然用上上述全部目标词（可用标准词缀变化，但确保词根清晰可见）；
2. 全文必须严格符合 EYD V（如介词 di/ke 与被动前缀 di- 分连写规范、禁止非标准口语拼写）；
3. 基于短文出 3 道完形填空题（每题挖空一个目标词，用 `____` 标出）。

请严格只输出一个合法 JSON 对象，不要加 Markdown 解释：
{
  "title": "简短印尼语标题",
  "idText": "80-130词印尼语短文正文",
  "zhText": "自然准确的中文全文翻译",
  "grammarFocus": "一句话中文点拨（说明本篇重点示范的词缀或易混语法）",
  "clozeBlanks": [
    {"sentence": "带 ____ 的单句", "answer": "标准答案词", "hint": "中文提示"}
  ]
}''';
}

String? _extractJsonObject(String raw) {
  var s = raw.trim();
  final fenced = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(s);
  if (fenced != null) s = fenced.group(1)!.trim();
  final start = s.indexOf('{');
  final end = s.lastIndexOf('}');
  if (start < 0 || end <= start) return null;
  return s.substring(start, end + 1);
}

MicroStoryResult? parseMicroStoryJson(
  String raw,
  List<String> fallbackWords,
) {
  final jsonStr = _extractJsonObject(raw);
  if (jsonStr == null) return null;
  try {
    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map) return null;
    final idText = (decoded['idText'] as String? ?? '').trim();
    final zhText = (decoded['zhText'] as String? ?? '').trim();
    if (idText.isEmpty) return null;
    final title = (decoded['title'] as String? ?? '').trim();
    final grammarFocus = (decoded['grammarFocus'] as String? ?? '').trim();
    final blanks = <MicroStoryBlank>[];
    final rawBlanks = decoded['clozeBlanks'];
    if (rawBlanks is List) {
      for (final b in rawBlanks) {
        if (b is! Map) continue;
        final sent = (b['sentence'] as String? ?? '').trim();
        final ans = (b['answer'] as String? ?? '').trim();
        final hint = (b['hint'] as String? ?? '').trim();
        if (sent.isNotEmpty && ans.isNotEmpty) {
          blanks.add(MicroStoryBlank(sentence: sent, answer: ans, hint: hint));
        }
      }
    }
    return MicroStoryResult(
      title: title.isEmpty ? '微情景串烧练习' : title,
      idText: idText,
      zhText: zhText,
      targetWords: fallbackWords,
      grammarFocus: grammarFocus,
      clozeBlanks: blanks,
    );
  } catch (_) {
    return null;
  }
}

/// 离线默认微情景示例（零 API Key 即可试听 Piper 朗读与完形练习）。
MicroStoryResult buildOfflineDemoMicroStory() => const MicroStoryResult(
      title: 'Rencana Akhir Pekan di Bandung',
      idText:
          'Pada hari Sabtu pagi, saya dan teman-teman membuat rencana untuk mengunjungi kota Bandung. '
          'Kami berangkat dari Jakarta pukul tujuh pagi agar tidak terkena macet di jalan tol. '
          'Saat tiba di sana, cuaca terasa sangat sejuk dan nyaman. '
          'Kami berjalan-jalan di taman kota, lalu menikmati secangkir kopi hangat bersama. '
          'Sebelum matahari terbenam, kami bersiap untuk pulang ke rumah dengan hati yang gembira.',
      zhText:
          '周六早上，我和朋友们制定了去万隆游玩的计划。为了不在高速公路上堵车，我们早上七点就从雅加达出发。'
          '到达那里时，天气让人觉得非常凉爽舒适。我们在城市公园散步，然后一起享用了一杯热咖啡。'
          '在日落之前，我们心情愉快地准备回家。',
      targetWords: [
        'rencana',
        'mengunjungi',
        'berangkat',
        'cuaca',
        'menikmati',
        'pulang',
      ],
      grammarFocus:
          '注意介词 di（在……，如 di Bandung、di jalan tol、di taman kota）一律与地名/名词分写；'
          '动词 mengunjungi（拜访/参观）由词根 kunjung + meN-…-i 构成（k 脱落）。',
      clozeBlanks: [
        MicroStoryBlank(
          sentence: 'Saya dan teman-teman membuat ____ untuk pergi ke Bandung.',
          answer: 'rencana',
          hint: '计划（名词）',
        ),
        MicroStoryBlank(
          sentence: 'Kami ____ dari Jakarta pukul tujuh pagi.',
          answer: 'berangkat',
          hint: '出发（动词）',
        ),
        MicroStoryBlank(
          sentence: 'Kami ____ secangkir kopi hangat bersama di taman.',
          answer: 'menikmati',
          hint: '享用/享受（动词）',
        ),
      ],
      isDemo: true,
    );
