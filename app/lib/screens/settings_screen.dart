library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../platform/io_shim.dart'
    show clearWebAudioCache, downloadWebAudioShards, webAudioCachedShardCount;

import '../audio.dart';
import '../theme/k_colors.dart';
import '../ai_chat.dart' show aiVendorNames;
import '../ai_tools.dart' show AiHomeTabs;
import '../app_state.dart';
import '../fsrs.dart';
import '../telemetry.dart' show kTelemetryEndpoint;
import '../widgets/kata_coach_tour.dart';
import '../widgets/postpone_sheet.dart';
import '../version.dart';
import 'algorithm_screen.dart';
import 'dict_screen.dart';
import '../widgets/ai_widgets.dart' show AiStatusPill;
import '../widgets/k_switch.dart';
import 'ai_settings_screen.dart';
import '../widgets/quota_dialog.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final k = context.k;
    return Scaffold(
      backgroundColor: k.bg,
      appBar: AppBar(

        centerTitle: false,
        titleSpacing: 0,
        backgroundColor: k.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 56,
        leading: Padding(
          padding: const EdgeInsets.only(left: 4),
          child: SizedBox(
            width: 40,
            height: 40,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: 22,
              tooltip: '返回',
              icon: Icon(Icons.chevron_left, color: k.text),
              onPressed: () => Navigator.maybePop(context),
            ),
          ),
        ),
        title: Text(
          '设置',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: k.text,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
        children: [
          _Group(
            title: '学习',
            first: true,
            children: [
              _Row(
                key: const ValueKey('settings.row.今日卡量'),
                title: '今日卡量',

                subtitle: '今天「复习 + 新词」一共学几张；到期复习优先排',
                trailing: Text('${app.dailyQuota} 张',
                    style: TextStyle(fontSize: 16, color: k.brand)),
                onTap: () => showQuotaDialog(context, app),
              ),
              _Row(
                key: const ValueKey('settings.row.学习方向'),
                title: '学习方向',
                subtitle: app.studyMode == 'id2zh'
                    ? '印尼语 → 中文（看词想义）'
                    : '中文 → 印尼语（看义想词）',
                trailing: Icon(Icons.swap_horiz, size: 22, color: k.t2),
                onTap: () {
                  showModalBottomSheet(
                    context: context,
                    builder: (ctx) => SafeArea(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ListTile(
                            title: const Text('印尼语 → 中文'),
                            subtitle: const Text('看印尼语单词，回忆中文释义（推荐）'),
                            trailing: app.studyMode == 'id2zh'
                                ? Icon(Icons.check, color: k.brand)
                                : null,
                            onTap: () {
                              app.setStudyMode('id2zh');
                              Navigator.pop(ctx);
                            },
                          ),
                          ListTile(
                            title: const Text('中文 → 印尼语'),
                            subtitle: const Text('看中文释义，回忆印尼语单词（强化输出）'),
                            trailing: app.studyMode == 'zh2id'
                                ? Icon(Icons.check, color: k.brand)
                                : null,
                            onTap: () {
                              app.setStudyMode('zh2id');
                              Navigator.pop(ctx);
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              if (!kIsWeb)
                _Row(
                  key: const ValueKey('settings.row.每日学习提醒'),
                  title: '每日学习提醒',
                  subtitle: '每天 21:00 未完成学习时提醒',
                  trailing: KSwitch(
                    value: app.reminderOn,
                    onChanged: (v) => app.setReminderOn(v),
                  ),
                  onTap: () => app.setReminderOn(!app.reminderOn),
                ),
              _Row(
                key: const ValueKey('settings.row.高级与算法'),
                title: '高级与算法',
                subtitle:
                    '保留率 ${(app.retention * 100).round()}% · ${app.simpleRating ? '二档评分' : '四档评分'} · 均衡${app.loadBalance ? '开' : '关'}',
                trailing: Icon(Icons.chevron_right, size: 22, color: k.t3),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const _AdvancedStudySettingsScreen(),
                  ),
                ),
              ),
            ],
          ),
          _Group(
            title: '发音',
            children: [
              _Row(
                key: const ValueKey('settings.row.自动朗读'),
                title: '自动朗读',
                subtitle: '翻面后自动播放发音',
                trailing: KSwitch(
                  value: app.autoSpeak,
                  onChanged: (v) => app.setAutoSpeak(v),
                ),
                onTap: () => app.setAutoSpeak(!app.autoSpeak),
              ),
              if (kIsWeb)
                _Row(
                  key: const ValueKey('settings.row.离线语音包'),
                  title: '离线语音包（防卡顿）',
                  subtitle: '集中缓存在浏览器沙盒中，不占手机文件目录',
                  trailing: Icon(Icons.download_for_offline_outlined,
                      size: 22, color: k.brand),
                  onTap: () => _showWebAudioPackSheet(context),
                ),
            ],
          ),
          _Group(
            title: '外观',
            children: [

              Builder(builder: (ctx) {
                final sysDark =
                    MediaQuery.platformBrightnessOf(ctx) == Brightness.dark;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('主题',
                          style: TextStyle(fontSize: 16, color: k.text)),
                      const SizedBox(height: 12),
                      _ThemeSegment(
                        value: app.themeMode,
                        onChanged: (m) => app.setThemeMode(m),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '跟随系统时，手机切换深浅色，这里立即跟着变。当前系统：'
                        '${sysDark ? '深色' : '浅色'}',
                        style: TextStyle(
                            fontSize: 12.5, height: 1.5, color: k.t3),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
          if (kAiChat)
            _Group(
              title: 'AI 助手',
              children: [
                _Row(
                  key: const ValueKey('settings.row.问一问'),
                  title: '问一问 · 模型与连接',
                  subtitle: app.aiReady
                      ? '${app.aiProvider.name} · ${app.aiConfig.model}'
                      : '支持 ${aiVendorNames(max: 5, sep: ' / ')}，填自己的 Key 即可',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AiStatusPill(
                          status: app.aiStatus, configured: app.aiReady),
                      Icon(Icons.chevron_right, size: 22, color: k.t3),
                    ],
                  ),
                  onTap: () => openAiSettings(context),
                ),
              ],
            ),
          _Group(
            title: '关于',
            children: [
              const _Row(
                key: ValueKey('settings.row.词库来源'),
                title: '词库来源',
                subtitle: '音标参考 KBBI + 维基百科（CC BY-SA 4.0）百科补充',
              ),
              const _Row(
                key: ValueKey('settings.row.发音来源'),
                title: '发音来源',
                subtitle: '印尼语神经网络合成音（男声，全库统一）',
              ),
              _Row(
                key: const ValueKey('settings.row.匿名使用统计'),
                title: '匿名学习计数',
                subtitle: '每天仅轻轻报一声「有人在背词」（不记 IP、不传词条与隐私），给作者一点继续更新的动力',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(Icons.info_outline, size: 18, color: k.nT2),
                      tooltip: '查看会发送什么',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _showTelemetryPreview(context),
                    ),
                    KSwitch(
                      value: app.telemetryOn,
                      onChanged: (v) => app.setTelemetryOn(v),
                    ),
                  ],
                ),
                onTap: () => app.setTelemetryOn(!app.telemetryOn),
              ),
              _Row(
                key: const ValueKey('settings.row.数据备份与换机'),
                title: '数据备份与换机',
                subtitle: kIsWeb
                    ? '导出或导入 JSON 备份（防清缓存丢进度，支持与安卓版互导）'
                    : '导出或导入 JSON 学习数据包，换机 / 重装不丢进度',
                trailing: Icon(Icons.chevron_right, size: 22, color: k.t3),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) =>
                          const AlgorithmScreen(scrollToBackup: true)),
                ),
              ),
              _Row(
                key: const ValueKey('settings.row.记忆算法'),
                title: '记忆算法',

                subtitle: _algoSubtitle(app),
                trailing: Icon(Icons.chevron_right, size: 22, color: k.t3),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AlgorithmScreen()),
                ),
              ),

              _Row(
                key: const ValueKey('settings.row.本地词典'),
                title: '本地词典',
                subtitle: '导入自己的词表（CSV / TSV / JSON），用于问 AI 参考',
                trailing: Icon(Icons.chevron_right, size: 22, color: k.t3),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const DictScreen()),
                ),
              ),

              _Row(
                key: const ValueKey('settings.row.新手引导'),
                title: '新手引导与教程',
                subtitle: '按模块管理分步导览，可随时重置重看',
                trailing: Icon(Icons.chevron_right, size: 22, color: k.t3),
                onTap: () => _openCoachManager(context),
              ),

              _Row(
                key: const ValueKey('settings.row.版本'),
                title: '版本',
                trailing: Text('v$kAppVersion · build $kBuildNumber',
                    style: TextStyle(fontSize: 14, color: k.t3)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _algoSubtitle(AppState app) {
    const base = 'FSRS-6 · 21 个参数 · ';
    if (!app.fsrsPersonalized) return '$base官方默认参数';
    final ts = app.fsrsWeightsTs;
    if (ts == null || ts <= 0) return '$base个性化参数';
    final d = DateTime.fromMillisecondsSinceEpoch(ts);
    return '$base个性化参数（${d.month}月${d.day}日导入）';
  }

  static String _retentionHint(double r) {
    if (r <= 0.85) {
      return '间隔显著拉长，复习压力更轻，留给新词的名额更多';
    }
    if (r <= 0.88) {
      return '复习负担偏轻，兼顾推进速度与记忆牢度';
    }
    if (r <= 0.91) {
      return '官方默认推荐区间（90%），效率与牢度最均衡';
    }
    return '间隔明显缩短，复习量会显著增加（可能占满今日卡量）';
  }

  static void _retentionDialog(BuildContext context, AppState app) {
    var r = app.retention;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('记忆强度'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('请求保留率：${(r * 100).round()}%'),
              Slider(
                value: r,
                min: 0.80,
                max: 0.95,
                divisions: 15,
                label: '${(r * 100).round()}%',
                onChanged: (v) => setState(() => r = v),
              ),
              Text(
                '${_retentionHint(r)}\n改动只影响之后新评的卡。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.45, color: context.k.t3),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            TextButton(
              onPressed: () {
                app.setRetention(r);
                Fsrs.requestedRetention = r;
                Navigator.pop(ctx);
              },
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCoachManager(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CoachTourManagerSheet(),
    );
  }
}

class _CoachTourManagerSheet extends StatefulWidget {
  const _CoachTourManagerSheet();

  @override
  State<_CoachTourManagerSheet> createState() => _CoachTourManagerSheetState();
}

class _CoachTourManagerSheetState extends State<_CoachTourManagerSheet> {
  bool _auto = true;
  Set<String> _seen = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = context.read<AppState>().db;
    final st = await CoachTourController.loadState(db);
    if (!mounted) return;
    setState(() {
      _auto = st.auto;
      _seen = st.seen;
      _loading = false;
    });
  }

  Future<void> _toggleAuto(bool v) async {
    final db = context.read<AppState>().db;
    await CoachTourController.setAutoEnabled(db, v);
    if (!mounted) return;
    setState(() => _auto = v);
  }

  Future<void> _replay(CoachTourDef tour) async {
    final db = context.read<AppState>().db;
    await CoachTourController.resetOne(db, tour.id);
    CoachTourController.requestReplay(tour.id);
    if (!mounted) return;
    setState(() => _seen = {..._seen}..remove(tour.id));
    final tabIdx = switch (tour.id) {
      'study' => 0,
      'core' => 1,
      'tools' => 2,
      'stats' => 3,
      _ => null,
    };
    if (tabIdx != null && AiHomeTabs.select != null) {
      Navigator.of(context).pop();
      Navigator.of(context).pop();
      AiHomeTabs.select!(tabIdx);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已重置「${tour.name}」，下次进入对应页面将自动播放')),
    );
  }

  Future<void> _resetAll() async {
    final db = context.read<AppState>().db;
    await CoachTourController.resetAll(db);
    if (!mounted) return;
    setState(() => _seen = {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已重置全部新手引导，进入各模块时将重新播放')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.78,
      ),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: k.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 8),
              child: Row(
                children: [
                  Text('新手引导与教程',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: k.text)),
                  const Spacer(),
                  TextButton(
                    onPressed: _loading ? null : _resetAll,
                    child: const Text('全部重置'),
                  ),
                ],
              ),
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              )
            else ...[
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: k.nBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: k.line.withValues(alpha: 0.7), width: 0.7),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('进入新功能时自动弹出指引',
                                style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: k.text)),
                            const SizedBox(height: 2),
                            Text('关闭后不再自动打扰，仍可在此随时重看',
                                style:
                                    TextStyle(fontSize: 11.5, color: k.t3)),
                          ],
                        ),
                      ),
                      KSwitch(value: _auto, onChanged: _toggleAuto),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: kCoachTours.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final tour = kCoachTours[i];
                    final seen = _seen.contains(tour.id);
                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 11),
                      decoration: BoxDecoration(
                        color: k.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: k.line.withValues(alpha: 0.75), width: 0.7),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(tour.name,
                                        style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: k.text)),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: seen
                                            ? k.nFaint2.withValues(alpha: 0.12)
                                            : k.tint,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        seen ? '已看过' : '待触发',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: seen ? k.t3 : k.deep,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(tour.subtitle,
                                    style:
                                        TextStyle(fontSize: 11.5, color: k.t3)),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => _replay(tour),
                            child: const Text('重看'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  final String title;
  final List<Widget> children;

  final bool first;

  const _Group({
    required this.title,
    required this.children,
    this.first = false,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(8, first ? 8 : 18, 8, 6),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 14,
                decoration: BoxDecoration(
                  color: k.brand,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: k.t2,
                ),
              ),
            ],
          ),
        ),
        Container(

          key: ValueKey('settings.group.$title'),
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(16),

            boxShadow: k.shadowOn
                ? const [
                    BoxShadow(
                      color: Color(0x14153C2D),
                      blurRadius: 3,
                      offset: Offset(0, 1),
                    ),
                  ]
                : const [
                    BoxShadow(
                      color: Color(0x73000000),
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                  ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) Container(height: 1, color: k.line),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  const _Row({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final row = Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: TextStyle(fontSize: 16, color: k.text)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(fontSize: 12.5, height: 1.4, color: k.t3),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 12),
            trailing!,
          ],
        ],
      ),
    );

    if (onTap == null) return row;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: row,
    );
  }
}

