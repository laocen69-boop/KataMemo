import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'data_repo.dart';
import 'db.dart';
import 'notifications.dart';
import 'perf_log.dart' show kFrameLog;
import 'screens/home_shell.dart';
import 'theme/k_colors.dart';
import 'version.dart' show kAppName, kOpenTheme;
import 'widgets/ai_widgets.dart' show AiFloatingBall, kRootNavKey;

/// 全局主字体：Plus Jakarta Sans（印尼官方数字视觉常用字体，SIL OFL 1.1），
/// 音标（IPA）与中文依次回退至 Noto Sans 与系统字体。
const String kAppFontFamily = 'PlusJakartaSans';
const bool _kBetaBanner =
    bool.fromEnvironment('KM_BETA_BANNER', defaultValue: false);
const List<String> kAppFontFallback = [
  if (!kIsWeb) 'NotoSans',
  'Noto Sans SC',
  'PingFang SC',
  'Microsoft YaHei',
];

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setPreferredOrientations(
      [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);

  if (kFrameLog) _installFrameLog();
  runApp(const KataMemoApp());
}

void _installFrameLog() {
  SchedulerBinding.instance.addTimingsCallback((timings) {
    for (final t in timings) {
      debugPrint(
          'KMF b=${(t.buildDuration.inMicroseconds / 1000).toStringAsFixed(1)} '
          'r=${(t.rasterDuration.inMicroseconds / 1000).toStringAsFixed(1)}');
    }
  });
}

class KataMemoApp extends StatelessWidget {
  const KataMemoApp({super.key});

  static ThemeData buildTheme(bool dark) => _AppBody.buildTheme(dark);

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppState(AppDb()),
      child: const _AppBody(),
    );
  }
}

class _AppBody extends StatelessWidget {
  const _AppBody();

  @override
  Widget build(BuildContext context) {

    final themeMode = context.select<AppState, ThemeMode>((a) => a.themeMode);
    final ready = context.select<AppState, bool>((a) => a.ready);
    final app = context.read<AppState>();
    return MaterialApp(
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.trackpad,
        },
      ),

      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        final mq = MediaQuery.of(context);
        final dark = Theme.of(context).brightness == Brightness.dark;
        KColors.current = kOpenTheme
            ? (dark ? KColorsBlue.dark : KColorsBlue.light)
            : (dark ? KColors.dark : KColors.light);
        final bool wideWeb = kIsWeb && mq.size.width > 500;
        final double targetW = wideWeb ? 420.0 : mq.size.width;
        const designW = 390.0;
        final scale = targetW / designW;
        final canvasH = mq.size.height / scale;
        Widget scaled = MediaQuery(
          data: mq.copyWith(
            size: Size(designW, canvasH),
            padding: mq.padding / scale,
            viewInsets: mq.viewInsets / scale,
            viewPadding: mq.viewPadding / scale,
          ),
          child: FittedBox(
            fit: BoxFit.fill,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: designW,
              height: canvasH,

              child: Stack(
                children: [
                  Positioned.fill(child: child),
                  const Positioned.fill(child: AiFloatingBall()),
                ],
              ),
            ),
          ),
        );
        if (wideWeb) {
          scaled = ColoredBox(
            color: dark ? const Color(0xFF0E1110) : const Color(0xFFEAF0ED),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints.tightFor(
                  width: targetW,
                  height: mq.size.height,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.symmetric(
                      vertical: BorderSide(
                        color: dark ? const Color(0xFF262D2A) : Colors.black12,
                        width: 0.8,
                      ),
                    ),
                    boxShadow: dark
                        ? const []
                        : const [
                            BoxShadow(
                              color: Colors.black12,
                              blurRadius: 24,
                            ),
                          ],
                  ),
                  child: ClipRect(child: scaled),
                ),
              ),
            ),
          );
        }

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            statusBarBrightness: dark ? Brightness.dark : Brightness.light,
          ),
          child: _kBetaBanner
              ? Column(
                  children: [
                    Container(
                      width: double.infinity,
                      color: const Color(0xFFD97706),
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: const SafeArea(
                        bottom: false,
                        child: Text(
                          '测试版 Beta · 仅用于验收',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                    Expanded(child: scaled),
                  ],
                )
              : scaled,
        );
      },
      title: kAppName,

      navigatorKey: kRootNavKey,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(false),
      darkTheme: buildTheme(true),

      themeMode: themeMode,
      home: _BootGate(app: app, ready: ready),
    );
  }

  static ThemeData buildTheme(bool dark) {

    final k = kOpenTheme
        ? (dark ? KColorsBlue.dark : KColorsBlue.light)
        : (dark ? KColors.dark : KColors.light);

    final base = dark ? const ColorScheme.dark() : const ColorScheme.light();
    final scheme = base.copyWith(
      primary: k.brand,
      onPrimary: k.onbrand,
      secondary: k.deep,
      onSecondary: k.onbrand,
      primaryContainer: k.tint,
      onPrimaryContainer: k.deep,
      secondaryContainer: k.tint,
      onSecondaryContainer: k.deep,

      inversePrimary: k.brand,

      surfaceTint: Colors.transparent,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: <ThemeExtension<dynamic>>[k],
      scaffoldBackgroundColor: k.bg,
      fontFamily: kAppFontFamily,
      fontFamilyFallback: kAppFontFallback,
      appBarTheme: AppBarTheme(
        backgroundColor: k.surface,

        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        toolbarHeight: 56,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: k.text,
          letterSpacing: 0.2,
          fontFamily: kAppFontFamily,
          fontFamilyFallback: kAppFontFallback,
        ),
        shape: Border(bottom: BorderSide(color: k.line, width: 0.5)),
      ),
      cardTheme: CardThemeData(
        elevation: k.shadowOn ? 2 : 0,
        shadowColor: Colors.black26,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        color: k.surface,
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: k.deep,
          backgroundColor: k.surface,
          side: BorderSide(color: k.border, width: 1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: k.bg,
        selectedColor: k.tint,
        side: BorderSide(color: k.border, width: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        labelStyle: const TextStyle(
          fontSize: 13,
          fontFamily: kAppFontFamily,
          fontFamilyFallback: kAppFontFallback,
        ).copyWith(color: k.text),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? k.tint : k.surface),
          foregroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? k.deep : k.t2),
          side: WidgetStatePropertyAll(BorderSide(color: k.border, width: 1)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: TextStyle(color: k.faint),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: k.brand,
          foregroundColor: k.onbrand,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? k.surface : k.text,
        contentTextStyle: TextStyle(
          fontSize: 13.5,
          color: dark ? k.text : k.surface,
          fontFamily: kAppFontFamily,
          fontFamilyFallback: kAppFontFallback,
        ),
        actionTextColor: k.brand,
        elevation: k.shadowOn ? 3 : 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: dark ? BorderSide(color: k.border, width: 1) : BorderSide.none,
        ),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: k.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: k.surface,
        modalElevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        dragHandleColor: k.border,
        dragHandleSize: const Size(36, 4),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: k.surface,
        surfaceTintColor: Colors.transparent,
        elevation: k.shadowOn ? 4 : 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: k.border, width: 1),
        ),
      ),
    );
  }
}

