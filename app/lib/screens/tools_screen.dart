library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ai_roleplay.dart' show aiRoleplayContext;
import '../app_state.dart';
import '../reader_articles.dart' show kBuiltInArticles;
import '../skill_overview.dart';
import '../speaking_studio.dart'
    show kPragmaticSpeakingDrills, kSpeakingDrills;
import '../theme/k_colors.dart';
import '../translation_studio.dart' show kCuratedTranslations;
import '../version.dart' show kAiChat;
import '../widgets/ai_chat_sheet.dart' show showAiChat;
import '../widgets/ai_roleplay_sheet.dart' show showAiRoleplaySheet;
import '../widgets/k_polish.dart';
import '../widgets/kata_coach_tour.dart';
import '../widgets/studio_shell.dart' show StudioBetaTag;
import '../writing_studio.dart' show kWritingTasks;
import 'ai_settings_screen.dart' show openAiSettings;
import 'listening_lab_screen.dart';
import 'micro_story_screen.dart';
import 'search_screen.dart';
import 'sentence_lab_screen.dart';
import 'speaking_lab_screen.dart';
import 'text_reader_screen.dart';
import 'typing_studio_screen.dart';
import 'writing_lab_screen.dart';

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({super.key, this.focusTick});

  final ValueNotifier<int>? focusTick;

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  int _leechCount = 0;
  SkillOverview? _skills;

  @override
  void initState() {
    super.initState();
    _load();
    widget.focusTick?.addListener(_load);
  }

  @override
  void dispose() {
    widget.focusTick?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final db = context.read<AppState>().db;
    var leechCount = 0;
    try {
      leechCount = (await db.leechCards(minLapses: 2, limit: 100)).length;
    } catch (_) {}
    SkillOverview? skills;
    try {
      skills = await SkillOverview.load(db);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _leechCount = leechCount;
      _skills = skills;
    });
  }

  String? _skillBadge(SkillKind kind) {
    final s = _skills?.of(kind);
    if (s == null) return null;
    if (kind == SkillKind.reading) {
      return s.mastered > 0 ? '已读 ${s.mastered} 篇' : null;
    }
    if (s.due > 0) return '${s.due} 待复习';
    if (s.mastered > 0) return '${s.mastered}/${s.total}';
    return null;
  }

  void _openSkill(SkillKind kind) {
    switch (kind) {
      case SkillKind.listening:
        _push(const ListeningLabScreen());
      case SkillKind.speaking:
        _push(const SpeakingLabScreen());
      case SkillKind.reading:
        _push(const TextReaderScreen());
      case SkillKind.writing:
        _push(const WritingLabScreen());
      case SkillKind.translation:
        _push(const SentenceLabScreen());
    }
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

  Future<void> _push(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final skills = _skills;
    final rec = skills?.recommended;
    final hasWork =
        skills != null && (skills.totalDue > 0 || skills.totalWrong > 0);

    return Scaffold(
      backgroundColor: k.nBg,
      appBar: AppBar(
        title: const Text('实战'),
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
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
        children: [
          // Layer 1 · 听说读写译 2x3 Bento Grid (1-tap access)
          Row(
            children: [
              const Expanded(
                child: _SectionHeader(title: '听说读写译', subtitle: '训练工坊'),
              ),
              if (hasWork && rec != null)
                FilledButton(
                  key: const ValueKey('tools-skill-hub-cta'),
                  onPressed: () => _openSkill(rec.kind),
                  style: FilledButton.styleFrom(
                    backgroundColor: k.orange2,
                    foregroundColor: k.onbrand,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    minimumSize: const Size(0, 40),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  child: Text(
                    '优先复习 · ${rec.label}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          CoachAnchor(
            id: 'tools.grid',
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _SkillBentoCard(
                        key: const ValueKey('tools-listening-lab'),
                        icon: Icons.volume_up_outlined,
                        title: '听力精听',
                        subtitle:
                            'BIPA 1–6 · ${_skills?.of(SkillKind.listening).total ?? 108} 题',
                        badge: _skillBadge(SkillKind.listening),
                        badgeAlert:
                            (_skills?.of(SkillKind.listening).due ?? 0) > 0,
                        onTap: () => _push(const ListeningLabScreen()),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SkillBentoCard(
                        key: const ValueKey('tools-speaking-lab'),
                        icon: Icons.forum_outlined,
                        title: '口语陪练',
                        subtitle:
                            'BIPA 1–7 · ${kSpeakingDrills.length + kPragmaticSpeakingDrills.length} 句',
                        badge: _skillBadge(SkillKind.speaking),
                        badgeAlert:
                            (_skills?.of(SkillKind.speaking).due ?? 0) > 0,
                        onTap: () => _push(const SpeakingLabScreen()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _SkillBentoCard(
                        key: const ValueKey('tools-reader'),
                        icon: Icons.auto_stories_outlined,
                        title: '生词精读',
                        subtitle: '分级+真语料 · ${kBuiltInArticles.length} 篇',
                        badge: _skillBadge(SkillKind.reading),
                        onTap: () => _push(const TextReaderScreen()),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SkillBentoCard(
                        key: const ValueKey('tools-writing-lab'),
                        icon: Icons.edit_note_outlined,
                        title: '应用文写作',
                        subtitle: 'BIPA 1–7 · ${kWritingTasks.length} 题',
                        badge: _skillBadge(SkillKind.writing),
                        badgeAlert:
                            (_skills?.of(SkillKind.writing).due ?? 0) > 0,
                        onTap: () => _push(const WritingLabScreen()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _SkillBentoCard(
                        key: const ValueKey('tools-sentence-lab'),
                        icon: Icons.rate_review_outlined,
                        title: '造句与翻译',
                        subtitle: '${kCuratedTranslations.length} 题双向精练',
                        badge: _skillBadge(SkillKind.translation),
                        badgeAlert:
                            (_skills?.of(SkillKind.translation).due ?? 0) > 0,
                        onTap: () => _push(const SentenceLabScreen()),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SkillBentoCard(
                        key: const ValueKey('tools-roleplay-row'),
                        icon: Icons.auto_awesome,
                        title: kAiChat ? 'AI 情景对话' : '微情景串烧',
                        subtitle: kAiChat ? '日常 / 校园 / 商务实战' : '难词短文巩固',
                        onTap: () => kAiChat
                            ? _openRoleplay(context)
                            : _push(const MicroStoryScreen()),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Layer 2 · 巩固特训
          const _SectionHeader(title: '巩固特训', subtitle: '串烧 · 盲打 · 顽固词'),
          const SizedBox(height: 8),
          CoachAnchor(
            id: 'tools.assets',
            child: Material(
              color: k.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: k.line.withValues(alpha: 0.75),
                  width: 0.6,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _ToolListRow(
                    key: const ValueKey('tool-micro-story'),
                    icon: Icons.auto_awesome_outlined,
                    title: '难词微情景串烧',
                    subtitle: 'FSRS 顽固词 + 薄弱语法串成短文 · 免费朗读',
                    onTap: () => _push(const MicroStoryScreen()),
                  ),
                  Divider(height: 1, thickness: 0.5, indent: 56, color: k.line),
                  _ToolListRow(
                    key: const ValueKey('tools-typing-studio'),
                    icon: Icons.keyboard_alt_outlined,
                    title: 'Qwerty 听音盲打',
                    subtitle: '逐键听音拼写 · 连击 Combo 与易错字母统计',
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
                    trailingBadge: _leechCount > 0 ? '$_leechCount 顽固词' : null,
                    onTap: () => _push(
                      const TypingStudioScreen(
                          initialSource: TypingSource.leeches),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 56),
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

class _SkillBentoCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? badge;
  final bool badgeAlert;
  final VoidCallback onTap;

  const _SkillBentoCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.badge,
    this.badgeAlert = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return KPressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        decoration: BoxDecoration(
          color: k.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: k.line.withValues(alpha: 0.75), width: 0.7),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: k.tint,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, size: 18, color: k.deep),
                ),
                const Spacer(),
                if (badge != null) ...[
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: badgeAlert
                          ? k.orange2.withValues(alpha: 0.14)
                          : k.alt,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badge!,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: badgeAlert ? k.orange2 : k.t3,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                const StudioBetaTag(compact: true),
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
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: k.t3),
            ),
          ],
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
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: k.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const StudioBetaTag(compact: true),
                    ],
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
