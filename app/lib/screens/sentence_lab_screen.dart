/// 今日词造句与行内红绿 Diff 批改实验室（Android + Web 通用，零新依赖）。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../ai_chat.dart' show AiMessage, aiChatStream;
import '../ai_polish_rag.dart';
import '../app_state.dart';
import '../audio.dart';
import '../models.dart';
import '../ratings.dart' show kRatingForget, kRatingKnow;
import '../theme/k_colors.dart';
import '../translation_studio.dart';
import '../vocab_recycle.dart';
import '../widgets/ai_markdown.dart';
import '../widgets/k_polish.dart';
import '../widgets/segmented_pill_bar.dart';
import '../widgets/tappable_text.dart';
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
  int? _trStageFilter; // null = 全部，1..6 = SKL BIPA 1..6
  bool _trDueOnly = false;
  bool _trWrongOnly = false;
  bool _trRecentOnly = false;
  bool _trVoiceOnly = false;
  RecentVocabMatcher _recentMatcher = RecentVocabMatcher.empty;
  bool _retrievalMode = false;
  int _trIndex = 0;
  bool _showHints = false;
  bool _showChunks = false;
  bool _usedFallbackStarter = false;
  bool _speakingSentence = false;
  final Map<String, String> _drafts = {};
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
      try {
        final recent = await db.recentStudiedCards(days: 7, limit: 80);
        _recentMatcher = RecentVocabMatcher.fromCards(recent);
      } catch (_) {}

      // 真实 SRS 已掌握词库查询，不再拿错题/到期词冒充已学词
      final srsIds = await db.learnedWordIds();
      var learnedPool = await db.learnedCardsWithExamples(limit: 60);
      if (learnedPool.isEmpty) {
        _usedFallbackStarter = true;
        learnedPool = pool;
      } else {
        _usedFallbackStarter = false;
      }
      final knownSet = srsIds.isNotEmpty
          ? srsIds
          : {for (final c in pool) c.id.toLowerCase()};
      _learnedItems =
          buildLearnedTranslationItems(learnedPool, knownSet, limit: 25);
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
    final refCtx = buildLocalPolishContext(
      queryText: text,
      extraSignals: const ['造句', '词缀', '语态'],
      maxChars: 800,
    );
    final refBlock = refCtx.isEmpty
        ? ''
        : '\n【内置印尼语参考规范（请对照把关，勿提书名）】\n$refCtx\n';
    final prompt = '''请批改下面这句中文母语者写的印尼语造句。
目标参考词：$targetWords$refBlock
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
        system: kSentencePolishSystemPrompt,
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
              _saveDraftForCurrent();
              setState(() {
                _tab = i;
                _clearTrResult();
                _restoreDraftForCurrent();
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

  // ==================== 中印双向翻译工坊（90+ 达标升级版）====================

  TranslateDirection get _activeDir =>
      _tab == 1 ? TranslateDirection.zh2id : TranslateDirection.id2zh;

  void _clearTrResult({bool clearInput = false}) {
    _trOffline = null;
    _trAiEval = null;
    _trAiRaw = null;
    _trAiError = null;
    _showHints = false;
    _showChunks = false;
    _retrievalMode = false;
    if (clearInput) _trCtl.clear();
  }

  void _startRetrievalRetry() {
    setState(() {
      _trOffline = null;
      _trAiEval = null;
      _trAiRaw = null;
      _trAiError = null;
      _trCtl.clear();
      _retrievalMode = true;
    });
  }

  String _draftKey(TranslateDirection dir, TranslationItem? item) => item == null
      ? '${dir.name}:custom'
      : '${dir.name}:${_trSource.name}:${item.id}';

  void _saveDraftForCurrent() {
    if (_tab == 0) return;
    final dir = _activeDir;
    final list = _activeTranslationList(dir);
    final item = _currentTranslationItem(list);
    final key = _draftKey(dir, item);
    final text = _trCtl.text;
    if (text.trim().isEmpty) {
      _drafts.remove(key);
    } else {
      _drafts[key] = text;
    }
  }

  void _restoreDraftForCurrent() {
    if (_tab == 0) return;
    final dir = _activeDir;
    final list = _activeTranslationList(dir);
    final item = _currentTranslationItem(list);
    final key = _draftKey(dir, item);
    _trCtl.text = _drafts[key] ?? '';
  }

  List<TranslationItem> _activeTranslationList([TranslateDirection? dir]) {
    final d = dir ?? _activeDir;
    if (_trSource == TranslateSource.learned) {
      return _learnedItems;
    }
    if (_trSource == TranslateSource.custom) {
      return const [];
    }
    if (_trVoiceOnly) {
      return kVoiceFocusDrills;
    }
    final wrongSet = _trProgress.wrongFor(d);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final basePool = (_trWrongOnly || _trDueOnly || _trRecentOnly)
        ? const [...kCuratedTranslations, ...kVoiceFocusDrills]
        : kCuratedTranslations;
    final filtered = [
      for (final item in basePool)
        if ((_trStageFilter == null ||
                stageNumberOfItem(item) == _trStageFilter) &&
            (!_trWrongOnly || wrongSet.contains(item.id)) &&
            (!_trDueOnly || _trProgress.isDueReview(d, item.id, nowMs)) &&
            (!_trRecentOnly || _recentMatcher.hasMatch(item.idFormal)))
          item,
    ];
    if ((_trWrongOnly || _trDueOnly) && filtered.length > 1) {
      // 待复习/错题本按间隔到期优先排序
      filtered.sort((a, b) {
        final da = _trProgress.isDueReview(d, a.id, nowMs) ? 0 : 1;
        final db = _trProgress.isDueReview(d, b.id, nowMs) ? 0 : 1;
        return da.compareTo(db);
      });
    }
    return filtered;
  }

  TranslationItem? _currentTranslationItem(List<TranslationItem> list) {
    if (list.isEmpty) return null;
    final idx = _trIndex % list.length;
    return list[idx];
  }

  void _goToIndex(int nextIndex, int total) {
    if (total <= 0) return;
    _saveDraftForCurrent();
    setState(() {
      _trIndex = ((nextIndex % total) + total) % total;
      _clearTrResult();
      _restoreDraftForCurrent();
    });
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
    int? score,
    bool isAi = false,
  }) {
    if (mastered) {
      final ok = isAi
          ? (score != null && score >= 65)
          : (_trOffline != null &&
              !_trOffline!.polarityMismatch &&
              _trOffline!.chrfScore >= 60);
      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('请先完成评估且得分 ≥ 60（AI ≥ 65）、无极性反转后再记为「已掌握」'),
          ),
        );
        return;
      }
    }
    final removedFromFilter = (_trDueOnly || _trWrongOnly) && mastered;
    final next = _trProgress.recordResult(
      dir,
      item.id,
      mastered: mastered,
      userText: _trCtl.text.trim(),
      score: score,
      isAi: isAi,
    );
    _drafts.remove(_draftKey(dir, item));
    unawaited(_saveTrProgress(next));
    setState(() {
      final newLen =
          removedFromFilter ? math.max(0, totalCount - 1) : totalCount;
      if (newLen == 0) {
        _trIndex = 0;
      } else if (removedFromFilter) {
        _trIndex = _trIndex.clamp(0, newLen - 1);
      } else if (newLen > 1) {
        _trIndex = (_trIndex + 1) % newLen;
      } else {
        _trIndex = 0;
      }
      _clearTrResult(clearInput: true);
      _restoreDraftForCurrent();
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
    final signals = <String>[
      for (final e in report.eydIssues) '${e.rule}: ${e.matched}',
      ...report.stemVoiceHints,
      if (report.polarityMismatch) '否定极性偏差',
      if (report.registerWarning != null && report.registerWarning!.isNotEmpty)
        report.registerWarning!,
      if (report.missedTokens.isNotEmpty)
        '遗漏关键词：${report.missedTokens.take(2).join("、")}',
    ];
    if (signals.isNotEmpty) {
      unawaited(
        context
            .read<AppState>()
            .recordLearnerSignals(signals, source: 'translation'),
      );
    }
  }

  Future<void> _speakIndonesianText(String idText) async {
    if (_speakingSentence) return;
    final words = idText
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9éê\s-]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(22)
        .toList();
    if (words.isEmpty) return;

    setState(() => _speakingSentence = true);
    try {
      final parts = <String>[];
      for (final w in words) {
        final p = await AudioService.instance.resolveBuiltInAudio(w);
        if (p != null) parts.add(p);
      }
      if (parts.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('该句暂无可拼接的内置词库语音')),
          );
        }
        return;
      }
      await AudioService.instance.playParts(parts);
    } finally {
      if (mounted) setState(() => _speakingSentence = false);
    }
  }

  Future<void> _saveTranslationNoteToCard(
    TranslationItem item,
    String idSentence,
    String zhSentence,
  ) async {
    final db = context.read<AppState>().db;
    WordCard? target;
    if (item.sourceWordId != null) {
      target = await db.getWord(item.sourceWordId!);
    }
    if (target == null) {
      for (final k in [...item.hints, ...item.keyTokensId]) {
        final c = await db.getWord(k.toLowerCase());
        if (c != null) {
          target = c;
          break;
        }
      }
    }
    if (target == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('未找到对应的词卡，可点击句中单词单独加入记忆')),
        );
      }
      return;
    }
    final norm = idSentence.trim().toLowerCase();
    if (target.examples.any((e) => e.text.trim().toLowerCase() == norm)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('「${target.word}」里已有这句例句')),
        );
      }
      return;
    }
    await db.saveExamples(target.id, [
      ...target.examples,
      WordExample(text: idSentence.trim(), zh: zhSentence.trim()),
    ]);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已将翻译例句存入「${target.word}」词卡')),
      );
    }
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
    final regLabel = item == null
        ? '标准书面语 baku'
        : switch (item.targetRegister) {
            'casual' => '日常口语 sehari-hari',
            'neutral' => '书面/口语皆可',
            _ => '标准书面 baku',
          };
    final refHint = item == null
        ? ''
        : '\n参考译文（仅供对齐语义）：${dir == TranslateDirection.zh2id ? item.idFormal : item.zh}';

    var localEydHint = '';
    if (dir == TranslateDirection.zh2id) {
      final issues = runEydVDiagnostics(userText);
      if (issues.isNotEmpty) {
        final lines = issues
            .map((e) => '- [${e.rule}] ${e.matched} → ${e.suggestion}')
            .join('\n');
        localEydHint = '\n本地 EYD V 预检已发现以下硬伤（务必核查并纳入批注）：\n$lines';
      }
    }

    final trRefCtx = buildLocalPolishContext(
      queryText: dir == TranslateDirection.zh2id ? userText : srcText,
      extraSignals: [dirLabel, regLabel, '语态', '标准词'],
      maxChars: 800,
    );
    final trRefBlock = trRefCtx.isEmpty
        ? ''
        : '\n【内置印尼语参考规范（请对照把关，勿提书名）】\n$trRefCtx\n';

    final prompt = '''请作为资深印尼语教学老师与 MQM 翻译评审，批改中文母语者的 $dirLabel 练习。