class _ThemeSegment extends StatelessWidget {
  final ThemeMode value;
  final ValueChanged<ThemeMode> onChanged;
  const _ThemeSegment({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    const items = <(ThemeMode, String)>[
      (ThemeMode.system, '跟随系统'),
      (ThemeMode.light, '浅色'),
      (ThemeMode.dark, '深色'),
    ];
    return Container(
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration:
          BoxDecoration(color: k.alt, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          for (final (mode, label) in items)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(mode),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: value == mode ? k.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: value == mode && k.shadowOn
                        ? [
                            const BoxShadow(
                                color: Color(0x141D342C),
                                blurRadius: 8,
                                offset: Offset(0, 2)),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (value == mode) ...[
                        Icon(Icons.check, size: 15, color: k.deep),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              value == mode ? FontWeight.w600 : FontWeight.w400,
                          color: value == mode ? k.deep : k.t2,
                        ),
                      ),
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

void _showWebAudioPackSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _WebAudioPackSheet(),
  );
}

class _WebAudioPackSheet extends StatefulWidget {
  const _WebAudioPackSheet();

  @override
  State<_WebAudioPackSheet> createState() => _WebAudioPackSheetState();
}

class _WebAudioPackSheetState extends State<_WebAudioPackSheet> {
  int _cached = 0;
  bool _downloading = false;
  bool _cancelled = false;
  int _done = 0;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    _refreshCount();
  }

  Future<void> _refreshCount() async {
    final n = await webAudioCachedShardCount();
    if (mounted) setState(() => _cached = n);
  }

  Future<void> _download(int from, int to) async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _cancelled = false;
      _done = 0;
      _total = to - from + 1;
    });
    await downloadWebAudioShards(
      from,
      to,
      onProgress: (d, t) {
        if (mounted) {
          setState(() {
            _done = d;
            _total = t;
          });
        }
      },
      isCancelled: () => _cancelled || !mounted,
    );
    await _refreshCount();
    if (mounted) setState(() => _downloading = false);
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final ratio = _total > 0 ? (_done / _total).clamp(0.0, 1.0) : 0.0;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '离线语音包管理',
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w700, color: k.text),
            ),
            const SizedBox(height: 6),
            Text(
              '已本地缓存 $_cached 个数据包（集中存放在浏览器私有沙盒，不会出现在手机「文件」里）。',
              style: TextStyle(fontSize: 13, height: 1.45, color: k.t2),
            ),
            if (_downloading) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 7,
                  color: k.brand,
                  backgroundColor: k.tint,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('正在缓存分片 $_done / $_total…',
                      style: TextStyle(fontSize: 12.5, color: k.t2)),
                  TextButton(
                    onPressed: () => setState(() => _cancelled = true),
                    child: const Text('暂停'),
                  ),
                ],
              ),
            ] else ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _download(0, 11),
                icon: const Icon(Icons.bolt_rounded),
                label: const Text('下载前 12 个语音分片（约 174 MB）'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () =>
                    _download(0, AudioService.instance.webTotalShards - 1),
                icon: const Icon(Icons.cloud_download_outlined),
                label: const Text('下载全库离线语音（16 分片，约 233 MB）'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _cached >= AudioService.instance.webTotalShards
                    ? null
                    : () {
                        AudioService.instance.showWebPackPill();
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              duration: Duration(milliseconds: 1400),
                              content: Text('已恢复显示悬浮进度球')),
                        );
                      },
                icon: const Icon(Icons.picture_in_picture_alt_outlined),
                label: const Text('恢复显示悬浮进度球'),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: _cached == 0
                    ? null
                    : () async {
                        await clearWebAudioCache();
                        await _refreshCount();
                      },
                child: Text('清空本地语音缓存',
                    style: TextStyle(
                        color: _cached == 0
                            ? k.t3
                            : Theme.of(context).colorScheme.error)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

void _showTelemetryPreview(BuildContext context) {
  final k = context.k;
  const endpointSet = kTelemetryEndpoint != '';
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: k.surface,
      surfaceTintColor: Colors.transparent,
      title: const Text('会发送什么数据？',
          style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            endpointSet
                ? '开启后每天最多发一条轻量计数，内容就是下面这几行：'
                : '当前构建未配置接收地址（纯离线模式），下面仅展示开启后会发送的字段格式：',
            style: TextStyle(fontSize: 13, height: 1.5, color: k.t2),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: k.alt,
              borderRadius: BorderRadius.circular(10),
            ),
            child: SelectableText(
              '{\n'
              '  "event": "app_open / study_active",\n'
              '  "uid": "本机随机匿名编号（非设备号）",\n'
              '  "ver": "$kAppVersion",\n'
              '  "build": "$kBuildNumber",\n'
              '  "platform": "android / web",\n'
              '  "learned": 120,  // 仅 study_active\n'
              '  "streak": 3,     // 仅 study_active\n'
              '  "today": 20,     // 仅 study_active\n'
              '  "ts": 1735360000000\n'
              '}',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                height: 1.45,
                color: k.text,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '严格单向发送（无反向通道）；网关日志已脱敏不留 IP 与浏览器信息，不采账号或手机号，不上传你背了什么词或笔记内容，可随时关闭。',
            style: TextStyle(fontSize: 12, height: 1.45, color: k.nT2),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('知道了'),
        ),
      ],
    ),
  );
}

