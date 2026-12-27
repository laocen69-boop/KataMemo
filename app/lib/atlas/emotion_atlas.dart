library;

import 'package:flutter/material.dart';

import '../theme/k_colors.dart';
import 'scene_atlas.dart';

/// 情绪感受场景图解（绑定 `topc_情绪感受`，覆盖 43/44 词并联动 `top_情感心理`）。
///
/// 2 视角面部表情教学图（全图面纯印尼语标签与图例，亮暗双模式自适应）：
/// - 视角 1「基本情绪」（`Emosi Dasar`）：`senang`/`gembira`/`sedih`/`marah`/`takut`/`kaget`/`malu`/`bosan`（8 词）；
/// - 视角 2「进阶情绪」（`Perasaan Lain`）：`kecewa`/`khawatir`/`puas`/`cemburu`/`bingung`/`grogi`/`bangga`/`tenang`（8 词）。
final SceneAtlas kEmotionAtlas = SceneAtlas(
  id: 'id_emotion',
  bookId: 'topc_情绪感受',
  title: '情绪感受',
  subtitle: '基本表情 · 进阶心境（纯印尼语图面）',
  sourceNote: '无文字表情教学插画（按 KBBI 规范词形标注；其余同主题词通过别名直连）',
  views: [
    AtlasViewSpec(
      id: 'basic',
      label: '基本情绪',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/emotion_basic.png',
      primaryLegendLabel: 'Positif',
      minorLegendLabel: 'Lainnya',
      painterBuilder: (ctx) => _EmotionCalloutPainter(
        anchors: _kBasicAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kBasicPins,
    ),
    AtlasViewSpec(
      id: 'nuanced',
      label: '进阶情绪',
      aspectRatio: 0.96,
      assetPath: 'assets/atlas/emotion_nuanced.png',
      primaryLegendLabel: 'Positif',
      minorLegendLabel: 'Lainnya',
      painterBuilder: (ctx) => _EmotionCalloutPainter(
        anchors: _kNuancedAnchors,
        k: ctx.k,
        isLight: Theme.of(ctx).brightness == Brightness.light,
      ),
      pins: _kNuancedPins,
    ),
  ],
);

typedef _EmLeader = ({double px, double py, double ax, double ay, bool top, bool minor});

// ── 视角 1：基本情绪（8 词，4 上 + 4 下）──
const List<AtlasPin> _kBasicPins = [
  AtlasPin(id: 'em_senang', x: 0.144, y: 0.062, wordId: 'senang', shortLabel: '高兴的；喜欢', kind: AtlasPinKind.label, displayName: 'Senang', badgeLabel: '积极'),
  AtlasPin(id: 'em_sedih', x: 0.615, y: 0.062, wordId: 'sedih', shortLabel: '悲伤；伤心', kind: AtlasPinKind.label, displayName: 'Sedih', badgeLabel: '消极', isMinor: true),
  AtlasPin(id: 'em_gembira', x: 0.380, y: 0.130, wordId: 'gembira', shortLabel: '高兴；喜悦', kind: AtlasPinKind.label, displayName: 'Gembira', badgeLabel: '积极'),
  AtlasPin(id: 'em_marah', x: 0.850, y: 0.140, wordId: 'marah', shortLabel: '生气；愤怒', kind: AtlasPinKind.label, displayName: 'Marah', badgeLabel: '消极', isMinor: true),
  AtlasPin(id: 'em_takut', x: 0.144, y: 0.855, wordId: 'takut', shortLabel: '害怕；敬畏', kind: AtlasPinKind.label, displayName: 'Takut', badgeLabel: '消极', isMinor: true),
  AtlasPin(id: 'em_malu', x: 0.617, y: 0.855, wordId: 'malu', shortLabel: '害羞；惭愧', kind: AtlasPinKind.label, displayName: 'Malu', badgeLabel: '情绪', isMinor: true),
  AtlasPin(id: 'em_kaget', x: 0.380, y: 0.938, wordId: 'kaget', shortLabel: '吓一跳；吃惊', kind: AtlasPinKind.label, displayName: 'Kaget', badgeLabel: '惊讶', isMinor: true),
  AtlasPin(id: 'em_bosan', x: 0.855, y: 0.938, wordId: 'bosan', shortLabel: '无聊；腻味', kind: AtlasPinKind.label, displayName: 'Bosan', badgeLabel: '消极', isMinor: true),
];

const List<_EmLeader> _kBasicAnchors = [
  (px: 0.144, py: 0.062, ax: 0.144, ay: 0.222, top: true, minor: false), // senang
  (px: 0.615, py: 0.062, ax: 0.615, ay: 0.214, top: true, minor: true), // sedih
  (px: 0.380, py: 0.130, ax: 0.380, ay: 0.197, top: true, minor: false), // gembira
  (px: 0.850, py: 0.140, ax: 0.850, ay: 0.218, top: true, minor: true), // marah
  (px: 0.144, py: 0.855, ax: 0.144, ay: 0.798, top: false, minor: true), // takut
  (px: 0.617, py: 0.855, ax: 0.617, ay: 0.798, top: false, minor: true), // malu
  (px: 0.380, py: 0.938, ax: 0.380, ay: 0.798, top: false, minor: true), // kaget
  (px: 0.855, py: 0.938, ax: 0.855, ay: 0.798, top: false, minor: true), // bosan
];

// ── 视角 2：进阶情绪（8 词，4 上 + 4 下）──
const List<AtlasPin> _kNuancedPins = [
  AtlasPin(id: 'en_kecewa', x: 0.149, y: 0.062, wordId: 'kecewa', shortLabel: '失望；不满', kind: AtlasPinKind.label, displayName: 'Kecewa', badgeLabel: '消极', isMinor: true),
  AtlasPin(id: 'en_puas', x: 0.631, y: 0.062, wordId: 'puas', shortLabel: '满意；满足', kind: AtlasPinKind.label, displayName: 'Puas', badgeLabel: '积极'),
  AtlasPin(id: 'en_khawatir', x: 0.389, y: 0.136, wordId: 'khawatir', shortLabel: '担心；焦虑', kind: AtlasPinKind.label, displayName: 'Khawatir', badgeLabel: '消极', isMinor: true),
  AtlasPin(id: 'en_cemburu', x: 0.865, y: 0.136, wordId: 'cemburu', shortLabel: '吃醋；嫉妒', kind: AtlasPinKind.label, displayName: 'Cemburu', badgeLabel: '消极', isMinor: true),
  AtlasPin(id: 'en_bingung', x: 0.165, y: 0.865, wordId: 'bingung', shortLabel: '困惑；发懵', kind: AtlasPinKind.label, displayName: 'Bingung', badgeLabel: '情绪', isMinor: true),
  AtlasPin(id: 'en_bangga', x: 0.630, y: 0.865, wordId: 'bangga', shortLabel: '自豪；骄傲', kind: AtlasPinKind.label, displayName: 'Bangga', badgeLabel: '积极'),
  AtlasPin(id: 'en_grogi', x: 0.387, y: 0.938, wordId: 'grogi', shortLabel: '紧张；怯场', kind: AtlasPinKind.label, displayName: 'Grogi', badgeLabel: '消极', isMinor: true),
  AtlasPin(id: 'en_tenang', x: 0.865, y: 0.938, wordId: 'tenang', shortLabel: '平静；冷静', kind: AtlasPinKind.label, displayName: 'Tenang', badgeLabel: '积极'),
];

const List<_EmLeader> _kNuancedAnchors = [
  (px: 0.149, py: 0.062, ax: 0.149, ay: 0.203, top: true, minor: true), // kecewa
  (px: 0.631, py: 0.062, ax: 0.631, ay: 0.200, top: true, minor: false), // puas
  (px: 0.389, py: 0.136, ax: 0.389, ay: 0.205, top: true, minor: true), // khawatir
  (px: 0.865, py: 0.136, ax: 0.865, ay: 0.205, top: true, minor: true), // cemburu
  (px: 0.165, py: 0.865, ax: 0.165, ay: 0.798, top: false, minor: true), // bingung
  (px: 0.630, py: 0.865, ax: 0.630, ay: 0.798, top: false, minor: false), // bangga
  (px: 0.387, py: 0.938, ax: 0.387, ay: 0.798, top: false, minor: true), // grogi
  (px: 0.865, py: 0.938, ax: 0.865, ay: 0.798, top: false, minor: false), // tenang
];

class _EmotionCalloutPainter extends CustomPainter {
  const _EmotionCalloutPainter({
    required this.anchors,
    required this.k,
    required this.isLight,
  });

  final List<_EmLeader> anchors;
  final KColors k;
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    for (final a in anchors) {
      final pStart = Offset(a.px * w, a.py * h);
      final pEnd = Offset(a.ax * w, a.ay * h);

      final lineColor = a.minor
          ? k.nFaint2.withValues(alpha: isLight ? 0.50 : 0.60)
          : k.brand.withValues(alpha: isLight ? 0.58 : 0.72);
      final lp = Paint()
        ..color = lineColor
        ..strokeWidth = 0.95
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      canvas.drawLine(pStart, pEnd, lp);

      final dotColor = a.minor ? k.nFaint2 : k.brand;
      canvas.drawCircle(pEnd, 3.8, Paint()..color = k.surface);
      canvas.drawCircle(pEnd, 2.5, Paint()..color = dotColor);
    }
  }

  @override
  bool shouldRepaint(covariant _EmotionCalloutPainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.k != k;
}
