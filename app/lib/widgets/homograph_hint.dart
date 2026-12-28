/// 同形词双向互指提示（支持 `-abbr` 缩写同形 / `-alt` 同形异读 / `-prop` 专名同形）。
///
/// 数据侧把同形异写/异读/专名/缩写拆成独立卡（见 `A80_abbr_cards.py` / `A133_homograph_cards.py`）。
/// 这里按 **id 后缀约定**查找兄弟卡——不加列、不改 schema：
///   · 宿主词（`apel` / `mars` / `ini`）→ 查找 `<id>-abbr`、`<id>-alt`、`<id>-prop`；
///   · 拆分卡（`apel-alt` / `mars-prop` / `ini-abbr`）→ 指回 `<host>` 以及其余同宿主兄弟卡。
/// 没有任何关联卡时什么都不画。点一下打开对应卡片的速览弹窗。
///
/// 详情页、学习页卡背、速览弹窗三处共用。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme/k_colors.dart';
import 'word_sheet.dart';

/// 缩写卡的 id 后缀（与 `A80_abbr_cards.py` / `cloze.py` 同一约定）。
const String kAbbrSuffix = '-abbr';

/// 异读同形卡的 id 后缀（与 `A133_homograph_cards.py` 同一约定）。
const String kAltSuffix = '-alt';

/// 专名同形卡的 id 后缀（与 `A133_homograph_cards.py` 同一约定）。
const String kPropSuffix = '-prop';

const List<String> kHomographSuffixes = [kAbbrSuffix, kAltSuffix, kPropSuffix];

String _hostIdOf(String cardId) {
  for (final s in kHomographSuffixes) {
    if (cardId.endsWith(s)) {
      return cardId.substring(0, cardId.length - s.length);
    }
  }
  return cardId;
}

/// 兼容旧接口：[cardId] 对应的主关联卡 id（缩写卡指回宿主，其余默认 `<id>-abbr`）。
String homographPartnerId(String cardId) {
  final host = _hostIdOf(cardId);
  return host != cardId ? host : '$cardId$kAbbrSuffix';
}

/// [cardId] 可能需要查询的全部同形兄弟卡 id 列表。
List<String> homographCandidateIds(String cardId) {
  final host = _hostIdOf(cardId);
  final out = <String>[];
  if (host != cardId) out.add(host);
  for (final s in kHomographSuffixes) {
    final cand = '$host$s';
    if (cand != cardId) out.add(cand);
  }
  return out;
}

class HomographHint extends StatefulWidget {
  const HomographHint({
    super.key,
    required this.card,
    this.onOpenDetail,
    this.bare = false,
  });

  final WordCard card;
  final OpenWordDetail? onOpenDetail;

  /// 新版学习页传 `true`：外层已是白色内容卡，这里不再画自己的底色盒子。
  final bool bare;

  @override
  State<HomographHint> createState() => _HomographHintState();
}

class _HomographHintState extends State<HomographHint> {
  List<WordCard> _others = const [];
  String? _loadedFor;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant HomographHint old) {
    super.didUpdateWidget(old);
    if (old.card.id != widget.card.id) {
      // 切卡时先清空上一张的兄弟列表，避免异步查询期间闪现旧词。
      _others = const [];
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.card.id;
    _loadedFor = id;
    final db = context.read<AppState>().db;
    final cands = homographCandidateIds(id);
    final found = <WordCard>[];
    try {
      for (final cid in cands) {
        final w = await db.getWord(cid);
        if (!mounted || _loadedFor != id) return;
        if (w != null) found.add(w);
      }
    } catch (e) {
      // 测试收尾或切库时数据库可能已关闭，不把 database_closed 抛进 zone。
      if (e.toString().contains('database_closed')) return;
      rethrow;
    }
    if (!mounted || _loadedFor != id) return;
    setState(() => _others = found);
  }

  /// 释义只取第一段，免得提示行变成第二个释义区。
  static String _short(String? zh) {
    final z = (zh ?? '').trim();
    if (z.isEmpty) return '';
    final first = z.split(RegExp(r'[；;]')).first.trim();
    return first.length > 22 ? '${first.substring(0, 22)}…' : first;
  }

  static String _labelFor(String otherId) {
    if (otherId.endsWith(kAbbrSuffix)) return '缩写同形';
    if (otherId.endsWith(kAltSuffix)) return '同形异读';
    if (otherId.endsWith(kPropSuffix)) return '专名同形';
    return '同形词';
  }

  @override
  Widget build(BuildContext context) {
    if (_others.isEmpty || _loadedFor != widget.card.id) {
      return const SizedBox.shrink();
    }
    final showPh = _others.any((o) => o.id.endsWith(kAltSuffix)) ||
        widget.card.id.endsWith(kAltSuffix);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < _others.length; i++)
          _buildRow(context, _others[i], showPh: showPh, topPad: i == 0 ? 10 : 6),
      ],
    );
  }

  Widget _buildRow(BuildContext context, WordCard other,
      {required bool showPh, required double topPad}) {
    final label = _labelFor(other.id);
    final gloss = _short(other.zh);
    final ph = (showPh && (other.phonetic ?? '').trim().isNotEmpty)
        ? ' ${other.phonetic!.trim()}'
        : '';
    final head = '${other.word}$ph';
    final accent = context.k.deep;
    return Padding(
      padding: EdgeInsets.only(top: topPad),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showWordSheet(context, other.id, onOpenDetail: widget.onOpenDetail),
        child: Container(
          width: double.infinity,
          padding: widget.bare
              ? const EdgeInsets.symmetric(vertical: 2)
              : const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: widget.bare
              ? null
              : BoxDecoration(
                  color: context.k.brand.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
          child: Row(
            children: [
              Text('$label：',
                  style: TextStyle(fontSize: 12.5, color: context.k.g700)),
              Flexible(
                child: Text(
                  gloss.isEmpty ? head : '$head = $gloss',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: accent),
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.chevron_right, size: 16, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}
