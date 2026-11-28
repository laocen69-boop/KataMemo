/// 跨端文章阅读与生词高亮页（Android + Web PWA 通用，零 `dart:io` 依赖）。
///
/// 功能闭环：
/// 1. 印尼语主流新闻外链导流 + 3 篇分级内置范文 + 本地阅读历史（自动记录、随时重温）；
/// 2. 词库 + 词形还原分析，实时计算词汇覆盖率与预计阅读时长；
/// 3. 杂志式排版（字号调节 A-/A+、标注模式切换：全部标注 / 仅标生词 / 纯净阅读）、
///    分段 AI 精讲，以及「原文 / 生词清单」批量加入记忆。
library;

import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:provider/provider.dart';

import '../ai_chat.dart'
    show
        AiChatContext,
        aiReadingContext,
        kAiReadingExplainParagraphPrompt,
        kAiReadingTranslateParagraphPrompt;
import '../app_state.dart';
import '../models.dart';
import '../open_url.dart';
import '../reader_articles.dart';
import '../telemetry.dart' show TelemetryService, kTranslateEndpoint;
import '../text_reader.dart';
import '../theme/k_colors.dart';
import '../widgets/kata_coach_tour.dart';
import '../version.dart' show kAiChat;
import '../widgets/ai_chat_sheet.dart' show showAiChat;
import '../widgets/ai_widgets.dart' show AiContextHub;
import '../widgets/quota_dialog.dart';
import '../widgets/word_search.dart' show SrsLevelMap, loadLevels, strengthOf;
import '../widgets/word_sheet.dart';
import '../widgets/word_tile.dart';
import 'ai_settings_screen.dart' show openAiSettings;
import 'select_screen.dart' show wordEnrolled;
import 'word_detail_screen.dart';

const String _kReaderHistoryKey = 'reader_history_v1';
const String _kReaderFontSizeKey = 'reader_font_size_v1';
const int _kMaxHistoryItems = 20;
const List<double> _kFontSizes = [15.0, 16.5, 18.5, 20.5];

enum _HighlightMode { all, unknownOnly, clean }

class _NewsSource {
  final String name;
  final String category;
  final String note;
  final String url;

  const _NewsSource({
    required this.name,
    required this.category,
    required this.note,
    required this.url,
  });
}

const List<_NewsSource> _kNewsSources = [
  _NewsSource(
    name: 'Kompas.com',
    category: '综合日报',
    note: '标准书面语',
    url: 'https://www.kompas.com',
  ),
  _NewsSource(
    name: 'BBC Indonesia',
    category: '国际/东盟',
    note: '句式规范',
    url: 'https://www.bbc.com/indonesia',
  ),
  _NewsSource(
    name: 'Tempo.co',
    category: '时政评论',
    note: '进阶精读',
    url: 'https://www.tempo.co',
  ),
  _NewsSource(
    name: 'CNN Indonesia',
    category: '科技财经',
    note: '现代高频词',
    url: 'https://www.cnnindonesia.com',
  ),
  _NewsSource(
    name: 'VOA Indonesia',
    category: '清晰慢速',
    note: '中级过渡',
    url: 'https://www.voaindonesia.com',
  ),
  _NewsSource(
    name: 'Detik.com',
    category: '国民快讯',
    note: '贴近日常',
    url: 'https://www.detik.com',
  ),
];

class _ReaderHistoryItem {
  final String id;
  final String title;
  final String text;
  final int savedAtMs;
  final int wordCount;
  final double coveragePct;
  final int unknownCount;
  final String? articleId;

  const _ReaderHistoryItem({
    required this.id,
    required this.title,
    required this.text,
    required this.savedAtMs,
    required this.wordCount,
    required this.coveragePct,
    required this.unknownCount,
    this.articleId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'text': text,
        'savedAtMs': savedAtMs,
        'wordCount': wordCount,
        'coveragePct': coveragePct,
        'unknownCount': unknownCount,
        if (articleId != null) 'articleId': articleId,
      };

  static _ReaderHistoryItem? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final text = (raw['text'] as String? ?? '').trim();
    if (text.isEmpty) return null;
    return _ReaderHistoryItem(
      id: raw['id'] as String? ?? _hashText(text),
      title: raw['title'] as String? ?? _extractTitle(text),
      text: text,
      savedAtMs: (raw['savedAtMs'] as num?)?.toInt() ?? 0,
      wordCount: (raw['wordCount'] as num?)?.toInt() ?? 0,
      coveragePct: (raw['coveragePct'] as num?)?.toDouble() ?? 0.0,
      unknownCount: (raw['unknownCount'] as num?)?.toInt() ?? 0,
      articleId: raw['articleId'] as String?,
    );
  }
}

String _hashText(String text) {
  var h = 0x811c9dc5;
  for (final code in text.codeUnits) {
    h ^= code;
    h = (h * 0x01000193) & 0x7fffffff;
  }
  return h.toRadixString(16);
}

String _extractTitle(String text) {
  for (final line in text.split('\n')) {
    final t = line.trim();
    if (t.isEmpty) continue;
    return t.length <= 42 ? t : '${t.substring(0, 42)}…';
  }
  return '印尼语文章';
}

class TextReaderScreen extends StatefulWidget {
  final String? initialText;

  const TextReaderScreen({super.key, this.initialText});

  @override
  State<TextReaderScreen> createState() => _TextReaderScreenState();
}

class _TextReaderScreenState extends State<TextReaderScreen> {
  final _ctl = TextEditingController();
  bool _analyzing = false;
  TextReaderResult? _result;
  SrsLevelMap _levels = const {};
  Set<String> _planned = const {};
  final Set<String> _sel = {};

