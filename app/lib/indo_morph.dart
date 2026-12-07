library;

import 'derived_form.dart';

const _vowels = {'a', 'e', 'i', 'o', 'u'};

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

  if (w.contains('-')) return out;

  if (w.endsWith('an') && w.length >= 7) {
    final noAn = w.substring(0, w.length - 2);
    if (noAn.startsWith('ke') && noAn.length >= 5) {
      add(noAn.substring(2), 'ke-...-an');
    }
    if (noAn.startsWith('per') && noAn.length >= 6) {
      add(noAn.substring(3), 'per-...-an');
    }
    if (noAn.startsWith('ber') && noAn.length >= 6) {
      add(noAn.substring(3), 'ber-...-an');
    }
    for (final r in _stripNasalisasi(noAn, 'pe')) {
      add(r, 'peN-...-an');
    }
  }

  if (w.startsWith('diper') && w.length >= 8) {
    add(w.substring(5), 'diper-');
  }
  if (w.startsWith('memper') && w.length >= 9) {
    add(w.substring(6), 'memper-');
  }

  for (final r in _stripNasalisasi(w, 'me')) {
    add(r, 'meN-');
  }
  for (final r in _stripNasalisasi(w, 'pe')) {
    add(r, 'peN-');
  }

  if (w.startsWith('ber') && w.length >= 6) {
    add(w.substring(3), 'ber-');
  } else if (w.startsWith('bel') && w.length >= 6) {
    add(w.substring(3), 'ber-');
  } else if (w.startsWith('be') && w.length >= 5) {
    add(w.substring(2), 'ber-');
  }
  if (w.startsWith('ter') && w.length >= 6) {
    add(w.substring(3), 'ter-');
  }
  if (w.startsWith('per') && w.length >= 6) {
    add(w.substring(3), 'per-');
  }

  if (w.startsWith('antar') && w.length >= 9) {
    add(w.substring(5), 'antar-');
  }
  if (w.startsWith('non') && w.length >= 7) {
    add(w.substring(3), 'non-');
  }
  if (w.startsWith('se') && w.length >= 6) {
    add(w.substring(2), 'se-');
  }

  if (w.endsWith('an') && w.length >= 5) {
    add(w.substring(0, w.length - 2), 'an');
  }

  return out;
}

List<String> _stripNasalisasi(String word, String base) {
  final out = <String>[];
  if (!word.startsWith(base) || word.length < base.length + 3) return out;

  final rest = word.substring(base.length);

  if (rest.startsWith('nge') && rest.length >= 6) {
    out.add(rest.substring(3));
  }

  if (rest.startsWith('ng') && rest.length >= 5) {
    final s = rest.substring(2);
    out.add('k$s');
    out.add(s);
  }

  if (rest.startsWith('ny') && rest.length >= 5) {
    final s = rest.substring(2);
    if (s.isNotEmpty && _vowels.contains(s[0])) {
      out.add('s$s');
    }
  }

  if (rest.startsWith('n') && rest.length >= 4) {
    final s = rest.substring(1);
    out.add('t$s');
    out.add(s);
  }

  if (rest.startsWith('m') && rest.length >= 4) {
    final s = rest.substring(1);
    out.add('p$s');
    out.add(s);
  }

  if (rest.length >= 3) {
    out.add(rest);
  }

  return out;
}
