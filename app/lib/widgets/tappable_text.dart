library;

import 'package:flutter/material.dart';

import '../db.dart';
import 'speak_button.dart' show kSpeakGreen;
import 'word_sheet.dart';

const _punct = r"""\s.,!?;:'"()\[\]{}<>«»“”‘’„–—…、。「」『』""";
final _edgePunct = RegExp('^[$_punct]+|[$_punct]+\$');

final _idShape = RegExp(r'^[A-Za-z][A-Za-z0-9éêÉÊ\-]*$');

final _trailingPunctRe = RegExp(
  r'''^[.,!?;:)\]}\u201d\u2019\u00bb\u2026"'、。，！？；：）》」』】]+''',
);

final _leadingOpenRe = RegExp(
  r'''[(\[{\u201c\u2018\u00ab"'（《「『【]+$''',
);

List<List<({String text, bool isWord})>> groupTappableSegments(String text) {
  final segs = AppDb.segments(text);
  final clusters = <List<({String text, bool isWord})>>[];
  String? pendingOpen;

  for (var i = 0; i < segs.length; i++) {
    final s = segs[i];
    if (s.isWord) {
      clusters.add([
        if (pendingOpen != null) (text: pendingOpen, isWord: false),
        s,
      ]);
      pendingOpen = null;
      continue;
    }

    var rem = s.text;
    if (clusters.isNotEmpty && clusters.last.any((e) => e.isWord)) {
      final m = _trailingPunctRe.firstMatch(rem);
      if (m != null) {
        clusters.last.add((text: m.group(0)!, isWord: false));
        rem = rem.substring(m.end);
      }
    }

    if (rem.isEmpty) continue;

    final nextIsWord = i + 1 < segs.length && segs[i + 1].isWord;
    if (nextIsWord) {
      final m = _leadingOpenRe.firstMatch(rem);
      if (m != null) {
        final before = rem.substring(0, m.start);
        if (before.isNotEmpty) {
          clusters.add([(text: before, isWord: false)]);
        }
        pendingOpen = m.group(0);
        continue;
      }
    }

    clusters.add([(text: rem, isWord: false)]);
  }

  if (pendingOpen != null) {
    clusters.add([(text: pendingOpen, isWord: false)]);
  }
  return clusters;
}

bool isTappableId(String raw) {
  final s = raw.trim().replaceAll(_edgePunct, '');
  if (s.isEmpty) return false;
  return _idShape.hasMatch(s);
}

class TappableIdText extends StatelessWidget {
  final String text;
  final TextStyle style;

  final bool enabled;

  final OpenWordDetail? onOpenDetail;

  final Set<String> highlight;

  final Color? highlightColor;

  const TappableIdText({
    super.key,
    required this.text,
    required this.style,
    this.enabled = true,
    this.onOpenDetail,
    this.highlight = const {},
    this.highlightColor,
  });

  @override
  Widget build(BuildContext context) {

    final clusters = groupTappableSegments(text);
    return Wrap(
      spacing: 0,
      runSpacing: 1,
      children: [
        for (final group in clusters)
          if (group.length == 1)
            group.first.isWord
                ? _buildWord(context, group.first.text)
                : Text(group.first.text, style: style)
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final s in group)
                  if (s.isWord)
                    _buildWord(context, s.text)
                  else
                    Text(s.text, style: style),
              ],
            ),
      ],
    );
  }

  Widget _buildWord(BuildContext context, String raw) {

    final isTarget = highlight.isNotEmpty &&
        highlight.any((h) => h.isNotEmpty && AppDb.fold(h) == AppDb.fold(raw));
    final st = isTarget
        ? style.copyWith(
            color: highlightColor ?? kSpeakGreen, fontWeight: FontWeight.w700)
        : style;

    if (!enabled || !isTappableId(raw)) return Text(raw, style: st);
    return GestureDetector(
      onTap: () => showWordSheet(context, raw, onOpenDetail: onOpenDetail),
      child: Text(raw, style: st),
    );
  }
}
