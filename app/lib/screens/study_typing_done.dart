part of 'study_screen.dart';

extension _StudyTypingDone on _StudyScreenState {

  ClozeQuestion? _spellQ(WordCard card) {
    final qs = clozeQuestions(card.examples, card.id);
    return qs.isEmpty ? null : qs.first;
  }

  String _shortZh(String? zh) {
    final s = (zh ?? '').trim();
    if (s.isEmpty) return '暂无释义';
    return s.length <= 22 ? s : '${s.substring(0, 22)}…';
  }

  Future<WordCard?> _lookupTypedWord(AppDb db, String raw) async {
    final cleaned = raw.trim().toLowerCase();
    if (cleaned.isEmpty) return null;
    final exact = await db.getWord(cleaned);
    if (exact != null) return exact;
    final folded = foldCloze(cleaned);
    if (folded.isNotEmpty && folded != cleaned) {
      return db.getWord(folded);
    }
    return null;
  }

  void _showProgressiveHint(WordCard card) {
    final q = _spellQ(card);
    if (q == null || _busy || _typeCorrect != null) return;
    final nextLevel = _typeHintLevel >= 2 ? 2 : _typeHintLevel + 1;
    final msg = clozeProgressiveHint(
      card: card,
      answer: q.answer,
      level: nextLevel,
    );
    _setState(() {
      _typeHintLevel = nextLevel;
      _typeHintMsg = '$msg（用提示答对记为吃力）';
    });
  }

  Future<void> _checkTyping(WordCard card) async {
    final q = _spellQ(card);
    if (q == null || _busy || _typeCorrect != null) return;
    final raw = _typeCtl.text;
    if (foldCloze(raw).isEmpty) return;
    final ok = clozeAnswerOk(raw,
        cardId: card.id, cardWord: card.word, answer: q.answer);
    if (ok) {
      final elapsedMs = _stopRecallTimer();
      final verdict = zh2idObjectiveSpellVerdict(
        elapsedMs: elapsedMs,
        targetWord: q.answer,
        usedHint: _typeHintLevel > 0,
        retriedNearMiss: _typeRetriedNearMiss,
      );
      _zh2idTotalMs += verdict.elapsedMs;
      _zh2idTimedCount++;
      _autoPlayCard(card);
      _typeCtl.clear();
      _setState(() {
        _typeHintLevel = 0;
        _typeHintMsg = null;
        _typeWrongContrast = null;
        _typeRetriedNearMiss = false;
        _lastSpellFeedback = '${card.word} · ${verdict.feedback}';
      });
      await _rate(verdict.rating);
      return;
    }
    final db = context.read<AppState>().db;
    final typedCard = await _lookupTypedWord(db, raw);
    if (!mounted) return;
    if (typedCard != null && foldCloze(typedCard.id) != foldCloze(card.id)) {
      final kind = clozeNearMissKind(target: card, typed: typedCard);
      if (kind == ClozeNearMissKind.sameRoot) {
        _setState(() {
          _typeRetriedNearMiss = true;
          _typeHintMsg =
              '「${typedCard.word}」意为「${_shortZh(typedCard.zhClean)}」，同词根但不是本题要填的词，再试一次';
        });
        return;
      }
      if (kind == ClozeNearMissKind.synonym) {
        _setState(() {
          _typeRetriedNearMiss = true;
          _typeHintMsg =
              '「${typedCard.word}」意思相近，但这句要填另一个 ${q.answer.length} 字母词，再试一次';
        });
        return;
      }
    }
    _stopRecallTimer();
    _setState(() {
      _typeCorrect = false;
      _typeGaveUp = false;
      _typeWrongContrast = typedCard != null
          ? '你写的是「${typedCard.word}」（${_shortZh(typedCard.zhClean)}）'
          : null;
    });
    _autoPlayCard(card);
  }

  void _peekTyping(WordCard card) {
    if (_spellQ(card) == null || _busy || _typeCorrect != null) return;
    _stopRecallTimer();
    _setState(() {
      _typeCorrect = false;
      _typeGaveUp = true;
      _typeWrongContrast = null;
    });
    _autoPlayCard(card);
  }

  Future<void> _continueAfterReveal() async {
    if (_busy || _typeCorrect != false) return;
    _setState(() {
      _typeCorrect = null;
      _typeGaveUp = false;
      _typeHintLevel = 0;
      _typeHintMsg = null;
      _typeWrongContrast = null;
      _typeRetriedNearMiss = false;
      _lastSpellFeedback = null;
    });
    _typeCtl.clear();
    await _rate(Fsrs.ratingForget);
  }

