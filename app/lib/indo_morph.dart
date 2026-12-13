/// 纯 Dart 印尼语 Sastrawi（Nazief-Adriani + ECS）多层派生/附着/重叠词形回溯。
///
/// 运行期零依赖，仅当词库中确有词根时才命中；内置 Sastrawi 非法词缀组合黑名单
/// （如 `be-...-i`、`di-...-an`、`ke-...-i`、`me-...-an`、`se-...-i`）。
library;

import 'derived_form.dart';

const _vowels = {'a', 'e', 'i', 'o', 'u'};

/// 生成 [folded]（已小写折叠的印尼语词形）的候选词根拆解列表，按优先级排序且去重。
List<DerivedParse> indoMorphParses(String folded) {
  final w = folded.trim();
  if (w.length < 4) return const [];

  final out = <DerivedParse>[];
  final seen = <String>{};

  void add(String root, String suffix) {
    if (root.length < 3 || root == w) return;
    final key = '$root\u0000$suffix';
    if (seen.add(key)) {
      out.add(DerivedParse(clicked: w, root: root, suffix: suffix));
    }
  }

  // 1. 重叠式（完全重叠 buku-buku；带前缀重叠 berlari-lari / sehari-hari）
  final dash = w.indexOf('-');
  if (dash > 0 && dash == w.lastIndexOf('-') && dash < w.length - 1) {
    final left = w.substring(0, dash);
    final right = w.substring(dash + 1);
    if (left == right) {
      add(left, '重叠式');
    } else if (right.length >= 3) {
      for (final p in const ['ber', 'ter', 'se', 'di']) {
        if (left == '$p$right') {
          add(right, '$p-...-重叠式');
        }
      }
      for (final r in _stripNasalisasi(left, 'me')) {
        if (r == right) add(right, 'meN-...-重叠式');
      }
      for (final r in _stripNasalisasi(left, 'pe')) {
        if (r == right) add(right, 'peN-...-重叠式');
      }
    }
  }

  // 含连字符的其他情况不再往下做单前缀猜测
  if (w.contains('-')) return out;

  // 2. 粒子/附着词剥离（Sastrawi 第一层：-lah/-kah/-pun 与 -ku/-mu/-nya），
  //    同时对原词与去附着词后的词干跑多层词缀拆解。
  final candidates = <({String word, String tag})>[(word: w, tag: '')];
  var base = w;
  var cliticTag = '';
  for (final p in const ['lah', 'kah', 'pun']) {
    if (base.endsWith(p) && base.length - p.length >= 4) {
      base = base.substring(0, base.length - p.length);
      cliticTag = '+-$p';
      candidates.add((word: base, tag: cliticTag));
      break;
    }
  }
  for (final c in const ['nya', 'ku', 'mu']) {
    if (base.endsWith(c) && base.length - c.length >= 4) {
      base = base.substring(0, base.length - c.length);
      cliticTag = '+-$c$cliticTag';
      candidates.add((word: base, tag: cliticTag));
      break;
    }
  }

  for (final cand in candidates) {
    _collectAffixParses(cand.word, cand.tag, add);
  }

  return out;
}

