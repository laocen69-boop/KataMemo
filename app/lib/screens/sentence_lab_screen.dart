library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ai_chat.dart' show AiMessage, aiChatStream;
import '../ai_skill.dart' show kIndoTutorSkill;
import '../app_state.dart';
import '../models.dart';
import '../ratings.dart' show kRatingForget;
import '../theme/k_colors.dart';
import '../widgets/ai_markdown.dart';
import '../widgets/k_polish.dart';
import '../widgets/word_sheet.dart';
import 'ai_settings_screen.dart' show openAiSettings;
import 'word_detail_screen.dart';

class SentenceDiffSegment {
  final String type;
  final String text;

  const SentenceDiffSegment({required this.type, required this.text});
}

class SentenceDiffResult {
  final int score;
  final String corrected;
  final List<SentenceDiffSegment> diffs;
  final List<String> notes;
  final String nativeTip;

  const SentenceDiffResult({
    required this.score,
    required this.corrected,
    required this.diffs,
    required this.notes,
    required this.nativeTip,
  });
}

SentenceDiffResult? parseSentenceDiffJson(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return null;
  final fence = RegExp(r'^```(?:json)?\s*([\s\S]*?)\s*```$', multiLine: true)
      .firstMatch(s);
  if (fence != null) {
    s = fence.group(1)!.trim();
  } else {
    final start = s.indexOf('{');
    final end = s.lastIndexOf('}');
    if (start >= 0 && end > start) {
      s = s.substring(start, end + 1);
    }
  }
  try {
    final obj = jsonDecode(s);
    if (obj is! Map) return null;
    final corrected = (obj['corrected'] as String? ?? '').trim();
    if (corrected.isEmpty) return null;
    final score = ((obj['score'] as num?)?.toInt() ?? 80).clamp(0, 100);
    final rawDiffs = obj['diffs'];
    final diffs = <SentenceDiffSegment>[];
    if (rawDiffs is List) {
      for (final d in rawDiffs) {
        if (d is! Map) continue;
        final type = (d['type'] as String? ?? 'keep').trim().toLowerCase();
        final text = (d['text'] as String? ?? '');
        if (text.isEmpty) continue;
        diffs.add(SentenceDiffSegment(
          type: (type == 'del' || type == 'add') ? type : 'keep',
          text: text,
        ));
      }
    }
    final rawNotes = obj['notes'];
    final notes = <String>[
      if (rawNotes is List)
        for (final n in rawNotes)
          if (n.toString().trim().isNotEmpty) n.toString().trim(),
    ];
    final tip = (obj['native_tip'] as String? ?? '').trim();
    return SentenceDiffResult(
      score: score,
      corrected: corrected,
      diffs: diffs,
      notes: notes,
      nativeTip: tip,
    );
  } catch (_) {
    return null;
  }
}

class SentenceLabScreen extends StatefulWidget {
  const SentenceLabScreen({super.key});

  @override
  State<SentenceLabScreen> createState() => _SentenceLabScreenState();
}