class _ImportSplash extends StatelessWidget {
  const _ImportSplash({required this.repo});

  final DataRepo repo;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: ValueListenableBuilder<double?>(
            valueListenable: repo.importProgress,
            builder: (context, p, _) {
              final pct = p == null ? null : (p * 100).clamp(0, 100).round();
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(repo.importIsUpdate ? '词库已更新，正在重新导入' : '正在准备词库',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),

                    child: LinearProgressIndicator(
                        value: p,
                        minHeight: 6,
                        color: context.k.brand,
                        backgroundColor: context.k.tint),
                  ),
                  const SizedBox(height: 10),
                  Text(pct == null ? '读取中…' : '$pct%',
                      style: const TextStyle(
                          fontSize: 13,
                          fontFeatures: [FontFeature.tabularFigures()])),
                  const SizedBox(height: 18),
                  Text(
                      repo.importIsUpdate
                          ? '只在词库更新后需要一次，约数秒。\n学习记录、加入的词和自建词都不受影响。'
                          : (kIsWeb
                              ? '首次打开需载入本地词库，请稍候（约数秒）。'
                              : '只有第一次打开需要，约十秒。'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 12.5,
                          height: 1.5,
                          color: Theme.of(context).hintColor)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _BootGate extends StatefulWidget {
  const _BootGate({required this.app, required this.ready});

  final AppState app;
  final bool ready;

  @override
  State<_BootGate> createState() => _BootGateState();
}

class _BootGateState extends State<_BootGate> {
  late Future<void> _initFuture;

  @override
  void initState() {
    super.initState();
    _initFuture = widget.app.init();
  }

  void _retry() {
    setState(() {
      _initFuture = widget.app.init();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _initFuture,
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline,
                        size: 44, color: Theme.of(context).colorScheme.error),
                    const SizedBox(height: 12),
                    const Text(
                      '词库初始化失败',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '请退出无痕/隐私浏览模式，或改用系统自带浏览器（Safari / 华为·小米·OPPO·vivo 浏览器 / Edge / Chrome）后重试。\n\n${snap.error}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.5,
                        color: Theme.of(context).hintColor,
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _retry,
                      icon: const Icon(Icons.refresh),
                      label: const Text('重试'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        if (!widget.ready) return _ImportSplash(repo: widget.app.repo);

        NotificationService.init(enabled: widget.app.reminderOn);
        return const HomeShell();
      },
    );
  }
}