void _collectAffixParses(
  String w,
  String cliticTag,
  void Function(String root, String suffix) add,
) {
  if (w.length < 4) return;
  if (cliticTag.isNotEmpty) {
    add(w, cliticTag.substring(1));
  }

  // 2a. ke-tidak-...-an 否定名词环缀（如 ketidakpastian）
  if (w.startsWith('ketidak') && w.endsWith('an') && w.length >= 12) {
    final stem = w.substring(7, w.length - 2);
    if (stem.length >= 3) {
      add(stem, 'ke-tidak-...-an$cliticTag');
    }
  }

  // 2b. 常规环缀（ke-...-an / peN-...-an / per-...-an / ber-...-an）
  //     注意 Sastrawi 禁配：di-...-an 与 me-...-an 不作为环缀拆解。
  if (w.endsWith('an') && w.length >= 7) {
    final noAn = w.substring(0, w.length - 2);
    if (noAn.startsWith('ke') && noAn.length >= 5) {
      add(noAn.substring(2), 'ke-...-an$cliticTag');
    }
    if (noAn.startsWith('per') && noAn.length >= 6) {
      add(noAn.substring(3), 'per-...-an$cliticTag');
    }
    if (noAn.startsWith('ber') && noAn.length >= 6) {
      add(noAn.substring(3), 'ber-...-an$cliticTag');
    }
    for (final r in _stripNasalisasi(noAn, 'pe')) {
      add(r, 'peN-...-an$cliticTag');
    }
  }

  // 2c. 动词环缀（meN-/di-/memper-/diper-/ter- × -kan / -i）
  //     注意 Sastrawi 禁配：be-...-i、ke-...-i、se-...-i 不在此列。
  if (w.endsWith('kan') && w.length >= 8) {
    final noKan = w.substring(0, w.length - 3);
    if (noKan.startsWith('memper') && noKan.length >= 9) {
      add(noKan.substring(6), 'memper-...-kan$cliticTag');
    }
    if (noKan.startsWith('diper') && noKan.length >= 8) {
      add(noKan.substring(5), 'diper-...-kan$cliticTag');
    }
    for (final r in _stripNasalisasi(noKan, 'me')) {
      add(r, 'meN-...-kan$cliticTag');
    }
    if (noKan.startsWith('di') && noKan.length >= 5) {
      add(noKan.substring(2), 'di-...-kan$cliticTag');
    }
    if (noKan.startsWith('ter') && noKan.length >= 6) {
      add(noKan.substring(3), 'ter-...-kan$cliticTag');
    }
  }
  if (w.endsWith('i') && w.length >= 6) {
    final noI = w.substring(0, w.length - 1);
    if (noI.startsWith('memper') && noI.length >= 9) {
      add(noI.substring(6), 'memper-...-i$cliticTag');
    }
    if (noI.startsWith('diper') && noI.length >= 8) {
      add(noI.substring(5), 'diper-...-i$cliticTag');
    }
    for (final r in _stripNasalisasi(noI, 'me')) {
      add(r, 'meN-...-i$cliticTag');
    }
    if (noI.startsWith('di') && noI.length >= 5) {
      add(noI.substring(2), 'di-...-i$cliticTag');
    }
    if (noI.startsWith('ter') && noI.length >= 6) {
      add(noI.substring(3), 'ter-...-i$cliticTag');
    }
  }

  // 3. 复合前缀（diper- / memper-）
  if (w.startsWith('diper') && w.length >= 8) {
    add(w.substring(5), 'diper-$cliticTag');
  }
  if (w.startsWith('memper') && w.length >= 9) {
    add(w.substring(6), 'memper-$cliticTag');
  }

  // 4. meN- / peN- 鼻音化前缀
  for (final r in _stripNasalisasi(w, 'me')) {
    add(r, 'meN-$cliticTag');
  }
  for (final r in _stripNasalisasi(w, 'pe')) {
    add(r, 'peN-$cliticTag');
  }

  // 5. ber- / ter- / per- / di-
  if (w.startsWith('ber') && w.length >= 6) {
    add(w.substring(3), 'ber-$cliticTag');
  } else if (w.startsWith('bel') && w.length >= 6) {
    add(w.substring(3), 'ber-$cliticTag');
  } else if (w.startsWith('be') && w.length >= 5) {
    add(w.substring(2), 'ber-$cliticTag');
  }
  if (w.startsWith('ter') && w.length >= 6) {
    add(w.substring(3), 'ter-$cliticTag');
  }
  if (w.startsWith('per') && w.length >= 6) {
    add(w.substring(3), 'per-$cliticTag');
  }
  if (w.startsWith('di') && w.length >= 5) {
    add(w.substring(2), 'di-$cliticTag');
  }

  // 5b. 常见构词前缀（antar- / non- / se-）
  if (w.startsWith('antar') && w.length >= 9) {
    add(w.substring(5), 'antar-$cliticTag');
  }
  if (w.startsWith('non') && w.length >= 7) {
    add(w.substring(3), 'non-$cliticTag');
  }
  if (w.startsWith('se') && w.length >= 6) {
    add(w.substring(2), 'se-$cliticTag');
  }

  // 6. 单后缀（-kan / -i / -an）
  if (w.endsWith('kan') && w.length >= 6) {
    add(w.substring(0, w.length - 3), '-kan$cliticTag');
  }
  if (w.endsWith('i') && w.length >= 5) {
    add(w.substring(0, w.length - 1), '-i$cliticTag');
  }
  if (w.endsWith('an') && w.length >= 5) {
    add(w.substring(0, w.length - 2), 'an$cliticTag');
  }
}

/// 剥离 `meN-` / `peN-` 并还原鼻音化脱落的首字母（p/t/k/s）。
List<String> _stripNasalisasi(String word, String base) {
  final out = <String>[];
  if (!word.startsWith(base) || word.length < base.length + 3) return out;

  final rest = word.substring(base.length);

  // menge- / penge-（单音节词根如 lap -> mengelap）
  if (rest.startsWith('nge') && rest.length >= 6) {
    out.add(rest.substring(3));
  }

  // meng- / peng- -> k + stem 或元音/g/h 开头的 stem
  if (rest.startsWith('ng') && rest.length >= 5) {
    final s = rest.substring(2);
    out.add('k$s');
    out.add(s);
  }

  // meny- / peny- -> s + stem
  if (rest.startsWith('ny') && rest.length >= 5) {
    final s = rest.substring(2);
    if (s.isNotEmpty && _vowels.contains(s[0])) {
      out.add('s$s');
    }
  }

  // men- / pen- -> t + stem 或 c/d/j/z/t 开头的 stem
  if (rest.startsWith('n') && rest.length >= 4) {
    final s = rest.substring(1);
    out.add('t$s');
    out.add(s);
  }

  // mem- / pem- -> p + stem 或 b/f/v/p 开头的 stem
  if (rest.startsWith('m') && rest.length >= 4) {
    final s = rest.substring(1);
    out.add('p$s');
    out.add(s);
  }

  // me- / pe- -> l/m/n/r/w/y 等
  if (rest.length >= 3) {
    out.add(rest);
  }

  return out;
}
