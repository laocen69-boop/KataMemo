/// Mem0 范式学习者长期认知记忆（轻量纯 Dart，随 `BackupPack` 与云同步走）。
///
/// 从写作 / 口语 / 翻译评估结果中自动提炼结构化薄弱点事实（去重、计数、保留例证、上限 20 条），
/// 注入 AI 助手系统提示词与写作批改 Prompt，并在 AI 设置页可视化删除/清空。
library;

import 'dart:convert';

const String kLearnerMemoryMetaKey = 'learner_memory_v1';

class MemoryFact {
  final String id;
  final String category;
  final String summary;
  final int count;
  final int lastSeenMs;
  final List<String> examples;

  const MemoryFact({
    required this.id,
    required this.category,
    required this.summary,
    required this.count,
    required this.lastSeenMs,
    this.examples = const [],
  });

  MemoryFact copyWith({
    String? id,
    String? category,
    String? summary,
    int? count,
    int? lastSeenMs,
    List<String>? examples,
  }) =>
      MemoryFact(
        id: id ?? this.id,
        category: category ?? this.category,
        summary: summary ?? this.summary,
        count: count ?? this.count,
        lastSeenMs: lastSeenMs ?? this.lastSeenMs,
        examples: examples ?? this.examples,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'category': category,
        'summary': summary,
        'count': count,
        'lastSeenMs': lastSeenMs,
        if (examples.isNotEmpty) 'examples': examples,
      };

  static MemoryFact? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = (raw['id'] as String? ?? '').trim();
    final category = (raw['category'] as String? ?? '').trim();
    final summary = (raw['summary'] as String? ?? '').trim();
    if (id.isEmpty || summary.isEmpty) return null;
    final count = (raw['count'] as num?)?.toInt() ?? 1;
    final lastSeenMs = (raw['lastSeenMs'] as num?)?.toInt() ?? 0;
    final exRaw = raw['examples'];
    final examples = <String>[
      if (exRaw is List)
        for (final e in exRaw)
          if (e is String && e.trim().isNotEmpty) e.trim(),
    ];
    return MemoryFact(
      id: id,
      category: category.isEmpty ? 'general' : category,
      summary: summary,
      count: count < 1 ? 1 : count,
      lastSeenMs: lastSeenMs,
      examples: examples.take(3).toList(),
    );
  }
}

class LearnerMemory {
  static const int maxFacts = 20;
  static const int maxExamplesPerFact = 3;

  final List<MemoryFact> facts;

  const LearnerMemory({this.facts = const []});

  bool get isEmpty => facts.isEmpty;
  bool get isNotEmpty => facts.isNotEmpty;

