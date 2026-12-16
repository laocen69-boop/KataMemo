/// 统计页「听说读写译 · 能力全景」可点击卡片。
library;

import 'package:flutter/material.dart';

import '../skill_overview.dart';
import '../theme/k_colors.dart';

class SkillOverviewCard extends StatelessWidget {
  final SkillOverview overview;
  final void Function(SkillKind kind) onTapSkill;

  const SkillOverviewCard({
    super.key = const ValueKey('stats.skillOverview'),
    required this.overview,
    required this.onTapSkill,
  });

  IconData _iconOf(SkillKind kind) => switch (kind) {
        SkillKind.listening => Icons.volume_up_outlined,
        SkillKind.speaking => Icons.forum_outlined,
        SkillKind.reading => Icons.auto_stories_outlined,
        SkillKind.writing => Icons.edit_note_outlined,
        SkillKind.translation => Icons.rate_review_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final totalDue = overview.totalDue;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.line.withValues(alpha: 0.75), width: 0.7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '听说读写译 · 能力全景',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: k.text,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                totalDue > 0 ? '待复习 $totalDue 题' : '状态良好',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: totalDue > 0 ? FontWeight.w600 : FontWeight.w400,
                  color: totalDue > 0 ? k.orange2 : k.t3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < overview.skills.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 0.5,
                color: k.line.withValues(alpha: 0.6),
              ),
            _SkillRow(
              stat: overview.skills[i],
              icon: _iconOf(overview.skills[i].kind),
              onTap: () => onTapSkill(overview.skills[i].kind),
            ),
          ],
        ],
      ),
    );
  }
}

class _SkillRow extends StatelessWidget {
  final SkillStat stat;
  final IconData icon;
  final VoidCallback onTap;

  const _SkillRow({
    required this.stat,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final isReading = stat.kind == SkillKind.reading;
    final countText = isReading
        ? '已读 ${stat.mastered} 篇'
        : '${stat.mastered}/${stat.total}';
    final hasAlert = stat.due > 0 || stat.wrong > 0;
    final alertText = stat.due > 0
        ? '${stat.due} 待复习'
        : (stat.wrong > 0 ? '${stat.wrong} 错题' : null);

    return InkWell(
      key: ValueKey('stats.skill.${stat.kind.name}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
        child: Row(
          children: [
            Icon(icon, size: 17, color: k.deep),
            const SizedBox(width: 8),
            SizedBox(
              width: 34,
              child: Text(
                stat.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: k.text,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: stat.progress,
                  minHeight: 6,
                  backgroundColor: k.ring.withValues(alpha: 0.5),
                  valueColor: AlwaysStoppedAnimation<Color>(k.brand),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              countText,
              style: TextStyle(
                fontSize: 11.5,
                color: k.t3,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (hasAlert && alertText != null) ...[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: k.orange2.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  alertText,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: k.orange2,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 16, color: k.t3),
          ],
        ),
      ),
    );
  }
}
