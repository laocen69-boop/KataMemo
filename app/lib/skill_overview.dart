/// 听说读写译五项技能统一进度聚合（纯 Dart · 零 Schema 改动）。
library;

import 'dart:convert';

import 'db.dart';
import 'listening_studio.dart';
import 'reader_articles.dart' show kBuiltInArticles;
import 'speaking_studio.dart';
import 'translation_studio.dart';
import 'writing_studio.dart';

enum SkillKind { listening, speaking, reading, writing, translation }

class SkillStat {
  final SkillKind kind;
  final String label;
  final int mastered;
  final int total;
  final int wrong;
  final int due;

  const SkillStat({
    required this.kind,
    required this.label,
    required this.mastered,
    required this.total,
    required this.wrong,
    required this.due,
  });

  double get progress =>
      total <= 0 ? 0.0 : (mastered / total).clamp(0.0, 1.0);
}

class SkillOverview {
  final List<SkillStat> skills;
  final int readerArticlesRead;

  const SkillOverview({
    required this.skills,
    required this.readerArticlesRead,
  });

  int get totalDue => skills.fold<int>(0, (a, b) => a + b.due);
  int get totalWrong => skills.fold<int>(0, (a, b) => a + b.wrong);
  int get totalMastered => skills.fold<int>(
        0,
        (a, b) => b.kind == SkillKind.reading ? a : a + b.mastered,
      );

  SkillStat of(SkillKind kind) =>
      skills.firstWhere((s) => s.kind == kind);

  SkillStat? get recommended {
    final candidates = [
      for (final s in skills)
        if (s.kind != SkillKind.reading) s,
    ];
    SkillStat? bestDue;
    for (final s in candidates) {
      if (s.due > 0 && (bestDue == null || s.due > bestDue.due)) {
        bestDue = s;
      }
    }
    if (bestDue != null) return bestDue;

    SkillStat? bestWrong;
    for (final s in candidates) {
      if (s.wrong > 0 && (bestWrong == null || s.wrong > bestWrong.wrong)) {
        bestWrong = s;
      }
    }
    return bestWrong;
  }

  static int _countDue(Iterable<int> timestamps, int nowMs) {
    var count = 0;
    for (final ts in timestamps) {
      if (ts <= nowMs) count++;
    }
    return count;
  }

  factory SkillOverview.fromRaw({
    String? listeningRaw,
    String? speakingRaw,
    String? writingRaw,
    String? translationRaw,
    String? readerHistoryRaw,
    int? nowMs,
  }) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final listen = ListeningProgress.fromJsonString(listeningRaw);
    final speak = SpeakingProgress.fromJsonString(speakingRaw);
    final write = WritingProgress.fromJsonString(writingRaw);
    final trans = TranslationProgress.fromJsonString(translationRaw);

    var articlesRead = 0;
    if (readerHistoryRaw != null && readerHistoryRaw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(readerHistoryRaw);
        if (decoded is List) {
          articlesRead = decoded.length;
        }
      } catch (_) {}
    }

    return SkillOverview(
      readerArticlesRead: articlesRead,
      skills: [
        SkillStat(
          kind: SkillKind.listening,
          label: '听力',
          mastered: listen.doneIds.length,
          total: 108,
          wrong: listen.wrongIds.length,
          due: _countDue(listen.nextReviewMs.values, now),
        ),
        SkillStat(
          kind: SkillKind.speaking,
          label: '口语',
          mastered: speak.doneIds.length,
          total: kSpeakingDrills.length,
          wrong: speak.wrongIds.length,
          due: _countDue(speak.nextReviewMs.values, now),
        ),
        SkillStat(
          kind: SkillKind.reading,
          label: '阅读',
          mastered: articlesRead,
          total: kBuiltInArticles.length,
          wrong: 0,
          due: 0,
        ),
        SkillStat(
          kind: SkillKind.writing,
          label: '写作',
          mastered: write.doneIds.length,
          total: kWritingTasks.length,
          wrong: write.wrongIds.length,
          due: _countDue(write.nextReviewMs.values, now),
        ),
        SkillStat(
          kind: SkillKind.translation,
          label: '翻译',
          mastered: trans.done.length,
          total: kCuratedTranslations.length,
          wrong: trans.wrong.length,
          due: _countDue(trans.nextReviewAt.values, now),
        ),
      ],
    );
  }

  static Future<SkillOverview> load(AppDb db, {int? nowMs}) async {
    final res = await Future.wait([
      db.metaGet('listening_progress_v1'),
      db.metaGet('speaking_progress_v1'),
      db.metaGet('writing_progress_v1'),
      db.metaGet('translation_progress_v1'),
      db.metaGet('reader_history_v1'),
    ]);
    return SkillOverview.fromRaw(
      listeningRaw: res[0],
      speakingRaw: res[1],
      writingRaw: res[2],
      translationRaw: res[3],
      readerHistoryRaw: res[4],
      nowMs: nowMs,
    );
  }
}