  /// 0 = 精读库，1 = 自由粘贴，2 = 最近阅读
  int _hubTab = 0;

  /// 0 = 原文高亮，1 = 生词清单
  int _viewTab = 0;

  /// 清单过滤：'unknown' = 仅生词，'all' = 全部命中
  String _listFilter = 'unknown';

  _HighlightMode _highlightMode = _HighlightMode.all;
  double _fontSize = 16.5;
  List<_ReaderHistoryItem> _history = const [];
  ReadingLevel? _levelFilter;
  BuiltInArticle? _activeArticle;
  bool _showTranslation = false;
  final Map<int, String> _inlineZh = {};
  final Set<int> _translatingIdx = {};

  @override
  void initState() {
    super.initState();
    if (kAiChat) AiContextHub.push(this, _aiContext);
    unawaited(_loadPrefs());
    final init = widget.initialText?.trim();
    if (init != null && init.isNotEmpty) {
      _ctl.text = init;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _analyze();
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) CoachTourController.maybeStart(context, 'reader');
      });
    }
  }

  @override
  void dispose() {
    if (kAiChat) AiContextHub.pop(this);
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _loadPrefs() async {
    final db = context.read<AppState>().db;
    final fontRaw = await db.metaGet(_kReaderFontSizeKey);
    final parsedFont = double.tryParse(fontRaw ?? '');
    final histRaw = await db.metaGet(_kReaderHistoryKey);
    final items = <_ReaderHistoryItem>[];
    if (histRaw != null && histRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(histRaw);
        if (decoded is List) {
          for (final e in decoded) {
            final item = _ReaderHistoryItem.fromJson(e);
            if (item != null) items.add(item);
          }
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      if (parsedFont != null && _kFontSizes.contains(parsedFont)) {
        _fontSize = parsedFont;
      }
      _history = items;
    });
  }

  Future<void> _saveHistory(List<_ReaderHistoryItem> items) async {
    final db = context.read<AppState>().db;
    await db.metaSet(
      _kReaderHistoryKey,
      jsonEncode([for (final item in items) item.toJson()]),
    );
  }

  Future<void> _recordHistory(String text, TextReaderResult res) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final id = _hashText(trimmed);
    final article = _activeArticle;
    final item = _ReaderHistoryItem(
      id: id,
      title: article?.title ?? _extractTitle(trimmed),
      text: trimmed,
      savedAtMs: DateTime.now().millisecondsSinceEpoch,
      wordCount: res.totalWords,
      coveragePct: res.coveragePct,
      unknownCount: res.unknownCount,
      articleId: article?.id,
    );
    final next = [
      item,
      for (final h in _history)
        if (h.id != id) h,
    ].take(_kMaxHistoryItems).toList();
    if (mounted) setState(() => _history = next);
    await _saveHistory(next);
  }

  Future<void> _deleteHistory(String id) async {
    final next = [
      for (final h in _history)
        if (h.id != id) h,
    ];
    setState(() => _history = next);
    await _saveHistory(next);
  }

  Future<void> _clearHistory() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空阅读历史'),
        content: const Text('确定清空本地保存的最近阅读记录吗？（不会影响你的词库和记忆进度）'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _history = const []);
    await _saveHistory(const []);
  }

  Future<void> _stepFontSize(int delta) async {
    final idx = _kFontSizes.indexOf(_fontSize);
    final cur = idx < 0 ? 1 : idx;
    final nextIdx = (cur + delta).clamp(0, _kFontSizes.length - 1);
    final next = _kFontSizes[nextIdx];
    if (next == _fontSize) return;
    setState(() => _fontSize = next);
    await context.read<AppState>().db.metaSet(
          _kReaderFontSizeKey,
          next.toString(),
        );
  }

  List<(String, String)> _glossesFor(List<WordCard> cards) {
    final res = _result;
    final ordered = [...cards];
    if (res != null) {
      ordered.sort((a, b) {
        final sa = res.statusById[a.id] ?? ReaderWordStatus.unknown;
        final sb = res.statusById[b.id] ?? ReaderWordStatus.unknown;
        final ua = sa == ReaderWordStatus.unknown ? 0 : 1;
        final ub = sb == ReaderWordStatus.unknown ? 0 : 1;
        return ua.compareTo(ub);
      });
    }
    final seen = <String>{};
    final out = <(String, String)>[];
    for (final c in ordered) {
      final zh = (c.zh ?? '').trim();
      if (zh.isEmpty) continue;
      if (!seen.add(c.word.toLowerCase())) continue;
      out.add((c.word, zh));
      if (out.length >= 25) break;
    }
    return out;
  }

  AiChatContext _aiContext() {
    final txt = _ctl.text.trim();
    final res = _result;
    final unknownWords = res == null
        ? const <String>[]
        : [
            for (final c in res.uniqueCards)
              if ((res.statusById[c.id] ?? ReaderWordStatus.unknown) ==
                  ReaderWordStatus.unknown)
                c.word,
          ];
    final coveragePct = res?.coveragePct.round();
    return aiReadingContext(
      text: txt.isEmpty ? '（尚未粘贴文章）' : txt,
      unknownWords: unknownWords,
      vocabGlosses: res == null ? const [] : _glossesFor(res.uniqueCards),
      coveragePct: coveragePct,
    );
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final txt = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (txt.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('剪贴板里没有文本')),
      );
      return;
    }
    _activeArticle = null;
    _showTranslation = false;
    _ctl.text = txt;
    await _analyze();
  }

  Future<void> _openBuiltInArticle(BuiltInArticle article) async {
    _activeArticle = article;
    _showTranslation = false;
    _ctl.text = article.fullText;
    await _analyze();
  }

  Future<void> _openNewsPortal(_NewsSource src) async {
    final ok = await openExternalUrl(src.url);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('无法打开 ${src.name}')),
      );
    }
  }

  Future<void> _analyze() async {
    final text = _ctl.text.trim();
    if (text.isEmpty || _analyzing) return;
    final db = context.read<AppState>().db;
    setState(() {
      _analyzing = true;
      _sel.clear();
      _inlineZh.clear();
      _translatingIdx.clear();
    });
    try {
      final res = await analyzeReadingText(db, text);
      final ids = res.uniqueCards.map((c) => c.id).toList();
      final levels = await loadLevels(db, res.uniqueCards);
      final planned = await db.plannedIds(ids);
      if (!mounted) return;
      setState(() {
        _result = res;
        _levels = levels;
        _planned = planned;
        _analyzing = false;
      });
      await _recordHistory(text, res);
    } catch (e) {
      if (!mounted) return;
      setState(() => _analyzing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('分析失败：$e')),
      );
    }
  }

  Future<void> _refreshStatus() async {
    final res = _result;
    if (res == null) return;
    final db = context.read<AppState>().db;
    final ids = res.uniqueCards.map((c) => c.id).toList();
    final levels = await loadLevels(db, res.uniqueCards);
    final planned = await db.plannedIds(ids);
    if (!mounted) return;
    final statusById = <String, ReaderWordStatus>{
      for (final id in ids) id: readerStatusOf(id, levels, planned),
    };
    var known = 0;
    var learning = 0;
    var unknown = 0;
    final paras = <List<ReaderToken>>[];
    for (final p in res.paragraphs) {
      final nextP = <ReaderToken>[];
      for (final tok in p) {
        if (tok.card == null) {
          nextP.add(tok);
        } else {
          final st = statusById[tok.card!.id] ?? ReaderWordStatus.unknown;
          switch (st) {
            case ReaderWordStatus.known:
              known++;
            case ReaderWordStatus.learning:
              learning++;
            case ReaderWordStatus.unknown:
              unknown++;
            case ReaderWordStatus.plain:
              break;
          }
          nextP.add(ReaderToken(tok.raw, card: tok.card, status: st));
        }
      }
      paras.add(nextP);
    }
    final sortedCards = [...res.uniqueCards]..sort((a, b) {
        final sa = statusById[a.id] ?? ReaderWordStatus.unknown;
        final sb = statusById[b.id] ?? ReaderWordStatus.unknown;
        final cmp = sa.index.compareTo(sb.index);
        return cmp != 0 ? cmp : (a.rank ?? 999999).compareTo(b.rank ?? 999999);
      });
    final updated = TextReaderResult(
      paragraphs: paras,
      uniqueCards: sortedCards,
      statusById: statusById,
      totalWords: res.totalWords,
      knownCount: known,
      learningCount: learning,
      unknownCount: unknown,
    );
    setState(() {
      _levels = levels;
      _planned = planned;
      _result = updated;
    });
    await _recordHistory(_ctl.text, updated);
  }

  bool _enrolledOf(WordCard w) =>
      wordEnrolled(w.id, w.enabled, planned: _planned, levels: _levels);

  Future<void> _openWord(WordCard card) async {
    await showWordSheet(
      context,
      card.id,
      onOpenDetail: (id) async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => WordDetailScreen(cardId: id)),
        );
      },
    );
    if (mounted) await _refreshStatus();
  }

  Future<void> _openExternalTranslate(String url) async {
    final ok = await openExternalUrl(url, popup: true);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('无法打开翻译浮窗')),
      );
    }
  }

  Future<void> _showInAppTranslateSheet({
    required String text,
    List<WordCard> cards = const [],
  }) async {
    final clipped = text.length > 1800 ? text.substring(0, 1800) : text;
    final encoded = Uri.encodeComponent(clipped);
    final bingUrl =
        'https://cn.bing.com/translator?from=id&to=zh-Hans&text=$encoded';
    final baiduUrl = 'https://fanyi.baidu.com/#id/zh/$encoded';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.k.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        final k = sheetCtx.k;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.78,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: k.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.translate_rounded, size: 19, color: k.deep),
                    const SizedBox(width: 8),
                    Text(
                      '译文与词库速查',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: k.text,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: k.deep,
                      ),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: text));
                        if (!sheetCtx.mounted) return;
                        ScaffoldMessenger.of(sheetCtx).showSnackBar(
                          const SnackBar(content: Text('已复制印尼语原文')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      label: const Text('复制原文'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: k.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: k.border),
                  ),
                  child: Text(
                    text.length > 360 ? '${text.substring(0, 360)}…' : text,
                    style: TextStyle(fontSize: 13.5, height: 1.55, color: k.text),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  cards.isEmpty
                      ? '本段暂无词库命中词（可在下方配置 AI 获取整句自然翻译）'
                      : '逐词离线速查（${cards.length} 词，点词看详情）',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: k.t2,
                  ),
                ),
                if (cards.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final c in cards.take(24))
                        ActionChip(
                          backgroundColor: k.bg,
                          side: BorderSide(color: k.border),
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            '${c.word} · ${(c.zh ?? '').isNotEmpty ? c.zh! : '点击查词'}',
                            style: TextStyle(fontSize: 12, color: k.text),
                          ),
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            unawaited(_openWord(c));
                          },
                        ),
                    ],
                  ),
                ],
                if (kAiChat) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: k.brand,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () {
                        Navigator.pop(sheetCtx);
                        unawaited(openAiSettings(context));
                      },
                      icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                      label: const Text(
                        '配置 AI 助手 · 获取整句自然翻译',
                        style: TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed: () => _openExternalTranslate(bingUrl),
                      icon: const Icon(Icons.open_in_new_rounded, size: 14),
                      label: const Text('必应翻译（小浮窗）',
                          style: TextStyle(fontSize: 12)),
                    ),
                    Text('·', style: TextStyle(color: k.t3)),
                    TextButton.icon(
                      onPressed: () => _openExternalTranslate(baiduUrl),
                      icon: const Icon(Icons.open_in_new_rounded, size: 14),
                      label: const Text('百度翻译（小浮窗）',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _translateText(
    String text, {
    List<String> unknownWords = const [],
    List<WordCard> cards = const [],
    bool paragraphMode = false,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final aiReady = context.read<AppState>().aiReady;
    if (kAiChat && aiReady) {
      await showAiChat(
        context,
        aiReadingContext(
          text: trimmed,
          unknownWords: unknownWords,
          vocabGlosses: _glossesFor(cards),
          paragraphMode: paragraphMode,
        ),
        draft: kAiReadingTranslateParagraphPrompt,
      );
      return;
    }
    await _showInAppTranslateSheet(text: trimmed, cards: cards);
  }

  Future<void> _translateParagraphInline(
    int paraIdx,
    String paraText, {
    List<String> unknownWords = const [],
    List<WordCard> cards = const [],
  }) async {
    if (_inlineZh.containsKey(paraIdx)) {
      setState(() => _inlineZh.remove(paraIdx));
      return;
    }
    if (kTranslateEndpoint.isNotEmpty) {
      if (_translatingIdx.contains(paraIdx)) return;
      setState(() => _translatingIdx.add(paraIdx));
      final zh = await TelemetryService.translateViaServer(paraText);
      if (!mounted) return;
      setState(() {
        _translatingIdx.remove(paraIdx);
        if (zh != null && zh.isNotEmpty) {
          _inlineZh[paraIdx] = zh;
        }
      });
      if (zh != null && zh.isNotEmpty) return;
    }
    await _translateText(
      paraText,
      unknownWords: unknownWords,
      cards: cards,
      paragraphMode: true,
    );
  }

  Future<void> _explainParagraph(
    String paraText,
    List<String> paraUnknowns,
    List<WordCard> paraCards,
  ) async {
    await showAiChat(
      context,
      aiReadingContext(
        text: paraText,
        unknownWords: paraUnknowns,
        vocabGlosses: _glossesFor(paraCards),
        paragraphMode: true,
      ),
      draft: kAiReadingExplainParagraphPrompt,
    );
  }

  Future<void> _enrollSelected() async {
    if (_sel.isEmpty) return;
    final app = context.read<AppState>();
    final ids = _sel.toList();
    await app.remember(ids);
    _sel.clear();
    await _refreshStatus();
    if (!mounted) return;
    final plan = await app.db.todayPlan(dailyQuota: app.dailyQuota);
    if (!mounted) return;
    if (plan.newPlan == 0 && plan.taskLeft == 0) {
      await showQuotaDialog(context, app);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已将 ${ids.length} 个词加入记忆计划')),
      );
    }
  }

  void _exitReadingView() {
    if (_analyzing) return;
    setState(() {
      _result = null;
      _sel.clear();
      _inlineZh.clear();
      _translatingIdx.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return PopScope(
      canPop: _result == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _result != null) _exitReadingView();
      },
      child: Scaffold(
        backgroundColor: k.nBg,
        appBar: AppBar(
          leading: _result != null
              ? IconButton(
                  icon: const Icon(Icons.arrow_back),
                  tooltip: '返回阅读列表',
                  onPressed: _exitReadingView,
                )
              : null,
          title: Text(_result == null ? '生词高亮阅读' : '文章精读'),
          actions: [
            if (_result != null)
              IconButton(
                tooltip: '翻译全文',
                icon: const Icon(Icons.translate_rounded, size: 20),
                onPressed: () => _translateText(
                  _ctl.text.trim(),
                  cards: _result!.uniqueCards,
                ),
              ),
            if (kAiChat && _result != null)
              IconButton(
                tooltip: '问 AI 这篇文章',
                icon: const Icon(Icons.auto_awesome_rounded, size: 20),
                onPressed: () => showAiChat(context, _aiContext()),
              ),
          ],
        ),
        body: _analyzing
            ? const Center(child: CircularProgressIndicator())
            : _result == null
                ? _buildInputBody(k)
                : _buildReadingBody(k, _result!),
        bottomNavigationBar: _result != null && _viewTab == 1 && _sel.isNotEmpty
            ? SafeArea(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: k.surface,
                    border: Border(top: BorderSide(color: k.border)),
                  ),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: k.brand,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _enrollSelected,
                    child: Text('加入记忆（已选 ${_sel.length} 个）'),
                  ),
                ),
              )
            : null,
      ),
    );
  }

  Widget _buildInputBody(KColors k) {
    final historyByArticleId = <String, _ReaderHistoryItem>{
      for (final h in _history)
        if (h.articleId != null && h.articleId!.isNotEmpty) h.articleId!: h,
    };

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          child: CoachAnchor(
            id: 'reader.tabs',
            child: _SegmentedPillBar(
              selectedIndex: _hubTab,
              onChanged: (i) => setState(() => _hubTab = i),
              items: [
                const _PillTabItem(
                  label: '精读库',
                  icon: Icons.menu_book_rounded,
                ),
                const _PillTabItem(
                  label: '自由粘贴',
                  icon: Icons.content_paste_go_rounded,
                ),
                _PillTabItem(
                  label: '最近阅读',
                  icon: Icons.history_rounded,
                  badge: _history.isEmpty ? null : '${_history.length}',
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: CoachAnchor(
            id: 'reader.articles',
            child: switch (_hubTab) {
              0 => _buildLibraryTab(k, historyByArticleId),
              1 => _buildPasteTab(k),
              _ => _buildHistoryTab(k),
            },
          ),
        ),
      ],
    );
  }

  Widget _buildLibraryTab(
    KColors k,
    Map<String, _ReaderHistoryItem> historyByArticleId,
  ) {
    final filteredArticles = _levelFilter == null
        ? kBuiltInArticles
        : [
            for (final a in kBuiltInArticles)
              if (a.level == _levelFilter) a,
          ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _ModeChip(
                      label: '全部 ${kBuiltInArticles.length}',
                      selected: _levelFilter == null,
                      onTap: () => setState(() => _levelFilter = null),
                    ),
                    const SizedBox(width: 6),
                    for (final lv in ReadingLevel.values) ...[
                      _ModeChip(
                        label: lv.label,
                        selected: _levelFilter == lv,
                        onTap: () => setState(() => _levelFilter = lv),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
            ),
            Text(
              '原创 · 中印对照',
              style: TextStyle(fontSize: 11, color: k.t3),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (final article in filteredArticles)
          _buildLibraryCard(k, article, historyByArticleId[article.id]),
      ],
    );
  }

  Widget _buildLibraryCard(
    KColors k,
    BuiltInArticle article,
    _ReaderHistoryItem? readItem,
  ) {
    final levelColor = switch (article.level) {
      ReadingLevel.beginner => k.brand,
      ReadingLevel.intermediate => k.deep,
      ReadingLevel.advanced => const Color(0xFFB35300),
    };
    final wordEst = article.fullText.split(RegExp(r'\s+')).length;
    final minEst = math.max(1, (wordEst / 110).ceil());
    final preview = article.paragraphs.isNotEmpty ? article.paragraphs.first : '';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.line.withValues(alpha: 0.75), width: 0.7),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: ValueKey('article-${article.id}'),
          borderRadius: BorderRadius.circular(16),
          onTap: () => _openBuiltInArticle(article),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: levelColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${article.level.label} · ${article.topic}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: levelColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: k.bg,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: k.border),
                      ),
                      child: Text(
                        '中印对照',
                        style: TextStyle(fontSize: 10.5, color: k.t2),
                      ),
                    ),
                    const Spacer(),
                    if (readItem != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: k.tint,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '已读 · ${readItem.coveragePct.round()}%',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: k.deep,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  article.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: k.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  article.titleZh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: k.t2,
                  ),
                ),
                if (preview.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: k.t3),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      '${article.paragraphs.length} 段 · 约 $minEst 分钟',
                      style: TextStyle(fontSize: 11.5, color: k.t3),
                    ),
                    const Spacer(),
                    Text(
                      '开始精读',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: k.deep,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded, size: 17, color: k.deep),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPasteTab(KColors k) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: k.line.withValues(alpha: 0.75), width: 0.7),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: k.tint,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.auto_stories_rounded,
                        color: k.deep, size: 19),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '粘贴印尼语文章或新闻',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: k.text,
                          ),
                        ),
                        Text(
                          '对照 FSRS 记忆库标出生词 · 支持词形还原与附着词',
                          style: TextStyle(fontSize: 12, color: k.t2),
                        ),
                      ],
                    ),
                  ),
                  if (_ctl.text.isNotEmpty)
                    IconButton(
                      tooltip: '清空输入',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _ctl.clear()),
                      icon: Icon(Icons.clear_rounded, size: 18, color: k.t3),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _ctl,
                maxLines: 7,
                minLines: 5,
                onChanged: (_) => setState(() {}),
                style: TextStyle(fontSize: 14, height: 1.55, color: k.text),
                decoration: InputDecoration(
                  hintText: '在此粘贴任意印尼语段落或新闻正文…',
                  hintStyle: TextStyle(color: k.faint),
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
              Row(
                children: [
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor: k.tint,
                      foregroundColor: k.deep,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _pasteFromClipboard,
                    icon: const Icon(Icons.content_paste_rounded, size: 16),
                    label: const Text('粘贴剪贴板'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: k.brand,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () {
                        if (_ctl.text.trim() != _activeArticle?.fullText) {
                          _activeArticle = null;
                          _showTranslation = false;
                        }
                        unawaited(_analyze());
                      },
                      icon: const Icon(Icons.highlight_rounded, size: 18),
                      label: const Text(
                        '开始高亮阅读',
                        style: TextStyle(
                            fontSize: 14.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _buildNewsPortalsSection(k),
      ],
    );
  }

  Widget _buildHistoryTab(KColors k) {
    if (_history.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: k.tint,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.history_rounded, size: 28, color: k.deep),
              ),
              const SizedBox(height: 14),
              Text(
                '还没有阅读记录',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: k.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '读过的精读库短文或粘贴段落会自动保存在这里，随时重温最新掌握度。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: k.t2, height: 1.5),
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
      children: [
        _buildHistorySection(k),
      ],
    );
  }

  Widget _buildNewsPortalsSection(KColors k) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: [
              Text(
                '印尼语新闻精读来源',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: k.text,
                ),
              ),
              const Spacer(),
              Text(
                '新标签页打开 · 复制回本页精读',
                style: TextStyle(fontSize: 11.5, color: k.t3),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoCols = constraints.maxWidth >= 320;
            final cardW = twoCols
                ? (constraints.maxWidth - 10) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final src in _kNewsSources)
                  SizedBox(
                    width: cardW,
                    child: Material(
                      color: k.surface,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        key: ValueKey('news-${src.name}'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _openNewsPortal(src),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: k.line.withValues(alpha: 0.7),
                              width: 0.6,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      src.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: k.text,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${src.category} · ${src.note}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          TextStyle(fontSize: 11, color: k.t2),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(Icons.open_in_new_rounded,
                                  size: 15, color: k.deep),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            '以上为第三方媒体官网外链，打开复制段落后回本页点「粘贴剪贴板」即可；本站不抓取或存储其内容。',
            style: TextStyle(fontSize: 11, color: k.t3),
          ),
        ),
      ],
    );
  }

  Widget _buildHistorySection(KColors k) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: [
              Text(
                '最近阅读（${_history.length}）',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: k.text,
                ),
              ),
              const Spacer(),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: k.t3,
                ),
                onPressed: _clearHistory,
                child: const Text('清空', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Container(
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: k.line.withValues(alpha: 0.75), width: 0.6),
          ),
          child: Column(
            children: [
              for (var i = 0; i < _history.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, thickness: 0.5, indent: 14, color: k.line),
                _buildHistoryRow(k, _history[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryRow(KColors k, _ReaderHistoryItem item) {
    final estMin = math.max(1, (item.wordCount / 110).ceil());
    final pct = item.coveragePct.round();
    final timeStr = _formatTimeAgo(item.savedAtMs);
    return InkWell(
      key: ValueKey('history-${item.id}'),
      onTap: () {
        _activeArticle = builtInArticleById(item.articleId);
        _showTranslation = false;
        _ctl.text = item.text;
        unawaited(_analyze());
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: k.text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '约 $estMin 分钟 · ${item.wordCount} 词 · 生词 ${item.unknownCount} · $timeStr',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: k.t2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: k.tint,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '$pct%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: k.deep,
                ),
              ),
            ),
            IconButton(
              tooltip: '删除记录',
              icon: Icon(Icons.close_rounded, size: 17, color: k.t3),
              visualDensity: VisualDensity.compact,
              onPressed: () => _deleteHistory(item.id),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTimeAgo(int ms) {
    if (ms <= 0) return '本地记录';
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 2) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) return '${diff.inHours} 小时前';
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$m-$d';
  }

  Widget _buildReadingBody(KColors k, TextReaderResult res) {
    final pct = res.coveragePct.toStringAsFixed(0);
    final estMin = math.max(1, (res.totalWords / 110).ceil());
    final unknownCards = res.uniqueCards
        .where((c) => res.statusById[c.id] == ReaderWordStatus.unknown)
        .toList();
    final listCards =
        _listFilter == 'unknown' ? unknownCards : res.uniqueCards;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final unknownColor =
        dark ? const Color(0xFFFFB74D) : const Color(0xFFE67E22);
    final total = math.max(1, res.totalWords);

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: k.line.withValues(alpha: 0.75), width: 0.7),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '词汇覆盖率 $pct%',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: k.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '约 $estMin 分钟 · ${res.totalWords} 词',
                        style: TextStyle(fontSize: 11.5, color: k.t2),
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 158,
                    child: _SegmentedPillBar(
                      compact: true,
                      selectedIndex: _viewTab,
                      onChanged: (i) => setState(() => _viewTab = i),
                      items: [
                        const _PillTabItem(label: '原文'),
                        _PillTabItem(
                          label: '清单',
                          badge: '${unknownCards.length}',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // 3-segment mastery bar: known (brand), learning (deep/teal), unknown (amber)
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 6,
                  child: Row(
                    children: [
                      if (res.knownCount > 0)
                        Expanded(
                          flex: math.max(1, (res.knownCount * 1000 ~/ total)),
                          child: Container(color: k.brand),
                        ),
                      if (res.learningCount > 0)
                        Expanded(
                          flex:
                              math.max(1, (res.learningCount * 1000 ~/ total)),
                          child: Container(color: k.deep.withValues(alpha: 0.6)),
                        ),
                      if (res.unknownCount > 0)
                        Expanded(
                          flex: math.max(1, (res.unknownCount * 1000 ~/ total)),
                          child: Container(color: unknownColor),
                        ),
                      if (res.knownCount + res.learningCount + res.unknownCount ==
                          0)
                        Expanded(child: Container(color: k.border)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _LegendPill(
                    label: '已掌握 ${res.knownCount}',
                    bg: k.brand.withValues(alpha: 0.14),
                    fg: k.deep,
                  ),
                  _LegendPill(
                    label: '学习中 ${res.learningCount}',
                    bg: k.tint,
                    fg: k.deep,
                  ),
                  _LegendPill(
                    label: '生词 ${res.unknownCount}',
                    bg: const Color(0x28E67E22),
                    fg: dark
                        ? const Color(0xFFFFB74D)
                        : const Color(0xFFB35300),
                  ),
                ],
              ),
              if (_viewTab == 0) ...[
                const SizedBox(height: 10),
                Divider(height: 1, thickness: 0.5, color: k.line),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _ModeChip(
                              label: '全标',
                              selected: _highlightMode == _HighlightMode.all,
                              onTap: () => setState(
                                  () => _highlightMode = _HighlightMode.all),
                            ),
                            const SizedBox(width: 6),
                            _ModeChip(
                              label: '生词',
                              selected:
                                  _highlightMode == _HighlightMode.unknownOnly,
                              onTap: () => setState(() =>
                                  _highlightMode = _HighlightMode.unknownOnly),
                            ),
                            const SizedBox(width: 6),
                            _ModeChip(
                              label: '纯净',
                              selected: _highlightMode == _HighlightMode.clean,
                              onTap: () => setState(
                                  () => _highlightMode = _HighlightMode.clean),
                            ),
                            if (_activeArticle != null) ...[
                              const SizedBox(width: 6),
                              _ModeChip(
                                label: '译文',
                                selected: _showTranslation,
                                onTap: () => setState(
                                    () => _showTranslation = !_showTranslation),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _FontSizePill(
                      canDecrease: _fontSize > _kFontSizes.first,
                      canIncrease: _fontSize < _kFontSizes.last,
                      onDecrease: () => _stepFontSize(-1),
                      onIncrease: () => _stepFontSize(1),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: _viewTab == 0
              ? _buildParagraphList(k, res)
              : _buildCardList(k, listCards, unknownCards.length),
        ),
      ],
    );
  }

  Widget _buildParagraphList(KColors k, TextReaderResult res) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final unknownBg =
        dark ? const Color(0x33F39C12) : const Color(0x28E67E22);
    final unknownFg =
        dark ? const Color(0xFFFFCC80) : const Color(0xFFA84300);

    final nonEmptyParas = [
      for (final p in res.paragraphs)
        if (p.isNotEmpty) p,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: k.line.withValues(alpha: 0.7), width: 0.7),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_activeArticle != null) ...[
                Text(
                  '${_activeArticle!.level.label} · ${_activeArticle!.topic}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: k.deep,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _activeArticle!.title,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: k.text,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _activeArticle!.titleZh,
                  style: TextStyle(fontSize: 13, color: k.t2),
                ),
                const SizedBox(height: 10),
                Divider(height: 1, thickness: 0.6, color: k.line),
                const SizedBox(height: 12),
              ],
              for (var idx = 0; idx < nonEmptyParas.length; idx++) ...[
                if (idx > 0) const SizedBox(height: 14),
                _buildSingleParagraph(
                  k,
                  nonEmptyParas[idx],
                  paraIdx: idx,
                  unknownBg: unknownBg,
                  unknownFg: unknownFg,
                  builtInZh: _activeArticle != null &&
                          idx < _activeArticle!.translations.length
                      ? _activeArticle!.translations[idx]
                      : null,
                ),
              ],
              if (_activeArticle != null) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: k.tint.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.lightbulb_outline_rounded,
                          size: 16, color: k.deep),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '语言亮点：${_activeArticle!.tip}',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.5,
                            color: k.deep,
                          ),
                        ),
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

  Widget _buildSingleParagraph(
    KColors k,
    List<ReaderToken> tokens, {
    required int paraIdx,
    required Color unknownBg,
    required Color unknownFg,
    String? builtInZh,
  }) {
    final paraText = tokens.map((t) => t.raw).join().trim();
    final seenIds = <String>{};
    final paraCards = <WordCard>[
      for (final t in tokens)
        if (t.card != null && seenIds.add(t.card!.id)) t.card!,
    ];
    final paraUnknowns = <String>{
      for (final t in tokens)
        if (t.card != null && t.status == ReaderWordStatus.unknown)
          t.card!.word,
    }.toList();
    final inlineZh = _inlineZh[paraIdx];
    final shownZh = builtInZh != null
        ? (_showTranslation ? builtInZh : null)
        : inlineZh;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            style: TextStyle(fontSize: _fontSize, height: 1.85, color: k.text),
            children: [
              for (final tok in tokens) _buildTokenSpan(k, tok, unknownBg, unknownFg),
            ],
          ),
        ),
        if (shownZh != null) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(11, 8, 11, 8),
            decoration: BoxDecoration(
              color: k.bg,
              borderRadius: BorderRadius.circular(10),
              border: Border(
                left: BorderSide(color: k.brand, width: 3),
              ),
            ),
            child: Text(
              shownZh,
              style: TextStyle(
                fontSize: math.max(13.0, _fontSize - 2.0),
                height: 1.6,
                color: k.t2,
              ),
            ),
          ),
        ],
        if (paraText.isNotEmpty) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (builtInZh == null)
                  _ParaActionPill(
                    icon: Icons.translate_rounded,
                    label: _translatingIdx.contains(paraIdx)
                        ? '翻译中…'
                        : (inlineZh != null ? '收起译文' : '翻译本段'),
                    onTap: () => _translateParagraphInline(
                      paraIdx,
                      paraText,
                      unknownWords: paraUnknowns,
                      cards: paraCards,
                    ),
                  )
                else
                  _ParaActionPill(
                    icon: Icons.translate_rounded,
                    label: _showTranslation ? '收起译文' : '查看译文',
                    onTap: () =>
                        setState(() => _showTranslation = !_showTranslation),
                  ),
                if (kAiChat)
                  _ParaActionPill(
                    icon: Icons.auto_awesome_rounded,
                    label: 'AI 精讲本段',
                    onTap: () =>
                        _explainParagraph(paraText, paraUnknowns, paraCards),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  InlineSpan _buildTokenSpan(
    KColors k,
    ReaderToken tok,
    Color unknownBg,
    Color unknownFg,
  ) {
    final showHighlight = switch (_highlightMode) {
      _HighlightMode.all =>
        tok.card != null && tok.status != ReaderWordStatus.known,
      _HighlightMode.unknownOnly =>
        tok.card != null && tok.status == ReaderWordStatus.unknown,
      _HighlightMode.clean => false,
    };

    if (!showHighlight) {
      return WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: tok.card == null
            ? Text(
                tok.raw,
                style: TextStyle(
                    fontSize: _fontSize, height: 1.85, color: k.text),
              )
            : GestureDetector(
                onTap: () => _openWord(tok.card!),
                child: Text(
                  tok.raw,
                  style: TextStyle(
                      fontSize: _fontSize, height: 1.85, color: k.text),
                ),
              ),
      );
    }

    final isUnknown = tok.status == ReaderWordStatus.unknown;
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: GestureDetector(
        onTap: () => _openWord(tok.card!),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
          decoration: isUnknown
              ? BoxDecoration(
                  color: unknownBg,
                  borderRadius: BorderRadius.circular(5),
                )
              : BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: k.brand, width: 1.8),
                  ),
                ),
          child: Text(
            tok.raw,
            style: TextStyle(
              fontSize: _fontSize,
              height: 1.5,
              fontWeight: isUnknown ? FontWeight.w600 : FontWeight.w500,
              color: isUnknown ? unknownFg : k.deep,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCardList(
      KColors k, List<WordCard> cards, int unknownTotal) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              ChoiceChip(
                label: Text('仅生词 ($unknownTotal)'),
                selected: _listFilter == 'unknown',
                onSelected: (_) => setState(() => _listFilter = 'unknown'),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text('全部命中 (${_result!.uniqueCards.length})'),
                selected: _listFilter == 'all',
                onSelected: (_) => setState(() => _listFilter = 'all'),
              ),
              const Spacer(),
              if (cards.isNotEmpty)
                TextButton(
                  onPressed: () {
                    setState(() {
                      final unEnrolled = cards
                          .where((c) => !_enrolledOf(c))
                          .map((c) => c.id)
                          .toList();
                      if (_sel.length == unEnrolled.length &&
                          unEnrolled.isNotEmpty) {
                        _sel.clear();
                      } else {
                        _sel
                          ..clear()
                          ..addAll(unEnrolled);
                      }
                    });
                  },
                  child: const Text('全选未加入'),
                ),
            ],
          ),
        ),
        Expanded(
          child: cards.isEmpty
              ? Center(
                  child: Text('这篇内容里没有生词，覆盖率很高！',
                      style: TextStyle(color: k.t2)),
                )
              : ListView.builder(
                  itemCount: cards.length,
                  itemBuilder: (_, i) {
                    final card = cards[i];
                    final enrolled = _enrolledOf(card);
                    return WordTile(
                      card: card,
                      selectMode: true,
                      selected: _sel.contains(card.id),
                      selectable: !enrolled,
                      member: enrolled,
                      enrolled: enrolled,
                      strength: strengthOf(_levels, card.id),
                      onTap: () {
                        if (!enrolled) {
                          setState(() {
                            if (!_sel.add(card.id)) _sel.remove(card.id);
                          });
                        } else {
                          _openWord(card);
                        }
                      },
                      onLongPress: () => _openWord(card),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _PillTabItem {
  final String label;
  final IconData? icon;
  final String? badge;

  const _PillTabItem({
    required this.label,
    this.icon,
    this.badge,
  });
}

class _SegmentedPillBar extends StatelessWidget {
  final List<_PillTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final bool compact;

  const _SegmentedPillBar({
    required this.items,
    required this.selectedIndex,
    required this.onChanged,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.all(compact ? 2.5 : 3.5),
      decoration: BoxDecoration(
        color: dark ? k.surface : k.line.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(compact ? 10 : 13),
        border: Border.all(
          color: k.line.withValues(alpha: dark ? 0.7 : 0.45),
          width: 0.6,
        ),
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: EdgeInsets.symmetric(
                    vertical: compact ? 5 : 7,
                    horizontal: 6,
                  ),
                  decoration: BoxDecoration(
                    color: i == selectedIndex
                        ? (dark ? k.tint : k.surface)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(compact ? 8 : 10),
                    boxShadow: i == selectedIndex && !dark
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 6,
                              offset: const Offset(0, 1.5),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (items[i].icon != null) ...[
                        Icon(
                          items[i].icon,
                          size: compact ? 13 : 15,
                          color: i == selectedIndex ? k.deep : k.t2,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          items[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: compact ? 12 : 13,
                            fontWeight: i == selectedIndex
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: i == selectedIndex ? k.deep : k.t2,
                          ),
                        ),
                      ),
                      if (items[i].badge != null) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 0.5),
                          decoration: BoxDecoration(
                            color: i == selectedIndex
                                ? k.brand.withValues(alpha: 0.14)
                                : k.line.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            items[i].badge!,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: i == selectedIndex ? k.deep : k.t2,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FontSizePill extends StatelessWidget {
  final bool canDecrease;
  final bool canIncrease;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;

  const _FontSizePill({
    required this.canDecrease,
    required this.canIncrease,
    required this.onDecrease,
    required this.onIncrease,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Container(
      height: 26,
      decoration: BoxDecoration(
        color: k.bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: k.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(999),
            ),
            onTap: canDecrease ? onDecrease : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Center(
                child: Text(
                  'A-',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: canDecrease ? k.text : k.t3,
                  ),
                ),
              ),
            ),
          ),
          Container(width: 1, height: 14, color: k.border),
          InkWell(
            borderRadius: const BorderRadius.horizontal(
              right: Radius.circular(999),
            ),
            onTap: canIncrease ? onIncrease : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Center(
                child: Text(
                  'A+',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: canIncrease ? k.text : k.t3,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ParaActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ParaActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: k.bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: k.line.withValues(alpha: 0.75)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: k.deep),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: k.deep,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? k.tint : k.bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? k.brand.withValues(alpha: 0.45) : k.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? k.deep : k.t2,
          ),
        ),
      ),
    );
  }
}

class _LegendPill extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;

  const _LegendPill({
    required this.label,
    required this.bg,
    required this.fg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }
}
