import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/research_export.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Database> _openMemDb() async {
  final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
  await db.execute('''
    CREATE TABLE words (
      id TEXT PRIMARY KEY,
      word TEXT NOT NULL,
      tier TEXT,
      phrase_tier TEXT,
      phrase_kind TEXT,
      word_class TEXT,
      rank INTEGER,
      no_freq INTEGER DEFAULT 0,
      affixes TEXT,
      topics TEXT,
      user_word INTEGER DEFAULT 0
    )
  ''');
  await db.execute('''
    CREATE TABLE srs (
      card_id TEXT PRIMARY KEY,
      stability REAL DEFAULT 0,
      difficulty REAL DEFAULT 5,
      due INTEGER,
      last_review INTEGER,
      reps INTEGER DEFAULT 0,
      lapses INTEGER DEFAULT 0,
      state INTEGER DEFAULT 0,
      first_seen INTEGER
    )
  ''');
  await db.execute('''
    CREATE TABLE study_log (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      card_id TEXT,
      rating INTEGER,
      ts INTEGER
    )
  ''');
  await db.execute('CREATE TABLE meta (k TEXT PRIMARY KEY, v TEXT)');
  await db.execute('''
    CREATE TABLE grammar_progress (
      card_id TEXT PRIMARY KEY,
      seen_at INTEGER,
      starred INTEGER NOT NULL DEFAULT 0,
      drill_ok INTEGER NOT NULL DEFAULT 0,
      drill_total INTEGER NOT NULL DEFAULT 0
    )
  ''');
  await db.execute('''
    CREATE TABLE user_edit (
      card_id TEXT NOT NULL,
      field TEXT NOT NULL,
      value TEXT,
      ts INTEGER,
      PRIMARY KEY (card_id, field)
    )
  ''');
  await db.execute('''
    CREATE TABLE word_list (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      ids_json TEXT NOT NULL,
      created_at INTEGER
    )
  ''');
  await db.execute(
      'CREATE TABLE plan (card_id TEXT PRIMARY KEY, ts INTEGER NOT NULL)');
  return db;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  test('21-day research export produces exact panel, unbiased recall, and scrubs privacy',
      () async {
    final db = await _openMemDb();
    addTearDown(db.close);

    // Seed words (2 library cards + 1 private custom card)
    await db.insert('words', {
      'id': 'makan',
      'word': 'makan',
      'tier': 't1',
      'word_class': 'v',
      'rank': 12,
      'no_freq': 0,
      'affixes': '',
      'topics': '餐饮食物,日常起居',
      'user_word': 0,
    });
    await db.insert('words', {
      'id': 'membaca',
      'word': 'membaca',
      'tier': 't2',
      'word_class': 'v',
      'rank': 120,
      'no_freq': 0,
      'affixes': 'meN-+baca',
      'topics': '学习教育',
      'user_word': 0,
    });
    await db.insert('words', {
      'id': 'secret_custom_word_xyz',
      'word': 'SUPERSECRETWORD',
      'tier': 'custom',
      'user_word': 1,
    });

    // Reference day: 2026-12-25 14:00 local
    final now = DateTime(2026, 12, 25, 14, 0);
    int dayTs(int daysAgo, int hour, int minute, [int second = 0]) =>
        DateTime(now.year, now.month, now.day)
            .subtract(Duration(days: daysAgo))
            .add(Duration(hours: hour, minutes: minute, seconds: second))
            .millisecondsSinceEpoch;

    // Prior-window event (25 days ago) -> baseline only
    await db.insert('study_log', {
      'card_id': 'makan',
      'rating': 2,
      'ts': dayTs(25, 9, 0),
    });
    // Day 1 of window (20 days ago): review of makan (good -> recalled), new membaca (again -> retry same day)
    await db.insert('study_log', {
      'card_id': 'makan',
      'rating': 2,
      'ts': dayTs(20, 10, 0, 0),
    });
    await db.insert('study_log', {
      'card_id': 'membaca',
      'rating': 0,
      'ts': dayTs(20, 10, 0, 15), // +15s in session
    });
    await db.insert('study_log', {
      'card_id': 'membaca',
      'rating': 2,
      'ts': dayTs(20, 10, 0, 40), // +25s same-day relearn retry
    });
    // Day 18 (2 days ago): review membaca (easy -> recalled), new custom word (good), after >60s break
    await db.insert('study_log', {
      'card_id': 'membaca',
      'rating': 3,
      'ts': dayTs(2, 20, 0, 0),
    });
    await db.insert('study_log', {
      'card_id': 'secret_custom_word_xyz',
      'rating': 2,
      'ts': dayTs(2, 20, 5, 0), // +5m (>60s) -> session break, excluded
    });
    // Today: review makan (again -> lapse on 20d interval)
    await db.insert('study_log', {
      'card_id': 'makan',
      'rating': 0,
      'ts': dayTs(0, 9, 30, 0),
    });

    await db.insert('srs', {
      'card_id': 'makan',
      'stability': 5.5,
      'difficulty': 4.2,
      'due': dayTs(0, 12, 0),
      'last_review': dayTs(0, 9, 30),
      'reps': 3,
      'lapses': 1,
      'state': 2,
      'first_seen': dayTs(25, 9, 0),
    });

    // Sensitive metadata that MUST NEVER leak
    await db.insert('meta', {'k': 'ai_key', 'v': 'sk-SECRET-API-KEY-12345'});
    await db.insert('meta', {'k': 'cloud_sync_code', 'v': 'SYNC-SECRET-999'});
    await db.insert('meta', {
      'k': 'writing_drafts_v1',
      'v': jsonEncode([{'text': 'PRIVATE_DRAFT_CONTENT'}]),
    });
    await db.insert('meta', {
      'k': 'log.search',
      'v': jsonEncode([
        {'t': 'PRIVATE_SEARCH_QUERY', 'ts': dayTs(2, 12, 0)},
      ]),
    });
    await db.insert('meta', {
      'k': 'log.grammar_wrong',
      'v': jsonEncode([
        {'page': 'x-passive', 'ts': dayTs(1, 12, 0), 'q': 'PRIVATE_Q'},
      ]),
    });
    await db.insert('meta', {'k': 'checkin:2026-12-23', 'v': '${dayTs(2, 20, 5)}'});
    await db.insert('meta', {'k': 'checkin:2026-12-25', 'v': '${dayTs(0, 9, 30)}'});
    await db.insert('user_edit', {
      'card_id': 'makan',
      'field': 'mnemonic',
      'value': 'PRIVATE_MNEMONIC_NOTE',
      'ts': dayTs(1, 10, 0),
    });
    await db.insert('grammar_progress', {
      'card_id': 'x-passive',
      'seen_at': dayTs(1, 12, 0),
      'starred': 1,
      'drill_ok': 3,
      'drill_total': 4,
    });

    final bundle = await ResearchExporter.build(
      db,
      window: ResearchWindow.days21,
      participantId: 'P01 隐私姓名!',
      appVersion: '3.2.2',
      buildNumber: '313',
      edition: 'pro',
      platform: 'android',
      timezoneName: 'Asia/Jakarta',
      schemaVersion: 30,
      dataVersion: 214,
      now: now,
    );

    final jsonStr = bundle.toJsonString();
    final enrichedCsv = bundle.toEnrichedCsv();
    final fsrsCsv = bundle.toFsrsCsv();

    // 1) Privacy leaks strictly zero
    for (final secret in [
      'sk-SECRET-API-KEY-12345',
      'SYNC-SECRET-999',
      'PRIVATE_DRAFT_CONTENT',
      'PRIVATE_SEARCH_QUERY',
      'PRIVATE_MNEMONIC_NOTE',
      'SUPERSECRETWORD',
      'secret_custom_word_xyz',
      '隐私姓名',
    ]) {
      expect(jsonStr.contains(secret), isFalse, reason: 'JSON leaked $secret');
      expect(enrichedCsv.contains(secret), isFalse, reason: 'CSV leaked $secret');
      expect(fsrsCsv.contains(secret), isFalse, reason: 'FSRS CSV leaked $secret');
    }

    // 2) Core longitudinal correctness
    final meta = bundle.data['meta'] as Map<String, Object?>;
    final baseline = bundle.data['baseline'] as Map<String, Object?>;
    final summary = bundle.data['summary'] as Map<String, Object?>;
    final panel = bundle.data['dailyPanel'] as List;

    expect(meta['participantId'], 'P01');
    expect(panel.length, 21);
    expect(baseline['priorTotalAnswers'], 1);
    expect(baseline['priorUniqueWords'], 1);
    expect(baseline['startedFromZeroInWindow'], isFalse);

    expect(summary['activeDays'], 3);
    expect(summary['checkinDays'], 2);
    expect(summary['totalAnswers'], 6);
    expect(summary['uniqueWordsTouched'], 3);
    expect(summary['newWordsIntroduced'], 2); // membaca + custom
    expect(summary['reviewWords'], 1); // makan (seen 25d ago)
    expect(summary['sameDayRelearnEvents'], 1); // membaca retry
    expect(summary['totalStudySeconds'], 40); // 15s + 25s (5m break excluded)

    // Review first-of-day recall: makan d-20 (good), membaca d-2 (easy), makan d-0 (again) => 2/3
    expect(summary['firstOfDayReviewTotal'], 3);
    expect(summary['firstOfDayReviewRecalled'], 2);
    expect(summary['firstOfDayReviewRecallRate'], closeTo(0.6667, 0.001));

    // Custom card pseudonymized deterministically
    final events = bundle.data['events'] as List;
    final customEv = events.firstWhere((e) => (e as Map)['isCustom'] == true) as Map;
    expect(customEv['cardId'].toString(), matches(RegExp(r'^custom_[0-9a-f]{8}$')));

    // Multimodal counts only
    final mm = bundle.data['multimodal'] as Map<String, Object?>;
    expect(mm['searchCountInWindow'], 1);
    expect((mm['grammar'] as Map)['drillOk'], 3);
    expect((mm['grammar'] as Map)['wrongCountInWindow'], 1);
    expect(((mm['workshops'] as Map)['writing'] as Map)['draftCount'], 1);
    expect(((mm['userAssetsCountsOnly'] as Map)['userEditsCount']), 1);

    // 3) CSV structure & filename convention
    expect(enrichedCsv.startsWith('\uFEFFparticipant_id,'), isTrue);
    expect(enrichedCsv.trim().split('\n').length, 7); // header + 6 events
    expect(fsrsCsv.startsWith('card_id,review_time,review_rating,review_state\n'), isTrue);
    expect(fsrsCsv.trim().split('\n').length, 7);

    final fname = ResearchExporter.fileName(
      window: ResearchWindow.days21,
      kind: ResearchExportKind.jsonBundle,
      participantId: 'P01',
      now: now,
    );
    expect(fname, startsWith('katamemo-research-21d-P01-'));
    expect(fname, endsWith('.json'));

    final human = bundle.formatHumanSummary();
    expect(human, contains('编号：P01'));
    expect(human, contains('66.7%'));
  });

  test('sanitizeParticipantId keeps only safe characters and caps length', () {
    expect(ResearchExporter.sanitizeParticipantId('  P-01_a.b / 中文  '), 'P-01_a.b');
    expect(
      ResearchExporter.sanitizeParticipantId('ABCDEFGHIJKLMNOPQRSTUVWXYZ123456').length,
      24,
    );
  });
}