  static LearnerMemory fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const LearnerMemory();
    try {
      final decoded = jsonDecode(raw);
      final list = decoded is Map ? decoded['facts'] : decoded;
      if (list is! List) return const LearnerMemory();
      final out = <MemoryFact>[];
      for (final item in list) {
        final f = MemoryFact.fromJson(item);
        if (f != null) out.add(f);
      }
      return LearnerMemory(facts: _sortedAndTrimmed(out));
    } catch (_) {
      return const LearnerMemory();
    }
  }

  String toJsonString() => jsonEncode({
        'v': 1,
        'facts': [for (final f in facts) f.toJson()],
      });

  static List<MemoryFact> _sortedAndTrimmed(List<MemoryFact> input) {
    final copy = List<MemoryFact>.from(input);
    copy.sort((a, b) {
      final c = b.count.compareTo(a.count);
      return c != 0 ? c : b.lastSeenMs.compareTo(a.lastSeenMs);
    });
    return copy.length > maxFacts ? copy.sublist(0, maxFacts) : copy;
  }

  LearnerMemory recordFact({
    required String id,
    required String category,
    required String summary,
    String? example,
    int? nowMs,
  }) {
    final ts = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final cleanEx = example?.trim() ?? '';
    final list = List<MemoryFact>.from(facts);
    final idx = list.indexWhere((f) => f.id == id);
    if (idx >= 0) {
      final cur = list[idx];
      final ex = List<String>.from(cur.examples);
      if (cleanEx.isNotEmpty && !ex.contains(cleanEx)) {
        if (ex.length >= maxExamplesPerFact) ex.removeAt(0);
        ex.add(cleanEx);
      }
      list[idx] = cur.copyWith(
        category: category,
        summary: summary,
        count: cur.count + 1,
        lastSeenMs: ts,
        examples: ex,
      );
    } else {
      list.add(MemoryFact(
        id: id,
        category: category,
        summary: summary,
        count: 1,
        lastSeenMs: ts,
        examples: cleanEx.isNotEmpty ? [cleanEx] : const [],
      ));
    }
    return LearnerMemory(facts: _sortedAndTrimmed(list));
  }

  LearnerMemory removeFact(String id) =>
      LearnerMemory(facts: facts.where((f) => f.id != id).toList());

  LearnerMemory clear() => const LearnerMemory();

  /// 从各工坊的扣分/问题诊断文本自动归类并沉淀认知记忆。
  LearnerMemory recordFromIssues(
    Iterable<String> issues, {
    required String source,
    int? nowMs,
  }) {
    var cur = this;
    final recordedInTurn = <String>{};
    for (final raw in issues) {
      final s = raw.trim();
      if (s.isEmpty) continue;
      final lower = s.toLowerCase();
      final shortEx = s.length > 48 ? '${s.substring(0, 48)}…' : s;

      void addOnce(String id, String cat, String summary) {
        if (!recordedInTurn.add(id)) return;
        cur = cur.recordFact(
          id: id,
          category: cat,
          summary: summary,
          example: shortEx,
          nowMs: nowMs,
        );
      }

      if (lower.contains('tidak baku') ||
          lower.contains('baku') ||
          s.contains('非标准') ||
          s.contains('不规范') ||
          s.contains('拼写') ||
          lower.contains('eyd')) {
        addOnce('eyd_tidak_baku', 'eyd', '易把非标准/口语拼写写入正式句（EYD V）');
      }
      if (lower.contains('di ') ||
          lower.contains('di-') ||
          s.contains('介词') ||
          s.contains('被动')) {
        addOnce('di_preposition', 'grammar', '介词 di 与被动前缀 di- 的分连写或语态易混');
      }
      if (s.contains('否定') || s.contains('极性') || lower.contains('negat')) {
        addOnce('negation_polarity', 'negation', '否定词（tidak / bukan / belum）极性易漏或误用');
      }
      if (s.contains('口语') || s.contains('语域') || s.contains('非正式')) {
        addOnce('colloquial_register', 'register', '正式书面/商务语境下易混入口语词');
      }
      if (s.contains('语序') || s.contains('词序') || s.contains('主语')) {
        addOnce('passive_word_order', 'grammar', '被动句或主谓语序/核心结构易偏差');
      }
      if (s.contains('关键词') || s.contains('关键短语') || s.contains('漏译')) {
        addOnce('missing_key_phrase', 'vocab', '练习中易遗漏核心搭配或关键表达');
      }
    }
    return cur;
  }

  static String _catLabel(String cat) => switch (cat) {
        'eyd' => '规范',
        'grammar' => '语法',
        'negation' => '否定',
        'register' => '语域',
        'vocab' => '词汇',
        'listening' => '听力',
        _ => '综合',
      };

  String toPromptBlock({int maxFacts = 8}) {
    if (facts.isEmpty) return '';
    final top = facts.take(maxFacts);
    final lines = <String>[
      for (final f in top)
        '- [${_catLabel(f.category)}/×${f.count}] ${f.summary}'
            '${f.examples.isEmpty ? '' : '（近期例证：${f.examples.last}）'}',
    ];
    return lines.join('\n');
  }
}