目标语域：$regLabel
原句：$srcText$refHint$localEydHint$trRefBlock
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
  "mqm_issues": [
    {
      "category": "准确|漏译|词缀语法|语态|语域|EYD拼写|地道度",
      "severity": "major|minor",
      "span": "原译文中有问题的片段",
      "fix": "建议修改为",
      "reason": "简短中文原因"
    }
  ],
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
        system: kSentencePolishSystemPrompt,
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
        TranslateLevel.passage => '微语篇',
      };

  String _registerLabel(String reg) => switch (reg) {
        'casual' => '口语',
        'neutral' => '书面/口语均可',
        _ => '标准书面 baku',
      };

  Future<void> _openJumpSheet(
    KColors k,
    List<TranslationItem> list,
    TranslateDirection dir,
  ) async {
    final doneSet = _trProgress.doneFor(dir);
    final wrongSet = _trProgress.wrongFor(dir);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: k.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('选题跳转（共 ${list.length} 题）',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: k.text)),
                  const Spacer(),
                  Text('绿=已掌握 · 红=错题',
                      style: TextStyle(fontSize: 11.5, color: k.t3)),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < list.length; i++)
                        GestureDetector(
                          onTap: () {
                            Navigator.pop(ctx);
                            _goToIndex(i, list.length);
                          },
                          child: Container(
                            width: 42,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: i == (_trIndex % list.length)
                                  ? k.brand
                                  : (doneSet.contains(list[i].id)
                                      ? kRatingKnow.withValues(alpha: 0.14)
                                      : (wrongSet.contains(list[i].id)
                                          ? kRatingForget.withValues(
                                              alpha: 0.14)
                                          : k.bg)),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: i == (_trIndex % list.length)
                                    ? k.brand
                                    : (doneSet.contains(list[i].id)
                                        ? kRatingKnow.withValues(alpha: 0.45)
                                        : (wrongSet.contains(list[i].id)
                                            ? kRatingForget.withValues(
                                                alpha: 0.45)
                                            : k.line)),
                              ),
                            ),
                            child: Text(
                              '${i + 1}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: i == (_trIndex % list.length)
                                    ? k.onbrand
                                    : (doneSet.contains(list[i].id)
                                        ? kRatingKnow
                                        : (wrongSet.contains(list[i].id)
                                            ? kRatingForget
                                            : k.text)),
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTranslationTab(KColors k, TranslateDirection dir) {
    final list = _activeTranslationList(dir);
    final item = _currentTranslationItem(list);
    final isZh2Id = dir == TranslateDirection.zh2id;
    final doneSet = _trProgress.doneFor(dir);
    final wrongSet = _trProgress.wrongFor(dir);

    final sourceIds = _trSource == TranslateSource.curated
        ? {for (final x in kCuratedTranslations) x.id}
        : (_trSource == TranslateSource.learned
            ? {for (final x in _learnedItems) x.id}
            : const <String>{});
    final masteredCount = doneSet.intersection(sourceIds).length;
    final totalSourceCount = sourceIds.length;
    final wrongCount = wrongSet.length;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final dueCount = _trProgress.dueReviewCount(
      dir,
      [for (final x in kCuratedTranslations) x.id],
      nowMs,
    );
    final activeStage = _trStageFilter == null
        ? null
        : kBipaStages.firstWhere((s) => s.number == _trStageFilter);
    final stageDoneCount = activeStage == null
        ? 0
        : itemsInBipaStage(activeStage.number)
            .where((x) => doneSet.contains(x.id))
            .length;
    final stageTotalCount =
        activeStage == null ? 0 : itemsInBipaStage(activeStage.number).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        // 1. 题源选择与当前方向精确进度摘要
        Row(
          children: [
            _sourceChip(k, TranslateSource.curated, '分级精编'),
            const SizedBox(width: 6),
            _sourceChip(k, TranslateSource.learned, '已学词 i+1'),
            const SizedBox(width: 6),
            _sourceChip(k, TranslateSource.custom, '自由粘贴'),
            const Spacer(),
            if (_trSource != TranslateSource.custom)
              Text(
                '已掌握 $masteredCount/$totalSourceCount',
                key: const ValueKey('tr-mastered-count'),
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
                _filterChip(
                    k,
                    '全部',
                    !_trWrongOnly &&
                        !_trDueOnly &&
                        !_trRecentOnly &&
                        !_trVoiceOnly &&
                        _trStageFilter == null, () {
                  _saveDraftForCurrent();
                  setState(() {
                    _trWrongOnly = false;
                    _trDueOnly = false;
                    _trRecentOnly = false;
                    _trVoiceOnly = false;
                    _trStageFilter = null;
                    _trIndex = 0;
                    _clearTrResult();
                    _restoreDraftForCurrent();
                  });
                }),
                const SizedBox(width: 6),
                _filterChip(
                  k,
                  '语态转换 (${kVoiceFocusDrills.length})',
                  _trVoiceOnly,
                  () {
                    _saveDraftForCurrent();
                    setState(() {
                      _trVoiceOnly = !_trVoiceOnly;
                      if (_trVoiceOnly) {
                        _trWrongOnly = false;
                        _trDueOnly = false;
                        _trRecentOnly = false;
                        _trStageFilter = null;
                      }
                      _trIndex = 0;
                      _clearTrResult();
                      _restoreDraftForCurrent();
                    });
                  },
                ),
                const SizedBox(width: 6),
                for (final st in kBipaStages) ...[
                  _filterChip(
                      k,
                      st.bipaCode,
                      !_trWrongOnly &&
                          !_trDueOnly &&
                          !_trRecentOnly &&
                          !_trVoiceOnly &&
                          _trStageFilter == st.number, () {
                    _saveDraftForCurrent();
                    setState(() {
                      _trWrongOnly = false;
                      _trDueOnly = false;
                      _trRecentOnly = false;
                      _trVoiceOnly = false;
                      _trStageFilter = st.number;
                      _trIndex = 0;
                      _clearTrResult();
                      _restoreDraftForCurrent();
                    });
                  }),
                  const SizedBox(width: 6),
                ],
                _filterChip(
                  k,
                  '待复习 ($dueCount)',
                  _trDueOnly,
                  () {
                    _saveDraftForCurrent();
                    setState(() {
                      _trDueOnly = !_trDueOnly;
                      if (_trDueOnly) {
                        _trWrongOnly = false;
                        _trRecentOnly = false;
                        _trVoiceOnly = false;
                      }
                      _trIndex = 0;
                      _clearTrResult();
                      _restoreDraftForCurrent();
                    });
                  },
                ),
                const SizedBox(width: 6),
                _filterChip(
                  k,
                  '错题本 ($wrongCount)',
                  _trWrongOnly,
                  () {
                    _saveDraftForCurrent();
                    setState(() {
                      _trWrongOnly = !_trWrongOnly;
                      if (_trWrongOnly) {
                        _trDueOnly = false;
                        _trRecentOnly = false;
                        _trVoiceOnly = false;
                      }
                      _trIndex = 0;
                      _clearTrResult();
                      _restoreDraftForCurrent();
                    });
                  },
                ),
                if (_recentMatcher.isNotEmpty) ...[
                  () {
                    final rc = const [
                      ...kCuratedTranslations,
                      ...kVoiceFocusDrills,
                    ].where((e) => _recentMatcher.hasMatch(e.idFormal)).length;
                    if (rc == 0) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: _filterChip(
                        k,
                        '含在学词 ($rc)',
                        _trRecentOnly,
                        () {
                          _saveDraftForCurrent();
                          setState(() {
                            _trRecentOnly = !_trRecentOnly;
                            if (_trRecentOnly) {
                              _trDueOnly = false;
                              _trWrongOnly = false;
                              _trVoiceOnly = false;
                              _trStageFilter = null;
                            }
                            _trIndex = 0;
                            _clearTrResult();
                            _restoreDraftForCurrent();
                          });
                        },
                      ),
                    );
                  }(),
                ],
              ],
            ),
          ),
          if (activeStage != null) ...[
            const SizedBox(height: 8),
            Container(
              key: const ValueKey('tr-stage-card'),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: k.tint.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: k.deep.withValues(alpha: 0.18)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '${activeStage.bipaCode} · CEFR ${activeStage.cefr} · ${activeStage.title}',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: k.deep),
                      ),
                      const Spacer(),
                      Text(
                        '$stageDoneCount/$stageTotalCount',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: k.deep,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: stageTotalCount == 0
                          ? 0
                          : stageDoneCount / stageTotalCount,
                      minHeight: 4,
                      color: k.brand,
                      backgroundColor: k.surface,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    activeStage.goal,
                    style: TextStyle(fontSize: 11.5, color: k.t2, height: 1.35),
                  ),
                ],
              ),
            ),
          ],
        ] else if (_trSource == TranslateSource.learned &&
            _usedFallbackStarter) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: k.tint.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '当前尚未有 SRS 学习记录，已为你展示基础高频示例句；背词后会自动切换为你的已学词 i+1 例句。',
              style: TextStyle(fontSize: 11.5, color: k.deep, height: 1.4),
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
                  _trDueOnly
                      ? '当前暂无到期待复习题目，太棒了！'
                      : (_trWrongOnly
                          ? '该方向错题本目前为空，做得不错！'
                          : '暂无可用的已学词双语例句，可以先背几张卡片或切换「分级精编」。'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.5, color: k.t2, height: 1.5),
                ),
              ],
            ),
          )
        else
          _translationPromptCard(k, item, dir, list),

        if (_trSource == TranslateSource.custom || item != null) ...[
          if (_retrievalMode) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: k.mFair.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: k.mFair.withValues(alpha: 0.4)),
              ),
              child: const Text(
                '🔁 巩固回译中：参考答案已遮盖，请凭记忆重新写出译文（提取练习）',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFB7791F)),
              ),
            ),
          ],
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
          _aiTranslationEvalCard(k, item, _trAiEval!, dir, list.length),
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
        _saveDraftForCurrent();
        setState(() {
          _trSource = src;
          _trIndex = 0;
          _clearTrResult();
          _restoreDraftForCurrent();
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
    List<TranslationItem> list,
  ) {
    final total = list.length;
    final isZh2Id = dir == TranslateDirection.zh2id;
    final isDone = _trProgress.doneFor(dir).contains(item.id);
    final isWrong = _trProgress.wrongFor(dir).contains(item.id);
    final pos = (_trIndex % total) + 1;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final isDue = _trProgress.isDueWrong(dir, item.id, nowMs);
    final matched = _trSource == TranslateSource.curated
        ? _recentMatcher.matchedWords(item.idFormal, maxHits: 2)
        : const <String>[];
    final canRevealMatched =
        !isZh2Id || _trOffline != null || _trAiEval != null;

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
          if (matched.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                canRevealMatched
                    ? '复现近期在学词：${matched.join('、')}'
                    : '含 ${matched.length} 个近期在学词（提交后揭晓）',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: k.deep,
                ),
              ),
            ),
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
                Text(isDue ? '待重练' : '错题',
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: kRatingForget)),
              ],
              const Spacer(),
              IconButton(
                key: const ValueKey('tr-prev'),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                icon: Icon(Icons.chevron_left_rounded,
                    size: 20, color: total > 1 ? k.deep : k.faint),
                onPressed: total > 1 ? () => _goToIndex(_trIndex - 1, total) : null,
              ),
              GestureDetector(
                key: const ValueKey('tr-jump'),
                onTap: () => _openJumpSheet(k, list, dir),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: k.bg,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: k.line, width: 0.6),
                  ),
                  child: Text(
                    '$pos/$total',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: k.t2,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('tr-next'),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                icon: Icon(Icons.chevron_right_rounded,
                    size: 20, color: total > 1 ? k.deep : k.faint),
                onPressed: total > 1 ? () => _goToIndex(_trIndex + 1, total) : null,
              ),
            ],
          ),
          if (isZh2Id) ...[
            const SizedBox(height: 6),
            Text(
              '目标语域：${_registerLabel(item.targetRegister)}',
              style: TextStyle(fontSize: 11, color: k.t3),
            ),
          ],
          const SizedBox(height: 8),
          if (isZh2Id)
            SelectableText(
              item.zh,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                height: 1.5,
                color: k.text,
              ),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TappableIdText(
                    text: item.idFormal,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      height: 1.5,
                      color: k.text,
                    ),
                    onOpenDetail: (id) => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => WordDetailScreen(cardId: id)),
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('tr-speak-prompt'),
                  visualDensity: VisualDensity.compact,
                  tooltip: '朗读原句',
                  onPressed: () => _speakIndonesianText(item.idFormal),
                  icon: Icon(Icons.volume_up_rounded, size: 20, color: k.deep),
                ),
              ],
            ),
          if (item.hints.isNotEmpty || (isZh2Id && item.chunks.isNotEmpty)) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                if (item.hints.isNotEmpty)
                  GestureDetector(
                    onTap: () => setState(() => _showHints = !_showHints),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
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
                          _showHints ? '收起提示词' : '核心词提示（点词查义）',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: k.deep),
                        ),
                      ],
                    ),
                  ),
                if (isZh2Id && item.chunks.isNotEmpty)
                  GestureDetector(
                    key: const ValueKey('tr-toggle-chunks'),
                    onTap: () => setState(() => _showChunks = !_showChunks),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _showChunks
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.extension_outlined,
                          size: 15,
                          color: k.deep,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _showChunks ? '收起词块脚手架' : '词块脚手架（点选拼句）',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: k.deep),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            if (_showHints && item.hints.isNotEmpty) ...[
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
            if (_showChunks && isZh2Id && item.chunks.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '已乱序打散，请按正确语序点选拼句',
                    style: TextStyle(fontSize: 11, color: k.t3),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => _trCtl.clear(),
                    child: Text('清空',
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: k.deep)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final chunk in shuffledChunksFor(item))
                    ActionChip(
                      label: Text(chunk, style: const TextStyle(fontSize: 12)),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        final cur = _trCtl.text.trimRight();
                        _trCtl.text = cur.isEmpty ? chunk : '$cur $chunk';
                        _trCtl.selection = TextSelection.fromPosition(
                          TextPosition(offset: _trCtl.text.length),
                        );
                      },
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
    void submitDefault() {
      if (_trSource != TranslateSource.custom && item != null) {
        _checkOffline(item, dir);
      } else if (!_trSubmitting) {
        unawaited(_checkWithAi(item, dir));
      }
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true):
            submitDefault,
        const SingleActivator(LogicalKeyboardKey.enter, meta: true):
            submitDefault,
      },
      child: Container(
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
                  isZh2Id ? '你的印尼语译文' : '你的中文译文',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: k.text),
                ),
                const Spacer(),
                Text(
                  'Ctrl+Enter 提交',
                  style: TextStyle(fontSize: 11, color: k.t3),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('tr-input'),
              controller: _trCtl,
              minLines: 2,
              maxLines: 5,
              onTapOutside: (_) {},
              style: TextStyle(fontSize: 14.5, color: k.text, height: 1.45),
              decoration: InputDecoration(
                hintText: isZh2Id
                    ? '输入印尼语翻译（含 EYD V 拼写体检与同义容错）…'
                    : '输入中文翻译，核对参考译文与关键要点…',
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
        : (scoreInt >= 50 ? k.mFair : kRatingForget);
    final prevAttempts = _trProgress.attemptsFor(dir, item.id);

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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '参考句贴近度（chrF++ · 同义容错）',
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: k.text),
                    ),
                    Text(
                      '仅衡量与多组参考译文的字面贴近度，同义改写可用 AI 深度批改复核',
                      style: TextStyle(fontSize: 11, color: k.t3),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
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
          if (r.polarityMismatch) ...[
            const SizedBox(height: 10),
            Container(
              key: const ValueKey('tr-polarity-warning'),
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: kRatingForget.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border:
                    Border.all(color: kRatingForget.withValues(alpha: 0.4)),
              ),
              child: const Text(
                '⚠️ 检测到否定/肯定极性反转（如漏译“不/没/tanpa”或方向相反），语义可能与原句相反，已限制离线得分。',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                    color: kRatingForget),
              ),
            ),
          ],
          if (r.registerWarning != null) ...[
            const SizedBox(height: 10),
            Container(
              key: const ValueKey('tr-register-warning'),
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: k.mFair.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: k.mFair.withValues(alpha: 0.4)),
              ),
              child: Text(
                '⚠️ ${r.registerWarning}',
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                    color: Color(0xFFB7791F)),
              ),
            ),
          ],
          if (r.eydIssues.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              key: const ValueKey('tr-eyd-issues'),
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: kRatingForget.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border:
                    Border.all(color: kRatingForget.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('EYD V 规范体检发现问题：',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: kRatingForget)),
                  const SizedBox(height: 4),
                  for (final issue in r.eydIssues)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• [${issue.rule}] ${issue.matched} → ${issue.suggestion}（${issue.explanation}）',
                        style: const TextStyle(
                            fontSize: 12, height: 1.4, color: kRatingForget),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (r.hitTokens.isNotEmpty || r.missedTokens.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              key: const ValueKey('tr-keyword-chips'),
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in r.hitTokens)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: kRatingKnow.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('✓ $t',
                        style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: kRatingKnow)),
                  ),
                for (final t in r.missedTokens)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: kRatingForget.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('漏 $t',
                        style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: kRatingForget)),
                  ),
              ],
            ),
          ],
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
            isZh2Id ? '标准书面参考（baku · 点词可查义）' : '参考中文译文',
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: k.t3),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: isZh2Id
                    ? TappableIdText(
                        text: item.idFormal,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            height: 1.45,
                            color: k.text),
                        onOpenDetail: (id) => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => WordDetailScreen(cardId: id)),
                        ),
                      )
                    : SelectableText(
                        item.zh,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            height: 1.45,
                            color: k.text),
                      ),
              ),
              if (isZh2Id)
                IconButton(
                  key: const ValueKey('tr-speak-ref'),
                  visualDensity: VisualDensity.compact,
                  tooltip: '朗读参考句',
                  icon: Icon(Icons.volume_up_rounded, size: 19, color: k.deep),
                  onPressed: () => _speakIndonesianText(item.idFormal),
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
            TappableIdText(
              text: item.idCasual,
              style: TextStyle(fontSize: 14, height: 1.45, color: k.t2),
              onOpenDetail: (id) => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => WordDetailScreen(cardId: id)),
              ),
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
          if (prevAttempts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: k.bg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '上次记录（${prevAttempts.first.score} 分）：${prevAttempts.first.userText}',
                style: TextStyle(fontSize: 12, color: k.t3, height: 1.4),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () =>
                      _saveTranslationNoteToCard(item, item.idFormal, item.zh),
                  icon: const Icon(Icons.bookmark_add_outlined, size: 17),
                  label: const Text('存入词卡'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('tr-retrieval-retry-offline'),
                  onPressed: _startRetrievalRetry,
                  icon: const Icon(Icons.replay_rounded, size: 17),
                  label: const Text('遮盖再默写'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _markTranslation(item, dir,
                      mastered: false,
                      totalCount: totalCount,
                      score: scoreInt),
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
                      mastered: true,
                      totalCount: totalCount,
                      score: scoreInt),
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
    TranslationItem? item,
    AiTranslationEval res,
    TranslateDirection dir,
    int totalCount,
  ) {
    final isZh2Id = dir == TranslateDirection.zh2id;
    final scoreColor = res.score >= 80
        ? k.deep
        : (res.score >= 60 ? k.mFair : kRatingForget);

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
      key: const ValueKey('tr-ai-report'),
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
              Text('AI 四维精批 · MQM',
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
          if (res.mqmIssues.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final m in res.mqmIssues)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: (m.severity == 'major'
                              ? kRatingForget
                              : k.mFair)
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '[${m.category}] ${m.span.isEmpty ? '' : '${m.span} → '}${m.fix}（${m.reason}）',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: m.severity == 'major'
                            ? kRatingForget
                            : k.mFair,
                      ),
                    ),
                  ),
              ],
            ),
          ],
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
          if (item != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const ValueKey('tr-retrieval-retry-ai'),
                onPressed: _startRetrievalRetry,
                icon: const Icon(Icons.replay_rounded, size: 17),
                label: const Text('遮盖参考 · 再默写巩固'),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _markTranslation(item, dir,
                        mastered: false,
                        totalCount: totalCount,
                        score: res.score,
                        isAi: true),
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
                        mastered: true,
                        totalCount: totalCount,
                        score: res.score,
                        isAi: true),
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
        ],
      ),
    );
  }
}
