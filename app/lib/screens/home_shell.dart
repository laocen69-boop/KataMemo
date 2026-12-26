library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemNavigator;
import 'package:provider/provider.dart';

import '../ai_tools.dart' show AiHomeTabs;
import '../app_state.dart';
import '../native_channel.dart';
import '../platform/io_shim.dart' show Platform;
import '../theme/k_colors.dart';
import '../version.dart' show kAiChat;
import '../widgets/ai_widgets.dart' show AiContextHub, openGeneralAi;
import '../widgets/first_notice.dart';
import '../widgets/kata_coach_tour.dart';
import '../widgets/k_polish.dart';
import '../widgets/web_audio_pill.dart';
import 'ai_settings_screen.dart' show openAiSettings;
import 'knowledge_hub_screen.dart';
import 'study_screen.dart';
import 'search_screen.dart';
import 'stats_screen.dart';
import 'text_reader_screen.dart';
import 'tools_screen.dart';
import 'profile_screen.dart';

String cleanLookupText(String raw) {
  final collapsed = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  return collapsed
      .replaceAll(RegExp(r'^[^\p{L}\p{N}]+', unicode: true), '')
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+$', unicode: true), '');
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  final Set<int> _visited = {0};
  final _studyActive = ValueNotifier<bool>(true);
  final _studyTick = ValueNotifier<int>(0);
  final _libraryTick = ValueNotifier<int>(0);
  final _toolsTick = ValueNotifier<int>(0);

  final _statsTick = ValueNotifier<int>(0);
  final _profileTick = ValueNotifier<int>(0);
  late final List<Widget> _pages = [
    StudyScreen(focusTick: _studyTick, activeListenable: _studyActive),
    KnowledgeHubScreen(focusTick: _libraryTick, onGoStudy: _goStudyTab),
    ToolsScreen(focusTick: _toolsTick),
    StatsScreen(focusTick: _statsTick),
    ProfileScreen(focusTick: _profileTick),
  ];

  void _goStudyTab() {
    _visited.add(0);
    if (_tab != 0) setState(() => _tab = 0);
    _studyTick.value++;
  }

  DateTime? _lastBackAt;

  void _onBack() {
    if (_tab != 0) {
      _selectTab(0);
      return;
    }
    final now = DateTime.now();
    final last = _lastBackAt;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBackAt = now;
    _showExitHint();
  }

  void _showExitHint() {
    final k = context.k;
    final m = ScaffoldMessenger.of(context);
    m.clearSnackBars();
    m.showSnackBar(SnackBar(
      duration: const Duration(milliseconds: 1600),
      behavior: SnackBarBehavior.floating,
      backgroundColor: k.surface,
      elevation: 6,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: k.border, width: 1),
      ),
      content: Row(
        children: [
          Icon(Icons.keyboard_return, size: 17, color: k.deep),
          const SizedBox(width: 8),
          Text('再按一次退出',
              style: TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w600, color: k.text)),
        ],
      ),
    ));
  }

  int _badge = 0;

  late final AppState _app;

  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();

    AiHomeTabs.select = _selectTab;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshTaskBadge();
      _maybeShowNotice();
      _consumeProcessText();
    });
    _landNewUserOnLibrary();
    if (!kIsWeb &&
        Platform.isAndroid &&
        !Platform.environment.containsKey('FLUTTER_TEST')) {
      kNativeChannel.setMethodCallHandler((call) async {
        if (call.method == 'onProcessText') {
          final raw = (call.arguments ?? '').toString();
          if (mounted) _openExternalLookup(raw);
        }
      });
    }

    _app.addListener(_onAppChanged);
  }

  Future<void> _landNewUserOnLibrary() async {
    final has = await _app.db.hasEnrolledCards();
    if (!has && mounted && _tab == 0) _selectTab(1);
  }

  Future<void> _maybeShowNotice() async {
    if (_app.noticeSeen || Platform.environment.containsKey('FLUTTER_TEST')) {
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            CoachTourController.maybeStart(context, 'core');
          }
        });
      }
      return;
    }
    if (!mounted) return;
    await showFirstNotice(context);
    await _app.markNoticeSeen();
    if (mounted) {
      await CoachTourController.maybeStart(context, 'core');
    }
  }

  void _onAppChanged() {
    if (!mounted) return;

    final revChanged = _app.queueRevision != _lastRev;
    final planChanged = _app.planRevision != _lastPlanRev;
    if (revChanged || planChanged) {
      _lastRev = _app.queueRevision;
      _lastPlanRev = _app.planRevision;
      final cached = (!revChanged && planChanged) ? _app.lastTodayPlan : null;
      if (cached != null) {
        final n = cached.taskLeft;
        if (n != _badge) setState(() => _badge = n);
      } else {
        _refreshTaskBadge();
      }
    }
  }

  int _lastRev = -1;
  int _lastPlanRev = -1;
  int _badgeSeq = 0;

  Future<void> _refreshTaskBadge() async {
    final seq = ++_badgeSeq;
    final plan = await _app.db.todayPlan(dailyQuota: _app.dailyQuota);
    final n = plan.taskLeft;
    if (!mounted || seq != _badgeSeq || n == _badge) return;
    setState(() => _badge = n);
  }

  Future<void> _consumeProcessText() async {
    if (kIsWeb ||
        !Platform.isAndroid ||
        Platform.environment.containsKey('FLUTTER_TEST') ||
        !_app.ready) {
      return;
    }
    try {
      final raw = await kNativeChannel.invokeMethod<String>('consumeProcessText');
      if (raw != null && raw.trim().isNotEmpty && mounted) {
        _openExternalLookup(raw);
      }
    } catch (_) {}
  }

  void _openExternalLookup(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || !mounted) return;
    final cleaned = cleanLookupText(trimmed);
    final isShortSingleLine =
        !trimmed.contains('\n') && cleaned.isNotEmpty && cleaned.length <= 80;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => isShortSingleLine
            ? SearchScreen(initialQuery: cleaned)
            : TextReaderScreen(initialText: trimmed),
      ),
    );
  }

  @override
  void dispose() {
    if (AiHomeTabs.select == _selectTab) AiHomeTabs.select = null;
    if (!kIsWeb &&
        Platform.isAndroid &&
        !Platform.environment.containsKey('FLUTTER_TEST')) {
      kNativeChannel.setMethodCallHandler(null);
    }
    _app.removeListener(_onAppChanged);
    AiContextHub.homePillVisible.value = false;
    _studyActive.dispose();
    _studyTick.dispose();
    _libraryTick.dispose();
    _toolsTick.dispose();
    _statsTick.dispose();
    _profileTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hideNav = _tab == 0 &&
        context.select<AppState, bool>((a) => a.studyFocusMode);
    final aiFabOn = context.select<AppState, bool>((a) => a.aiFab);
    final showAiFab = kAiChat && aiFabOn && (_tab == 1 || _tab == 2 || _tab == 3);
    if (AiContextHub.homePillVisible.value != showAiFab) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) AiContextHub.homePillVisible.value = showAiFab;
      });
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _onBack();
      },
      child: HomeTabs(
        select: _selectTab,
        child: Scaffold(
          body: Stack(
            children: [
              IndexedStack(
                index: _tab,
                children: [
                  for (var i = 0; i < _pages.length; i++)
                    _visited.contains(i) ? _pages[i] : const SizedBox.shrink(),
                ],
              ),
              const Positioned.fill(child: WebAudioPackPill()),
            ],
          ),
          floatingActionButton: showAiFab
              ? _AiFloatingPill(
                  onTap: () {
                    final ready = context.read<AppState>().aiReady;
                    if (ready) {
                      openGeneralAi(context);
                    } else {
                      openAiSettings(context);
                    }
                  },
                )
              : null,
          bottomNavigationBar: hideNav
              ? null
              : Container(
                  color: context.k.surface,
                  padding: const EdgeInsets.only(bottom: kIsWeb ? 20 : 0),
                  child: _FlatNavBar(
                    index: _tab,
                    taskBadge: _badge,
                    items: const [
                      (icon: Icons.school_outlined, active: Icons.school, label: '背词'),
                      (
                        icon: Icons.menu_book_outlined,
                        active: Icons.menu_book,
                        label: '知识库'
                      ),
                      (
                        icon: Icons.bolt_outlined,
                        active: Icons.bolt_rounded,
                        label: '实战'
                      ),
                      (
                        icon: Icons.insights_outlined,
                        active: Icons.insights,
                        label: '统计'
                      ),
                      (icon: Icons.person_outline, active: Icons.person, label: '我的'),
                    ],
                    onTap: _selectTab,
                  ),
                ),
        ),
      ),
    );
  }

  void _selectTab(int i) {
    if (i != 0 && _app.studyFocusMode) {
      _app.setStudyFocusMode(false);
    }
    final firstVisit = _visited.add(i);
    if (i != _tab && !firstVisit) {

      if (i == 0) {
        _studyTick.value++;
        _refreshTaskBadge();
      }
      if (i == 1) _libraryTick.value++;
      if (i == 2) _toolsTick.value++;
      if (i == 3) _statsTick.value++;
      if (i == 4) _profileTick.value++;
    } else if (i != _tab && i == 0) {
      _refreshTaskBadge();
    }
    _studyActive.value = i == 0;
    setState(() => _tab = i);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (i == 0) CoachTourController.maybeStart(context, 'study');
      if (i == 1) CoachTourController.maybeStart(context, 'core');
      if (i == 2) CoachTourController.maybeStart(context, 'tools');
      if (i == 3) CoachTourController.maybeStart(context, 'stats');
    });
  }
}

