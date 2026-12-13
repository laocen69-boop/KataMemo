library;

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ai_chat.dart' show aiVendorNames;
import '../ai_roleplay.dart' show aiRoleplayContext, kAiRoleplayScenarios;
import '../app_state.dart';
import '../dict_import/dict_store.dart';
import '../grammar/grammar_edit.dart' show kGScopeGrammar;
import '../theme/k_colors.dart';
import '../version.dart' show kAiChat;
import '../widgets/ai_chat_sheet.dart' show showAiChat;
import '../widgets/ai_roleplay_sheet.dart' show showAiRoleplaySheet;
import '../widgets/ai_widgets.dart' show openGeneralAi;
import '../widgets/kata_coach_tour.dart';
import '../widgets/postpone_sheet.dart' show showPostponeSheet;
import '../widgets/study_report_sheet.dart'
    show loadStudyReportData, showStudyReportSheet;
import 'ai_settings_screen.dart' show openAiSettings;
import 'dict_screen.dart';
import 'favorites_screen.dart';
import 'grammar/grammar_edits_screen.dart';
import 'grammar/grammar_hub_screen.dart';
import 'grammar/grammar_page_screen.dart' show GrammarPageScreen;
import 'listening_lab_screen.dart';
import 'micro_story_screen.dart';
import 'speaking_lab_screen.dart';
import 'writing_lab_screen.dart';
import 'scan_screen.dart';
import 'search_screen.dart';
import 'sentence_lab_screen.dart';
import 'text_reader_screen.dart';
import 'typing_studio_screen.dart';

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({super.key, this.focusTick});

  final ValueNotifier<int>? focusTick;

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  int _wordLists = 0;
  int _wordListCards = 0;
  int _overdueCount = 0;
  int _dictCount = 0;
  int _leechCount = 0;
  String? _lastGrammarId;
  bool _loadingReport = false;

  @override
  void initState() {
    super.initState();
    _load();
    widget.focusTick?.addListener(_load);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final app = context.read<AppState>();
      unawaited(app.grammar.ensureLoaded());
      unawaited(app.writing.ensureLoaded());
    });
  }

  @override
  void dispose() {
    widget.focusTick?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final db = context.read<AppState>().db;
    final lists = await db.listWordLists();
    final overdue = await db.overdueReviewCount();
    final lastG = await db.grammarLastCard();
    var dictCount = 0;
    try {
      dictCount = (await db.dictSources()).length;
    } catch (_) {}
    var leechCount = 0;
    try {
      leechCount = (await db.leechCards(minLapses: 2, limit: 100)).length;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _wordLists = lists.length;
      _wordListCards = [for (final l in lists) l.$3].fold(0, (a, b) => a + b);
      _overdueCount = overdue;
      _dictCount = dictCount;
      _leechCount = leechCount;
      _lastGrammarId = lastG;
    });
  }

  Future<void> _push(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) unawaited(_load());
  }

  Future<void> _openRoleplay(BuildContext context) async {
    final app = context.read<AppState>();
    if (!app.aiReady) {
      await openAiSettings(context);
      return;
    }
    final sel = await showAiRoleplaySheet(context, app);
    if (sel == null || !context.mounted) return;
    await showAiChat(
      context,
      aiRoleplayContext(sel.scenario, targetWords: sel.targetWords),
    );
  }

  Future<void> _openReport() async {
    if (_loadingReport) return;
    setState(() => _loadingReport = true);
    try {
      final app = context.read<AppState>();
      final data = await loadStudyReportData(
        app.db,
        currentBookName: app.book?.name,
      );
      if (!mounted) return;
      await showStudyReportSheet(context, data);
    } finally {
      if (mounted) setState(() => _loadingReport = false);
    }
  }

  Future<void> _openPostpone() async {
    final app = context.read<AppState>();
    final overdue = await app.db.overdueReviewCount();
    if (!mounted) return;
    final moved = await showPostponeSheet(
      context,
      app,
      overdueCount: overdue,
    );
    if (moved != null && moved > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已将 $moved 张逾期复习卡温和顺延')),
      );
    }
    if (mounted) unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final app = context.read<AppState>();
    final aiReady = context.select<AppState, bool>((a) => a.aiReady);
    final aiName = context.select<AppState, String>((a) => a.aiProvider.name);

    return Scaffold(
      backgroundColor: k.nBg,
      appBar: AppBar(
        title: const Text('工具'),
        titleTextStyle: mainAppBarTitleStyle(context),
        actions: [
          IconButton(
            key: const ValueKey('tools-search'),
            icon: const Icon(Icons.search),
            tooltip: '全库搜词',
            onPressed: () => _push(const SearchScreen()),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
        children: [

          ListenableBuilder(
            listenable: Listenable.merge([app.grammar, app.writing]),
            builder: (context, _) {
              final gReady = app.grammar.ready;
              final wReady = app.writing.ready;
              final gCount = gReady ? app.grammar.doc.pages.length : 0;
              final wCount = wReady ? app.writing.doc.pages.length : 0;
              final lastPage = gReady && _lastGrammarId != null
                  ? app.grammar.pageById[_lastGrammarId!]
                  : null;
              return CoachAnchor(
                id: 'tools.grammar',
                child: _GrammarHeroCard(
                  grammarCount: gCount,
                  writingCount: wCount,
                  lastTitle: lastPage?.title,
                  onContinueLast: lastPage == null
                      ? null
                      : () => _push(
                          GrammarPageScreen(repo: app.grammar, page: lastPage)),
                  onOpenGrammar: () => _push(const GrammarHubScreen()),
                  onOpenWriting: () =>
                      _push(const GrammarHubScreen(writing: true)),
                  onOpenNotes: () => _push(
                    GrammarEditsScreen(
                      repo: app.grammar,
                      scope: kGScopeGrammar,
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 18),

          const _SectionHeader(title: '实战工具', subtitle: '阅读 · 抓词 · 问答 · 查词'),
          const SizedBox(height: 8),
          CoachAnchor(
            id: 'tools.grid',
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _ToolGridCard(
                        key: const ValueKey('tools-reader'),
                        icon: Icons.auto_stories_outlined,
                        title: '生词高亮阅读',
                        subtitle: '粘贴文章标生词加词',
                        onTap: () => _push(const TextReaderScreen()),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ToolGridCard(
                        key: const ValueKey('tools-scan'),
                        icon: Icons.document_scanner_outlined,
                        title: kIsWeb ? '粘贴文本抓词' : '拍照 / 粘贴抓词',
                        subtitle:
                            kIsWeb ? '粘贴段落批量匹配加词' : '拍书本或粘贴段落加词',
                        onTap: () => _push(const ScanScreen()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (kAiChat) ...[
                      Expanded(
                        child: _ToolGridCard(
                          key: const ValueKey('tools-ai'),
                          icon: Icons.auto_awesome,
                          title: 'AI 印尼语助手',
                          subtitle: aiReady
                              ? '$aiName · 已就绪'
                              : '配置 ${aiVendorNames(max: 2, sep: '/')}',
                          badgeDot: aiReady,
                          onTap: () => aiReady
                              ? openGeneralAi(context)
                              : openAiSettings(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: _ToolGridCard(
                        key: const ValueKey('tools-dict'),
                        icon: Icons.menu_book_outlined,
                        title: '本地词典',
                        subtitle: _dictCount > 0
                            ? '已导入 $_dictCount 本词典'
                            : '查词 / 导入第三方词典',
                        onTap: () => _push(const DictScreen()),
                      ),
                    ),
                    if (!kAiChat) const Spacer(),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          const _SectionHeader(title: '学习资产与效率', subtitle: '词单 · 战报 · 节奏调整'),
          const SizedBox(height: 8),
          CoachAnchor(
            id: 'tools.assets',
            child: Container(
            decoration: BoxDecoration(
              color: k.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: k.line.withValues(alpha: 0.75),
                width: 0.6,
              ),
            ),
            child: Column(
              children: [
                if (kAiChat) ...[
                  _ToolListRow(
                    key: const ValueKey('tools-roleplay-row'),
                    icon: Icons.forum_outlined,
                    title: 'AI 情景对话',
                    subtitle: '${kAiRoleplayScenarios.length} 个日常 / 校园 / 商务实战对话',
                    onTap: () => _openRoleplay(context),
                  ),
                  Divider(height: 1, thickness: 0.5, indent: 56, color: k.line),
                  _ToolListRow(
                    key: const ValueKey('tools-sentence-lab'),
                    icon: Icons.rate_review_outlined,
                    title: '造句与翻译工坊',
                    subtitle: '今日词造句 · 汉译印 / 印译汉双向精练（离线 Diff + AI 精批）',
                    onTap: () => _push(const SentenceLabScreen()),
                  ),
                  Divider(height: 1, thickness: 0.5, indent: 56, color: k.line),
                  _ToolListRow(
                    key: const ValueKey('tools-listening-lab'),
                    icon: Icons.headphones_outlined,
                    title: '分级听力与听写工坊',
                    subtitle: 'BIPA 1–6 真人精听 90 题 · 盲听/填空/全句听写 + AI 实时自由练',
                    onTap: () => _push(const ListeningLabScreen()),
                  ),
                  Divider(height: 1, thickness: 0.5, indent: 56, color: k.line),
                  _ToolListRow(
                    key: const ValueKey('tools-speaking-lab'),
                    icon: Icons.record_voice_over_outlined,
                    title: '分级口语陪练工坊',
                    subtitle: 'BIPA 1–7 情景跟读 35 句 · AI 语音陪练 + DeepSeek TTS/ASR 一键接',
                    onTap: () => _push(const SpeakingLabScreen()),
                  ),
                  Divider(height: 1, thickness: 0.5, indent: 56, color: k.line),
                  _ToolListRow(
                    key: const ValueKey('tools-writing-lab'),
                    icon: Icons.edit_note_outlined,
                    title: '应用文写作与评估工坊',
                    subtitle: 'BIPA 1–7 五维练习评分 28 题 · Badan Bahasa / EYD V 规范诊断',
                    onTap: () => _push(const WritingLabScreen()),
                  ),
                  Divider(height: 1, thickness: 0.5, indent: 56, color: k.line),
                  _ToolListRow(
                    key: const ValueKey('tool-micro-story'),
                    icon: Icons.auto_stories_outlined,
                    title: '难词微情景串烧',
                    subtitle: '把 FSRS 顽固词与薄弱语法串成短文 · 免费朗读 + 完形巩固',
                    onTap: () => _push(const MicroStoryScreen()),
                  ),
                  Divider(height: 1, thickness: 0.5, indent: 56, color: k.line),
                ],
                _ToolListRow(
                  key: const ValueKey('tools-typing-studio'),
                  icon: Icons.keyboard_alt_outlined,
                  title: 'Qwerty 听音盲打',
                  subtitle: '逐键听音拼写 · 连击 Combo 与 WPM 速度训练',
                  onTap: () => _push(const TypingStudioScreen()),
                ),
                Divider(height: 1, thickness: 0.5, indent: 56, color: k.line),
                _ToolListRow(
                  key: const ValueKey('tools-leech-drill'),
                  icon: Icons.fitness_center_outlined,
                  title: '顽固词与错词特训',
                  subtitle: _leechCount > 0
                      ? '针对多次遗忘词与近期错词做拼写强化'
                      : '按 FSRS 遗忘记录筛选高频错词专项练习',
                  trailingBadge: _leechCount > 0 ? '$_leechCount 个顽固词' : null,
                  onTap: () => _push(
                    const TypingStudioScreen(
                        initialSource: TypingSource.leeches),
                  ),
                ),
                Divider(height: 1, thickness: 0.5, indent: 56, color: k.line),
                _ToolListRow(
                  key: const ValueKey('tools-favorites'),
                  icon: Icons.star_border_rounded,
                  title: '我的收藏与词单',
                  subtitle: _wordLists > 0
                      ? '$_wordLists 个词单 · $_wordListCards 张卡'
                      : '在单词详情页点星标收藏',
                  onTap: () => _push(const FavoritesScreen()),
                ),
                Divider(height: 1, thickness: 0.5, indent: 56, color: k.line),
                _ToolListRow(
                  key: const ValueKey('tools-report'),
                  icon: Icons.ios_share_outlined,
                  title: '生成学习战报',
                  subtitle: _loadingReport ? '正在汇总学习数据…' : '海报级打卡卡片与文字战报',
                  onTap: _openReport,
                ),
                Divider(height: 1, thickness: 0.5, indent: 56, color: k.line),
                _ToolListRow(
                  key: const ValueKey('tools-postpone'),
                  icon: Icons.event_repeat_rounded,
                  title: '断签温和顺延',
                  subtitle: _overdueCount > 0
                      ? '当前 $_overdueCount 张逾期卡可温和分摊'
                      : '逾期积压较多时按稳定度温和分摊',
                  trailingBadge:
                      _overdueCount > 0 ? '$_overdueCount 逾期' : null,
                  onTap: _openPostpone,
                ),
              ],
            ),
          ),
          ),
        ],
      ),
    );
  }
}

class _GrammarHeroCard extends StatelessWidget {
  final int grammarCount;
  final int writingCount;
  final String? lastTitle;
  final VoidCallback? onContinueLast;
  final VoidCallback onOpenGrammar;
  final VoidCallback onOpenWriting;
  final VoidCallback onOpenNotes;

  const _GrammarHeroCard({
    required this.grammarCount,
    required this.writingCount,
    required this.lastTitle,
    this.onContinueLast,
    required this.onOpenGrammar,
    required this.onOpenWriting,
    required this.onOpenNotes,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: k.deep.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [k.deep, k.brand],
                ),
              ),
            ),
          ),
          Positioned(
            right: -24,
            top: -30,
            child: Container(
              width: 118,
              height: 118,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          ),
          Positioned(
            right: 40,
            bottom: 12,
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25),
                          width: 0.6,
                        ),
                      ),
                      child: const Text(
                        '核心语言知识库',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Spacer(),
                    InkWell(
                      key: const ValueKey('tools-grammar-notes'),
                      onTap: onOpenNotes,
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.edit_note_outlined,
                                color: Colors.white, size: 13.5),
                            SizedBox(width: 3),
                            Text(
                              '我的笔记',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                key: const ValueKey('tools-grammar'),
                onTap: onOpenGrammar,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '印尼语语法手册',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.2,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${grammarCount > 0 ? '$grammarCount 篇专题 · ' : ''}词缀体系 / 易混辨析 / 句法详解',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.88),
                                fontSize: 12,
                              ),
                            ),
                            if (lastTitle != null && lastTitle!.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              InkWell(
                                key: const ValueKey('tools-grammar-continue'),
                                onTap: onContinueLast ?? onOpenGrammar,
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.play_arrow_rounded,
                                          size: 13, color: Colors.white),
                                      const SizedBox(width: 3),
                                      Flexible(
                                        child: Text(
                                          '继续阅读：$lastTitle',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.28),
                            width: 0.7,
                          ),
                        ),
                        child: const Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 19,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Divider(
                height: 1,
                thickness: 0.6,
                color: Colors.white.withValues(alpha: 0.18),
              ),
              InkWell(
                key: const ValueKey('tools-writing'),
                onTap: onOpenWriting,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 11, 14, 12),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.edit_note_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '写作指南${writingCount > 0 ? ' · $writingCount 篇' : ''} · 书信 / 通知 / 简历 / 句型',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.94),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: Colors.white.withValues(alpha: 0.85),
                        size: 19,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  const _SectionHeader({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: k.text,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          subtitle,
          style: TextStyle(fontSize: 11.5, color: k.nFaint2),
        ),
      ],
    );
  }
}

class _ToolGridCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool badgeDot;
  final VoidCallback onTap;

  const _ToolGridCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badgeDot = false,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Material(
      color: k.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: k.line.withValues(alpha: 0.75),
              width: 0.6,
            ),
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
                    child: Icon(icon, size: 19, color: k.deep),
                  ),
                  const Spacer(),
                  if (badgeDot)
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: k.brand,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: k.text,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: k.nT2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolListRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? trailingBadge;
  final VoidCallback onTap;

  const _ToolListRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailingBadge,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: k.tint.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: k.deep),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: k.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: k.nT2),
                  ),
                ],
              ),
            ),
            if (trailingBadge != null) ...[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: k.tint,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  trailingBadge!,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: k.deep,
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            Icon(Icons.chevron_right_rounded, size: 19, color: k.nFaint),
          ],
        ),
      ),
    );
  }
}