  String _slotTarget(WordCard card, String typed) {
    final q = _spellQ(card);
    final ans = q?.answer ?? card.word;
    final ansF = foldCloze(ans);
    final wordF = foldCloze(card.word);
    if (wordF.isEmpty || ansF == wordF) return ans;
    final x = foldCloze(typed);
    if (x.isEmpty) return card.word;
    if (ansF.startsWith(x) && !wordF.startsWith(x)) return ans;
    if (x.length > wordF.length && ansF.startsWith(wordF) && ansF.startsWith(x)) {
      return ans;
    }
    return card.word;
  }

  Widget _spellBar(WordCard card) {
    final q = _spellQ(card)!;
    final revealed = _typeCorrect == false;
    final k = context.k;
    if (revealed) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.cancel, size: 18, color: kRatingForget),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                      (_typeGaveUp ? '正确答案：' : '没拼对 · 正确答案：') +
                          (foldCloze(q.answer) != foldCloze(card.word)
                              ? '${q.answer}（原形：${card.word}）'
                              : q.answer) +
                          (_frozenRecallMs != null
                              ? ' · 用时 ${formatRecallDuration(_frozenRecallMs!)}'
                              : ''),
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: kRatingForget)),
                ),
                SpeakButton(card: card, iconSize: 22, color: k.nSlate),
              ],
            ),
            if (_typeWrongContrast != null) ...[
              const SizedBox(height: 4),
              Text(
                _typeWrongContrast!,
                key: const Key('spell-wrong-contrast'),
                style: TextStyle(fontSize: 12.5, color: k.t2),
              ),
            ],
            const SizedBox(height: 8),
            SizedBox(
              height: 46,
              child: FilledButton(
                key: const Key('spell-verify'),
                onPressed: _busy ? null : _continueAfterReveal,
                style: FilledButton.styleFrom(
                  backgroundColor: k.brand,
                  foregroundColor: k.onbrand,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(23)),
                ),
                child: const Text('继续（记为再记）',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_lastSpellFeedback != null && _typeHintMsg == null) ...[
            Container(
              key: const Key('spell-timing-feedback'),
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: k.tint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '上一词：$_lastSpellFeedback',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: k.deep,
                ),
              ),
            ),
          ],
          if (_typeHintMsg != null) ...[
            Container(
              key: const Key('spell-hint-msg'),
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: kRatingFuzzy.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: kRatingFuzzy.withValues(alpha: 0.35),
                  width: 0.7,
                ),
              ),
              child: Text(
                _typeHintMsg!,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: k.text,
                ),
              ),
            ),
          ],
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('spell-input'),
                  controller: _typeCtl,
                  focusNode: _typeFocus,
                  autofocus: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) async {
                    await _checkTyping(card);
                    if (mounted && _typeCorrect != false) {
                      _typeFocus.requestFocus();
                    }
                  },
                  style: const TextStyle(fontSize: 17),
                  decoration: InputDecoration(
                    hintText: '输入印尼语拼写',
                    hintStyle: TextStyle(fontSize: 13.5, color: k.g400),
                    isDense: true,
                    filled: true,
                    fillColor: k.surface,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(23),
                        borderSide: BorderSide(color: k.border)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(23),
                        borderSide: BorderSide(color: k.border)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(23),
                        borderSide: BorderSide(color: k.brand, width: 1.4)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 46,
                height: 46,
                child: IconButton.filled(
                  key: const Key('spell-verify'),
                  tooltip: '提交',
                  onPressed: _busy ? null : () => _checkTyping(card),
                  style: IconButton.styleFrom(
                      backgroundColor: k.brand, foregroundColor: k.onbrand),
                  icon: const Icon(Icons.check_rounded, size: 24),
                ),
              ),
            ],
          ),
          Row(
            children: [
              GestureDetector(
                key: const Key('spell-give-up'),
                behavior: HitTestBehavior.opaque,
                onTap: _busy ? null : () => _peekTyping(card),
                child: SizedBox(
                  height: 44,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Center(
                      child: Text('不会',
                          style: TextStyle(fontSize: 14, color: k.t2)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                key: const Key('spell-hint'),
                behavior: HitTestBehavior.opaque,
                onTap: _busy ? null : () => _showProgressiveHint(card),
                child: SizedBox(
                  height: 44,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Center(
                      child: Text(
                        _typeHintLevel == 0
                            ? '提示'
                            : (_typeHintLevel == 1 ? '再提示' : '已提示'),
                        style: TextStyle(
                          fontSize: 14,
                          color: _typeHintLevel >= 2 ? k.faint : k.deep,
                          fontWeight: _typeHintLevel > 0
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const Spacer(),
              SpeakButton(card: card, iconSize: 22, color: k.nSlate),
            ],
          ),
        ],
      ),
    );
  }

  ({
    String title,
    String hint,
    Color tone,
    IconData icon,
    bool zero,
    bool quotaOut,
    bool moreGroup,
    bool nothingToLearn,
    bool empty,
  }) _doneCopy() {
    final app = context.read<AppState>();
    final quota = app.dailyQuota;

    final reviewOwe = _plan.reviewPlan - _plan.reviewDone;
    final parts = <String>[
      if (reviewOwe > 0) '$reviewOwe 张复习',
      if (_plan.poolLeft > 0) '${_plan.poolLeft} 个生词',
    ];
    final stop = studyStopOf(_plan);
    final zero = stop == StudyStop.zero;
    final quotaOut = stop == StudyStop.quotaOut;

    final moreGroup = stop == StudyStop.moreGroup;
    final nothingToLearn = stop == StudyStop.nothingToLearn;

    final empty = nothingToLearn && _neverEnrolled;
    final tone = zero
        ? context.k.q4
        : quotaOut
            ? context.k.star
            : kSpeakGreen;
    final title = zero
        ? '今日卡量是 0'
        : quotaOut
            ? '今日卡量已用完'
            : moreGroup
                ? '这一组学完了'
                : empty
                    ? '还没有要学的词'

                    : _plan.finished == 0
                        ? '今天没有要学的卡'

                        : _plan.finished < _plan.quotaShown
                            ? '已加入的词都学完了'
                            : '今日任务已全部完成！';
    final hint = empty
        ? '先去词库挑一些词「加入记忆」，这里才会有卡片。\n'
            '加多少都行，每天学几张由卡量决定。'
        : zero
            ? '卡量 0 = 今天一张都不排（复习和新词都占卡量）。'
                '想学就把它调高${parts.isNotEmpty ? '：今天其实还有 ${parts.join('、')}' : ''}'
            : quotaOut
                ? (reviewOwe > 0
                    ? '还有${parts.join('、')}待排，明天优先复习；'
                        '想提速可调高卡量，或将记忆强度调至 85%–88%'
                    : '还有${parts.join('、')}待学，明天会继续排。')
                : moreGroup
                    ? '还有 ${parts.join('、')}，今日卡量还剩 '
                        '${(quota - _plan.finished).clamp(0, quota)} 张 '
                        '→ 点「再学一组」接着排'
                    : nothingToLearn

                        ? (_plan.finished < _plan.quotaShown
                            ? '「已加入记忆」的新词不够了：今天还差 '
                                '${_plan.quotaShown - _plan.finished} 张才够卡量。'
                                '点下面去词库添加卡片，回来接着学'
                            : '今天的卡都过完了，词库里也没有「已加入记忆」的新词了。'
                                '去词库挑些词加入记忆才能继续学')
                        : '';
    return (
      title: title,
      hint: hint,
      tone: tone,
      icon: zero
          ? Icons.pause_circle_outline
          : quotaOut
              ? Icons.hourglass_bottom
              : moreGroup
                  ? Icons.skip_next_outlined
                  : (empty || _plan.finished == 0)
                      ? Icons.auto_stories_outlined
                      : Icons.check_circle_outline,
      zero: zero,
      quotaOut: quotaOut,
      moreGroup: moreGroup,
      nothingToLearn: nothingToLearn,
      empty: empty,
    );
  }

  void _goLibraryTab() {
    final tabs = HomeTabs.maybeOf(context);
    if (tabs != null) {
      tabs.select(1);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _openAddCards(AppState app) async {
    final target = app.book;
    if (target == null && HomeTabs.maybeOf(context) != null) {
      _goLibraryTab();
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => target != null
            ? WordListScreen(book: target, fromStudy: true)
            : const SelectScreen(),
      ),
    );
  }

  Widget _buildDone() {
    final app = context.read<AppState>();
    final c = _doneCopy();
    final k = context.k;
    final statsBody = <Widget>[
      if (!c.empty)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: k.bg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: _doneStat(
                    '复习', '${_plan.reviewDone}/${_plan.reviewShown}'),
              ),
              Container(width: 1, height: 24, color: k.line),
              Expanded(
                child: _doneStat('新学', '${_plan.newDone}/${_plan.newPlan}'),
              ),
              Container(width: 1, height: 24, color: k.line),
              Expanded(
                child: _doneStat(
                    '今日', '${_plan.finished}/${_plan.quotaShown}'),
              ),
            ],
          ),
        ),
      if (_plan.newPending + _plan.reviewPending > 0) ...[
        const SizedBox(height: 8),
        Text(
            '另有 ${_plan.newPending + _plan.reviewPending} 张答了但今天还要再考'
            '（点「再记」会回队，不算「彻底过了」）',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: k.faint)),
      ],
      if (c.hint.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(c.hint,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, height: 1.45, color: k.t3)),
      ],
      if (_plan.taskTotal > 0 && _plan.taskLeft == 0) ...[
        const SizedBox(height: 12),
        Divider(height: 1, thickness: 0.6, color: k.line),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle, size: 14, color: k.brand),
            const SizedBox(width: 5),
            Text('已自动签到 · 今日打卡完成',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: k.deep)),
          ],
        ),
      ],
    ];
    return Scaffold(
      backgroundColor: k.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  decoration: kStudyNewCard(context),
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
                  child: Column(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration:
                            BoxDecoration(color: k.tint, shape: BoxShape.circle),
                        child: Icon(c.icon,
                            size: 28,
                            color: c.zero || c.quotaOut ? k.t3 : k.brand),
                      ),
                      const SizedBox(height: 12),
                      Text(c.title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.w700,
                              color: k.text)),
                      if (statsBody.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        ...statsBody,
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                if (c.nothingToLearn)
                  FilledButton(
                    onPressed: () async {
                      await _openAddCards(app);
                      if (mounted) await _load(newSession: true);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: k.brand,
                      foregroundColor: k.onbrand,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24)),
                    ),
                    child: Text(c.empty ? '去词库挑词' : '去词库选词',
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                  )
                else if (c.moreGroup)
                  FilledButton(
                    onPressed: _load,
                    style: FilledButton.styleFrom(
                      backgroundColor: k.brand,
                      foregroundColor: k.onbrand,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24)),
                    ),
                    child: const Text('再学一组',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                  )
                else if (!c.empty && _plan.finished > 0 && !c.zero)
                  FilledButton.icon(
                    key: const Key('done.microStoryRecent'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const MicroStoryScreen(
                          initialSource: MicroStorySource.recent,
                        ),
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: k.brand,
                      foregroundColor: k.onbrand,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24)),
                    ),
                    icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                    label: const Text('用今日新词做情景串烧',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                  )
                else
                  FilledButton(
                    onPressed: () => showQuotaDialog(context, app),
                    style: FilledButton.styleFrom(
                      backgroundColor: k.brand,
                      foregroundColor: k.onbrand,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24)),
                    ),
                    child: const Text('修改卡量',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                if (!c.empty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('done.studyReport'),
                          onPressed: () async {
                            final data = await loadStudyReportData(
                              app.db,
                              currentBookName: app.book?.name,
                            );
                            if (!mounted) return;
                            await showStudyReportSheet(context, data);
                          },
                          style: OutlinedButton.styleFrom(
                            backgroundColor: k.surface,
                            foregroundColor: k.text,
                            side: BorderSide(color: k.border),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          icon: Icon(Icons.ios_share_outlined,
                              size: 16, color: k.deep),
                          label: const Text(
                            '学习战报',
                            style: TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      if (!c.zero && !(!c.nothingToLearn && !c.moreGroup && _plan.finished == 0)) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => showQuotaDialog(context, app),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: k.surface,
                              foregroundColor: k.text,
                              side: BorderSide(color: k.border),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            child: const Text(
                              '调整卡量',
                              style: TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (app.book == null) ...[
                      TextButton(
                        key: const Key('done.pickTarget'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () async {
                          await showTargetPicker(context, app);
                          if (mounted) await _load(newSession: true);
                        },
                        child: Text('选学习目标',
                            style: TextStyle(fontSize: 12.5, color: k.t3)),
                      ),
                      Text('·', style: TextStyle(fontSize: 12.5, color: k.t3)),
                    ],
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const SettingsScreen())),
                      child: Text('更多设置',
                          style: TextStyle(fontSize: 12.5, color: k.t3)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _doneStat(String label, String value) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: context.k.text)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 11.5, color: context.k.t3)),
        ],
      );
}