class HomeTabs extends InheritedWidget {
  const HomeTabs({super.key, required this.select, required super.child});

  final void Function(int) select;

  static HomeTabs? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeTabs>();

  @override
  bool updateShouldNotify(HomeTabs oldWidget) => select != oldWidget.select;
}

class _FlatNavBar extends StatelessWidget {
  final int index;
  final void Function(int) onTap;
  final List<({IconData icon, IconData active, String label})> items;

  final int taskBadge;

  const _FlatNavBar({
    required this.index,
    required this.items,
    required this.onTap,
    this.taskBadge = 0,
  });

  @override
  Widget build(BuildContext context) {

    final active = context.k.brand;
    final inactive = context.k.nFaint2;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Container(
      decoration: BoxDecoration(
        color: context.k.surface,

        border: Border(top: BorderSide(color: context.k.g200)),
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SizedBox(
        height: 64,
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: Builder(builder: (context) {
                  final tile = KPressable(
                    scale: 0.94,
                    haptic: true,
                    onTap: () => onTap(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Icon(i == index ? items[i].active : items[i].icon,
                                size: 23, color: i == index ? active : inactive),
                            if (i == 0 && taskBadge > 0)
                              Positioned(
                                top: -6,
                                left: 12,
                                child: _Badge(count: taskBadge),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(items[i].label,
                            style: TextStyle(
                                fontSize: 10.5,
                                height: 1.1,
                                fontWeight: i == index
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: i == index ? active : inactive)),
                      ],
                    ),
                  );
                  return i == 2
                      ? CoachAnchor(id: 'core.tools_tab', child: tile)
                      : tile;
                }),
              ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final int count;
  const _Badge({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(

      padding: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: context.k.badge,
        borderRadius: BorderRadius.circular(9),
      ),
      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
      child: Text(count > 999 ? '999+' : '$count',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 10.5,
              height: 1.25,
              color: context.k.onbrand,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()])),
    );
  }
}

class _AiFloatingPill extends StatelessWidget {
  final VoidCallback onTap;
  const _AiFloatingPill({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Tooltip(
      message: 'AI 印尼语助手',
      child: KPressable(
        key: const ValueKey('home-ai-fab'),
        scale: 0.94,
        haptic: true,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  k.deep.withValues(alpha: 0.94),
                  k.brand.withValues(alpha: 0.94),
                ],
              ),
              border: Border.all(
                color: k.onbrand.withValues(alpha: 0.22),
                width: 0.8,
              ),
              boxShadow: [
                BoxShadow(
                  color: k.deep.withValues(alpha: 0.24),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.auto_awesome, size: 17, color: k.onbrand),
                const SizedBox(width: 5),
                Text(
                  '问 AI',
                  style: TextStyle(
                    color: k.onbrand,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