class _AdvancedStudySettingsScreen extends StatelessWidget {
  const _AdvancedStudySettingsScreen();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final k = context.k;
    return Scaffold(
      backgroundColor: k.bg,
      appBar: AppBar(
        backgroundColor: k.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 0,
        leadingWidth: 56,
        leading: Padding(
          padding: const EdgeInsets.only(left: 4),
          child: SizedBox(
            width: 40,
            height: 40,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: 22,
              tooltip: '返回',
              icon: Icon(Icons.chevron_left, color: k.text),
              onPressed: () => Navigator.maybePop(context),
            ),
          ),
        ),
        title: Text(
          '高级与算法',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: k.text,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
        children: [
          _Group(
            title: '调度与负荷',
            first: true,
            children: [
              _Row(
                key: const ValueKey('settings.row.记忆强度（请求保留率）'),
                title: '记忆强度（请求保留率）',
                subtitle:
                    '${(app.retention * 100).round()}% — 觉得间隔偏宽可调至 92%–95%，不必硬点「吃力」',
                trailing: Icon(Icons.tune, size: 22, color: k.t2),
                onTap: () => SettingsScreen._retentionDialog(context, app),
              ),
              _Row(
                key: const ValueKey('settings.row.复习负荷均衡'),
                title: '复习负荷均衡',
                subtitle: '自动摊平未来到期复习峰值，避免某天突然扎堆',
                trailing: KSwitch(
                  value: app.loadBalance,
                  onChanged: (v) => app.setLoadBalance(v),
                ),
                onTap: () => app.setLoadBalance(!app.loadBalance),
              ),
              _Row(
                key: const ValueKey('settings.row.断签温和顺延'),
                title: '断签温和顺延',
                subtitle: '逾期积压较多时，按记忆稳定度温和推迟部分复习',
                trailing:
                    Icon(Icons.event_repeat_rounded, size: 22, color: k.t2),
                onTap: () async {
                  final overdue = await app.db.overdueReviewCount();
                  if (!context.mounted) return;
                  final moved = await showPostponeSheet(
                    context,
                    app,
                    overdueCount: overdue,
                  );
                  if (moved != null && moved > 0 && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('已将 $moved 张逾期复习卡温和顺延')),
                    );
                  }
                },
              ),
            ],
          ),
          _Group(
            title: '界面与释义',
            children: [
              _Row(
                key: const ValueKey('settings.row.按钮显示复习时间'),
                title: '按钮显示复习时间',
                subtitle: '关闭时显示简洁语义提示，开启时显示下次复习天数（如 3天后）',
                trailing: KSwitch(
                  value: app.showIntervals,
                  onChanged: (v) => app.setShowIntervals(v),
                ),
                onTap: () => app.setShowIntervals(!app.showIntervals),
              ),
              _Row(
                key: const ValueKey('settings.row.评分防误触提示'),
                title: '评分防误触提示',
                subtitle: '翻面后在按钮上方提示「忘了或只眼熟必按不认识/再记」（也可点 × 关闭）',
                trailing: KSwitch(
                  value: app.showAgainHint,
                  onChanged: (v) => app.setShowAgainHint(v),
                ),
                onTap: () => app.setShowAgainHint(!app.showAgainHint),
              ),
              _Row(
                key: const ValueKey('settings.row.极简二档评分'),
                title: '极简二档评分',
                subtitle: '仅留「记得 / 再记」两档（默认四档），零纠结且杜绝误点污染 FSRS',
                trailing: KSwitch(
                  value: app.simpleRating,
                  onChanged: (v) => app.setSimpleRating(v),
                ),
                onTap: () => app.setSimpleRating(!app.simpleRating),
              ),
              _Row(
                key: const ValueKey('settings.row.按分类优先显示'),
                title: '按分类优先显示释义与例句',
                subtitle: '从专业词库加入记忆或浏览分类时，自动前置相关义项与例句',
                trailing: KSwitch(
                  value: app.smartSenseOn,
                  onChanged: (v) => app.setSmartSenseOn(v),
                ),
                onTap: () => app.setSmartSenseOn(!app.smartSenseOn),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
