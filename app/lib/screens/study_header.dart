part of 'study_screen.dart';

/// [_StudyScreenState] 的构建/交互方法（2026-10-22 从 `study_screen.dart` 原样搬出；状态机 _load/_rate/_flip/_resetCardUi 与生命周期仍在类里）。
extension _StudyHeader on _StudyScreenState {
  // ---------- 构建 ----------

  /// 这张卡走不走**拼写题**：中-印尼模式，且挑得出至少一道挖空题。
  ///
  /// 「没有挖空题」的三类卡：「本来没例句、AI 例句也没补上」（老库还没重导）、
  /// 「例句里就是没有这个词」（比如 `sepertinya`）与「句子太短/是义项串」。
  /// 这三类退回原来的中-印尼界面（中文大字 + 看答案自评），**不硬出题**——
  /// 用户 2026-09-26 的口径是「把可以拿来作为题目的例句拿来做题目」，
  /// 出不了的由 `A53_ex_gen.py` 补例句，不在界面上凑数。
  bool _spellingOf(AppState app, WordCard card) =>
      app.studyMode == 'zh2id' &&
      clozeQuestions(card.examples, card.id).isNotEmpty;

  /// 顶部：薄荷色 band（今日计数 + 词频 + 词性 chip + 工具栏 + 单词 + 音标 + 释义条）。
  ///
  /// （2026-10-24 起学习页只有这一套外观，原来的「经典」青绿渐变版已整体删除。）
  ///
  /// 要点：
  ///   · 每一行的高度写死（chip 36 / 单词 38 / 喇叭 30），释义条挂在它们下面，
  ///     所以正背面同坐标、矮屏也不溢出；
  ///   · `zh2id` / 拼写题正面 / 释义条的口径：`promptFront` / `mainText` /
  ///     `showPhonetic` / `stripText` 四个量决定显示什么（中→印尼模式正面不能亮音标，
  ///     拼写题正面主干位置是提示框——否则泄题）。
  Widget _studyHeader(
      AppState app, WordCard card, ({WordCard card, bool isNew}) item,
      {required bool spelling}) {
    final zh2id = app.studyMode == 'zh2id';
    final promptFront = spelling && !_flipped;
    final pCtx = app.resolvePriorityContext(card);
    final senseRes = pCtx.book != null && card.zhClean != null
        ? resolveSenseHighlight(
            card: card,
            book: pCtx.book,
            enableHighlight: app.smartSenseOn,
          )
        : null;
    final exRes = pCtx.book != null
        ? prioritizeExamplesForBook(
            card.examples,
            card: card,
            book: pCtx.book,
            enabled: app.smartSenseOn,
          )
        : null;
    final prioritizedZh =
        (senseRes != null && senseRes.reordered) ? senseRes.fullText : card.zhClean;
    final frontMaskedZh = prioritizedZh == null
        ? null
        : maskTargetWordInGloss(
            prioritizedZh,
            cardId: card.id,
            cardWord: card.word,
          );
    final mainText = promptFront
        ? null
        : (zh2id && !_flipped ? (frontMaskedZh ?? card.word) : card.word);
    final showPhonetic = !zh2id || _flipped;
    // KBBI 视图（2026-10-19 转换键）：翻面后点释义文字末尾的内联 chip，
    // 中文释义 ⇄ KBBI 印尼语原文，方便对照。只在翻面后 + 有 KBBI 释义时成立
    // （拼写正面那条是题面；senses 为空的词不给键，见渲染处）。
    final kbbiOn =
        _flipped && card.senses.isNotEmpty && _stripKbbiFor == card.id;
    final rawQuizHeader =
        promptFront ? _StudyScreenState.quizHeaderOf(card) : null;
    final String? stripText = promptFront
        ? (rawQuizHeader == null
            ? null
            : maskTargetWordInGloss(
                rawQuizHeader,
                cardId: card.id,
                cardWord: card.word,
              ))
        : (_flipped
            ? (kbbiOn
                ? _kbbiStripText(card)
                : (prioritizedZh == null
                    ? (kKbbiLocal ? '（暂无中文释义，见下方 KBBI 释义）' : '（暂无中文释义）')
                    // 2026-11-01：有「中文段 ↔ 义项」对齐表时逐段画词性
                    // （`v. 知道；n. 豆腐`）；没有就回退卡级前缀，绝不硬猜。
                    : (senseRes != null && senseRes.reordered
                        ? (card.posCodePrefix != null
                            ? '${card.posCodePrefix}. $prioritizedZh'
                            : prioritizedZh)
                        : (card.zhPosLabeled ??
                            (card.posCodePrefix != null
                                ? '${card.posCodePrefix}. ${card.zhClean}'
                                : card.zhClean!)))))
            : null);
    final showPriorityBanner = _flipped &&
        !kbbiOn &&
        pCtx.book != null &&
        ((senseRes?.reordered ?? false) ||
            (exRes?.reordered ?? false) ||
            (senseRes?.hasHighlight ?? false));

    // 改动二优化：行数只量一次（原来 style 三元里连调 3 次 = 3 次 layout）。
    // 2026-10-18 方案 A：KBBI 键改成文字末尾的内联 chip，右侧只剩笔（25 宽）。
    // chip 占最后一行的宽度 ⇒ 估算行数时把它一起量进去，否则会少算一行。
    // 开源版（!kKbbiLocal）：没有 KBBI 原文，链接只做官网跳转，所以背面一律显示。
    final bool canToggleKbbi =
        _flipped && (!kKbbiLocal || card.senses.isNotEmpty);
    final String measureText = stripText == null
        ? ''
        : (canToggleKbbi
            ? '$stripText  ${kbbiOn ? '看中文' : '看KBBI'}'
            : stripText);
    final int mlines = stripText == null
        ? 0
        : _meaningLineCount(context, measureText,
            fontSize: kbbiOn ? 15.5 : 18, rightInset: 25);

    // U7（2026-10-17）：不再有浅色专用的颜色常量——band 里的所有颜色
    // 一律走主题令牌，夜间模式才看得见单词。
    final k = context.k;

    // U6（2026-10-17）→ 2026-10-18「无限长显示」改版：正常释义**完整铺开、不再截断**
    // —— 上限只兜极端长（几十行）的释义，且按「屏高 − 页面固定开销」取值：
    //   · 固定开销 ≈ 380 = 顶栏（状态栏避让+计数行+进度条+chip/单词/喇叭）+ 底部控件；
    //   · 下限 120 防 小屏/极小窗口 下算出负值；
    // 这样 band + 控件永远 ≤ 一屏，`Expanded` 里的背面内容（自身可滚动）再怎么缩
    // 也不会把 Column 撑溢出（B1 黄黑条纹在数学上不可能复现）。
    // 上限触发时条内滚动 + 底部 12px 渐隐（沿用 U6 的提示方式）。
    final double scrH = MediaQuery.sizeOf(context).height;
    final double kbH = MediaQuery.viewInsetsOf(context).bottom;
    final double availH = scrH - kbH - 380;
    final double stripMaxH =
        kbH > 0 ? availH.clamp(72.0, 220.0) : (availH < 120 ? 120 : availH);
    // 行高估值：KBBI 视图是阅读型排版（15.5×1.45），中文释义按原口径分级。
    final double lineH =
        kbbiOn ? 15.5 * 1.45 : (mlines > 3 ? 16 * 1.35 : 18 * 1.3);
    final bool stripScrolls = stripText != null && mlines * lineH > stripMaxH;
    final Widget stripBody = SingleChildScrollView(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                text: stripText ?? '',
                children: [
                  if (canToggleKbbi)
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () async {
                          if (!kKbbiLocal) {
                            // 开源版：跳官网单词页，不在 App 内展示任何 KBBI 内容。
                            final ok = await openKbbiOfficial(card.word);
                            if (!ok && mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('打不开浏览器，请稍后再试')),
                              );
                            }
                            return;
                          }
                          _setState(
                              () => _stripKbbiFor = kbbiOn ? null : card.id);
                        },
                        // 2026-10-18 用户：不要胶囊，做成**链接文字**——
                        // 主题绿 + 下划线 + 比释义小一号；强制单行。
                        // WidgetSpan 换行时整体落到下一行，不会从中间断开。
                        child: Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text(kbbiOn ? '看中文' : '看KBBI',
                              key: const Key('study.kbbiToggle'),
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.clip,
                              style: TextStyle(
                                  // 2026-10-18 用户：「还是太明细，让人忍不住想点，
                                  // 干扰记忆」——再缩到 11 / 10 / 9.5，并降字重。
                                  fontSize:
                                      kbbiOn ? 9.5 : (mlines > 3 ? 10 : 11),
                                  fontWeight: FontWeight.w400,
                                  height: 1.0,
                                  color: k.deep,
                                  decoration: TextDecoration.underline,
                                  decorationColor: k.deep,
                                  decorationThickness: 1)),
                        ),
                      ),
                    ),
                ],
              ),
              style: kbbiOn
                  // KBBI 视图：原文是句子不是短语 ⇒ 换阅读型排版
                  //（小一点、轻一点、行距松一点），与中文释义的标题式大字区分开。
                  ? TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w500,
                      color: k.text,
                      height: 1.45)
                  // 字号分级：≤3 行 18/w700/1.3；>3 行 16/w600/1.35
                  : TextStyle(
                      fontSize: mlines > 3 ? 16 : 18,
                      fontWeight:
                          mlines > 3 ? FontWeight.w600 : FontWeight.w700,
                      color: k.text,
                      height: mlines > 3 ? 1.35 : 1.3),
            ),
          ),
          // 释义右侧只留铅笔（只改这一条；拼写正面改的是题面）。
          // 2026-10-18 方案 A：KBBI 键已内联到文字末尾，不再占竖列；
          // 列宽 25 = 笔 17 + 左内边距 8，比原来的 36 窄，把宽度还给释义。
          SizedBox(
            width: 25,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _editCard(card, only: promptFront ? 'qz' : 'zh'),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: _PenIcon(size: 17, color: k.bandFaint),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ---------- band（U6 2026-10-17：薄荷渐变 + 正背面位置统一）----------
        //
        // 旧实现的两个病根（命令 3 已核对）：
        //   ①「屏高 × 0.28」封顶包着一个 `mainAxisAlignment: spaceBetween` 的
        //     Column —— 内容再少也撑满 28% 屏高，翻面后多出释义块、空隙重新分配，
        //     单词就上下跳；
        //   ② 320×568 上内容比封顶高 10px ⇒ 黄黑溢出条纹（B1）。
        // 新版把每一行的高度**写死**（chip 36 / 单词 38 / 喇叭 30），释义条挂在
        // 它们下面，band 随内容长高、不再封顶，所以正背面同坐标，矮屏也不溢出。
        Container(
          key: const Key('study.band'),
          // 2026-11-09：回到「头部独立色带」——渐变只铺在 band 上，下沿一条
          // `bandLine` 细线把它和下面的页面底色分开；卡背块恢复白卡。
          // （11-06 曾改成整页一路渐变、头部透明，用户看过之后要求回这一版。）
          // ⚠️ 2026-11-12 修回归：以上只针对 Pro。开源新设计（kOpenStudyLayout）
          // 是整页一张渐变、头部透明、**没有这条分割线**——11-10 分流时漏了
          // 条件，开源版误带了 Pro 的 band 下沿线（用户真机指出）。
          decoration: kOpenStudyLayout
              ? null
              : BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [k.bandGradTop, k.bandGradBottom],
                  ),
                  border: Border(
                    bottom: BorderSide(color: k.bandLine, width: 0.5),
                  ),
                ),
          // 只有顶部避让（状态栏后面也要铺到）。左右内边距**不放这里**：
          // 释义条要铺满全宽，而 Flutter 的 Padding 不接受负 margin。
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 1),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (app.studyFocusMode)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  child: Row(
                    children: [
                      Text('专注模式',
                          style: TextStyle(fontSize: 11, color: k.bandText)),
                      const Spacer(),
                      KPressable(
                        key: const Key('study.exitFocus'),
                        scale: 0.95,
                        onTap: () => app.setStudyFocusMode(false),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.fullscreen_exit_rounded,
                                  size: 14, color: k.bandText),
                              const SizedBox(width: 3),
                              Text('退出专注',
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: k.bandText)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                // ① 复习 / 新学 / 词频
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  child: Row(
                    key: const Key('study.newProgressRow'),
                    children: [
                      Text('复习 ${_plan.reviewDone}/${_plan.reviewShown}',
                          style: TextStyle(
                              fontSize: 11,
                              color: k.bandText,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ])),
                      const SizedBox(width: 10),
                      Text('新学 ${_plan.newDone}/${_plan.newPlan}',
                          style: TextStyle(
                              fontSize: 11,
                              color: k.bandText,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ])),
                      const Spacer(),
                      if (card.rank != null)
                        Text('语料排名 #${card.rank}',
                            style: TextStyle(
                                fontSize: 11,
                                color: k.bandText,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ])),
                    ],
                  ),
                ),
                // ② 三段进度条（轨道走 bandTrack —— 原来是 ring，压在渐变上偏灰）
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 15)
                      .copyWith(top: 5),
                  child: _planBar(),
                ),
              ],
              // ③ chip / 单词 / 音标：三行高度写死，正背面同坐标。
              // 卡背往下滑时整块收成一行小字（[_collapsibleHead]），释义条留着。
              _collapsibleHead(card, mainText ?? card.word, Padding(
                // 设计稿 Main/Back.dc.html 是 margin:8px 14px 0（内容块离进度条 8），
                // 命令草稿写的 12 会让 band 比设计稿高 5.6dp（实测 front 154.5 vs
                // 148.9），验收要求 ≤4dp ⇒ 按设计稿取 8。
                padding:
                    const EdgeInsets.symmetric(horizontal: 29).copyWith(top: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // chip 行：左词性 chip（多词性时可横滑、不许把行撑高），
                    // 右四图标 —— 正面用 Visibility 占位不可见，翻面才亮出来，
                    // 这样 chip 与单词的坐标正背面完全一致。
                    SizedBox(
                      height: 36,
                      child: Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                if (card.wordClassLabels.isNotEmpty)
                                  Flexible(
                                    // 放得下几个画几个，其余收成「+N」（见 [_PosChipRow]）
                                    child: _PosChipRow(
                                      labels: card.wordClassLabels,
                                      color: k.bandChipText,
                                      bg: k.bandChipBg,
                                    ),
                                  ),
                                // 易忘词极简微标（方案 C）：翻面后紧随词性行，不占例句前首屏；
                                // 点击直接写/改助记，不再重复放「问 AI」（右下已有悬浮胶囊）。
                                if (_flipped && (_curSrs?.lapses ?? 0) >= 4) ...[
                                  if (card.wordClassLabels.isNotEmpty)
                                    const SizedBox(width: 6),
                                  Tooltip(
                                    message:
                                        '已遗忘 ${_curSrs!.lapses} 次，点击${card.hasOwnMnemonic ? '修改' : '添加'}助记',
                                    child: GestureDetector(
                                      key: const Key('study.leechBadge'),
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => _editCard(card, only: 'mn'),
                                      child: Container(
                                        height: 20,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: k.orange.withValues(
                                              alpha: Theme.of(context)
                                                          .brightness ==
                                                      Brightness.dark
                                                  ? 0.22
                                                  : 0.14),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border: Border.all(
                                              color: k.orange
                                                  .withValues(alpha: 0.45),
                                              width: 0.6),
                                        ),
                                        child: Text(
                                          '易忘 ${_curSrs!.lapses}',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            height: 1.0,
                                            fontWeight: FontWeight.w600,
                                            color: Theme.of(context)
                                                        .brightness ==
                                                    Brightness.dark
                                                ? k.orange
                                                : const Color(0xFFB45309),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Visibility(
                            visible: _flipped,
                            maintainSize: true,
                            maintainAnimation: true,
                            maintainState: true,
                            // maintainInteractivity 默认 false ⇒ 正面占位但点不到
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _HeaderIcon(
                                  icon: Icons.track_changes,
                                  tooltip: '调整今日卡量',
                                  color: k.bandFaint,
                                  size: 19,
                                  padding: const EdgeInsets.all(8),
                                  onTap: () => showQuotaDialog(context, app),
                                ),
                                _HeaderIcon(
                                  icon: Icons.edit_outlined,
                                  tooltip: '编辑中文 / 例句 / 助记',
                                  color: k.bandFaint,
                                  size: 19,
                                  padding: const EdgeInsets.all(8),
                                  onTap: () => _editCard(card),
                                ),
                                _HeaderIcon(
                                  icon: Icons.article_outlined,
                                  tooltip: '看完整词条',
                                  color: k.bandFaint,
                                  size: 19,
                                  padding: const EdgeInsets.all(8),
                                  onTap: _goDetail,
                                ),
                                _HeaderIcon(
                                  icon: Icons.more_vert,
                                  tooltip: '详情 / 设置',
                                  color: k.bandFaint,
                                  size: 19,
                                  padding: const EdgeInsets.all(8),
                                  onTap: () => _showCardMenu(card),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    // 主干：拼写提示框（68 = 38 单词 + 30 喇叭，翻面后单词落在同一
                    // 坐标）/ 单词大字（中→印出不了题时给中文）
                    if (promptFront)
                      ConstrainedBox(
                        // 测试要拿它量「翻面后单词是否落在这个 68 区块里」
                        key: const Key('study.promptBlock'),
                        constraints: const BoxConstraints(minHeight: 68),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          // 点提示框 = 把光标放回输入框（键盘被收起时用）
                          onTap: () => _typeFocus.requestFocus(),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            decoration: BoxDecoration(
                              color: k.surface,
                              border: Border.all(color: k.brand, width: 0.8),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                // 字母格：先告诉你这个词有几个字母（不泄漏任何一个字）
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 12),
                                  // 边打边填；揭晓后逐格对错上色
                                  child: ValueListenableBuilder<
                                      TextEditingValue>(
                                    valueListenable: _typeCtl,
                                    builder: (_, v, __) => LetterSlots(
                                        key: const Key('study.letterSlots'),
                                        target: _slotTarget(card, v.text),
                                        typed: v.text,
                                        verdict: _typeCorrect == false,
                                        tile: 19),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text('先想想这个词怎么拼',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontSize: 14,
                                        height: 1.2,
                                        fontWeight: FontWeight.w500,
                                        color: k.deep)),
                                const SizedBox(height: 1),
                                Text('一格一个字母',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontSize: 12, color: k.bandText)),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      // 2026-11-05 用户：去掉单词下面的喇叭，改成**点单词发音**；
                      // 单词下一条短线是发音提示，播放时伸缩一下。
                      // 高度仍是 38（单词）+ 30（短线 + 音标），正背面同坐标。
                      _SpeakWord(
                        card: card,
                        text: mainText ?? card.word,
                        // 中→印正面不能发音（否则泄题），短线和音标也不画，但占位保留
                        canSpeak: showPhonetic,
                      ),
                    if (zh2id && !promptFront && !_flipped)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          _zh2idTimedCount > 0
                              ? '客观计时中 · 均时 ${formatRecallDuration(_zh2idTotalMs ~/ _zh2idTimedCount)}'
                              : '客观计时中（翻面后显示用时）',
                          key: const Key('study.zh2idTimerBadge'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11, color: k.bandText),
                        ),
                      ),
                    if (promptFront)
                      SizedBox(
                        height: 30,
                        child: Center(
                          child: Text(
                            _zh2idTimedCount > 0
                                ? '客观计时中 · 均时 ${formatRecallDuration(_zh2idTotalMs ~/ _zh2idTimedCount)}'
                                : '客观计时中',
                            key: const Key('study.zh2idTimerBadge'),
                            maxLines: 1,
                            style: TextStyle(
                                fontSize: 11, color: k.bandText),
                          ),
                        ),
                      ),
                  ],
                ),
              )),
              // ④ 释义条（只有翻面后 / 拼写正面的题面才渲染；正面整块不存在，
              // 连分隔线和占位都没有）。它**自己没有背景色**，颜色全部来自外层
              // 渐变，只有顶上一条 0.5 的 bandDivider。
              if (stripText != null)
                Container(
                  key: const Key('study.meaningStrip'),
                  // 2026-11-06：去掉释义条顶上的分隔线——单词与释义落在同一片渐变上，
                  // 不再切成两块（释义与例句之间仍有一条，那是第一个内容块的顶线）。
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.fromLTRB(18, 9, 14, 9),
                  child: ConstrainedBox(
                    // 只兜极端长的释义：超出就在条内滚动，band 本身不再封顶
                    constraints: BoxConstraints(maxHeight: stripMaxH),
                    child: stripScrolls
                        // 超长时底部 12px 渐隐，提示「下面还有」（不是省略号）
                        ? ShaderMask(
                            blendMode: BlendMode.dstIn,
                            shaderCallback: (rect) => LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: const [
                                Colors.white,
                                Colors.white,
                                Colors.transparent,
                              ],
                              stops: [
                                0,
                                (rect.height - 12) / rect.height,
                                1,
                              ],
                            ).createShader(rect),
                            child: stripBody,
                          )
                        : stripBody,
                  ),
                ),
              // 没有释义条时由这一行补 band 的底部内边距（设计稿 12）
              if (showPriorityBanner)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 14, 4),
                  child: ContextPriorityBanner(
                    bookName: pCtx.book!.name,
                    fromPlanSource: pCtx.fromPlanSource,
                    onDisable: () => disableSmartSenseWithUndo(context, app),
                    margin: const EdgeInsets.only(top: 2),
                  ),
                ),

              SizedBox(height: stripText == null ? 12 : 0),
            ],
          ),
        ),
      ],
    );
  }

  /// 卡背往下滑时，把「词性 chip / 工具栏 / 单词 / 音标」这一整块收成一行小字
  /// （2026-11-05 用户：内容滑到释义条下面「非常生硬」，头部又占掉三分之一屏）。
  ///
  /// 收起 / 展开由 [_onBackScroll] 按滚动位置切（带回差，见那里）；正面永远展开。
  Widget _collapsibleHead(WordCard card, String word, Widget full) {
    final k = context.k;
    return ValueListenableBuilder<bool>(
      valueListenable: _hdrCollapsed,
      builder: (context, collapsed, _) => AnimatedCrossFade(
        duration: const Duration(milliseconds: 180),
        sizeCurve: Curves.easeOut,
        crossFadeState: (_flipped && collapsed)
            ? CrossFadeState.showSecond
            : CrossFadeState.showFirst,
        firstChild: full,
        // AnimatedCrossFade 两个子树都会建 ⇒ 没收起时第二个给空占位，
        // 免得树里同时有两个单词（点词 / 测试找词都会认错）。
        secondChild: SizedBox(
          key: const Key('study.headCompact'),
          height: 40,
          child: !(_flipped && collapsed) ? null : Center(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _speakCard(context, card),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(word,
                      maxLines: 1,
                      style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: k.bandInk,
                          letterSpacing: -0.3)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // 2026-11-09：评分区回到「四个独立按钮」，11-06 的分段横条与 11-08 的扩散动画
  // （`_rateWithFlash` / `_rateBarGradient` / `kRateFlash`）一并删除——
  // 按钮自带按下缩放 + 底色加深，已经够反馈；横条那套在这版布局里没有落点。

  /// 卡片「更多」菜单（详情 / 设置）——原来这两个入口在 AppBar 上，
  /// 改成经典式无 AppBar 后收进这里。
  Future<void> _showCardMenu(WordCard card) async {
    final app = context.read<AppState>();
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            key: const Key('study.menuFocus'),
            leading: Icon(app.studyFocusMode
                ? Icons.fullscreen_exit_rounded
                : Icons.center_focus_strong_outlined),
            title: Text(app.studyFocusMode ? '退出专注模式' : '专注模式'),
            subtitle: const Text('隐藏底部导航与顶部计数，专心记词'),
            onTap: () {
              Navigator.pop(ctx);
              app.setStudyFocusMode(!app.studyFocusMode);
            },
          ),
          ListTile(
            key: const Key('study.menuSimpleRating'),
            leading: const Icon(Icons.bolt_outlined),
            title: Text(app.simpleRating ? '切回四档评分' : '极简二档评分'),
            subtitle: const Text('仅保留「记得 / 再记」两档，零纠结且不污染算法'),
            onTap: () {
              Navigator.pop(ctx);
              unawaited(app.setSimpleRating(!app.simpleRating));
            },
          ),
          ListTile(
            leading: const Icon(Icons.article_outlined),
            title: const Text('看完整词条'),
            onTap: () {
              Navigator.pop(ctx);
              _goDetail();
            },
          ),
          if (_overdueCount >= 30)
            ListTile(
              key: const Key('study.menuPostpone'),
              leading: const Icon(Icons.event_repeat_rounded),
              title: const Text('断签温和顺延'),
              subtitle: Text('当前积压 $_overdueCount 张逾期复习，按稳定度推迟'),
              onTap: () async {
                Navigator.pop(ctx);
                final moved = await showPostponeSheet(
                  context,
                  app,
                  overdueCount: _overdueCount,
                );
                if (moved != null && moved > 0 && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('已将 $moved 张逾期复习卡温和顺延')),
                  );
                }
              },
            ),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('设置'),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()));
            },
          ),
        ]),
      ),
    );
  }

  /// 底部控制区：一条可点的空白 + 三档评分。
  ///
  /// **三档只在看完答案之后出现**（v2.5.20，用户 2026-09-18「正面完全不显示，
  /// 和同类记忆 App一样」）：先自己回忆，翻面看到答案再自评，评分才有意义。
  ///
  /// 「收起答案」按钮 2026-09-19 已按用户要求**删除**（原话「把收起答案这个功能
  /// 删了，点现在看答案位置的空白处也能显示答案」）——那一行现在是**固定高度的
  /// 一条留白**，未翻面时整条可点（等于「看答案」），翻面后是纯留白。
  /// 翻面后想回去只有顶部「撤销」（与同类记忆 App一致：翻面即评分）。
  ///
  /// 第三档的措辞按卡片状态分流（用户同上）：**新学 → 「认识」**（第一次见，
  /// 谈不上「记得」）｜**复习 → 「记得」**（学过、到期回来，问的是记不记得住）。
  ///
  /// 第三十六轮（拼写题）：正面底下那条空白换成**「核对拼写」+ 喇叭**（同类记忆 App第一张
  /// 截图的样子）——但**只在这一组卡是拼写题时**；翻面之后照样是三档评分。
  /// 出不了题的卡（没例句）保持原样，否则会出现一个点了没反应的按钮。
  /// 四个等宽圆角方块按钮，默认显示简洁语义提示小字（设置可切回显示下次复习天数）。
  Widget _controls(AppState app, WordCard card,
      {required bool isNew, required bool spelling, _FuzzyConfirm? confirm}) {
    // 「熟知」的禁用条件：卡正在学习/重学阶段时不可点。
    final easyDisabled = _curSrs != null &&
        (_curSrs!.state == FsrsState.learning ||
            _curSrs!.state == FsrsState.relearning);
    final isConfirm = confirm != null;
    final canReconfirm =
        isConfirm && confirm.round < _StudyScreenState._maxFuzzyConfirmRounds;
    final showZh2IdAdvice = !isConfirm &&
        _flipped &&
        app.studyMode == 'zh2id' &&
        !spelling &&
        _frozenRecallMs != null;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final againHintText = app.simpleRating
        ? (isNew ? '没记住或只是眼熟，请必按「不认识」' : '忘了或没想起，请必按「再记」')
        : (isNew
            ? '没记住或只眼熟，请必按「不认识」；勉强推对才按「勉强」（本轮再巩固）'
            : '忘了或没想起，请必按「再记」；想起了但慢才按「吃力」（本轮再巩固）');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (spelling && !_flipped)
          _spellBar(card)
        else
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: (!_flipped && !_busy) ? _flip : null,
            child: SizedBox(height: _flipped ? 6 : 34, width: double.infinity),
          ),
        if (isConfirm)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            child: Container(
              key: const Key('study.confirmHint'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: kRatingFuzzy.withValues(alpha: dark ? 0.16 : 0.10),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: kRatingFuzzy.withValues(alpha: 0.30),
                  width: 0.7,
                ),
              ),
              child: Text(
                _flipped
                    ? '当堂巩固（第 ${confirm.round} 次）· 点「记住了」不影响排期'
                    : '当堂巩固 · 刚才标为「${isNew ? '勉强' : '吃力'}」，再试着想起一次',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: HSLColor.fromColor(kRatingFuzzy)
                      .withLightness(dark ? 0.80 : 0.34)
                      .toColor(),
                ),
              ),
            ),
          )
        else if (showZh2IdAdvice)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 5),
            child: Container(
              key: const Key('study.zh2idAdvice'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: context.k.tint,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                zh2idFlipAdvice(_frozenRecallMs!, isNew: isNew),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: context.k.deep,
                ),
              ),
            ),
          )
        else if (_flipped && app.showAgainHint)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            child: Container(
              key: const Key('study.againHint'),
              padding: const EdgeInsets.fromLTRB(10, 3.5, 4, 3.5),
              decoration: BoxDecoration(
                color: kRatingForget.withValues(alpha: dark ? 0.14 : 0.09),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: kRatingForget.withValues(alpha: 0.25),
                  width: 0.7,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      againHintText,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: HSLColor.fromColor(kRatingForget)
                            .withLightness(dark ? 0.80 : 0.36)
                            .toColor(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  GestureDetector(
                    key: const Key('study.againHintClose'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      unawaited(app.setShowAgainHint(false));
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(const SnackBar(
                          content: Text('已关闭提示，可在「设置 → 界面与释义」重新开启'),
                          duration: Duration(seconds: 2),
                        ));
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 14,
                        color: HSLColor.fromColor(kRatingForget)
                            .withLightness(dark ? 0.80 : 0.36)
                            .toColor()
                            .withValues(alpha: 0.78),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        // 评分行：**只有翻面后才存在**（AnimatedSize 让底部区域平滑长出来，
        // 不然翻面时卡片高度会「跳」一下）。
        AnimatedSize(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: _flipped
              ? (isConfirm
                  ? Padding(
                      key: const Key('study.confirmRateRow'),
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                      child: Row(
                        children: [
                          _RateButton(
                            label: '记住了',
                            color: kRatingKnow,
                            icon: Icons.check,
                            flex: canReconfirm ? 40 : 55,
                            enabled: !_busy,
                            hint: '保留排期',
                            onTap: _confirmKeep,
                          ),
                          if (canReconfirm) ...[
                            const SizedBox(width: 7),
                            _RateButton(
                              label: '再过一遍',
                              color: kRatingFuzzy,
                              icon: Icons.schedule_rounded,
                              flex: 26,
                              enabled: !_busy,
                              hint: '稍后再看',
                              onTap: _confirmAgain,
                            ),
                          ],
                          const SizedBox(width: 7),
                          _RateButton(
                            label: isNew ? '改判不认识' : '改判再记',
                            color: kRatingForget,
                            icon: Icons.refresh_rounded,
                            flex: canReconfirm ? 34 : 45,
                            enabled: !_busy,
                            hint: '重新安排',
                            onTap: _confirmReviseForget,
                          ),
                        ],
                      ),
                    )
                  : (app.simpleRating
                  ? Padding(
                      key: const Key('study.simpleRateRow'),
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                      child: Row(
                        children: [
                          _RateButton(
                            label: isNew ? '认识' : '记得',
                            color: kRatingKnow,
                            icon: Icons.check,
                            flex: 50,
                            enabled: !_busy,
                            hint: app.showIntervals
                                ? nextStudyLabel(_curSrs, Fsrs.ratingKnow,
                                    elapsedDays: _elapsedDays)
                                : (isNew ? '正常排期' : '正常想起'),
                            onTap: () => _rate(Fsrs.ratingKnow),
                          ),
                          const SizedBox(width: 8),
                          _RateButton(
                            label: isNew ? '不认识' : '再记',
                            color: kRatingForget,
                            icon: Icons.refresh_rounded,
                            flex: 50,
                            enabled: !_busy,
                            hint: app.showIntervals
                                ? nextStudyLabel(_curSrs, Fsrs.ratingForget,
                                    elapsedDays: _elapsedDays)
                                : (isNew ? '没记住·重学' : '没想起·重学'),
                            onTap: () => _rate(Fsrs.ratingForget),
                          ),
                        ],
                      ),
                    )
                  // 统一使用等宽等重圆角方块（25 : 25 : 25 : 25），吃力/勉强本轮会当堂巩固
                  : Padding(
                  key: const Key('study.rateRow'),
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  child: Row(
                    children: [
                      _RateButton(
                        label: isNew ? '已掌握' : '轻松',
                        color: kRatingEasy,
                        icon: Icons.bolt,
                        flex: 25,
                        enabled: !_busy && !easyDisabled,
                        disabledBg: context.k.ring,
                        disabledFg: context.k.faint,
                        hint: easyDisabled
                            ? '—'
                            : (app.showIntervals
                                ? nextStudyLabel(_curSrs, Fsrs.ratingEasy,
                                    elapsedDays: _elapsedDays)
                                : (isNew ? '完全熟识' : '秒想起')),
                        onTap: () => _rate(Fsrs.ratingEasy),
                      ),
                      const SizedBox(width: 7),
                      _RateButton(
                        label: isNew ? '认识' : '记得',
                        color: kRatingKnow,
                        icon: Icons.check,
                        flex: 25,
                        enabled: !_busy,
                        hint: app.showIntervals
                            ? nextStudyLabel(_curSrs, Fsrs.ratingKnow,
                                elapsedDays: _elapsedDays)
                            : (isNew ? '正常排期' : '正常想起'),
                        onTap: () => _rate(Fsrs.ratingKnow),
                      ),
                      const SizedBox(width: 7),
                      _RateButton(
                        label: isNew ? '勉强' : '吃力',
                        color: kRatingFuzzy,
                        icon: Icons.schedule_rounded,
                        flex: 25,
                        enabled: !_busy,
                        hint: app.showIntervals
                            ? nextStudyLabel(_curSrs, Fsrs.ratingFuzzy,
                                elapsedDays: _elapsedDays)
                            : (isNew ? '靠推·本轮巩固' : '慢·本轮巩固'),
                        onTap: () => _rate(Fsrs.ratingFuzzy),
                      ),
                      const SizedBox(width: 7),
                      _RateButton(
                        label: isNew ? '不认识' : '再记',
                        color: kRatingForget,
                        icon: Icons.refresh_rounded,
                        flex: 25,
                        enabled: !_busy,
                        hint: app.showIntervals
                            ? nextStudyLabel(_curSrs, Fsrs.ratingForget,
                                elapsedDays: _elapsedDays)
                            : (isNew ? '没记住·重学' : '没想起·重学'),
                        onTap: () => _rate(Fsrs.ratingForget),
                      ),
                    ],
                  ),
                )))
              : const SizedBox(width: double.infinity, height: 0),
        ),
      ],
    );
  }
}

/// 播这张卡的发音（点单词发音 / 收起后的小字共用；口径同 [SpeakButton]）。
Future<void> _speakCard(BuildContext context, WordCard card) async {
  final r = await AudioService.instance.playCard(
    audio: card.audio,
    parts: card.audioParts,
    word: card.word,
  );
  if (r == PlayOutcome.none && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('这个词没有配音（内置音频没有，你也没导入音频）'),
      duration: Duration(seconds: 2),
    ));
  }
}

