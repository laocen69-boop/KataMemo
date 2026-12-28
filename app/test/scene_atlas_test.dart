import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:katamemo/atlas/scene_atlas.dart';
import 'package:katamemo/atlas/time_calendar_atlas.dart';
import 'package:katamemo/atlas/time_date_widget.dart';
import 'package:katamemo/models.dart';
import 'package:katamemo/theme/k_colors.dart';
import 'package:katamemo/widgets/atlas_mnemonic_card.dart';
import 'package:katamemo/widgets/scene_atlas_view.dart';

void main() {
  WordCard makeCard(String id, String word, String zh, {String? phonetic}) =>
      WordCard(
        id: id,
        word: word,
        tier: 't1',
        rank: 1,
        frequency: 1000,
        phonetic: phonetic,
        wordClass: 'n',
        zh: zh,
        enabled: true,
        favorite: false,
      );

  SceneAtlas fixtureAtlas() => const SceneAtlas(
        id: 'test_atlas',
        bookId: 'top_测试图解',
        title: '测试图解',
        sourceNote: '测试夹具（非生产图资）',
        views: [
          AtlasViewSpec(
            id: 'front',
            label: '正面',
            aspectRatio: 1.0,
            pins: [
              AtlasPin(id: 'p1', x: 0.25, y: 0.25, wordId: 'kepala'),
              AtlasPin(id: 'p2', x: 0.75, y: 0.25, wordId: 'tangan'),
              AtlasPin(id: 'p3', x: 0.50, y: 0.75, wordId: 'kaki'),
            ],
          ),
          AtlasViewSpec(
            id: 'back',
            label: '背面',
            aspectRatio: 1.0,
            pins: [
              AtlasPin(id: 'p4', x: 0.50, y: 0.30, wordId: 'punggung'),
              AtlasPin(id: 'p5', x: 0.50, y: 0.70, wordId: 'bahu'),
            ],
          ),
        ],
      );

  Widget wrap(Widget child, {Brightness brightness = Brightness.light}) =>
      MaterialApp(
        theme: ThemeData(
          brightness: brightness,
          extensions: [
            brightness == Brightness.dark ? KColors.dark : KColors.light,
          ],
          splashFactory: InkRipple.splashFactory,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: child,
          ),
        ),
      );

  group('注册表与防重叠几何校验', () {
    test('生产图解注册表：全部已上线视图通过零重叠与来源说明校验', () {
      expect(SceneAtlasRegistry.kSceneAtlases, isNotEmpty);
      expect(SceneAtlasRegistry.hasAtlasForBook('prop'), isTrue);
      // 方向方位纯矢量图解已上线，「主题词库」自动亮出「含图解」；身体部位尚未上线不虚标
      expect(SceneAtlasRegistry.hasAnyTopicAtlas(), isTrue);
      expect(SceneAtlasRegistry.hasAtlasForBook('topc_方向方位'), isTrue);
      expect(SceneAtlasRegistry.hasAtlasForBook('topc_颜色'), isTrue);
      expect(SceneAtlasRegistry.hasAtlasForBook('topc_亲属称谓'), isTrue);
      expect(SceneAtlasRegistry.hasAtlasForBook('top_时间日历'), isTrue);
      expect(SceneAtlasRegistry.hasAtlasForBook('top_身体部位'), isTrue);
      expect(SceneAtlasRegistry.hasAtlasForBook('topc_房间家具'), isTrue);
      expect(SceneAtlasRegistry.hasAtlasForBook('topc_厨房用具'), isTrue);
      expect(SceneAtlasRegistry.hasAtlasForBook('top_服饰穿着'), isTrue);
      expect(SceneAtlasRegistry.hasAtlasForBook('topc_学习用品'), isTrue);
      expect(SceneAtlasRegistry.hasAtlasForBook('topc_交通工具'), isTrue);
      expect(SceneAtlasRegistry.hasAtlasForBook('topc_水果'), isTrue);
      expect(SceneAtlasRegistry.lookupAtlasRefs('becak'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('bajaj'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('durian'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('kangkung'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('pulpen'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('kemeja'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('celana panjang'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('baju'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('batik'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('kebaya'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('sarung'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('peci'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('songkok'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('hijab'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('cobek'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('ulekan'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('sumpit'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('nampan'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('guling'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('bak mandi'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('gayung'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('rumah'), isNotEmpty);
      // 印尼地图已上线，v220 新转正地名自动获得助记反查索引
      expect(SceneAtlasRegistry.lookupAtlasRefs('sabang'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('merauke'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('sulawesi'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('krakatau'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('halmahera'), isNotEmpty);
      // 方向方位与颜色色卡核心词自动获得助记反查索引
      expect(SceneAtlasRegistry.lookupAtlasRefs('utara'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('tenggara'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('atas'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('dalam'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('merah'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('biru langit'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('toska'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('merah marun'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('perunggu'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('kakek'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('keponakan'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('menantu'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('setengah'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('kemarin lusa'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('senin'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('agustus'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('otak'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('jantung'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('paru-paru'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('telapak kaki'), isNotEmpty);
      expect(SceneAtlasRegistry.lookupAtlasRefs('bulu mata'), isNotEmpty);

      for (final atlas in SceneAtlasRegistry.kSceneAtlases) {
        expect(atlas.sourceNote, isNotEmpty,
            reason: '${atlas.id} 必须注明真实图资参考来源');
        // id_unified_map 使用屏幕空间实时碰撞抽稀，随缩放等级 1×–12× 动态避让，不走静态单张距检
        if (atlas.id == 'id_unified_map') {
          expect(atlas.views.single.pins.length, greaterThanOrEqualTo(140));
          expect(SceneAtlasRegistry.atlasForBook('pk_place')?.id, 'id_unified_map');
          expect(SceneAtlasRegistry.atlasForBook('pkp_jawa_bali')?.id, 'id_unified_map');
          expect(SceneAtlasRegistry.atlasForBook('pkp_alam_id')?.id, 'id_unified_map');
          expect(SceneAtlasRegistry.atlasForBook('pkp_china'), isNull);
          expect(SceneAtlasRegistry.atlasForBook('pkp_world_countries'), isNull);
          continue;
        }
        for (final view in atlas.views) {
          for (final sec in view.effectiveSections) {
            final overlaps = SceneAtlasRegistry.findOverlappingPins(
              sec.pins,
              aspectRatio: sec.aspectRatio,
            );
            expect(overlaps, isEmpty,
                reason: '${atlas.id}/${view.id}/${sec.id} 存在重叠标点: $overlaps');
          }
        }
      }
    });

    test('findOverlappingPins 正确识别过近标点并放行合理间距', () {
      final good = fixtureAtlas().views.first.pins;
      expect(
        SceneAtlasRegistry.findOverlappingPins(good, aspectRatio: 1.0),
        isEmpty,
      );

      const bad = [
        AtlasPin(id: 'a', x: 0.50, y: 0.50, wordId: 'mata'),
        AtlasPin(id: 'b', x: 0.53, y: 0.52, wordId: 'hidung'),
      ];
      final hits =
          SceneAtlasRegistry.findOverlappingPins(bad, aspectRatio: 1.0);
      expect(hits, hasLength(1));
      expect(hits.first.a.id, 'a');
      expect(hits.first.b.id, 'b');

      // 矮胖画布（aspectRatio=2.0）下，纵向 0.14 换算后实际仅 0.07 < 0.095
      const wideBad = [
        AtlasPin(id: 'a', x: 0.50, y: 0.40, wordId: 'utara'),
        AtlasPin(id: 'b', x: 0.50, y: 0.54, wordId: 'selatan'),
      ];
      expect(
        SceneAtlasRegistry.findOverlappingPins(wideBad, aspectRatio: 2.0),
        hasLength(1),
      );
    });

    test('lookupAtlasRefs / atlasForBook / hasAnyTopicAtlas 正常索引', () {
      final list = [fixtureAtlas()];
      expect(SceneAtlasRegistry.hasAnyTopicAtlas(atlases: list), isTrue);
      expect(
        SceneAtlasRegistry.hasAtlasForBook('top_测试图解', atlases: list),
        isTrue,
      );
      final refs =
          SceneAtlasRegistry.lookupAtlasRefs('punggung', atlases: list);
      expect(refs, hasLength(1));
      expect(refs.first.view.id, 'back');
      expect(refs.first.pinNumber, 1);
    });
  });

  group('SceneAtlasView 与助记联动组件', () {
    testWidgets('320/390/412px 亮暗双模式零溢出，词卡不遮挡图面', (tester) async {
      final atlas = fixtureAtlas();
      final cards = {
        'kepala': makeCard('kepala', 'kepala', '头；首领', phonetic: '/kêpala/'),
        'tangan': makeCard('tangan', 'tangan', '手；势力', phonetic: '/tangan/'),
        'kaki': makeCard('kaki', 'kaki', '脚；足部', phonetic: '/kaki/'),
        'punggung': makeCard('punggung', 'punggung', '背；脊背'),
        'bahu': makeCard('bahu', 'bahu', '肩膀'),
      };

      for (final width in [320.0, 390.0, 412.0]) {
        for (final b in [Brightness.light, Brightness.dark]) {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            wrap(
              SceneAtlasView(
                atlas: atlas,
                cardsById: cards,
                plannedIds: const {'kepala'},
                onTogglePlan: (_) async {},
                onOpenDetail: (_) {},
              ),
              brightness: b,
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull,
              reason: 'width=$width brightness=$b 不得溢出');

          // 验证底部词卡严格在画布下方，物理上绝不遮挡任何标点
          final cardRect =
              tester.getRect(find.byKey(const ValueKey('atlas.wordCard')));
          final pinRect =
              tester.getRect(find.byKey(const ValueKey('atlas.pin-p3')));
          expect(cardRect.top, greaterThanOrEqualTo(pinRect.bottom),
              reason: '词卡必须位于画布下方，不能盖住热区标点');
        }
      }
    });

    testWidgets('点击标点更新词卡 + initialWordId 自动切视角高亮', (tester) async {
      final atlas = fixtureAtlas();
      final cards = {
        'kepala': makeCard('kepala', 'kepala', '头；首领'),
        'tangan': makeCard('tangan', 'tangan', '手；势力'),
        'kaki': makeCard('kaki', 'kaki', '脚；足部'),
        'punggung': makeCard('punggung', 'punggung', '背；脊背'),
        'bahu': makeCard('bahu', 'bahu', '肩膀'),
      };

      await tester.pumpWidget(
        wrap(
          SceneAtlasView(
            atlas: atlas,
            cardsById: cards,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('kepala'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('atlas.pin-p2')));
      await tester.pumpAndSettle();
      expect(find.text('tangan'), findsOneWidget);

      // 深链跳入背面词条 punggung
      await tester.pumpWidget(
        wrap(
          SceneAtlasView(
            atlas: atlas,
            cardsById: cards,
            initialWordId: 'punggung',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('punggung'), findsOneWidget);
      expect(find.text('背；脊背'), findsOneWidget);
    });

    testWidgets('AtlasMnemonicBanner：未关联不占位，已关联可点跳转', (tester) async {
      await tester.pumpWidget(
        wrap(const AtlasMnemonicBanner(wordId: 'tidak')),
      );
      expect(find.byKey(const ValueKey('atlas.mnemonic-tidak')), findsNothing);

      AtlasRef? tapped;
      await tester.pumpWidget(
        wrap(
          AtlasMnemonicBanner(
            wordId: 'punggung',
            atlases: [fixtureAtlas()],
            onTapRef: (r) => tapped = r,
          ),
        ),
      );
      expect(find.textContaining('测试图解 · 背面 #1'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('atlas.mnemonic-punggung')));
      expect(tapped?.pin.wordId, 'punggung');

      // 分层地图标点展示语义徽章（首都），而非 #N 编号
      await tester.pumpWidget(
        wrap(const AtlasMnemonicBanner(wordId: 'jakarta')),
      );
      expect(find.textContaining('首都'), findsOneWidget);
      expect(find.textContaining('#'), findsNothing);

      // 方向罗盘标点展示自定义徽章（主方位），而非 #N 编号
      await tester.pumpWidget(
        wrap(const AtlasMnemonicBanner(wordId: 'utara')),
      );
      expect(find.textContaining('主方位'), findsOneWidget);
      expect(find.textContaining('#'), findsNothing);
    });
  });

  group('InteractiveTimeClock 与印尼语报时换算', () {
    test('formatIndonesianTime 覆盖整点/一刻/半点/差一刻/过/差/午夜', () {
      expect(formatIndonesianTime(7, 0).phrase, 'pukul tujuh tepat');
      expect(formatIndonesianTime(7, 10).phrase, 'pukul tujuh lewat sepuluh');
      expect(formatIndonesianTime(7, 15).phrase, 'pukul tujuh lewat seperempat');
      expect(formatIndonesianTime(7, 30).phrase, 'pukul setengah delapan');
      expect(formatIndonesianTime(7, 45).phrase, 'pukul delapan kurang seperempat');
      expect(formatIndonesianTime(7, 50).phrase, 'pukul delapan kurang sepuluh');
      expect(formatIndonesianTime(0, 0).phrase, 'pukul dua belas tepat');
      expect(formatIndonesianTime(0, 0).period, 'tengah malam');
      expect(formatIndonesianTime(0, 30).phrase, 'pukul setengah satu');
      expect(formatIndonesianTime(12, 0).period, 'siang');
      expect(formatIndonesianTime(16, 20).phrase, 'pukul empat lewat dua puluh');
      expect(formatIndonesianTime(20, 30).phrase, 'pukul setengah sembilan');
      expect(formatIndonesianTime(20, 30).period, 'malam');
      expect(indonesianNumberWord(29), 'dua puluh sembilan');

      final r0730 = formatIndonesianTime(7, 30).alternatives.map((e) => e.text).toList();
      expect(r0730, contains('pukul tujuh lewat tiga puluh'));
      expect(r0730, contains('pukul tujuh lebih tiga puluh'));
      expect(r0730, contains('jam tujuh tiga puluh'));

      final r1620 = formatIndonesianTime(16, 20).alternatives.map((e) => e.text).toList();
      expect(r1620, contains('pukul empat lebih dua puluh'));
      expect(r1620, contains('pukul enam belas dua puluh'));

      final r0705 = formatIndonesianTime(7, 5).alternatives.map((e) => e.text).toList();
      expect(r0705, contains('jam tujuh kosong lima'));

      final r1200 = formatIndonesianTime(12, 0).alternatives.map((e) => e.text).toList();
      expect(r1200.any((s) => s.contains('tengah hari')), isTrue);

      final r0000 = formatIndonesianTime(0, 0).alternatives.map((e) => e.text).toList();
      expect(r0000, contains('pukul nol nol'));
      final r1300 = formatIndonesianTime(13, 0).alternatives.map((e) => e.text).toList();
      expect(r1300, contains('pukul tiga belas tepat'));

      // 全 1,440 分钟回归断言：绝无三连 nol / 双空格 / kosong nol
      for (var h = 0; h < 24; h++) {
        for (var m = 0; m < 60; m++) {
          final r = formatIndonesianTime(h, m);
          for (final t in [r.phrase, ...r.alternatives.map((a) => a.text)]) {
            expect(t.contains('nol nol nol'), isFalse, reason: '${r.digital}: $t');
            expect(t.contains('  '), isFalse, reason: '${r.digital}: $t');
            expect(t.contains('kosong nol'), isFalse, reason: '${r.digital}: $t');
          }
        }
      }
    });

    testWidgets('按钮步进 / 时段跳转 / 随机自测揭晓均正常联动', (tester) async {
      await tester.pumpWidget(wrap(const InteractiveTimeClock()));
      await tester.pumpAndSettle();

      expect(find.text('07.30'), findsOneWidget);
      expect(find.textContaining('pukul setengah delapan'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('clock.p15')));
      await tester.pumpAndSettle();
      expect(find.text('07.45'), findsOneWidget);
      expect(find.textContaining('pukul delapan kurang seperempat'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('clock.period-Malam')));
      await tester.pumpAndSettle();
      expect(find.text('20.00'), findsOneWidget);
      expect(find.textContaining('pukul delapan tepat'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('clock.quiz')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('clock.reveal')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('clock.reveal')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('clock.phrase')), findsOneWidget);
    });
  });

  group('InteractiveDateBuilder 与印尼语具体日期读写', () {
    test('formatIndonesianDate 覆盖独立日/闰年/星期计算/seribu/seratus/EYD大小写', () {
      final ind = formatIndonesianDate(1945, 8, 17);
      expect(ind.weekdayName, 'Jumat');
      expect(ind.writtenFormal, 'Jumat, 17 Agustus 1945');
      expect(ind.numericDmy, '17/08/1945');
      expect(
        ind.spokenFull,
        'hari Jumat, tanggal tujuh belas bulan Agustus tahun seribu sembilan ratus empat puluh lima',
      );
      expect(ind.specialNote, isNotNull);

      final leap = formatIndonesianDate(2024, 2, 29);
      expect(leap.isLeapYear, isTrue);
      expect(leap.daysInMonth, 29);
      expect(leap.weekdayName, 'Kamis');
      expect(indonesianYearWord(2026), 'dua ribu dua puluh enam');
      expect(indonesianYearWord(2000), 'dua ribu');
      expect(indonesianYearWord(1900), 'seribu sembilan ratus');

      // 非闰年自动夹紧 2 月 29 日 → 28 日
      final nonLeap = formatIndonesianDate(2026, 2, 29);
      expect(nonLeap.day, 28);
      expect(nonLeap.daysInMonth, 28);
    });

    testWidgets('日期步进 / 1945 独立日 / 2024 闰日 / 随机自测联动', (tester) async {
      tester.view.physicalSize = const Size(400, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(wrap(const InteractiveDateBuilder()));
      await tester.pumpAndSettle();
      expect(find.text('17/08/2026'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('date.y1945')));
      await tester.pumpAndSettle();
      expect(find.text('Jumat, 17 Agustus 1945'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('date.y2024')));
      await tester.pumpAndSettle();
      expect(find.text('Kamis, 29 Februari 2024'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('date.y2026')));
      await tester.pumpAndSettle();
      expect(find.text('Sabtu, 28 Februari 2026'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('date.quiz')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('date.reveal')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('date.reveal')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('date.written')), findsOneWidget);
    });
  });

  group('词条别名映射与 initialWordId 智能定位', () {
    test('kAtlasWordAliases 全部别名均命中真实图解标点（零死链）', () {
      expect(SceneAtlasRegistry.kAtlasWordAliases, isNotEmpty);
      for (final entry in SceneAtlasRegistry.kAtlasWordAliases.entries) {
        final refs = SceneAtlasRegistry.lookupAtlasRefs(entry.key);
        expect(
          refs,
          isNotEmpty,
          reason: '别名 ${entry.key} -> ${entry.value} 未命中任何已注册图解标点',
        );
        expect(refs.first.pin.wordId, entry.value);
      }
      expect(SceneAtlasRegistry.lookupAtlasRefs('ibu mertua').first.view.id, 'inlaws');
      expect(SceneAtlasRegistry.lookupAtlasRefs('dini hari').first.view.id, 'clock');
      expect(SceneAtlasRegistry.lookupAtlasRefs('merah darah').first.view.id, 'shades');
      expect(SceneAtlasRegistry.lookupAtlasRefs('di atas').first.view.id, 'spatial');
    });

    testWidgets('AtlasMnemonicBanner 别名词显示「对应」并传递锚点词 ID', (tester) async {
      AtlasRef? tapped;
      await tester.pumpWidget(
        wrap(
          AtlasMnemonicBanner(
            wordId: 'ibu mertua',
            onTapRef: (r) => tapped = r,
          ),
        ),
      );
      expect(find.textContaining('对应 Mertua'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('atlas.mnemonic-ibu mertua')));
      expect(tapped?.pin.wordId, 'mertua');
    });

    testWidgets('时钟与日期拼装器按 initialWordId 自动拨到对应状态', (tester) async {
      expect(timeMinutesForWord('kurang'), 7 * 60 + 45);
      expect(timeMinutesForWord('seperempat'), 7 * 60 + 15);
      expect(timeMinutesForWord('tepat'), 8 * 60);
      expect(timeMinutesForWord('malam'), 20 * 60);
      expect(timeMinutesForWord('tengah malam'), 0);

      await tester.pumpWidget(
        wrap(const InteractiveTimeClock(key: ValueKey('ic_kurang'), initialWordId: 'kurang')),
      );
      await tester.pumpAndSettle();
      expect(find.text('07.45'), findsOneWidget);

      await tester.pumpWidget(
        wrap(const InteractiveDateBuilder(key: ValueKey('id_feb'), initialWordId: 'februari')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kamis, 29 Februari 2024'), findsOneWidget);

      await tester.pumpWidget(
        wrap(const InteractiveDateBuilder(key: ValueKey('id_jum'), initialWordId: 'jumat')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Jumat, 21 Agustus 2026'), findsOneWidget);
    });

    testWidgets('sections 视图底部悬浮卡必须完整显示朗读 / 加入记忆 / 详情按钮', (tester) async {
      final palet = WordCard(
        id: 'palet',
        word: 'palet',
        zh: '调色盘；托盘',
        tier: 't5',
      );
      final stationery = SceneAtlasRegistry.atlasForBook('topc_学习用品')!;
      WordCard? opened;
      await tester.pumpWidget(
        wrap(
          SizedBox(
            width: 390,
            height: 580,
            child: SceneAtlasView(
              atlas: stationery,
              cardsById: {'palet': palet},
              initialWordId: 'palet',
              floatingBottomCard: true,
              onTogglePlan: (_) async {},
              onOpenDetail: (c) => opened = c,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('atlas.floatingBottomCard')), findsOneWidget);
      expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
      expect(find.byIcon(Icons.add_circle_outline_rounded), findsOneWidget);
      expect(find.text('详情'), findsOneWidget);
      await tester.tap(find.text('详情'));
      expect(opened?.id, 'palet');
    });
  });
}
