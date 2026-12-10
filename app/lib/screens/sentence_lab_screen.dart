/// 今日词造句与行内红绿 Diff 批改实验室（Android + Web 通用，零新依赖）。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../ai_chat.dart' show AiMessage, aiChatStream;
import '../ai_skill.dart' show kIndoTutorSkill;
import '../app_state.dart';
import '../models.dart';
import '../ratings.dart' show kRatingForget, kRatingKnow;
import '../theme/k_colors.dart';
import '../translation_studio.dart';
import '../widgets/ai_markdown.dart';
import '../widgets/k_polish.dart';
import '../widgets/segmented_pill_bar.dart';
import '../widgets/word_sheet.dart';
import 'ai_settings_screen.dart' show openAiSettings;
import 'word_detail_screen.dart';

class SentenceDiffSegment {
  final String type; // keep | del | add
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

/// 解析 AI 返回的造句批改 JSON（容错去除 Markdown 代码块围栏）。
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
  final int initialTab;

  const SentenceLabScreen({super.key, this.initialTab = 0});

  @override
  State<SentenceLabScreen> createState() => _SentenceLabScreenState();
}

class _SentenceLabScreenState extends State<SentenceLabScreen> {
  final _ctl = TextEditingController();
  final _trCtl = TextEditingController();
  final _customSrcCtl = TextEditingController();

  late int _tab;
  bool _loadingWords = true;
  bool _submitting = false;
  List<WordCard> _pool = const [];
  List<WordCard> _targets = const [];
  SentenceDiffResult? _diff;
  String? _fallbackRaw;
  String? _error;