class _SentenceLabScreenState extends State<SentenceLabScreen> {
  final _ctl = TextEditingController();
  bool _loadingWords = true;
  bool _submitting = false;
  List<WordCard> _pool = const [];
  List<WordCard> _targets = const [];
  SentenceDiffResult? _diff;
  String? _fallbackRaw;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadTargets());
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _loadTargets() async {
    final db = context.read<AppState>().db;
    final pool = <WordCard>[];
    final seen = <String>{};

    void addAll(List<WordCard> list) {
      for (final c in list) {
        if (c.word.contains(' ')) continue;
        if (seen.add(c.id)) pool.add(c);
      }
    }

    try {
      addAll(await db.recentMistakeCards(days: 3, limit: 15));
      addAll(await db.dueCards(limit: 15));
      if (pool.length < 6) {
        addAll(await db.wordsByFilter({'tier': ['t1']}, limit: 30));
      }
    } catch (_) {}

    if (!mounted) return;
    _pool = pool;
    _pickNextBatch(clearResult: false);
    setState(() => _loadingWords = false);
  }

  void _pickNextBatch({bool clearResult = true}) {
    if (_pool.isEmpty) {
      setState(() {
        _targets = const [];
        if (clearResult) {
          _diff = null;
          _fallbackRaw = null;
          _error = null;
        }
      });
      return;
    }
    final copy = [..._pool]..shuffle(math.Random());
    setState(() {
      _targets = copy.take(3).toList();
      if (clearResult) {
        _diff = null;
        _fallbackRaw = null;
        _error = null;
      }
    });
  }

  Future<void> _submit() async {
    final text = _ctl.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('先写一句印尼语再提交批改')),
      );
      return;
    }
    final app = context.read<AppState>();
    if (!app.aiReady) {
      await openAiSettings(context);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _diff = null;
      _fallbackRaw = null;
      _error = null;
    });

    final targetWords = _targets.map((c) => '${c.word}(${c.zhClean ?? ''})').join('、');
    final prompt = '''请批改下面这句中文母语者写的印尼语造句。
目标参考词：$targetWords
用户原句：$text

请严格只返回一个 JSON 对象（不要加多余开场白），格式如下：
{
  "score": 0到100的整数,
  "corrected": "修改后的自然地道印尼语句子",
  "diffs": [
    {"type": "keep", "text": "保留片段"},
    {"type": "del", "text": "原句中需删除或改错的片段"},
    {"type": "add", "text": "对应替换或新增的地道片段"}
  ],
  "notes": ["用中文逐条说明为什么这样改（语法/词缀/搭配）"],
  "native_tip": "一句话母语者地道表达提示"
}''';

    final buf = StringBuffer();
    try {
      await for (final chunk in aiChatStream(
        config: app.aiConfig,
        system: '$kIndoTutorSkill\n\n当要求输出 JSON 时，只返回合法 JSON。',
        history: [AiMessage('user', prompt)],
      )) {
        if (!mounted) return;
        buf.write(chunk);
      }
      final raw = buf.toString().trim();
      final parsed = parseSentenceDiffJson(raw);
      if (!mounted) return;
      setState(() {
        _submitting = false;
        if (parsed != null) {
          _diff = parsed;
        } else {
          _fallbackRaw = raw;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = '批改请求失败：$e';
      });
    }
  }

  Future<void> _saveToCard(String sentence) async {
    if (_targets.isEmpty) return;
    final lower = sentence.toLowerCase();
    final matched = _targets
        .where((c) => lower.contains(c.id.toLowerCase()))
        .firstOrNull ??
        _targets.first;
    final db = context.read<AppState>().db;
    final latest = await db.getWord(matched.id) ?? matched;
    final norm = sentence.trim().toLowerCase();
    if (latest.examples.any((e) => e.text.trim().toLowerCase() == norm)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('「${latest.word}」里已有这句例句')),
        );
      }
      return;
    }
    await db.saveExamples(latest.id, [
      ...latest.examples,
      WordExample(text: sentence.trim(), zh: '（造句批改地道例句）'),
    ]);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已将地道例句存入「${latest.word}」')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Scaffold(
      backgroundColor: k.bg,
      appBar: AppBar(
        title: const Text('今日词造句批改'),
        titleTextStyle: mainAppBarTitleStyle(context),
      ),
      body: _loadingWords
          ? const KSkeletonPage(key: Key('sentence_lab.skeleton'))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                _targetCard(k),
                const SizedBox(height: 12),
                _inputCard(k),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: kRatingForget.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: kRatingForget.withValues(alpha: 0.35)),
                    ),
                    child: Text(_error!,
                        style: const TextStyle(
                            fontSize: 13, color: kRatingForget)),
                  ),
                ],
                if (_diff != null) ...[
                  const SizedBox(height: 14),
                  _diffResultCard(k, _diff!),
                ] else if (_fallbackRaw != null &&
                    _fallbackRaw!.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: k.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: k.border, width: 0.7),
                    ),
                    child: AiMarkdown(_fallbackRaw!),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _targetCard(KColors k) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.line, width: 0.7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '选 1–3 个目标词造句（点词可速览）',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: k.deep,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => _pickNextBatch(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.refresh_rounded, size: 15, color: k.deep),
                      const SizedBox(width: 3),
                      Text('换一批',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: k.deep)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_targets.isEmpty)
            Text('词库加载后可自动抽取练习词',
                style: TextStyle(fontSize: 12.5, color: k.t3))
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in _targets)
                  KPressable(
                    onTap: () => showWordSheet(
                      context,
                      c.id,
                      onOpenDetail: (id) => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => WordDetailScreen(cardId: id)),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: k.tint,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${c.word} · ${c.zhClean ?? ''}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: k.deep,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _inputCard(KColors k) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.line, width: 0.7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _ctl,
            minLines: 3,
            maxLines: 6,
            style: TextStyle(fontSize: 15, height: 1.5, color: k.text),
            decoration: InputDecoration(
              hintText: '用上面的词写 1–2 句印尼语（例：Saya belajar bahasa Indonesia setiap hari.）',
              hintStyle: TextStyle(fontSize: 13, color: k.faint),
              filled: true,
              fillColor: k.bg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: k.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: k.border),
              ),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            key: const Key('sentence_lab.submit'),
            style: FilledButton.styleFrom(
              backgroundColor: k.brand,
              foregroundColor: k.onbrand,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _submitting ? null : _submit,
            icon: Icon(
              _submitting ? Icons.hourglass_top_rounded : Icons.auto_fix_high_rounded,
              size: 18,
            ),
            label: Text(
              _submitting ? 'AI 逐词批改中…' : 'AI 逐词批改',
              style:
                  const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _diffResultCard(KColors k, SentenceDiffResult res) {
    return Container(
      key: const Key('sentence_lab.diffCard'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.brand.withValues(alpha: 0.45), width: 0.9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '行内修改对比',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: k.deep,
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: k.tint,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '评分 ${res.score}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: k.deep,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (res.diffs.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: k.bg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    for (final seg in res.diffs)
                      if (seg.type == 'del')
                        TextSpan(
                          text: '${seg.text} ',
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.55,
                            color: kRatingForget,
                            backgroundColor:
                                kRatingForget.withValues(alpha: 0.12),
                            decoration: TextDecoration.lineThrough,
                          ),
                        )
                      else if (seg.type == 'add')
                        TextSpan(
                          text: '${seg.text} ',
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.55,
                            fontWeight: FontWeight.w700,
                            color: k.deep,
                            backgroundColor: k.tint,
                          ),
                        )
                      else
                        TextSpan(
                          text: '${seg.text} ',
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.55,
                            color: k.text,
                          ),
                        ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text('地道改写',
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: k.t3)),
          const SizedBox(height: 4),
          SelectableText(
            res.corrected,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              height: 1.45,
              color: k.text,
            ),
          ),
          if (res.notes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('修改说明',
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, color: k.t3)),
            const SizedBox(height: 4),
            for (var i = 0; i < res.notes.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '${i + 1}. ${res.notes[i]}',
                  style: TextStyle(fontSize: 13, height: 1.45, color: k.t2),
                ),
              ),
          ],
          if (res.nativeTip.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: k.tint.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '💡 ${res.nativeTip}',
                style: TextStyle(fontSize: 12.5, height: 1.45, color: k.deep),
              ),
            ),
          ],
          if (_targets.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _saveToCard(res.corrected),
                icon: const Icon(Icons.bookmark_add_outlined, size: 17),
                label: const Text('将地道例句存入词卡'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
