import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/models.dart';
import 'package:katamemo/telemetry.dart';
import 'package:katamemo/widgets/study_report_sheet.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('学习战报与匿名统计', () {
    test('computeLast14DaysActive 正确统计最近 14 天活跃轨迹', () {
      final now = DateTime(2026, 11, 28, 12);
      final daily = <String, ({int easy, int know, int fuzzy, int forget})>{
        '2026-11-28': (easy: 2, know: 10, fuzzy: 1, forget: 0),
        '2026-11-26': (easy: 0, know: 5, fuzzy: 0, forget: 0),
        '2026-11-15': (easy: 1, know: 0, fuzzy: 0, forget: 0),
        '2026-11-14': (easy: 5, know: 5, fuzzy: 0, forget: 0), // 15 天前，不计入
      };
      final active = computeLast14DaysActive(daily, now: now);
      expect(active.length, 14);
      expect(active.first, isTrue); // 2026-11-15
      expect(active.last, isTrue); // 2026-11-28
      expect(active.where((e) => e).length, 3);
    });

    test('formatStudyReportText 输出完整打卡摘要（含空数据与满数据）', () {
      final empty = StudyReportData(
        generatedAt: DateTime(2026, 11, 28),
        streakDays: 0,
        todayTotal: 0,
        todayNew: 0,
        totalStarted: 0,
        totalEnrolled: 0,
        bands: kEmptyBands,
        recallRate: null,
        medianStabilityDays: null,
        totalStudyMinutes: 0,
        last14DaysActive: List.filled(14, false),
      );
      final emptyTxt = formatStudyReportText(empty);
      expect(emptyTxt, contains('【KataMemo 印尼语学习打卡】2026-11-28'));
      expect(emptyTxt, contains('连续学习：0 天（近14天活跃 0/14 天）'));
      expect(emptyTxt, contains('记忆保持率：—'));

      final rich = StudyReportData(
        generatedAt: DateTime(2026, 11, 28),
        streakDays: 7,
        todayTotal: 25,
        todayNew: 10,
        totalStarted: 180,
        totalEnrolled: 220,
        bands: (
          mastered: 60,
          familiar: 70,
          fair: 30,
          weak: 20,
          newSel: 40,
        ),
        recallRate: 0.88,
        medianStabilityDays: 12.4,
        totalStudyMinutes: 95,
        last14DaysActive: [
          ...List.filled(7, false),
          ...List.filled(7, true),
        ],
        currentBookName: '最高频 340',
      );
      final richTxt = formatStudyReportText(rich);
      expect(richTxt, contains('连续学习：7 天（近14天活跃 7/14 天）'));
      expect(richTxt, contains('掌握 60 · 熟悉 70'));
      expect(richTxt, contains('记忆保持率：88%'));
      expect(richTxt, contains('当前词库：最高频 340'));
    });

    testWidgets('StudyReportCard 正常渲染战报卡片且无溢出', (tester) async {
      final data = StudyReportData(
        generatedAt: DateTime(2026, 11, 28),
        streakDays: 5,
        todayTotal: 20,
        todayNew: 8,
        totalStarted: 120,
        totalEnrolled: 150,
        bands: (
          mastered: 40,
          familiar: 50,
          fair: 20,
          weak: 10,
          newSel: 30,
        ),
        recallRate: 0.85,
        medianStabilityDays: 9.2,
        totalStudyMinutes: 64,
        last14DaysActive: [
          ...List.filled(9, false),
          ...List.filled(5, true),
        ],
        currentBookName: '日常起居',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: StudyReportCard(data: data),
            ),
          ),
        ),
      );
      expect(find.text('KataMemo · 印尼语学习战报'), findsOneWidget);
      expect(find.text('85%'), findsOneWidget);
      expect(find.text('近 14 天活跃轨迹（5/14 天）'), findsOneWidget);
      expect(find.text('64 分钟'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  StudyReportCard(data: data, theme: StudyReportTheme.obsidian),
                  const SizedBox(height: 12),
                  StudyReportCard(data: data, theme: StudyReportTheme.paper),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text('KataMemo · 印尼语学习战报'), findsNWidgets(2));
    });

    test('TelemetryService 生成并持久化随机匿名 UID，且未配 endpoint 时静默跳过', () async {
      final db = AppDb(dbPath: inMemoryDatabasePath);
      final uid1 = await TelemetryService.ensureAnonId(db);
      final uid2 = await TelemetryService.ensureAnonId(db);
      expect(uid1.length, 32);
      expect(uid1, uid2);

      expect(await TelemetryService.isEnabled(db), isTrue);
      await TelemetryService.setEnabled(db, false);
      expect(await TelemetryService.isEnabled(db), isFalse);

      await TelemetryService.ping(db, event: 'app_open');
      await TelemetryService.recordStudyActive(db);
      expect(await TelemetryService.hasSentToday(db, 'study_active'), isFalse);
      await db.close();
    });
  });
}
