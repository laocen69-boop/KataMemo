/// 跨模块词汇复现匹配器（Cross-Module Vocabulary Recycling）。
///
/// 将用户近期在「背词」中学过的有效实词（含词根与 Sastrawi 形态还原）
/// 与听力 / 口语 / 翻译题库文本匹配，自动排除极高频功能词与停用词，
/// 确保只有真正有巩固价值的词汇触发「含在学词」复现标记。
library;

import 'indo_morph.dart';
import 'models.dart';

/// 过滤掉超常见功能词/代词/连词，避免几乎每道题都被无意义标亮。
const Set<String> _kRecycleStopWords = {
  'aku', 'saya', 'kamu', 'anda', 'dia', 'kami', 'kita', 'mereka',
  'ini', 'itu', 'yang', 'dan', 'atau', 'tapi', 'tetapi', 'karena',
  'kalau', 'jika', 'bila', 'agar', 'supaya', 'bahwa', 'untuk', 'buat',
  'dengan', 'dari', 'pada', 'dalam', 'oleh', 'tentang', 'seperti',
  'tidak', 'bukan', 'belum', 'jangan', 'sudah', 'telah', 'sedang',
  'akan', 'masih', 'pernah', 'bisa', 'dapat', 'boleh', 'harus',
  'mau', 'ingin', 'juga', 'lagi', 'saja', 'hanya', 'sangat', 'sekali',
  'lebih', 'paling', 'ada', 'jadi', 'menjadi', 'adalah', 'ialah',
  'apa', 'siapa', 'mana', 'kapan', 'mengapa', 'kenapa', 'bagaimana',
  'berapa', 'sini', 'situ', 'sana', 'semua', 'setiap', 'beberapa',
  'satu', 'dua', 'tiga', 'empat', 'lima', 'orang', 'hari', 'waktu',
  'tahun', 'baik', 'baru', 'lama', 'besar', 'kecil', 'banyak',
};

final RegExp _kIdWordRe = RegExp(r"[a-zA-Zéêèáàîïóôúû]+(?:-[a-zA-Zéêèáàîïóôúû]+)?");

String _foldToken(String raw) {
  var s = raw.trim().toLowerCase();
  if (s.isEmpty) return '';
  s = s
      .replaceAll('é', 'e')
      .replaceAll('ê', 'e')
      .replaceAll('è', 'e')
      .replaceAll('á', 'a')
      .replaceAll('à', 'a')
      .replaceAll('î', 'i')
      .replaceAll('ï', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ô', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('û', 'u');
  return s;
}

/// 轻量跨模块复现匹配器（纯内存，毫秒级匹配全题库）。
class RecentVocabMatcher {
  /// 折叠词形或词根 -> 展示给用户的原词（保留最近学习优先顺序）。
  final Map<String, String> _keyToDisplay;

  const RecentVocabMatcher._(this._keyToDisplay);

  static const RecentVocabMatcher empty = RecentVocabMatcher._({});

  bool get isEmpty => _keyToDisplay.isEmpty;
  bool get isNotEmpty => _keyToDisplay.isNotEmpty;

  factory RecentVocabMatcher.fromCards(List<WordCard> cards) {
    if (cards.isEmpty) return empty;
    final map = <String, String>{};
    for (final c in cards) {
      if (c.word.contains(' ')) continue;
      final id = _foldToken(c.id.isNotEmpty ? c.id : c.word);
      if (id.length < 3 || _kRecycleStopWords.contains(id)) continue;
      map.putIfAbsent(id, () => c.word);

      final bw = _foldToken(c.baseWord ?? '');
      if (bw.length >= 3 && !_kRecycleStopWords.contains(bw)) {
        map.putIfAbsent(bw, () => c.word);
      }
      // 也提取 Sastrawi 词根，使学过 `mengirim` 的用户也能命中 `dikirim / kiriman`
      for (final p in indoMorphParses(id)) {
        if (p.root.length >= 4 && !_kRecycleStopWords.contains(p.root)) {
          map.putIfAbsent(p.root, () => c.word);
          break;
        }
      }
    }
    return map.isEmpty ? empty : RecentVocabMatcher._(map);
  }

  /// 返回 [idText] 中命中的近期在学词（去重，最多 [maxHits] 个）。
  List<String> matchedWords(String idText, {int maxHits = 3}) {
    if (_keyToDisplay.isEmpty || idText.trim().isEmpty) return const [];
    final hits = <String>[];
    final seen = <String>{};

    for (final m in _kIdWordRe.allMatches(idText)) {
      final tok = _foldToken(m.group(0)!);
      if (tok.length < 3 || _kRecycleStopWords.contains(tok)) continue;

      String? display = _keyToDisplay[tok];
      if (display == null) {
        for (final p in indoMorphParses(tok)) {
          final cand = _keyToDisplay[p.root];
          if (cand != null) {
            display = cand;
            break;
          }
        }
      }
      if (display != null && seen.add(display)) {
        hits.add(display);
        if (hits.length >= maxHits) break;
      }
    }
    return hits;
  }

  bool hasMatch(String idText) => matchedWords(idText, maxHits: 1).isNotEmpty;
}