  // 翻译工坊状态
  TranslateSource _trSource = TranslateSource.curated;
  TranslateLevel? _trLevelFilter;
  bool _trWrongOnly = false;
  int _trIndex = 0;
  bool _showHints = false;
  TranslationProgress _trProgress = const TranslationProgress();
  List<TranslationItem> _learnedItems = const [];
  OfflineTranslationReport? _trOffline;
  AiTranslationEval? _trAiEval;
  String? _trAiRaw;
  String? _trAiError;
  bool _trSubmitting = false;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 2);
    unawaited(_loadTargets());
  }

  @override
  void dispose() {
    _ctl.dispose();
    _trCtl.dispose();
    _customSrcCtl.dispose();
    super.dispose();
  }

  Future<void> _loadTargets() async {
    final db = context.read<AppState>().db;
    final pool = <WordCard>[];
    final seen = <String>{};

    void addAll(List<WordCard> list) {
      for (final c in list) {
        if (c.word.contains(' ')) continue; // 优先单词，方便造句
        if (seen.add(c.id)) pool.add(c);
      }
    }

    try {
      addAll(await db.recentMistakeCards(days: 3, limit: 15));
      addAll(await db.dueCards(limit: 15));
      if (pool.length < 6) {
        addAll(await db.wordsByFilter({'tier': ['t1']}, limit: 30));
      }
      final progRaw = await db.metaGet('translation_progress_v1');
      _trProgress = TranslationProgress.fromJsonString(progRaw);
      final knownSet = <String>{
        for (final c in pool) c.id.toLowerCase(),
      };
      _learnedItems = buildLearnedTranslationItems(pool, knownSet, limit: 25);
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
        title: const Text('造句与翻译工坊'),
        titleTextStyle: mainAppBarTitleStyle(context),
      ),
      body: Column(
        children: [
          SegmentedPillBar(
            activeIndex: _tab,
            labels: const ['自由造句', '汉译印', '印译汉'],
            itemKeys: const [
              ValueKey('lab-tab-sentence'),
              ValueKey('lab-tab-zh2id'),
              ValueKey('lab-tab-id2zh'),
            ],
            onChanged: (i) {
              if (_tab == i) return;
              setState(() {
                _tab = i;
                _clearTrResult();
              });
            },
          ),
          Expanded(
            child: _loadingWords
                ? const KSkeletonPage(key: Key('sentence_lab.skeleton'))
                : _tab == 0
                    ? ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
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
                                    color:
                                        kRatingForget.withValues(alpha: 0.35)),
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
                      )
                    : _buildTranslationTab(
                        k,
                        _tab == 1
                            ? TranslateDirection.zh2id
                            : TranslateDirection.id2zh,
                      ),
          ),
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

  // ==================== 中印双向翻译工坊 ====================

  void _clearTrResult({bool clearInput = false}) {
    _trOffline = null;
    _trAiEval = null;
    _trAiRaw = null;
    _trAiError = null;
    _showHints = false;
    if (clearInput) _trCtl.clear();
  }

  List<TranslationItem> _activeTranslationList() {
    if (_trSource == TranslateSource.learned) {
      return _learnedItems;
    }
    if (_trSource == TranslateSource.custom) {
      return const [];
    }
    return [
      for (final item in kCuratedTranslations)
        if ((_trLevelFilter == null || item.level == _trLevelFilter) &&
            (!_trWrongOnly || _trProgress.wrong.contains(item.id)))
          item,
    ];
  }

  TranslationItem? _currentTranslationItem(List<TranslationItem> list) {
    if (list.isEmpty) return null;
    final idx = _trIndex % list.length;
    return list[idx];
  }

  Future<void> _saveTrProgress(TranslationProgress next) async {
    setState(() => _trProgress = next);
    try {
      await context
          .read<AppState>()
          .db
          .metaSet('translation_progress_v1', next.toJsonString());
    } catch (_) {}
  }

  void _markTranslation(
    TranslationItem item,
    TranslateDirection dir, {
    required bool mastered,
    required int totalCount,
  }) {
    final nextDone = {..._trProgress.done};
    final nextWrong = {..._trProgress.wrong};
    if (mastered) {
      nextDone.add(item.id);
      nextWrong.remove(item.id);
    } else {
      nextWrong.add(item.id);
    }
    final next = _trProgress.copyWith(
      done: nextDone,
      wrong: nextWrong,
      zh2idCount:
          dir == TranslateDirection.zh2id ? _trProgress.zh2idCount + 1 : null,
      id2zhCount:
          dir == TranslateDirection.id2zh ? _trProgress.id2zhCount + 1 : null,
    );
    unawaited(_saveTrProgress(next));
    setState(() {
      if (totalCount > 1) {
        _trIndex = (_trIndex + 1) % totalCount;
      }
      _clearTrResult(clearInput: true);
    });
  }

  void _checkOffline(TranslationItem item, TranslateDirection dir) {
    final userText = _trCtl.text.trim();
    if (userText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(dir == TranslateDirection.zh2id
                ? '先写一句印尼语译文再核对'
                : '先写一句中文译文再核对')),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    final report = evaluateOfflineTranslation(item, userText, dir);
    setState(() {
      _trOffline = report;
      _trAiError = null;
    });
  }

  Future<void> _checkWithAi(
    TranslationItem? item,
    TranslateDirection dir,
  ) async {
    final userText = _trCtl.text.trim();
    if (userText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('先写下你的译文再提交 AI 批改')),
      );
      return;
    }
    final srcText = _trSource == TranslateSource.custom
        ? _customSrcCtl.text.trim()
        : (dir == TranslateDirection.zh2id ? item?.zh : item?.idFormal) ?? '';
    if (srcText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先输入需要翻译的原句')),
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
      _trSubmitting = true;
      _trAiEval = null;
      _trAiRaw = null;
      _trAiError = null;
    });

    final dirLabel =
        dir == TranslateDirection.zh2id ? '汉译印（中文 → 印尼语）' : '印译汉（印尼语 → 中文）';
    final refHint = item == null ? '' : '\n参考译文（仅供对齐语义）：${dir == TranslateDirection.zh2id ? item.idFormal : item.zh}';
    final prompt = '''请作为资深印尼语教学老师，批改中文母语者的 $dirLabel 练习。
原句：$srcText$refHint
学生译文：$userText

请严格只返回一个 JSON 对象（不要多余开场白），格式如下：
{
  "score": 0到100的整数,
  "dims": {
    "accuracy": 0到100（语义准确度）,
    "grammar": 0到100（语法词缀与语序）,
    "register": 0到100（正式/口语语域得体度）,
    "naturalness": 0到100（地道自然度）
  },
  "corrected": "最自然的参考译文（汉译印给标准书面 baku 版，印译汉给地道中文）",
  "casual_alt": "汉译印时附一句日常口语版（sehari-hari）；印译汉可留空字符串",
  "diffs": [
    {"type": "keep", "text": "保留片段"},
    {"type": "del", "text": "学生原译文中需修改的片段"},
    {"type": "add", "text": "对应替换或补充的地道片段"}
  ],
  "notes": ["用中文逐条说明为什么这样改（指出词缀、语态 di-/meN-、介词或中式表达问题）"],
  "native_tip": "一句话地道表达或商务礼貌提示"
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
      final parsed = parseTranslationEvalJson(raw);
      if (!mounted) return;
      setState(() {
        _trSubmitting = false;
        if (parsed != null) {
          _trAiEval = parsed;
        } else {
          _trAiRaw = raw;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _trSubmitting = false;
        _trAiError = 'AI 批改失败：$e';
      });
    }
  }

  String _levelLabel(TranslateLevel lv) => switch (lv) {
        TranslateLevel.beginner => '初级',
        TranslateLevel.intermediate => '中级',
        TranslateLevel.advanced => '进阶',
      };

  Widget _buildTranslationTab(KColors k, TranslateDirection dir) {
    final list = _activeTranslationList();
    final item = _currentTranslationItem(list);
    final isZh2Id = dir == TranslateDirection.zh2id;
    final doneCount = _trProgress.done.length;
    final wrongCount = _trProgress.wrong.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        // 1. 题源选择与进度摘要
        Row(
          children: [
            _sourceChip(k, TranslateSource.curated, '分级精编'),
            const SizedBox(width: 6),
            _sourceChip(k, TranslateSource.learned, '已学词 i+1'),
            const SizedBox(width: 6),
            _sourceChip(k, TranslateSource.custom, '自由粘贴'),
            const Spacer(),
            Text(
              '已掌握 $doneCount/${kCuratedTranslations.length}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: k.t2,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        if (_trSource == TranslateSource.curated) ...[
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _filterChip(k, '全部', !_trWrongOnly && _trLevelFilter == null,
                    () {
                  setState(() {
                    _trWrongOnly = false;
                    _trLevelFilter = null;
                    _trIndex = 0;
                    _clearTrResult(clearInput: true);
                  });
                }),
                const SizedBox(width: 6),
                for (final lv in TranslateLevel.values) ...[
                  _filterChip(
                      k,
                      _levelLabel(lv),
                      !_trWrongOnly && _trLevelFilter == lv,
                      () {
                    setState(() {
                      _trWrongOnly = false;
                      _trLevelFilter = lv;
                      _trIndex = 0;
                      _clearTrResult(clearInput: true);
                    });
                  }),
                  const SizedBox(width: 6),
                ],
                _filterChip(
                  k,
                  '错题本 ($wrongCount)',
                  _trWrongOnly,
                  () {
                    setState(() {
                      _trWrongOnly = !_trWrongOnly;
                      _trIndex = 0;
                      _clearTrResult(clearInput: true);
                    });
                  },
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),

        // 2. 题干卡 / 自由粘贴源句
        if (_trSource == TranslateSource.custom)
          _customSourceCard(k, isZh2Id)
        else if (item == null)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: k.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: k.line, width: 0.7),
            ),
            child: Column(
              children: [
                Text(
                  _trWrongOnly
                      ? '错题本目前为空，做得不错！'
                      : '暂无可用的已学词双语例句，可以先背几张卡片或切换「分级精编」。',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.5, color: k.t2, height: 1.5),
                ),
              ],
            ),
          )
        else
          _translationPromptCard(k, item, dir, list.length),

        if (_trSource == TranslateSource.custom || item != null) ...[
          const SizedBox(height: 12),
          _translationInputCard(k, item, dir),
        ],

        if (_trAiError != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: kRatingForget.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kRatingForget.withValues(alpha: 0.35)),
            ),
            child: Text(_trAiError!,
                style: const TextStyle(fontSize: 13, color: kRatingForget)),
          ),
        ],

        if (_trOffline != null && item != null) ...[
          const SizedBox(height: 14),
          _offlineReportCard(k, item, dir, _trOffline!, list.length),
        ],

        if (_trAiEval != null) ...[
          const SizedBox(height: 14),
          _aiTranslationEvalCard(k, _trAiEval!, dir),
        ] else if (_trAiRaw != null && _trAiRaw!.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: k.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: k.border, width: 0.7),
            ),
            child: AiMarkdown(_trAiRaw!),
          ),
        ],
      ],
    );
  }

  Widget _sourceChip(KColors k, TranslateSource src, String label) {
    final active = _trSource == src;
    return GestureDetector(
      key: ValueKey('tr-src-${src.name}'),
      onTap: () {
        if (_trSource == src) return;
        setState(() {
          _trSource = src;
          _trIndex = 0;
          _clearTrResult(clearInput: true);
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? k.brand : k.surface,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: active ? k.brand : k.line, width: 0.7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: active ? k.onbrand : k.t2,
          ),
        ),
      ),
    );
  }

  Widget _filterChip(
    KColors k,
    String label,
    bool active,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: active ? k.tint : k.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: active ? k.deep.withValues(alpha: 0.4) : k.line,
              width: 0.7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: active ? k.deep : k.t2,
          ),
        ),
      ),
    );
  }

  Widget _customSourceCard(KColors k, bool isZh2Id) {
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
          Text(
            isZh2Id ? '输入或粘贴中文原句' : '输入或粘贴印尼语原句',
            style: TextStyle(
                fontSize: 12.5, fontWeight: FontWeight.w700, color: k.deep),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _customSrcCtl,
            minLines: 2,
            maxLines: 4,
            style: TextStyle(fontSize: 14, color: k.text, height: 1.45),
            decoration: InputDecoration(
              hintText: isZh2Id
                  ? '例如：麻烦把修改后的报价单今天下午发给我。'
                  : '例如：Mohon kirimkan penawaran harga terbaru sebelum sore ini.',
              hintStyle: TextStyle(fontSize: 13, color: k.faint),
              filled: true,
              fillColor: k.bg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: k.border, width: 0.6),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: k.border, width: 0.6),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _translationPromptCard(
    KColors k,
    TranslationItem item,
    TranslateDirection dir,
    int total,
  ) {
    final isZh2Id = dir == TranslateDirection.zh2id;
    final isDone = _trProgress.done.contains(item.id);
    final isWrong = _trProgress.wrong.contains(item.id);
    final pos = (_trIndex % total) + 1;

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
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: k.tint,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${_levelLabel(item.level)} · ${item.topic}',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: k.deep),
                ),
              ),
              if (isDone) ...[
                const SizedBox(width: 6),
                const Text('已掌握',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: kRatingKnow)),
              ] else if (isWrong) ...[
                const SizedBox(width: 6),
                const Text('错题',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: kRatingForget)),
              ],
              const Spacer(),
              Text(
                '$pos/$total',
                style: TextStyle(
                  fontSize: 12,
                  color: k.t3,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () {
                  setState(() {
                    if (total > 1) _trIndex = (_trIndex + 1) % total;
                    _clearTrResult(clearInput: true);
                  });
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.skip_next_rounded, size: 17, color: k.deep),
                    Text('下一题',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: k.deep)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SelectableText(
            isZh2Id ? item.zh : item.idFormal,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              height: 1.5,
              color: k.text,
            ),
          ),
          if (item.hints.isNotEmpty) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () => setState(() => _showHints = !_showHints),
              child: Row(
                children: [
                  Icon(
                    _showHints
                        ? Icons.visibility_off_outlined
                        : Icons.lightbulb_outline_rounded,
                    size: 15,
                    color: k.deep,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _showHints ? '收起核心词提示' : '核心词提示（点词可查义）',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: k.deep),
                  ),
                ],
              ),
            ),
            if (_showHints) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final h in item.hints)
                    KPressable(
                      onTap: () => showWordSheet(
                        context,
                        h.toLowerCase(),
                        onOpenDetail: (id) => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => WordDetailScreen(cardId: id)),
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: k.bg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: k.line, width: 0.7),
                        ),
                        child: Text(
                          h,
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: k.text),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _translationInputCard(
    KColors k,
    TranslationItem? item,
    TranslateDirection dir,
  ) {
    final isZh2Id = dir == TranslateDirection.zh2id;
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
          Text(
            isZh2Id ? '你的印尼语译文' : '你的中文译文',
            style: TextStyle(
                fontSize: 12.5, fontWeight: FontWeight.w700, color: k.text),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('tr-input'),
            controller: _trCtl,
            minLines: 2,
            maxLines: 5,
            style: TextStyle(fontSize: 14.5, color: k.text, height: 1.45),
            decoration: InputDecoration(
              hintText: isZh2Id
                  ? '输入印尼语翻译（不区分大小写，离线 chrF++ 即可评分）…'
                  : '输入中文翻译，核对参考译文与考点…',
              hintStyle: TextStyle(fontSize: 13, color: k.faint),
              filled: true,
              fillColor: k.bg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: k.border, width: 0.6),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: k.border, width: 0.6),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (_trSource != TranslateSource.custom && item != null) ...[
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: FilledButton.icon(
                      key: const ValueKey('tr-check-offline'),
                      style: FilledButton.styleFrom(
                        backgroundColor: k.brand,
                        foregroundColor: k.onbrand,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () => _checkOffline(item, dir),
                      icon: const Icon(Icons.fact_check_outlined, size: 18),
                      label: const Text('核对参考译文',
                          style: TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton.icon(
                    key: const ValueKey('tr-check-ai'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: k.deep,
                      side: BorderSide(color: k.deep.withValues(alpha: 0.45)),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed:
                        _trSubmitting ? null : () => _checkWithAi(item, dir),
                    icon: _trSubmitting
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.auto_awesome_rounded, size: 17),
                    label: Text(_trSubmitting ? '批改中…' : 'AI 深度批改',
                        style: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _diffRichText(
      KColors k, List<TranslationDiffSeg> diffs, bool isChinese) {
    final sep = isChinese ? '' : ' ';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: k.bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            for (final seg in diffs)
              if (seg.type == 'del')
                TextSpan(
                  text: '${seg.text}$sep',
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.55,
                    color: kRatingForget,
                    decoration: TextDecoration.lineThrough,
                    backgroundColor: kRatingForget.withValues(alpha: 0.12),
                  ),
                )
              else if (seg.type == 'add')
                TextSpan(
                  text: '${seg.text}$sep',
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.55,
                    fontWeight: FontWeight.w700,
                    color: k.deep,
                    backgroundColor: k.tint,
                  ),
                )
              else
                TextSpan(
                  text: '${seg.text}$sep',
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.55,
                    color: k.text,
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _offlineReportCard(
    KColors k,
    TranslationItem item,
    TranslateDirection dir,
    OfflineTranslationReport r,
    int totalCount,
  ) {
    final isZh2Id = dir == TranslateDirection.zh2id;
    final scoreInt = r.chrfScore.round();
    final scoreColor = scoreInt >= 75
        ? k.deep
        : (scoreInt >= 50 ? const Color(0xFFB7791F) : kRatingForget);

    return Container(
      key: const ValueKey('tr-offline-report'),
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
                '离线对比结果（chrF++）',
                style: TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w700, color: k.text),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: scoreColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$scoreInt 分',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: scoreColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          if (r.diffs.isNotEmpty) ...[
            const SizedBox(height: 10),
            _diffRichText(k, r.diffs, !isZh2Id),
          ],
          if (r.stemVoiceHints.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final h in r.stemVoiceHints)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('• $h',
                    style: const TextStyle(
                        fontSize: 12.5, height: 1.45, color: kRatingForget)),
              ),
          ],
          const SizedBox(height: 12),
          Text(
            isZh2Id ? '标准书面参考（baku）' : '参考中文译文',
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: k.t3),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SelectableText(
                  isZh2Id ? item.idFormal : item.zh,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.45,
                      color: k.text),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.copy_rounded, size: 17, color: k.t3),
                onPressed: () async {
                  await Clipboard.setData(
                      ClipboardData(text: isZh2Id ? item.idFormal : item.zh));
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('已复制参考译文')));
                  }
                },
              ),
            ],
          ),
          if (isZh2Id && item.idCasual.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('日常口语参考（sehari-hari）',
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, color: k.t3)),
            const SizedBox(height: 4),
            SelectableText(
              item.idCasual,
              style: TextStyle(fontSize: 14, height: 1.45, color: k.t2),
            ),
          ],
          if (item.grammarPoint.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: k.tint.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '📌 考点：${item.grammarPoint}',
                style: TextStyle(fontSize: 12.5, height: 1.45, color: k.deep),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _markTranslation(item, dir,
                      mastered: false, totalCount: totalCount),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kRatingForget,
                    side: BorderSide(
                        color: kRatingForget.withValues(alpha: 0.45)),
                  ),
                  child: const Text('记入错题 · 下一题'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => _markTranslation(item, dir,
                      mastered: true, totalCount: totalCount),
                  style: FilledButton.styleFrom(
                    backgroundColor: k.brand,
                    foregroundColor: k.onbrand,
                  ),
                  child: const Text('已掌握 · 下一题'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _aiTranslationEvalCard(
    KColors k,
    AiTranslationEval res,
    TranslateDirection dir,
  ) {
    final isZh2Id = dir == TranslateDirection.zh2id;
    final scoreColor = res.score >= 80
        ? k.deep
        : (res.score >= 60 ? const Color(0xFFB7791F) : kRatingForget);

    Widget dimPill(String label, int val) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
            decoration: BoxDecoration(
              color: k.bg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              children: [
                Text(label, style: TextStyle(fontSize: 11, color: k.t3)),
                const SizedBox(height: 2),
                Text(
                  '$val',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: k.text,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        );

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
              Text('AI 四维精批',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700, color: k.text)),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: scoreColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${res.score} 分',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: scoreColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              dimPill('准确', res.accuracy),
              const SizedBox(width: 6),
              dimPill('语法', res.grammar),
              const SizedBox(width: 6),
              dimPill('语域', res.register),
              const SizedBox(width: 6),
              dimPill('地道', res.naturalness),
            ],
          ),
          if (res.diffs.isNotEmpty) ...[
            const SizedBox(height: 10),
            _diffRichText(k, res.diffs, !isZh2Id),
          ],
          const SizedBox(height: 12),
          Text(isZh2Id ? '推荐书面译文（baku）' : '推荐中文译文',
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: k.t3)),
          const SizedBox(height: 4),
          SelectableText(
            res.corrected,
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                height: 1.45,
                color: k.text),
          ),
          if (isZh2Id && res.casualAlt.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('日常口语说法',
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, color: k.t3)),
            const SizedBox(height: 4),
            SelectableText(
              res.casualAlt,
              style: TextStyle(fontSize: 14, height: 1.45, color: k.t2),
            ),
          ],
          if (res.notes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('逐条批注',
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, color: k.t3)),
            const SizedBox(height: 4),
            for (var i = 0; i < res.notes.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('${i + 1}. ${res.notes[i]}',
                    style: TextStyle(fontSize: 13, height: 1.45, color: k.t2)),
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
        ],
      ),
    );
  }
}
