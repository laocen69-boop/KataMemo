import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/ai_chat.dart';
import 'package:katamemo/reader_articles.dart';

void main() {
  test('内置精读库共 26 篇，14 篇印尼神话寓言置顶且文化资料齐全', () {
    expect(kBuiltInArticles.length, 26);

    final folklore = kBuiltInArticles
        .where((a) => a.category == ArticleCategory.folklore)
        .toList();
    final chapters = folklore.where((a) => a.isMultiChapter).toList();
    final daily = kBuiltInArticles
        .where((a) => a.category == ArticleCategory.daily)
        .toList();

    expect(folklore.length, 14);
    expect(chapters.length, 6);
    expect(daily.length, 12);
    expect(kBuiltInArticles.first.category, ArticleCategory.folklore);
    expect(kBuiltInArticles.first.isMultiChapter, isTrue);

    final ids = <String>{};
    for (final a in kBuiltInArticles) {
      expect(ids.add(a.id), isTrue, reason: 'Duplicate id: ${a.id}');
      expect(a.tip.trim(), isNotEmpty);
      if (a.isMultiChapter) {
        expect(a.chapters.length, 3, reason: '${a.id} chapters != 3');
        for (final ch in a.chapters) {
          expect(ch.paragraphs, isNotEmpty);
          expect(ch.translations.length, ch.paragraphs.length,
              reason: '${a.id} ${ch.title} mismatch');
        }
        expect(a.totalWordEst, greaterThanOrEqualTo(900),
            reason: '${a.id} totalWordEst=${a.totalWordEst} < 900');
        expect(a.characters, isNotEmpty, reason: a.id);
        expect((a.historicalNote ?? '').trim(), isNotEmpty, reason: a.id);
      } else {
        expect(a.paragraphs, isNotEmpty);
        expect(a.translations.length, a.paragraphs.length,
            reason: 'Paragraph/translation mismatch in ${a.id}');
      }
      if (a.category == ArticleCategory.folklore) {
        final totalParas = a.isMultiChapter
            ? a.chapters.fold<int>(0, (s, c) => s + c.paragraphs.length)
            : a.paragraphs.length;
        expect(totalParas, greaterThanOrEqualTo(8),
            reason: '${a.id} totalParas < 8');
        expect(a.totalWordEst, greaterThanOrEqualTo(280),
            reason: '${a.id} wordCount=${a.totalWordEst} < 280');
        expect((a.region ?? '').trim(), isNotEmpty, reason: a.id);
        expect((a.culturalNote ?? '').trim(), isNotEmpty, reason: a.id);
        expect((a.moral ?? '').trim(), isNotEmpty, reason: a.id);
        expect(a.keyExpressions, isNotEmpty, reason: a.id);
      }
    }
  });

  test('神话寓言正文中无常见 EYD V 附着词分写错误', () {
    final detachedClitic = RegExp(r'\s+(?:nya|ku|mu|lah|kah|tah)\b');
    for (final a in kBuiltInArticles) {
      for (final p in a.paragraphs) {
        expect(detachedClitic.hasMatch(p), isFalse,
            reason: 'Detached clitic in ${a.id}: $p');
      }
      for (final ch in a.chapters) {
        for (final p in ch.paragraphs) {
          expect(detachedClitic.hasMatch(p), isFalse,
              reason: 'Detached clitic in ${a.id} ${ch.title}: $p');
        }
      }
    }
  });

  test('aiReadingContext 注入故事文化背景并追加「讲文化典故」快捷提问', () {
    final myth = builtInArticleById('myth-malin-kundang')!;
    final ctx = aiReadingContext(
      text: myth.fullText,
      articleTitle: '${myth.title}（${myth.titleZh}）',
      articleRegion: myth.region,
      culturalNote: myth.culturalNote,
      moral: myth.moral,
      keyExpressions: myth.keyExpressions,
      languageTip: myth.tip,
    );

    expect(ctx.system, contains('Malin Kundang'));
    expect(ctx.system, contains('西苏门答腊'));
    expect(ctx.system, contains('【文化背景与典故】'));
    expect(ctx.system, contains('【故事寓意】'));
    expect(ctx.system, contains('【本篇核心表达】'));
    expect(ctx.quick.any((q) => q.$1 == '讲文化典故'), isTrue);
  });
}
