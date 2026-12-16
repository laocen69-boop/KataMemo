import 'package:flutter_test/flutter_test.dart';

import 'package:katamemo/ai_polish_rag.dart';
import 'package:katamemo/ai_skill.dart' show kAppGuide, kIndoTutorSkill;
import 'package:katamemo/grammar/grammar_models.dart';
import 'package:katamemo/writing_studio.dart';

void main() {
  test('润色系统提示词包含核心教学规范、EYD V / 有效句硬规则且零禁提书名', () {
    expect(kWritingPolishSystemPrompt, contains(kIndoTutorSkill));
    expect(kWritingPolishSystemPrompt, contains('EYD V'));
    expect(kWritingPolishSystemPrompt, contains('Kalimat Efektif'));
    expect(kWritingPolishSystemPrompt, contains('Rp50.000,00'));
    expect(kWritingPolishSystemPrompt.contains('TBBBI'), isFalse);

    expect(kSentencePolishSystemPrompt, contains(kIndoTutorSkill));
    expect(kSentencePolishSystemPrompt, contains('kata baku'));
    expect(kSentencePolishSystemPrompt.contains('TBBBI'), isFalse);
  });

  test('多路聚焦路由：长作文含 kami/sudah/yang 干扰词时仍精准命中有效句与 EYD V 标点', () {
    const noisyEssay =
        'Kepada Yth. Bapak Direktur. Kami sudah baca laporan yang kemarin dikirim, '
        'tapi aku bikin catatan baru sedangkan tim kami masih sibuk banget. '
        'Biaya totalnya Rp. 50.000 saja.';

    final plan = extractFocusedKbQueries(
      queryText: noisyEssay,
      extraSignals: const ['正式商务书信', '正式'],
      genreHint: '正式商务书信',
    );
    expect(plan.isNotEmpty, isTrue);
    expect(plan.first.exactKey, '有效句 编辑 写作');
    expect(
      plan.any((e) => e.exactKey == '拼写 标点 分写 分行 缩略 正字法'),
      isTrue,
    );

    final ctx = buildLocalPolishContext(
      queryText: noisyEssay,
      extraSignals: const ['正式商务书信', '正式'],
      genreHint: '正式商务书信',
      maxChars: 1100,
    );
    expect(ctx, contains('【语法规范 · 有效句 编辑 写作】'));
    expect(ctx, contains('【语法规范 · 拼写 标点 分写 分行 缩略 正字法】'));
    expect(ctx, isNot(contains('【语法规范 · 代词')));
    expect(ctx, isNot(contains('【语法规范 · 时体')));
    expect(ctx.length, lessThanOrEqualTo(1100));
    expect(ctx.contains('TBBBI'), isFalse);
  });

  test('buildLocalPolishContext 能从双库检索、截断上限并自动剥离参考书出处', () {
    const mockGuide = GDoc(
      pages: [
        GPage(
          id: 'wr-letter',
          title: '正式商务书信与公文格式',
          summary: '包含抬头 Yth.、致意 Dengan hormat 与落款 Hormat saya 规范。',
          blocks: [
            GTextBlock('称呼后用逗号，落款前用 Hormat saya,。依据：TBBBI 第 4 章'),
            GPitBlock(['避免使用口语缩写 gak / udah']),
          ],
        ),
      ],
    );

    final ctx = buildLocalPolishContext(
      queryText: 'Agar supaya rapat berjalan lancar, mohon hadir di kantor.',
      extraSignals: const ['正式商务书信', 'kalimat efektif', 'kata baku'],
      writingDoc: mockGuide,
      genreHint: '正式商务书信',
      maxChars: 900,
    );

    expect(ctx, isNotEmpty);
    expect(ctx.length, lessThanOrEqualTo(900));
    expect(ctx, contains('【语法规范 · 有效句 编辑 写作】'));
    expect(ctx, contains('【写作指南 · 正式商务书信与公文格式】'));
    expect(ctx.contains('TBBBI'), isFalse);
  });

  test('buildWritingAiPrompt 在传入 referenceContext 时注入规范块，空串时不注入', () {
    final withRef = buildWritingAiPrompt(
      null,
      'Saya ingin izin tidak masuk.',
      referenceContext: '【语法规范 · 有效句】\n避免成分冗余。',
    );
    expect(withRef, contains('【内置参考规范与写作指南'));
    expect(withRef, contains('避免成分冗余'));

    final withoutRef = buildWritingAiPrompt(
      null,
      'Saya ingin izin tidak masuk.',
    );
    expect(withoutRef.contains('【内置参考规范与写作指南'), isFalse);
  });

  test('kAppGuide 已同步至最新 5-Tab 架构（背词 / 知识库 / 实战 / 问 AI）', () {
    final overview = kAppGuide['总览'] ?? '';
    expect(overview, contains('背词'));
    expect(overview, contains('知识库'));
    expect(overview, contains('实战'));
    expect(overview, contains('问 AI'));
    expect(kAppGuide.containsKey('实战'), isTrue);
    expect(kAppGuide['语法'], contains('写作指南'));
  });
}