/// 头部的单词 + 发音短线 + 音标（2026-11-05：取代单词下面的喇叭按钮）。
///
/// 点单词（或下面的短线/音标）就发音；短线平时是一小截淡绿，播放时伸长再收回，
/// 告诉用户「这里能点、正在念」。高度固定 38 + 30，和原来「单词 + 喇叭行」一致。
class _SpeakWord extends StatefulWidget {
  final WordCard card;
  final String text;
  final bool canSpeak;

  const _SpeakWord(
      {required this.card, required this.text, required this.canSpeak});

  @override
  State<_SpeakWord> createState() => _SpeakWordState();
}

class _SpeakWordState extends State<_SpeakWord>
    with SingleTickerProviderStateMixin {
  // ⚠️ 不能写成 `late final … = AnimationController(...)`：没点过的单词，第一次
  // 读到它是在 dispose 里，那时再建 ticker 会去找已失效的祖先（测试当场红）。
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700));
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _tap() {
    _pulse.forward(from: 0);
    _speakCard(context, widget.card);
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final word = SizedBox(
      height: 38,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(widget.text,
              key: const Key('study.word'),
              maxLines: 1,
              style: TextStyle(
                  fontSize: 30,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                  color: k.bandInk,
                  letterSpacing: -0.7)),
        ),
      ),
    );
    final below = SizedBox(
      height: 30,
      child: !widget.canSpeak
          ? null
          : Column(
              children: [
                const SizedBox(height: 3),
                AnimatedBuilder(
                  animation: _pulse,
                  builder: (_, __) {
                    final t = math.sin(_pulse.value * math.pi);
                    return Container(
                      key: const Key('study.speakLine'),
                      width: 22 + 30 * t,
                      height: 3,
                      decoration: BoxDecoration(
                        color: k.brand.withValues(alpha: 0.55 + 0.45 * t),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 5),
                if (widget.card.phonetic != null)
                  Text(widget.card.phonetic!,
                      style: TextStyle(
                          fontSize: 11.5, height: 1.2, color: k.bandText)),
              ],
            ),
    );
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [word, below],
    );
    if (!widget.canSpeak) return body;
    return Tooltip(
      message: '点单词发音',
      child: GestureDetector(
        key: const Key('study.speakWord'),
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        child: body,
      ),
    );
  }
}
